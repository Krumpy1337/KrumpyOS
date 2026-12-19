const RAMFS_MAX_FILES = 256;
const RAMFS_NAME_BYTES = 48;
const RAMFS_SLOT_BYTES = 32768;
const VFS_PERSIST_NAME_MAX = 44;
const VFS_USER_MAX = 31;

enum VfsResult {
    VFS_OK = 0,
    NO_PARENT = 1,
    IS_DIR = 2,
    NOT_DIR = 3,
    EXISTS = 4,
    FULL = 5,
    BAD_PATH = 6,
    READ_ONLY = 7,
    NOT_EMPTY = 8,
    NOT_FOUND = 9,
}

enum VfsVirtual {
    VNODE_NONE = 0,
    VNODE_PROC = 1,
    VNODE_CPUINFO = 2,
    VNODE_DEV = 3,
    VNODE_PTMX = 4,
    VNODE_PTS = 5,
    VNODE_PTS_N = 6,
}

static u8 ramfs_names[12288];
static int ramfs_nlen[256];
static u8 ramfs_data[8388608];
static int ramfs_dlen[256];
static int ramfs_used[256];
static int ramfs_isdir[256];
static int ramfs_mode[256];
static u8 vfs_cwd[64];
static int vfs_cwd_len;
static u8 vfs_tmp_path[64];
static u8 vfs_norm[64];
static int vfs_norm_len;
static u8 vfs_home_buf[64];
static int vfs_ls_idx[256];

u8* ramfs_name_ptr(int id) {
    return (u8*)((int)ramfs_names + id * RAMFS_NAME_BYTES);
}

u8* ramfs_slot_ptr(int id) {
    return (u8*)((int)ramfs_data + id * RAMFS_SLOT_BYTES);
}

bool vfs_user_name_ok(u8* user, int ulen) {
    if (ulen < 1 || ulen > VFS_USER_MAX) { return false; }
    if (buf_eq(user, ulen, ".") || buf_eq(user, ulen, "..")) { return false; }
    return path_seg_end(user, ulen, 0) == ulen;
}

int vfs_home_path(u8* out) {
    assert(sys_ulen >= 0 && sys_ulen <= VFS_USER_MAX + 1);
    let len = 5;
    if (sys_uid == 0) {
        buf_copy(out, (u8*)"/root", 5);
    } else if (vfs_user_name_ok(sys_user, sys_ulen)) {
        buf_copy(out, (u8*)"/home/", 6);
        buf_copy((u8*)((int)out + 6), sys_user, sys_ulen);
        len = 6 + sys_ulen;
    } else {
        buf_copy(out, (u8*)"/home", 5);
    }
    assert(path_is_canonical(out, len));
    return len;
}

int vfs_normalize_into(u8* path, int len, u8* out, int* out_len) {
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    assert(len >= 0);
    let hlen = vfs_home_path(vfs_home_buf);
    return path_normalize(vfs_cwd, vfs_cwd_len, vfs_home_buf, hlen, path, len, out, out_len);
}

int vfs_resolve_path(u8* path, int len, u8* out) {
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    assert(len >= 0);
    if (len == 0) {
        buf_copy(out, vfs_cwd, vfs_cwd_len);
        return vfs_cwd_len;
    }
    let olen = 0;
    if (vfs_normalize_into(path, len, out, &olen) != PATH_OK) { return -1; }
    return olen;
}

bool vfs_norm_input(u8* path, int len) {
    assert(len >= 0);
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    vfs_norm_len = 0;
    return vfs_normalize_into(path, len, vfs_norm, &vfs_norm_len) == PATH_OK;
}

int ramfs_find(u8* name, int nlen) {
    assert(nlen >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) {
            return -1;
        }
        if (ramfs_used[i] != 0 && ramfs_nlen[i] == nlen) {
            if (buf_eq_buf(ramfs_name_ptr(i), nlen, name, nlen)) {
                return i;
            }
        }
        i += 1;
    }
    k_warn_limit("ramfs_find");
    return -1;
}

int vfs_find_rel(u8* path, int len) {
    assert(len >= 0);
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    if (!vfs_norm_input(path, len)) { return -1; }
    return ramfs_find(vfs_norm, vfs_norm_len);
}

