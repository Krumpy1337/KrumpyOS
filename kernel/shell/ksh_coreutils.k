enum NodeKind { NODE_NONE, NODE_FILE, NODE_DIR, NODE_VFILE, NODE_VDIR }
enum ShOp { OP_LS, OP_MKDIR, OP_RMDIR, OP_RM, OP_TOUCH, OP_CAT, OP_STAT, OP_WC }

const SH_VNODES = 6;
const SH_MULTI = 1073741824;
const SH_PATH_MAX = 47;

static u8 ksh_home[64];
static int ksh_home_len;
static u8 ksh_pa[64];
static int ksh_pa_len;
static u8 ksh_pb[64];
static int ksh_pb_len;
static int ksh_ls_idx[256];

int cu_find_space(u8* buf, int len) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len) { return -1; }
        if (buf[i] == (u8)32) { return i; }
        i += 1;
    }
    k_warn_limit("cu_find_space");
    return -1;
}

bool cu_has_slash(u8* s, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(s != (u8*)0);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len) { return false; }
        if (s[i] == (u8)47) { return true; }
        i += 1;
    }
    k_warn_limit("cu_has_slash");
    return false;
}

void ksh_home_refresh() {
    assert(sys_ulen >= 0 && sys_ulen <= 31);
    assert(sys_uid >= 0);
    ksh_home_len = vfs_home_path(ksh_home);
    assert(path_is_canonical(ksh_home, ksh_home_len));
}

int sh_resolve(u8* in, int len, u8* out, int* out_len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    ksh_home_refresh();
    let r = path_normalize(vfs_cwd, vfs_cwd_len, ksh_home, ksh_home_len, in, len, out, out_len);
    assert(r != PATH_OK || path_is_canonical(out, *out_len));
    return r;
}

char* sh_vfs_err(int r) {
    assert(r != VFS_OK);
    assert(r >= NO_PARENT && r <= NOT_FOUND);
    if (r == NO_PARENT || r == NOT_FOUND) { return "No such file or directory"; }
    if (r == IS_DIR) { return "Is a directory"; }
    if (r == NOT_DIR) { return "Not a directory"; }
    if (r == EXISTS) { return "File exists"; }
    if (r == FULL) { return "No space left on device"; }
    if (r == READ_ONLY) { return "Read-only file system"; }
    if (r == NOT_EMPTY) { return "Directory not empty"; }
    return "Invalid argument";
}

char* sh_path_err(int r) {
    assert(r != PATH_OK);
    assert(r == PATH_TOO_LONG || r == PATH_EMPTY);
    if (r == PATH_TOO_LONG) { return "File name too long"; }
    return "No such file or directory";
}

void sh_fail(char* cmd, char* verb, u8* arg, int alen, char* err) {
    assert(alen >= 0 && alen <= limit_line_bytes());
    assert((u8)cmd[0] != (u8)0);
    ksh_status = 1;
    con_puts(cmd);
    con_puts(": ");
    if ((u8)verb[0] == (u8)0) {
        con_put_buf(arg, alen);
    } else {
        con_puts(verb);
        con_puts(" '");
        con_put_buf(arg, alen);
        con_putc((u8)39);
    }
    if ((u8)err[0] != (u8)0) { con_puts(": "); con_puts(err); }
    con_putc((u8)10);
}

char* sh_vnode(int i) {
    assert(i >= 0 && i < SH_VNODES);
    assert(SH_VNODES == 6);
    if (i == 0) { return "/dev"; }
    if (i == 1) { return "/dev/ptmx"; }
    if (i == 2) { return "/dev/pts"; }
    if (i == 3) { return "/dev/pts/0"; }
    if (i == 4) { return "/proc"; }
    return "/proc/cpuinfo";
}

int sh_kind(u8* p, int len, int* slot) {
    assert(path_is_canonical(p, len));
    assert(len <= SH_PATH_MAX);
    *slot = -1;
    if (len == 1) { return NODE_DIR; }
    let vk = vfs_virtual_kind(p, len);
    if (vfs_virtual_is_dir(vk)) { return NODE_VDIR; }
    if (vk != VNODE_NONE) { return NODE_VFILE; }
    let id = ramfs_find(p, len);
    if (id < 0) { return NODE_NONE; }
    *slot = id;
    if (ramfs_isdir[id] != 0) { return NODE_DIR; }
    return NODE_FILE;
}

bool sh_is_dir_kind(int k) {
    assert(k >= NODE_NONE && k <= NODE_VDIR);
    assert(NODE_NONE == 0);
    return k == NODE_DIR || k == NODE_VDIR;
}

