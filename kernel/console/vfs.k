const RAMFS_MAX_FILES = 64;
const RAMFS_NAME_BYTES = 48;
const RAMFS_SLOT_BYTES = 32768;

static u8 ramfs_names[3072];
static int ramfs_nlen[64];
static u8 ramfs_data[2097152];
static int ramfs_dlen[64];
static int ramfs_used[64];
static int ramfs_isdir[64];
static u8 vfs_cwd[64];
static int vfs_cwd_len;
static u8 vfs_tmp_path[64];

int vfs_resolve_path(u8* path, int len, u8* out) {
    if (len <= 0) {
        buf_copy(out, vfs_cwd, vfs_cwd_len);
        return vfs_cwd_len;
    }
    if (path[0] == (u8)47) {
        let clen = len;
        if (clen > 47) { clen = 47; }
        buf_copy(out, path, clen);
        return clen;
    }
    if (vfs_cwd_len <= 1) {
        let clen = len;
        if (clen > 47) { clen = 47; }
        buf_copy(out, path, clen);
        return clen;
    }
    let pos = vfs_cwd_len;
    if (pos > 30) { pos = 30; }
    buf_copy(out, vfs_cwd, pos);
    out[pos] = (u8)47;
    pos = pos + 1;
    let rem = 47 - pos;
    let clen = len;
    if (clen > rem) { clen = rem; }
    buf_copy((u8*)((int)out + pos), path, clen);
    return pos + clen;
}

int vfs_find_rel(u8* path, int len) {
    let rlen = vfs_resolve_path(path, len, vfs_tmp_path);
    let id = ramfs_find(vfs_tmp_path, rlen);
    if (id >= 0) { return id; }
    return ramfs_find(path, len);
}

u8* ramfs_name_ptr(int id) {
    return (u8*)((int)ramfs_names + id * RAMFS_NAME_BYTES);
}

u8* ramfs_slot_ptr(int id) {
    return (u8*)((int)ramfs_data + id * RAMFS_SLOT_BYTES);
}

void vfs_mkdir(u8* path, int len) {
    let rlen = vfs_resolve_path(path, len, vfs_tmp_path);
    let id = ramfs_alloc_slot(vfs_tmp_path, rlen);
    if (id < 0) { con_puts("mkdir: filesystem full\n"); return; }
    ramfs_isdir[id] = 1;
    ramfs_dlen[id] = 0;
    kfs_sync_slot(id);
}

void vfs_cd(u8* path, int len) {
    if (len == 0 || buf_eq(path, len, "/") || buf_eq(path, len, "..")) {
        vfs_cwd[0] = (u8)47;
        vfs_cwd_len = 1;
        return;
    }
    let rlen = vfs_resolve_path(path, len, vfs_tmp_path);
    let id = ramfs_find(vfs_tmp_path, rlen);
    if (id < 0 || ramfs_isdir[id] == 0) {
        con_puts("cd: not a directory: ");
        con_put_buf(path, len);
        con_putc((u8)10);
        return;
    }
    buf_copy(vfs_cwd, vfs_tmp_path, rlen);
    vfs_cwd_len = rlen;
}

int ramfs_find(u8* name, int nlen) {
    assert(nlen >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) {
            return -1;
        }
        if (ramfs_used[i] != 0 && ramfs_nlen[i] == nlen) {
            if (buf_eq_buf(ramfs_name_ptr(i), nlen, name, nlen)) {
                return i;
            }
        }
        i = i + 1;
    }
    k_warn_limit("ramfs_find");
    return -1;
}

int ramfs_alloc_slot(u8* name, int nlen) {
    let existing = ramfs_find(name, nlen);
    if (existing >= 0) {
        ramfs_dlen[existing] = 0;
        ramfs_isdir[existing] = 0;
        return existing;
    }
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) {
            return -1;
        }
        if (ramfs_used[i] == 0) {
            ramfs_used[i] = 1;
            ramfs_isdir[i] = 0;
            let clen = nlen;
            if (clen > 47) { clen = 47; }
            ramfs_nlen[i] = clen;
            ramfs_dlen[i] = 0;
            buf_copy(ramfs_name_ptr(i), name, clen);
            return i;
        }
        i = i + 1;
    }
    k_warn_limit("ramfs_alloc");
    return -1;
}

void ramfs_seed_file(char* name, char* content) {
    let nlen = cstr_len(name);
    let clen = cstr_len(content);
    let id = ramfs_alloc_slot((u8*)name, nlen);
    if (id < 0) { return; }
    if (clen > RAMFS_SLOT_BYTES - 1) { clen = RAMFS_SLOT_BYTES - 1; }
    buf_copy(ramfs_slot_ptr(id), (u8*)content, clen);
    ramfs_dlen[id] = clen;
}

void vfs_init() {
    vfs_cwd[0] = (u8)47;
    vfs_cwd_len = 1;
    vfs_mkdir((u8*)"/bin", 4);
    vfs_mkdir((u8*)"/etc", 4);
    vfs_mkdir((u8*)"/home", 5);
    vfs_mkdir((u8*)"/src", 4);
    ramfs_seed_file("hello.k", "int main() {\n    print(\"hello from kcore\\n\");\n    return 0;\n}\n");
    ramfs_seed_file("/etc/motd", "kcore 0.1.1 (x86_64)\n");
    ramfs_seed_file("/etc/hostname", "kcore\n");
    ramfs_seed_file("/etc/version", "kcore 0.1.1 x86_64\n");
    ramfs_seed_file("/etc/kpkg.conf", "10.0.0.73\n");
    ramfs_seed_file("/bin/kwm", "kwm 0.1.1 NeXTSTEP Window Maker desktop\n");
    ramfs_seed_file("/bin/kterm", "kterm 0.1.1 bash-style color terminal\n");
}

void vfs_ls() {
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) {
            con_puts("  /proc/cpuinfo\n");
            return;
        }
        if (ramfs_used[i] != 0) {
            con_puts("  ");
            con_put_buf(ramfs_name_ptr(i), ramfs_nlen[i]);
            if (ramfs_isdir[i] != 0) {
                con_puts("/ (dir)\n");
            } else {
                con_puts(" (");
                con_put_u64((u64)ramfs_dlen[i]);
                con_puts(" B)\n");
            }
        }
        i = i + 1;
    }
    k_warn_limit("vfs_ls");
}

void vfs_cat(u8* path, int len) {
    if (buf_eq(path, len, "/proc/cpuinfo") || buf_eq(path, len, "cpuinfo")) {
        cmd_cpuinfo();
        return;
    }
    let id = vfs_find_rel(path, len);
    if (id < 0) {
        con_puts("cat: no such file: ");
        con_put_buf(path, len);
        con_putc((u8)10);
        return;
    }
    con_put_buf_long(ramfs_slot_ptr(id), ramfs_dlen[id]);
}

void vfs_rm(u8* path, int len) {
    let id = vfs_find_rel(path, len);
    if (id < 0) {
        con_puts("rm: no such file: ");
        con_put_buf(path, len);
        con_putc((u8)10);
        return;
    }
    ramfs_used[id] = 0;
    ramfs_dlen[id] = 0;
    ramfs_isdir[id] = 0;
    kfs_sync_slot(id);
    con_puts("removed ");
    con_put_buf(path, len);
    con_putc((u8)10);
}