int vfs_pts_number(u8* name, int nlen) {
    assert(path_is_canonical(name, nlen));
    assert(nlen <= PATH_MAX_LEN);
    if (nlen < 10 || nlen > 12 || !buf_starts_with(name, nlen, "/dev/pts/")) { return -1; }
    let id = 0;
    let i = 9;
    let steps = 0;
    while (steps < limit_ramfs_name()) {
        steps += 1;
        if (i >= nlen) { return id; }
        if (name[i] < (u8)48 || name[i] > (u8)57) { return -1; }
        id = id * 10 + ((int)name[i] - 48);
        i += 1;
    }
    k_warn_limit("vfs_pts_number");
    return -1;
}

int vfs_virtual_kind(u8* name, int nlen) {
    assert(path_is_canonical(name, nlen));
    assert(nlen <= PATH_MAX_LEN);
    if (buf_eq(name, nlen, "/proc")) { return VNODE_PROC; }
    if (buf_eq(name, nlen, "/proc/cpuinfo")) { return VNODE_CPUINFO; }
    if (buf_eq(name, nlen, "/dev")) { return VNODE_DEV; }
    if (buf_eq(name, nlen, "/dev/ptmx")) { return VNODE_PTMX; }
    if (buf_eq(name, nlen, "/dev/pts")) { return VNODE_PTS; }
    if (vfs_pts_number(name, nlen) >= 0) { return VNODE_PTS_N; }
    return VNODE_NONE;
}

bool vfs_virtual_is_dir(int kind) {
    assert(kind >= VNODE_NONE && kind <= VNODE_PTS_N);
    assert(VNODE_NONE == 0);
    return kind == VNODE_PROC || kind == VNODE_DEV || kind == VNODE_PTS;
}

bool vfs_in_virtual_tree(u8* name, int nlen) {
    assert(path_is_canonical(name, nlen));
    assert(nlen <= PATH_MAX_LEN);
    if (vfs_virtual_kind(name, nlen) != VNODE_NONE) { return true; }
    return path_is_under((u8*)"/proc", 5, name, nlen) || path_is_under((u8*)"/dev", 4, name, nlen);
}

bool vfs_is_dir_name(u8* name, int nlen) {
    assert(path_is_canonical(name, nlen));
    assert(nlen <= PATH_MAX_LEN);
    if (nlen == 1) { return true; }
    if (vfs_virtual_is_dir(vfs_virtual_kind(name, nlen))) { return true; }
    let id = ramfs_find(name, nlen);
    return id >= 0 && ramfs_isdir[id] != 0;
}

int vfs_parent_state(u8* name, int nlen) {
    assert(path_is_canonical(name, nlen));
    assert(nlen > 1);
    let plen = path_dirname(name, nlen);
    if (vfs_is_dir_name(name, plen)) { return VFS_OK; }
    if (ramfs_find(name, plen) >= 0) { return NOT_DIR; }
    return NO_PARENT;
}

int ramfs_alloc_slot(u8* name, int nlen) {
    assert(path_is_canonical(name, nlen) && nlen <= VFS_PERSIST_NAME_MAX);
    assert(ramfs_find(name, nlen) < 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) {
            return -1;
        }
        if (ramfs_used[i] == 0) {
            ramfs_used[i] = 1;
            ramfs_isdir[i] = 0;
            ramfs_mode[i] = 420;
            if (buf_starts_with(name, nlen, "/bin/")) { ramfs_mode[i] = 493; }
            ramfs_nlen[i] = nlen;
            ramfs_dlen[i] = 0;
            buf_copy(ramfs_name_ptr(i), name, nlen);
            return i;
        }
        i += 1;
    }
    k_warn_limit("ramfs_alloc");
    return -1;
}

int vfs_create_check(u8* name, int nlen) {
    assert(path_is_canonical(name, nlen));
    assert(nlen <= PATH_MAX_LEN);
    if (vfs_in_virtual_tree(name, nlen)) { return READ_ONLY; }
    if (nlen == 1) { return EXISTS; }
    if (nlen > VFS_PERSIST_NAME_MAX) { return BAD_PATH; }
    return vfs_parent_state(name, nlen);
}