bool sh_is_virtual_kind(int k) {
    assert(k >= NODE_NONE && k <= NODE_VDIR);
    assert(NODE_NONE == 0);
    return k == NODE_VFILE || k == NODE_VDIR;
}

int sh_open_file(char* cmd, char* verb, u8* arg, int alen) {
    assert(alen >= 0 && alen <= limit_line_bytes());
    assert(con_redir_slot == -1 || ramfs_used[con_redir_slot] != 0);
    let r = sh_resolve(arg, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail(cmd, verb, arg, alen, sh_path_err(r)); return -1; }
    let slot = -1;
    let k = sh_kind(ksh_pa, ksh_pa_len, &slot);
    if (k == NODE_NONE) { sh_fail(cmd, verb, arg, alen, "No such file or directory"); return -1; }
    if (sh_is_dir_kind(k)) { sh_fail(cmd, verb, arg, alen, "Is a directory"); return -1; }
    if (k == NODE_VFILE) { sh_fail(cmd, verb, arg, alen, "Operation not supported"); return -1; }
    assert(slot >= 0 && slot < RAMFS_MAX_FILES);
    return slot;
}

int sh_lookup(u8* arg, int alen) {
    assert(alen >= 0 && alen <= limit_line_bytes());
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    if (sh_resolve(arg, alen, ksh_pa, &ksh_pa_len) != PATH_OK) { return -1; }
    let slot = -1;
    if (sh_kind(ksh_pa, ksh_pa_len, &slot) != NODE_FILE) { return -1; }
    return slot;
}

int sh_create_file(char* cmd, u8* arg, int alen) {
    assert(alen >= 0 && alen <= limit_line_bytes());
    let r = sh_resolve(arg, alen, ksh_pb, &ksh_pb_len);
    if (r != PATH_OK) { sh_fail(cmd, "", arg, alen, sh_path_err(r)); return -1; }
    let slot = -1;
    let v = vfs_open_create(ksh_pb, ksh_pb_len, &slot);
    if (v != VFS_OK) { sh_fail(cmd, "", arg, alen, sh_vfs_err(v)); return -1; }
    assert(slot >= 0 && slot < RAMFS_MAX_FILES);
    assert(ramfs_dlen[slot] == 0 && ramfs_isdir[slot] == 0);
    return slot;
}

bool ksh_ensure_home() {
    ksh_home_refresh();
    assert(path_is_canonical(ksh_home, ksh_home_len));
    assert(ksh_home_len <= SH_PATH_MAX);
    if (ksh_home_len == 1) { return true; }
    let r = vfs_mkdir(ksh_home, ksh_home_len);
    if (r != VFS_OK && r != EXISTS) {
        sh_fail("ksh", "cannot create home directory", ksh_home, ksh_home_len, sh_vfs_err(r));
        return false;
    }
    let slot = -1;
    if (!sh_is_dir_kind(sh_kind(ksh_home, ksh_home_len, &slot))) {
        sh_fail("ksh", "home", ksh_home, ksh_home_len, "Not a directory");
        return false;
    }
    return true;
}

void sh_remove_under(u8* dir, int dlen) {
    assert(path_is_canonical(dir, dlen));
    assert(dlen > 1 && vfs_virtual_kind(dir, dlen) == VNODE_NONE);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) { return; }
        if (ramfs_used[i] != 0 && path_is_under(dir, dlen, ramfs_name_ptr(i), ramfs_nlen[i])) { vfs_free_slot(i); }
        i += 1;
    }
    k_warn_limit("sh_remove_under");
}

void sh_put_padded(int v, int width) {
    assert(v >= 0);
    assert(width >= 0 && width <= 12);
    let digits = 1;
    let t = v;
    let steps = 0;
    while (steps < limit_u64_digits()) {
        steps += 1;
        if (t < 10) { sh_put_spaces(width - digits); con_put_u64((u64)v); return; }
        t = t / 10;
        digits += 1;
    }
    k_warn_limit("sh_put_padded");
}

void sh_put_spaces(int n) {
    assert(n <= 12);
    assert(limit_line_bytes() > 12);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= n) { return; }
        con_putc((u8)32);
        i += 1;
    }
    k_warn_limit("sh_put_spaces");
}

int sh_mode_of(int kind, int slot) {
    assert(kind >= NODE_NONE && kind <= NODE_VDIR);
    assert(slot >= -1 && slot < RAMFS_MAX_FILES);
    let m = 0;
    if (slot >= 0) { m = ramfs_mode[slot]; }
    if (m != 0) { return m; }
    if (sh_is_dir_kind(kind)) { return 493; }
    if (kind == NODE_VFILE) { return 292; }
    return 420;
}

