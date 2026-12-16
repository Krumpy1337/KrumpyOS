static u8 ramfs_names[512];
static int ramfs_nlen[16];
static u8 ramfs_data[32768];
static int ramfs_dlen[16];
static int ramfs_used[16];
static int ramfs_isdir[16];
static u8 vfs_cwd[64];
static int vfs_cwd_len;

void vfs_mkdir(u8* path, int len) {
    let id = ramfs_alloc_slot(path, len);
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
    let id = ramfs_find(path, len);
    if (id < 0 || ramfs_isdir[id] == 0) {
        con_puts("cd: not a directory: ");
        con_put_buf(path, len);
        con_putc((u8)10);
        return;
    }
    let clen = len;
    if (clen > 63) { clen = 63; }
    buf_copy(vfs_cwd, path, clen);
    vfs_cwd_len = clen;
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
            let slot = (u8*)((int)ramfs_names + i * 32);
            if (buf_eq_buf(slot, nlen, name, nlen)) {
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
            let clen = nlen;
            if (clen > 31) { clen = 31; }
            ramfs_nlen[i] = clen;
            ramfs_dlen[i] = 0;
            buf_copy((u8*)((int)ramfs_names + i * 32), name, clen);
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
    if (id < 0) {
        return;
    }
    if (clen > 2047) { clen = 2047; }
    buf_copy((u8*)((int)ramfs_data + id * 2048), (u8*)content, clen);
    ramfs_dlen[id] = clen;
}

void vfs_init() {
    vfs_cwd[0] = (u8)47;
    vfs_cwd_len = 1;
    vfs_mkdir((u8*)"/etc", 4);
    vfs_mkdir((u8*)"/bin", 4);
    vfs_mkdir((u8*)"/home", 5);
    ramfs_seed_file("hello.k", "int main() {\n    print(\"hello from kcore\\n\");\n    return 0;\n}\n");
    ramfs_seed_file("/etc/motd", "kcore 0.1.0 (x86_64)\n");
    ramfs_seed_file("/etc/hostname", "kcore\n");
    ramfs_seed_file("/etc/version", "kcore 0.1.0 x86_64\n");
}

void vfs_ls() {
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) {
            con_puts("  /bin/ksh  /bin/k  /proc/cpuinfo\n");
            return;
        }
        if (ramfs_used[i] != 0) {
            con_puts("  ");
            con_put_buf((u8*)((int)ramfs_names + i * 32), ramfs_nlen[i]);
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
    let id = ramfs_find(path, len);
    if (id < 0) {
        con_puts("cat: no such file: ");
        con_put_buf(path, len);
        con_putc((u8)10);
        return;
    }
    con_put_buf_long((u8*)((int)ramfs_data + id * 2048), ramfs_dlen[id]);
}

void vfs_rm(u8* path, int len) {
    let id = ramfs_find(path, len);
    if (id < 0) {
        con_puts("rm: no such file: ");
        con_put_buf(path, len);
        con_putc((u8)10);
        return;
    }
    ramfs_used[id] = 0;
    ramfs_dlen[id] = 0;
    kfs_sync_slot(id);
    con_puts("removed ");
    con_put_buf(path, len);
    con_putc((u8)10);
}