int vfs_open_create(u8* path, int len, int* slot) {
    assert(len >= 0);
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    *slot = -1;
    if (!vfs_norm_input(path, len)) { return BAD_PATH; }
    let id = ramfs_find(vfs_norm, vfs_norm_len);
    if (id >= 0) {
        if (ramfs_isdir[id] != 0) { return IS_DIR; }
        ramfs_dlen[id] = 0;
        *slot = id;
        return VFS_OK;
    }
    let r = vfs_create_check(vfs_norm, vfs_norm_len);
    if (r == EXISTS) { return IS_DIR; }
    if (r != VFS_OK) { return r; }
    id = ramfs_alloc_slot(vfs_norm, vfs_norm_len);
    if (id < 0) { return FULL; }
    *slot = id;
    return VFS_OK;
}

int vfs_mkdir(u8* path, int len) {
    assert(len >= 0);
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    if (!vfs_norm_input(path, len)) { return BAD_PATH; }
    if (ramfs_find(vfs_norm, vfs_norm_len) >= 0) { return EXISTS; }
    let r = vfs_create_check(vfs_norm, vfs_norm_len);
    if (r != VFS_OK) { return r; }
    let id = ramfs_alloc_slot(vfs_norm, vfs_norm_len);
    if (id < 0) { return FULL; }
    ramfs_isdir[id] = 1;
    ramfs_mode[id] = 493;
    kfs_sync_slot(id);
    return VFS_OK;
}

char* vfs_strerror(int r) {
    assert(r >= VFS_OK && r <= NOT_FOUND);
    assert(NOT_FOUND == 9);
    if (r == NO_PARENT) { return "no such directory"; }
    if (r == IS_DIR) { return "is a directory"; }
    if (r == NOT_DIR) { return "not a directory"; }
    if (r == EXISTS) { return "file exists"; }
    if (r == FULL) { return "filesystem full"; }
    if (r == BAD_PATH) { return "invalid or too long path"; }
    if (r == READ_ONLY) { return "read-only file system"; }
    if (r == NOT_EMPTY) { return "directory not empty"; }
    if (r == NOT_FOUND) { return "no such file or directory"; }
    return "ok";
}

void vfs_report(char* what, u8* path, int len, int r) {
    assert(r != VFS_OK);
    assert(len >= 0);
    con_puts(what);
    con_puts(": ");
    con_put_buf(path, len);
    con_puts(": ");
    con_puts(vfs_strerror(r));
    con_putc((u8)10);
}

void vfs_cd(u8* path, int len) {
    assert(len >= 0);
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    let ok = false;
    if (len == 0) { ok = vfs_norm_input((u8*)"~", 1); } else { ok = vfs_norm_input(path, len); }
    if (!ok) { vfs_report("cd", path, len, BAD_PATH); return; }
    if (!vfs_is_dir_name(vfs_norm, vfs_norm_len)) {
        let r = NOT_FOUND;
        if (ramfs_find(vfs_norm, vfs_norm_len) >= 0 || vfs_virtual_kind(vfs_norm, vfs_norm_len) != VNODE_NONE) { r = NOT_DIR; }
        vfs_report("cd", path, len, r);
        return;
    }
    buf_copy(vfs_cwd, vfs_norm, vfs_norm_len);
    vfs_cwd_len = vfs_norm_len;
}

bool vfs_dir_has_children(u8* name, int nlen) {
    assert(path_is_canonical(name, nlen));
    assert(RAMFS_NAME_BYTES == PATH_NAME_STRIDE);
    let n = ls_select(name, nlen, true, ramfs_names, ramfs_nlen, ramfs_used, RAMFS_MAX_FILES, vfs_ls_idx, 1);
    return n > 0;
}

void vfs_free_slot(int id) {
    assert(id >= 0 && id < RAMFS_MAX_FILES);
    assert(ramfs_used[id] != 0);
    ramfs_used[id] = 0;
    ramfs_dlen[id] = 0;
    ramfs_isdir[id] = 0;
    kfs_sync_slot(id);
}

int vfs_remove(u8* path, int len, bool want_dir) {
    assert(len >= 0);
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    if (!vfs_norm_input(path, len)) { return BAD_PATH; }
    if (vfs_in_virtual_tree(vfs_norm, vfs_norm_len) || vfs_norm_len == 1) { return READ_ONLY; }
    let id = ramfs_find(vfs_norm, vfs_norm_len);
    if (id < 0) { return NOT_FOUND; }
    if (want_dir && ramfs_isdir[id] == 0) { return NOT_DIR; }
    if (!want_dir && ramfs_isdir[id] != 0) { return IS_DIR; }
    if (want_dir && vfs_dir_has_children(vfs_norm, vfs_norm_len)) { return NOT_EMPTY; }
    vfs_free_slot(id);
    return VFS_OK;
}