u8 sh_mode_char(int mode, int bit) {
    assert(bit >= 0 && bit <= 8);
    assert(mode >= 0 && mode <= 4095);
    if ((mode & (1 << bit)) == 0) { return (u8)45; }
    let r = bit % 3;
    if (r == 2) { return (u8)114; }
    if (r == 1) { return (u8)119; }
    return (u8)120;
}

void sh_print_mode(int kind, int mode) {
    assert(kind >= NODE_NONE && kind <= NODE_VDIR);
    assert(mode >= 0 && mode <= 4095);
    if (sh_is_dir_kind(kind)) { con_putc((u8)100); } else { con_putc((u8)45); }
    let bit = 8;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (bit < 0) { return; }
        con_putc(sh_mode_char(mode, bit));
        bit -= 1;
    }
    k_warn_limit("sh_print_mode");
}

void sh_name_color(int kind, int mode) {
    assert(kind >= NODE_NONE && kind <= NODE_VDIR);
    assert(mode >= 0 && mode <= 4095);
    if (sh_is_dir_kind(kind)) { vga_set_color(11); return; }
    if (kind == NODE_VFILE) { vga_set_color(14); return; }
    if ((mode & 73) != 0) { vga_set_color(10); return; }
    vga_set_color(15);
}

int sh_ls_item(u8* name, int nlen, int kind, int slot, int flags, int col) {
    assert(nlen > 0 && nlen <= limit_line_bytes());
    assert(col >= 0);
    let mode = sh_mode_of(kind, slot);
    if (ksh_flag(flags, "l")) {
        sh_print_mode(kind, mode);
        let size = 0;
        if (slot >= 0) { size = ramfs_dlen[slot]; }
        sh_put_padded(size, 8);
        con_putc((u8)32);
        sh_name_color(kind, mode);
        con_put_buf(name, nlen);
        vga_set_color(15);
        con_putc((u8)10);
        return 0;
    }
    let c = col;
    if (c > 0 && c + nlen + 2 > 78) { con_putc((u8)10); c = 0; }
    sh_name_color(kind, mode);
    con_put_buf(name, nlen);
    vga_set_color(15);
    con_puts("  ");
    return c + nlen + 2;
}

int sh_ls_virtual(u8* dir, int dlen, int flags, int col) {
    assert(path_is_canonical(dir, dlen));
    assert(col >= 0);
    let c = col;
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= SH_VNODES) { return c; }
        let vp = (u8*)sh_vnode(i);
        let vl = cstr_len(sh_vnode(i));
        if (path_is_child(dir, dlen, vp, vl)) {
            let k = NODE_VFILE;
            if (vfs_virtual_is_dir(vfs_virtual_kind(vp, vl))) { k = NODE_VDIR; }
            let off = dlen + 1;
            if (dlen == 1) { off = 1; }
            c = sh_ls_item((u8*)((int)vp + off), vl - off, k, -1, flags, c);
        }
        i += 1;
    }
    k_warn_limit("sh_ls_virtual");
    return c;
}

int sh_ls_slots(u8* dir, int dlen, int flags, int col) {
    assert(path_is_canonical(dir, dlen));
    assert(col >= 0);
    let n = ls_select(dir, dlen, ksh_flag(flags, "a"), ramfs_names, ramfs_nlen, ramfs_used, limit_ramfs_files(), ksh_ls_idx, RAMFS_MAX_FILES);
    assert(n >= 0 && n <= RAMFS_MAX_FILES);
    let off = dlen + 1;
    if (dlen == 1) { off = 1; }
    let c = col;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= n) { return c; }
        let id = ksh_ls_idx[i];
        assert(path_is_child(dir, dlen, ramfs_name_ptr(id), ramfs_nlen[id]));
        let k = NODE_FILE;
        if (ramfs_isdir[id] != 0) { k = NODE_DIR; }
        c = sh_ls_item((u8*)((int)ramfs_name_ptr(id) + off), ramfs_nlen[id] - off, k, id, flags, c);
        i += 1;
    }
    k_warn_limit("sh_ls_slots");
    return c;
}

void sh_ls_dir(u8* dir, int dlen, int flags) {
    assert(path_is_canonical(dir, dlen));
    assert(flags >= 0);
    let c = 0;
    if (ksh_flag(flags, "a")) {
        c = sh_ls_item((u8*)".", 1, NODE_DIR, -1, flags, c);
        c = sh_ls_item((u8*)"..", 2, NODE_DIR, -1, flags, c);
    }
    c = sh_ls_slots(dir, dlen, flags, c);
    c = sh_ls_virtual(dir, dlen, flags, c);
    if (c > 0) { con_putc((u8)10); }
}