int vfs_unlink(u8* path, int len) { return vfs_remove(path, len, false); }

int vfs_rmdir(u8* path, int len) { return vfs_remove(path, len, true); }

int vfs_longest_under(u8* dir, int dlen) {
    assert(path_is_canonical(dir, dlen));
    assert(dlen > 1);
    let longest = dlen;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) { return longest; }
        if (ramfs_used[i] != 0 && ramfs_nlen[i] > longest && path_is_under(dir, dlen, ramfs_name_ptr(i), ramfs_nlen[i])) { longest = ramfs_nlen[i]; }
        i += 1;
    }
    k_warn_limit("vfs_longest_under");
    return longest;
}

void vfs_rename_slot(int id, u8* name, int nlen) {
    assert(id >= 0 && id < RAMFS_MAX_FILES && ramfs_used[id] != 0);
    assert(path_is_canonical(name, nlen) && nlen <= VFS_PERSIST_NAME_MAX);
    buf_copy(ramfs_name_ptr(id), name, nlen);
    ramfs_nlen[id] = nlen;
    kfs_sync_slot(id);
}

void vfs_move_children(u8* from, int flen, u8* to, int tlen) {
    assert(path_is_canonical(from, flen) && flen > 1);
    assert(path_is_canonical(to, tlen) && tlen > 1);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) { return; }
        if (ramfs_used[i] != 0 && ramfs_nlen[i] > flen && path_is_under(from, flen, ramfs_name_ptr(i), ramfs_nlen[i])) {
            let tail = ramfs_nlen[i] - flen;
            buf_copy(vfs_tmp_path, to, tlen);
            buf_copy((u8*)((int)vfs_tmp_path + tlen), (u8*)((int)ramfs_name_ptr(i) + flen), tail);
            vfs_rename_slot(i, vfs_tmp_path, tlen + tail);
        }
        i += 1;
    }
    k_warn_limit("vfs_move_children");
}

int vfs_rename(int id, u8* to, int tlen) {
    assert(id >= 0 && id < RAMFS_MAX_FILES && ramfs_used[id] != 0);
    assert(path_is_canonical(to, tlen) && tlen > 1);
    let from = ramfs_name_ptr(id);
    let flen = ramfs_nlen[id];
    if (tlen > VFS_PERSIST_NAME_MAX) { return BAD_PATH; }
    if (ramfs_isdir[id] != 0 && vfs_longest_under(from, flen) - flen + tlen > VFS_PERSIST_NAME_MAX) { return BAD_PATH; }
    let did = ramfs_find(to, tlen);
    if (did >= 0 && ramfs_isdir[did] != 0) { return IS_DIR; }
    if (did >= 0) { vfs_free_slot(did); }
    if (ramfs_isdir[id] != 0) { vfs_move_children(from, flen, to, tlen); }
    vfs_rename_slot(id, to, tlen);
    return VFS_OK;
}

void vfs_seed_root() {
    assert(RAMFS_MAX_FILES == limit_ramfs_files());
    if (ramfs_find((u8*)"/", 1) >= 0) { return; }
    let id = ramfs_alloc_slot((u8*)"/", 1);
    if (id < 0) { k_warn_limit("vfs_seed_root"); return; }
    ramfs_isdir[id] = 1;
    ramfs_mode[id] = 493;
    kfs_sync_slot(id);
}

void vfs_seed_dir(char* name) {
    let nlen = cstr_len(name);
    assert(path_is_canonical((u8*)name, nlen) && nlen > 1);
    assert(nlen <= VFS_PERSIST_NAME_MAX);
    let r = vfs_mkdir((u8*)name, nlen);
    if (r != VFS_OK && r != EXISTS) { k_warn_limit("vfs_seed_dir"); }
}

void vfs_write_slot(int id, char* content) {
    assert(id >= 0 && id < RAMFS_MAX_FILES);
    assert(ramfs_used[id] != 0 && ramfs_isdir[id] == 0);
    let clen = cstr_len(content);
    if (clen > RAMFS_SLOT_BYTES - 1) { clen = RAMFS_SLOT_BYTES - 1; }
    buf_copy(ramfs_slot_ptr(id), (u8*)content, clen);
    ramfs_dlen[id] = clen;
    kfs_sync_slot(id);
}