void sh_ls_one(u8* arg, int alen, int flags) {
    assert(alen > 0 && alen <= limit_line_bytes());
    assert(flags >= 0);
    let r = sh_resolve(arg, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("ls", "cannot access", arg, alen, sh_path_err(r)); return; }
    let slot = -1;
    let k = sh_kind(ksh_pa, ksh_pa_len, &slot);
    if (k == NODE_NONE) { sh_fail("ls", "cannot access", arg, alen, "No such file or directory"); return; }
    if (!sh_is_dir_kind(k)) {
        if (sh_ls_item(arg, alen, k, slot, flags, 0) > 0) { con_putc((u8)10); }
        return;
    }
    if ((flags & SH_MULTI) != 0) { con_put_buf(arg, alen); con_puts(":\n"); }
    sh_ls_dir(ksh_pa, ksh_pa_len, flags);
}

void sh_mkdir_one(u8* arg, int alen, int flags) {
    assert(alen > 0 && alen <= limit_line_bytes());
    assert(flags >= 0);
    let r = sh_resolve(arg, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("mkdir", "cannot create directory", arg, alen, sh_path_err(r)); return; }
    let v = VFS_OK;
    if (ksh_flag(flags, "p")) { v = sh_mkdir_parents(ksh_pa, ksh_pa_len); }
    else { v = vfs_mkdir(ksh_pa, ksh_pa_len); }
    if (v != VFS_OK) { sh_fail("mkdir", "cannot create directory", arg, alen, sh_vfs_err(v)); }
}

int sh_mkdir_parents(u8* p, int len) {
    assert(path_is_canonical(p, len));
    assert(len <= SH_PATH_MAX);
    if (len == 1) { return VFS_OK; }
    let i = 1;
    let steps = 0;
    while (steps < limit_ramfs_name()) {
        steps += 1;
        if (i > len) { return VFS_OK; }
        if (i == len || p[i] == (u8)47) {
            let v = sh_mkdir_step(p, i);
            if (v != VFS_OK) { return v; }
        }
        i += 1;
    }
    k_warn_limit("sh_mkdir_parents");
    return VFS_OK;
}

int sh_mkdir_step(u8* p, int len) {
    assert(path_is_canonical(p, len));
    assert(len > 1);
    let slot = -1;
    let k = sh_kind(p, len, &slot);
    if (sh_is_dir_kind(k)) { return VFS_OK; }
    if (k != NODE_NONE) { return NOT_DIR; }
    return vfs_mkdir(p, len);
}

void sh_rmdir_one(u8* arg, int alen, int flags) {
    assert(alen > 0 && alen <= limit_line_bytes());
    assert(flags >= 0);
    let r = sh_resolve(arg, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("rmdir", "failed to remove", arg, alen, sh_path_err(r)); return; }
    let v = vfs_rmdir(ksh_pa, ksh_pa_len);
    if (v != VFS_OK) { sh_fail("rmdir", "failed to remove", arg, alen, sh_vfs_err(v)); }
}

void sh_rm_one(u8* arg, int alen, int flags) {
    assert(alen > 0 && alen <= limit_line_bytes());
    assert(flags >= 0);
    let r = sh_resolve(arg, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("rm", "cannot remove", arg, alen, sh_path_err(r)); return; }
    let slot = -1;
    let k = sh_kind(ksh_pa, ksh_pa_len, &slot);
    let v = VFS_OK;
    if (k == NODE_DIR && ksh_flag(flags, "r")) { v = sh_rm_tree(); }
    else { v = vfs_unlink(ksh_pa, ksh_pa_len); }
    if (v == NOT_FOUND && ksh_flag(flags, "f")) { return; }
    if (v != VFS_OK) { sh_fail("rm", "cannot remove", arg, alen, sh_vfs_err(v)); }
}

int sh_rm_tree() {
    assert(path_is_canonical(ksh_pa, ksh_pa_len));
    assert(ramfs_find(ksh_pa, ksh_pa_len) >= 0 || ksh_pa_len == 1);
    if (ksh_pa_len == 1) { return READ_ONLY; }
    sh_remove_under(ksh_pa, ksh_pa_len);
    return vfs_rmdir(ksh_pa, ksh_pa_len);
}

void sh_touch_one(u8* arg, int alen, int flags) {
    assert(alen > 0 && alen <= limit_line_bytes());
    assert(flags >= 0);
    let r = sh_resolve(arg, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("touch", "cannot touch", arg, alen, sh_path_err(r)); return; }
    let slot = -1;
    if (sh_kind(ksh_pa, ksh_pa_len, &slot) != NODE_NONE) { return; }
    let v = vfs_open_create(ksh_pa, ksh_pa_len, &slot);
    if (v != VFS_OK) { sh_fail("touch", "cannot touch", arg, alen, sh_vfs_err(v)); return; }
    assert(slot >= 0 && slot < RAMFS_MAX_FILES);
    kfs_sync_slot(slot);
}

void sh_cat_one(u8* arg, int alen, int flags) {
    assert(alen > 0 && alen <= limit_line_bytes());
    assert(flags >= 0);
    let r = sh_resolve(arg, alen, ksh_pa, &ksh_pa_len);
    if (r == PATH_OK && vfs_virtual_kind(ksh_pa, ksh_pa_len) == VNODE_CPUINFO) {
        cmd_cpuinfo();
        return;
    }
    let slot = sh_open_file("cat", "", arg, alen);
    if (slot < 0) { return; }
    con_put_buf_long(ramfs_slot_ptr(slot), ramfs_dlen[slot]);
}

char* sh_kind_name(int k) {
    assert(k >= NODE_NONE && k <= NODE_VDIR);
    assert(k != NODE_NONE);
    if (k == NODE_DIR) { return "directory"; }
    if (k == NODE_VDIR) { return "virtual directory"; }
    if (k == NODE_VFILE) { return "virtual file"; }
    return "regular file";
}

void sh_stat_one(u8* arg, int alen, int flags) {
    assert(alen > 0 && alen <= limit_line_bytes());
    assert(flags >= 0);
    let r = sh_resolve(arg, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("stat", "cannot statx", arg, alen, sh_path_err(r)); return; }
    let slot = -1;
    let k = sh_kind(ksh_pa, ksh_pa_len, &slot);
    if (k == NODE_NONE) { sh_fail("stat", "cannot statx", arg, alen, "No such file or directory"); return; }
    let mode = sh_mode_of(k, slot);
    let size = 0;
    if (slot >= 0) { size = ramfs_dlen[slot]; }
    con_puts("  File: "); con_put_buf(ksh_pa, ksh_pa_len);
    con_puts("\n  Size: "); con_put_u64((u64)size);
    con_puts("\t  Type: "); con_puts(sh_kind_name(k));
    con_puts("\nAccess: (0");
    con_putc((u8)(48 + ((mode >> 6) & 7)));
    con_putc((u8)(48 + ((mode >> 3) & 7)));
    con_putc((u8)(48 + (mode & 7)));
    con_putc((u8)47);
    sh_print_mode(k, mode);
    con_puts(")\n");
}

void sh_wc_one(u8* arg, int alen, int flags) {
    assert(alen > 0 && alen <= limit_line_bytes());
    assert(flags >= 0);
    let slot = sh_open_file("wc", "", arg, alen);
    if (slot < 0) { return; }
    let lines = 0;
    let words = ksh_wc_words(ramfs_slot_ptr(slot), ramfs_dlen[slot], &lines);
    con_put_u64((u64)lines); con_putc((u8)32);
    con_put_u64((u64)words); con_putc((u8)32);
    con_put_u64((u64)ramfs_dlen[slot]); con_putc((u8)32);
    con_put_buf(arg, alen); con_putc((u8)10);
}

void sh_apply(int op, u8* arg, int alen, int flags) {
    assert(op >= OP_LS && op <= OP_WC);
    assert(alen > 0 && alen <= limit_line_bytes());
    if (op == OP_LS) { sh_ls_one(arg, alen, flags); }
    if (op == OP_MKDIR) { sh_mkdir_one(arg, alen, flags); }
    if (op == OP_RMDIR) { sh_rmdir_one(arg, alen, flags); }
    if (op == OP_RM) { sh_rm_one(arg, alen, flags); }
    if (op == OP_TOUCH) { sh_touch_one(arg, alen, flags); }
    if (op == OP_CAT) { sh_cat_one(arg, alen, flags); }
    if (op == OP_STAT) { sh_stat_one(arg, alen, flags); }
    if (op == OP_WC) { sh_wc_one(arg, alen, flags); }
}

int sh_count_args(u8* s, int len, int start) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(start >= 0 && start <= len);
    let n = 0;
    let alen = 0;
    let a = ksh_next_arg(s, len, start, &alen);
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (a < 0) { return n; }
        n += 1;
        a = ksh_next_arg(s, len, a + alen, &alen);
    }
    k_warn_limit("sh_count_args");
    return n;
}