void ramfs_seed_file(char* name, char* content) {
    let nlen = cstr_len(name);
    assert(path_is_canonical((u8*)name, nlen));
    let id = -1;
    let r = vfs_open_create((u8*)name, nlen, &id);
    if (r != VFS_OK) { vfs_report("seed", (u8*)name, nlen, r); return; }
    vfs_write_slot(id, content);
}

void vfs_seed_default(char* name, char* content) {
    let nlen = cstr_len(name);
    assert(path_is_canonical((u8*)name, nlen));
    assert(nlen <= VFS_PERSIST_NAME_MAX);
    if (ramfs_find((u8*)name, nlen) >= 0) { return; }
    ramfs_seed_file(name, content);
}

void vfs_seed() {
    vfs_seed_root();
    vfs_seed_dir("/bin");
    vfs_seed_dir("/etc");
    vfs_seed_dir("/src");
    vfs_seed_dir("/home");
    vfs_seed_dir("/root");
    vfs_seed_default("/hello.k", "int main() {\n    print(\"hello from kOS\\n\");\n    return 0;\n}\n");
}

void vfs_reset_cwd() {
    vfs_cwd[0] = (u8)47;
    vfs_cwd_len = 1;
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
}

void vfs_init() {
    vfs_reset_cwd();
    vfs_seed();
    vfs_seed_default("/src/hello.c", "#include <stdio.h>\n\nint main() {\n    int i = 0;\n    while (i < 3) {\n        printf(\"Hello from C on kOS!\\n\");\n        i++;\n    }\n    return 0;\n}\n");
    vfs_seed_default("/etc/motd", "kOS 0.2.0 (kcore x86_64)\n");
    vfs_seed_default("/etc/hostname", "kos\n");
    vfs_seed_default("/etc/version", "kOS 0.2.0 (kcore x86_64)\n");
    vfs_seed_default("/etc/kpkg.conf", "10.0.0.73\n");
    vfs_seed_default("/bin/kwm", "kwm 0.2.0 Window Maker desktop for kOS\n");
    vfs_seed_default("/bin/kterm", "kterm 0.2.0 bash-style color terminal\n");
}

void vfs_print_mode(int isdir, int mode) {
    if (isdir != 0) { con_putc((u8)100); } else { con_putc((u8)45); }
    let m = mode;
    if (m == 0) { if (isdir != 0) { m = 493; } else { m = 420; } }
    if ((m & 256) != 0) { con_putc((u8)114); } else { con_putc((u8)45); }
    if ((m & 128) != 0) { con_putc((u8)119); } else { con_putc((u8)45); }
    if ((m & 64) != 0) { con_putc((u8)120); } else { con_putc((u8)45); }
    if ((m & 32) != 0) { con_putc((u8)114); } else { con_putc((u8)45); }
    if ((m & 16) != 0) { con_putc((u8)119); } else { con_putc((u8)45); }
    if ((m & 8) != 0) { con_putc((u8)120); } else { con_putc((u8)45); }
    if ((m & 4) != 0) { con_putc((u8)114); } else { con_putc((u8)45); }
    if ((m & 2) != 0) { con_putc((u8)119); } else { con_putc((u8)45); }
    if ((m & 1) != 0) { con_putc((u8)120); } else { con_putc((u8)45); }
}

void vfs_ls_one(int i) {
    assert(i >= 0 && i < RAMFS_MAX_FILES);
    assert(ramfs_used[i] != 0);
    let np = ramfs_name_ptr(i);
    let base = path_basename(np, ramfs_nlen[i]);
    let bp = (u8*)((int)np + base);
    let bl = ramfs_nlen[i] - base;
    vga_set_color(0x07);
    vfs_print_mode(ramfs_isdir[i], ramfs_mode[i]);
    con_puts("  ");
    if (ramfs_isdir[i] != 0) {
        vga_set_color(0x0B);
        con_put_buf(bp, bl);
        con_puts("/\n");
        vga_set_color(0x0F);
        return;
    }
    if ((ramfs_mode[i] & 73) != 0) { vga_set_color(0x0A); } else { vga_set_color(0x0F); }
    con_put_buf(bp, bl);
    vga_set_color(0x07);
    con_puts(" (");
    con_put_u64((u64)ramfs_dlen[i]);
    con_puts(" B)\n");
    vga_set_color(0x0F);
}