void sh_for_each(int op, char* cmd, char* allowed, u8* args, int len) {
    assert(op >= OP_LS && op <= OP_WC);
    assert(len >= 0 && len <= limit_line_bytes());
    let flags = 0;
    let rest = 0;
    let bad = ksh_parse_flags(args, len, allowed, &flags, &rest);
    if (bad != 0) {
        ksh_status = 1;
        con_puts(cmd); con_puts(": invalid option -- '"); con_putc((u8)bad); con_puts("'\n");
        return;
    }
    let count = sh_count_args(args, len, rest);
    if (count == 0 && op == OP_LS) { sh_ls_one((u8*)".", 1, flags); return; }
    if (count == 0) { ksh_status = 1; con_puts(cmd); con_puts(": missing operand\n"); return; }
    if (count > 1) { flags |= SH_MULTI; }
    let alen = 0;
    let a = ksh_next_arg(args, len, rest, &alen);
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (a < 0) { return; }
        sh_apply(op, (u8*)((int)args + a), alen, flags);
        a = ksh_next_arg(args, len, a + alen, &alen);
    }
    k_warn_limit("sh_for_each");
}

void cmd_cd(u8* args, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    if (sh_count_args(args, len, 0) > 1) { ksh_status = 1; con_puts("ksh: cd: too many arguments\n"); return; }
    let arg = args;
    let alen = len;
    if (alen == 0) { arg = (u8*)"~"; alen = 1; }
    let r = sh_resolve(arg, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("ksh: cd", "", arg, alen, sh_path_err(r)); return; }
    let slot = -1;
    let k = sh_kind(ksh_pa, ksh_pa_len, &slot);
    if (k == NODE_NONE) { sh_fail("ksh: cd", "", arg, alen, "No such file or directory"); return; }
    if (!sh_is_dir_kind(k)) { sh_fail("ksh: cd", "", arg, alen, "Not a directory"); return; }
    buf_copy(vfs_cwd, ksh_pa, ksh_pa_len);
    vfs_cwd_len = ksh_pa_len;
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
}

void cmd_pwd() {
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    assert(vfs_cwd_len <= SH_PATH_MAX);
    con_put_buf(vfs_cwd, vfs_cwd_len);
    con_putc((u8)10);
}

bool sh_name_match(u8* p, int len, u8* name, int nlen) {
    assert(path_is_canonical(p, len));
    assert(nlen >= 0);
    if (nlen == 0) { return true; }
    let b = path_basename(p, len);
    assert(b >= 0 && b <= len);
    return buf_eq_buf((u8*)((int)p + b), len - b, name, nlen);
}

void sh_find_print(u8* p, int len, u8* name, int nlen) {
    assert(path_is_canonical(p, len));
    assert(nlen >= 0 && nlen <= limit_line_bytes());
    if (!sh_name_match(p, len, name, nlen)) { return; }
    con_put_buf(p, len);
    con_putc((u8)10);
}

void sh_find_under(u8* dir, int dlen, u8* name, int nlen) {
    assert(path_is_canonical(dir, dlen));
    assert(nlen >= 0 && nlen <= limit_line_bytes());
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) { sh_find_virtual(dir, dlen, name, nlen); return; }
        if (ramfs_used[i] != 0 && ramfs_nlen[i] > dlen && path_is_under(dir, dlen, ramfs_name_ptr(i), ramfs_nlen[i])) {
            sh_find_print(ramfs_name_ptr(i), ramfs_nlen[i], name, nlen);
        }
        i += 1;
    }
    k_warn_limit("sh_find_under");
}

void sh_find_virtual(u8* dir, int dlen, u8* name, int nlen) {
    assert(path_is_canonical(dir, dlen));
    assert(nlen >= 0 && nlen <= limit_line_bytes());
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= SH_VNODES) { return; }
        let v = sh_vnode(i);
        let vl = cstr_len(v);
        if (vl > dlen && path_is_under(dir, dlen, (u8*)v, vl)) { sh_find_print((u8*)v, vl, name, nlen); }
        i += 1;
    }
    k_warn_limit("sh_find_virtual");
}

void cmd_find(u8* args, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    let plen = 0;
    let p = ksh_next_arg(args, len, 0, &plen);
    let start = (u8*)".";
    let slen = 1;
    let npos = 0;
    if (p >= 0 && args[p] != (u8)45) { start = (u8*)((int)args + p); slen = plen; npos = p + plen; }
    let nlen = 0;
    let name = (u8*)0;
    let opt = ksh_next_arg(args, len, npos, &nlen);
    if (opt >= 0) {
        let vlen = 0;
        let v = ksh_next_arg(args, len, opt + nlen, &vlen);
        if (!buf_eq((u8*)((int)args + opt), nlen, "-name") || v < 0) { ksh_status = 1; con_puts("usage: find [path] [-name NAME]\n"); return; }
        name = (u8*)((int)args + v);
        nlen = vlen;
    }
    let r = sh_resolve(start, slen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("find", "", start, slen, sh_path_err(r)); return; }
    let slot = -1;
    let k = sh_kind(ksh_pa, ksh_pa_len, &slot);
    if (k == NODE_NONE) { sh_fail("find", "", start, slen, "No such file or directory"); return; }
    sh_find_print(ksh_pa, ksh_pa_len, name, nlen);
    if (sh_is_dir_kind(k)) { sh_find_under(ksh_pa, ksh_pa_len, name, nlen); }
}

bool sh_append_base(u8* dst, int* dlen, u8* src, int slen) {
    assert(path_is_canonical(dst, *dlen));
    assert(path_is_canonical(src, slen) && slen > 1);
    let b = path_basename(src, slen);
    assert(b > 0 && b < slen);
    let blen = slen - b;
    let pos = *dlen;
    if (pos > 1) { pos += 1; }
    if (pos + blen > SH_PATH_MAX) { return false; }
    dst[pos - 1] = (u8)47;
    buf_copy((u8*)((int)dst + pos), (u8*)((int)src + b), blen);
    *dlen = pos + blen;
    return true;
}

int sh_two_args(char* cmd, u8* args, int len, int* blen_out) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(*blen_out == 0);
    let n = sh_count_args(args, len, 0);
    if (n < 2) { ksh_status = 1; con_puts(cmd); con_puts(": missing file operand\n"); return -1; }
    if (n > 2) { ksh_status = 1; con_puts(cmd); con_puts(": extra operand\n"); return -1; }
    let alen = 0;
    let a = ksh_next_arg(args, len, 0, &alen);
    return ksh_next_arg(args, len, a + alen, blen_out);
}

int sh_resolve_dest(u8* dst, int dlen, int src_kind) {
    assert(path_is_canonical(ksh_pa, ksh_pa_len));
    assert(src_kind != NODE_NONE);
    let r = sh_resolve(dst, dlen, ksh_pb, &ksh_pb_len);
    if (r != PATH_OK) { return -1 - r; }
    let slot = -1;
    let k = sh_kind(ksh_pb, ksh_pb_len, &slot);
    if (sh_is_dir_kind(k) && !(ksh_pb_len == ksh_pa_len && buf_eq_buf(ksh_pb, ksh_pb_len, ksh_pa, ksh_pa_len))) {
        if (!sh_append_base(ksh_pb, &ksh_pb_len, ksh_pa, ksh_pa_len)) { return -1 - PATH_TOO_LONG; }
        k = sh_kind(ksh_pb, ksh_pb_len, &slot);
    }
    return k;
}

void cmd_cp(u8* args, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(con_redir_slot == -1 || ramfs_used[con_redir_slot] != 0);
    let blen = 0;
    let b = sh_two_args("cp", args, len, &blen);
    if (b < 0) { return; }
    let alen = cu_find_space(args, len);
    let r = sh_resolve(args, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("cp", "cannot stat", args, alen, sh_path_err(r)); return; }
    let sid = -1;
    let sk = sh_kind(ksh_pa, ksh_pa_len, &sid);
    if (sk == NODE_NONE) { sh_fail("cp", "cannot stat", args, alen, "No such file or directory"); return; }
    if (sh_is_dir_kind(sk)) { sh_fail("cp", "-r not specified; omitting directory", args, alen, ""); return; }
    if (sk == NODE_VFILE) { sh_fail("cp", "cannot open", args, alen, "Operation not supported"); return; }
    let dst = (u8*)((int)args + b);
    let dk = sh_resolve_dest(dst, blen, sk);
    if (dk < 0) { sh_fail("cp", "cannot create regular file", dst, blen, sh_path_err(-1 - dk)); return; }
    if (ksh_pb_len == ksh_pa_len && buf_eq_buf(ksh_pb, ksh_pb_len, ksh_pa, ksh_pa_len)) {
        ksh_status = 1;
        con_puts("cp: '"); con_put_buf(args, alen); con_puts("' and '"); con_put_buf(dst, blen); con_puts("' are the same file\n");
        return;
    }
    let did = -1;
    let v = vfs_open_create(ksh_pb, ksh_pb_len, &did);
    if (v != VFS_OK) { sh_fail("cp", "cannot create regular file", dst, blen, sh_vfs_err(v)); return; }
    assert(did >= 0 && did != sid);
    buf_copy(ramfs_slot_ptr(did), ramfs_slot_ptr(sid), ramfs_dlen[sid]);
    ramfs_dlen[did] = ramfs_dlen[sid];
    ramfs_mode[did] = ramfs_mode[sid];
    kfs_sync_slot(did);
}