void vfs_ls_virtual_line(bool isdir, char* label) {
    assert(cstr_len(label) > 0);
    assert(cstr_len(label) <= PATH_MAX_LEN);
    vga_set_color(0x07);
    if (isdir) { con_puts("dr-xr-xr-x  "); vga_set_color(0x0B); } else { con_puts("-r--r--r--  "); vga_set_color(0x0F); }
    con_puts(label);
    if (isdir) { con_putc((u8)47); }
    con_putc((u8)10);
    vga_set_color(0x0F);
}

void vfs_ls_virtual_children(u8* dir, int dlen) {
    assert(path_is_canonical(dir, dlen));
    assert(dlen <= PATH_MAX_LEN);
    if (dlen == 1) {
        vfs_ls_virtual_line(true, "dev");
        vfs_ls_virtual_line(true, "proc");
        return;
    }
    let kind = vfs_virtual_kind(dir, dlen);
    if (kind == VNODE_PROC) { vfs_ls_virtual_line(false, "cpuinfo"); }
    if (kind == VNODE_DEV) {
        vfs_ls_virtual_line(false, "ptmx");
        vfs_ls_virtual_line(true, "pts");
    }
    if (kind == VNODE_PTS) { vfs_ls_virtual_line(false, "0"); }
}

void vfs_ls_print(int n) {
    assert(n >= 0 && n <= RAMFS_MAX_FILES);
    assert(RAMFS_MAX_FILES == limit_ramfs_files());
    let k = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (k >= n) { return; }
        vfs_ls_one(vfs_ls_idx[k]);
        k += 1;
    }
    k_warn_limit("vfs_ls_print");
}

int vfs_ls_dir(u8* path, int len, bool show_all) {
    assert(len >= 0);
    assert(RAMFS_NAME_BYTES == PATH_NAME_STRIDE);
    if (len == 0) { if (!vfs_norm_input((u8*)".", 1)) { return BAD_PATH; } }
    else if (!vfs_norm_input(path, len)) { return BAD_PATH; }
    if (!vfs_is_dir_name(vfs_norm, vfs_norm_len)) {
        if (ramfs_find(vfs_norm, vfs_norm_len) >= 0 || vfs_virtual_kind(vfs_norm, vfs_norm_len) != VNODE_NONE) { return NOT_DIR; }
        return NOT_FOUND;
    }
    if (show_all) {
        vfs_ls_virtual_line(true, ".");
        vfs_ls_virtual_line(true, "..");
    }
    let n = ls_select(vfs_norm, vfs_norm_len, show_all, ramfs_names, ramfs_nlen, ramfs_used, RAMFS_MAX_FILES, vfs_ls_idx, RAMFS_MAX_FILES);
    vfs_ls_print(n);
    vfs_ls_virtual_children(vfs_norm, vfs_norm_len);
    return VFS_OK;
}

void vfs_ls() {
    let r = vfs_ls_dir((u8*)".", 1, false);
    if (r != VFS_OK) { vfs_report("ls", vfs_cwd, vfs_cwd_len, r); }
}

void vfs_cat(u8* path, int len) {
    assert(len >= 0);
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    if (!vfs_norm_input(path, len)) { vfs_report("cat", path, len, BAD_PATH); return; }
    let kind = vfs_virtual_kind(vfs_norm, vfs_norm_len);
    if (kind == VNODE_CPUINFO) {
        cmd_cpuinfo();
        return;
    }
    if (vfs_is_dir_name(vfs_norm, vfs_norm_len)) { vfs_report("cat", path, len, IS_DIR); return; }
    let id = ramfs_find(vfs_norm, vfs_norm_len);
    if (id < 0) { vfs_report("cat", path, len, NOT_FOUND); return; }
    con_put_buf_long(ramfs_slot_ptr(id), ramfs_dlen[id]);
}

void vfs_rm(u8* path, int len) {
    let r = vfs_unlink(path, len);
    if (r != VFS_OK) { vfs_report("rm", path, len, r); return; }
    con_puts("removed ");
    con_put_buf(path, len);
    con_putc((u8)10);
}