int sh_mv_check(int sk, int dk) {
    assert(sk == NODE_FILE || sk == NODE_DIR);
    assert(dk >= NODE_NONE && dk <= NODE_VDIR);
    if (sh_is_virtual_kind(dk)) { return READ_ONLY; }
    if (dk == NODE_DIR) { return IS_DIR; }
    if (dk == NODE_FILE && sk == NODE_DIR) { return NOT_DIR; }
    if (sk == NODE_DIR && path_is_under(ksh_pa, ksh_pa_len, ksh_pb, ksh_pb_len)) { return BAD_PATH; }
    let plen = path_dirname(ksh_pb, ksh_pb_len);
    assert(plen >= 1 && plen < ksh_pb_len);
    let pslot = -1;
    let pk = sh_kind(ksh_pb, plen, &pslot);
    if (pk == NODE_NONE) { return NO_PARENT; }
    if (sh_is_virtual_kind(pk)) { return READ_ONLY; }
    if (pk != NODE_DIR) { return NOT_DIR; }
    return VFS_OK;
}

void cmd_mv(u8* args, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    let blen = 0;
    let b = sh_two_args("mv", args, len, &blen);
    if (b < 0) { return; }
    let alen = cu_find_space(args, len);
    let r = sh_resolve(args, alen, ksh_pa, &ksh_pa_len);
    if (r != PATH_OK) { sh_fail("mv", "cannot stat", args, alen, sh_path_err(r)); return; }
    let sid = -1;
    let sk = sh_kind(ksh_pa, ksh_pa_len, &sid);
    if (sk == NODE_NONE) { sh_fail("mv", "cannot stat", args, alen, "No such file or directory"); return; }
    if (sh_is_virtual_kind(sk) || ksh_pa_len == 1) { sh_fail("mv", "cannot move", args, alen, sh_vfs_err(READ_ONLY)); return; }
    let dst = (u8*)((int)args + b);
    let dk = sh_resolve_dest(dst, blen, sk);
    if (dk < 0) { sh_fail("mv", "cannot move to", dst, blen, sh_path_err(-1 - dk)); return; }
    if (ksh_pb_len == ksh_pa_len && buf_eq_buf(ksh_pb, ksh_pb_len, ksh_pa, ksh_pa_len)) { return; }
    let v = sh_mv_check(sk, dk);
    if (v != VFS_OK) { sh_fail("mv", "cannot move to", dst, blen, sh_vfs_err(v)); return; }
    v = vfs_rename(sid, ksh_pb, ksh_pb_len);
    if (v != VFS_OK) { sh_fail("mv", "cannot move to", dst, blen, sh_vfs_err(v)); }
}

bool ksh_exec_fs(u8* line, int len) {
    assert(len > 0 && len <= limit_line_bytes());
    assert(line[0] != (u8)32);
    let nlen = 0;
    let n0 = ksh_next_arg(line, len, 0, &nlen);
    assert(n0 == 0);
    let astart = 0;
    let alen = ksh_trim(line, len, nlen, &astart);
    let a = (u8*)((int)line + astart);
    if (buf_eq(line, nlen, "ls")) { sh_for_each(OP_LS, "ls", "al", a, alen); return true; }
    if (buf_eq(line, nlen, "mkdir")) { sh_for_each(OP_MKDIR, "mkdir", "p", a, alen); return true; }
    if (buf_eq(line, nlen, "rmdir")) { sh_for_each(OP_RMDIR, "rmdir", "", a, alen); return true; }
    if (buf_eq(line, nlen, "rm")) { sh_for_each(OP_RM, "rm", "rf", a, alen); return true; }
    if (buf_eq(line, nlen, "touch")) { sh_for_each(OP_TOUCH, "touch", "", a, alen); return true; }
    if (buf_eq(line, nlen, "cat")) { sh_for_each(OP_CAT, "cat", "", a, alen); return true; }
    if (buf_eq(line, nlen, "stat")) { sh_for_each(OP_STAT, "stat", "", a, alen); return true; }
    if (buf_eq(line, nlen, "wc")) { sh_for_each(OP_WC, "wc", "", a, alen); return true; }
    if (buf_eq(line, nlen, "cd")) { cmd_cd(a, alen); return true; }
    if (buf_eq(line, nlen, "pwd")) { cmd_pwd(); return true; }
    if (buf_eq(line, nlen, "cp")) { cmd_cp(a, alen); return true; }
    if (buf_eq(line, nlen, "mv")) { cmd_mv(a, alen); return true; }
    if (buf_eq(line, nlen, "find")) { cmd_find(a, alen); return true; }
    if (buf_eq(line, nlen, "head")) { cmd_head_tail(a, alen, false); return true; }
    if (buf_eq(line, nlen, "tail")) { cmd_head_tail(a, alen, true); return true; }
    return ksh_exec_text(line, nlen, a, alen);
}
