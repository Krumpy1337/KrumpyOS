static int sys_uid;
static u8 sys_root_pw[32];
static int sys_root_pwlen;
static u8 sys_std_user[32];
static int sys_std_ulen;
static u8 sys_std_pw[32];
static int sys_std_pwlen;
static u8 kperm_tmp[128];

bool sys_is_installed() {
    return ramfs_find((u8*)"/etc/installed", 14) >= 0;
}

int kperm_find_ch(u8* s, int start, int len, u8 ch) {
    let i = start;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len) { return -1; }
        if (s[i] == ch) { return i; }
        i += 1;
    }
    k_warn_limit("kperm_fch");
    return -1;
}

void sys_load_passwd() {
    sys_uid = 0;
    buf_copy(sys_root_pw, (u8*)"root", 4); sys_root_pwlen = 4;
    buf_copy(sys_std_user, (u8*)"user", 4); sys_std_ulen = 4;
    buf_copy(sys_std_pw, (u8*)"kos", 3); sys_std_pwlen = 3;
    let id = ramfs_find((u8*)"/etc/passwd", 11);
    if (id < 0 || ramfs_dlen[id] <= 0) { return; }
    let d = ramfs_slot_ptr(id);
    let len = ramfs_dlen[id];
    let nl1 = kperm_find_ch(d, 0, len, (u8)10);
    if (nl1 < 0) { nl1 = len; }
    let c1 = kperm_find_ch(d, 0, nl1, (u8)58);
    if (c1 > 0 && nl1 - c1 - 1 > 0) {
        let rl = nl1 - c1 - 1;
        if (rl > 31) { rl = 31; }
        buf_copy(sys_root_pw, (u8*)((int)d + c1 + 1), rl);
        sys_root_pwlen = rl;
    }
    if (nl1 + 1 >= len) { return; }
    let nl2 = kperm_find_ch(d, nl1 + 1, len, (u8)10);
    if (nl2 < 0) { nl2 = len; }
    let c2 = kperm_find_ch(d, nl1 + 1, nl2, (u8)58);
    if (c2 > nl1 + 1) {
        let ul = c2 - (nl1 + 1);
        if (ul > 31) { ul = 31; }
        buf_copy(sys_std_user, (u8*)((int)d + nl1 + 1), ul);
        sys_std_ulen = ul;
        let pl = nl2 - c2 - 1;
        if (pl > 31) { pl = 31; }
        if (pl > 0) { buf_copy(sys_std_pw, (u8*)((int)d + c2 + 1), pl); sys_std_pwlen = pl; }
    }
}

void sys_save_passwd() {
    let p = 0;
    buf_copy(kperm_tmp, (u8*)"root:", 5); p = 5;
    buf_copy((u8*)((int)kperm_tmp + p), sys_root_pw, sys_root_pwlen); p += sys_root_pwlen;
    kperm_tmp[p] = (u8)10; p += 1;
    buf_copy((u8*)((int)kperm_tmp + p), sys_std_user, sys_std_ulen); p += sys_std_ulen;
    kperm_tmp[p] = (u8)58; p += 1;
    buf_copy((u8*)((int)kperm_tmp + p), sys_std_pw, sys_std_pwlen); p += sys_std_pwlen;
    kperm_tmp[p] = (u8)10; p += 1;
    assert(p > 0 && p <= 5 + 31 + 1 + 31 + 1 + 31 + 1);
    let id = -1;
    let r = vfs_open_create((u8*)"/etc/passwd", 11, &id);
    if (r != VFS_OK) { vfs_report("passwd", (u8*)"/etc/passwd", 11, r); return; }
    assert(id >= 0 && ramfs_isdir[id] == 0);
    buf_copy(ramfs_slot_ptr(id), kperm_tmp, p);
    ramfs_dlen[id] = p;
    ramfs_mode[id] = 384;
    kfs_sync_slot(id);
}

bool sys_check_login(u8* u, int ul, u8* pw, int pl) {
    if (buf_eq(u, ul, "root") && buf_eq_buf(pw, pl, sys_root_pw, sys_root_pwlen)) {
        buf_copy(sys_user, (u8*)"root", 4); sys_ulen = 4; sys_uid = 0;
        return true;
    }
    if (buf_eq_buf(u, ul, sys_std_user, sys_std_ulen) && buf_eq_buf(pw, pl, sys_std_pw, sys_std_pwlen)) {
        buf_copy(sys_user, sys_std_user, sys_std_ulen); sys_ulen = sys_std_ulen; sys_uid = 1000;
        return true;
    }
    return false;
}

bool kperm_is_root() {
    if (sys_uid == 0) { return true; }
    vga_set_color(0x04);
    con_puts("permission denied: root required (use: sudo <cmd>)\n");
    vga_set_color(0x0F);
    return false;
}

bool kperm_can_exec(int slot) {
    if (slot < 0) { return false; }
    if ((ramfs_mode[slot] & 73) != 0) { return true; }
    vga_set_color(0x04);
    con_puts("permission denied: missing execute bit (run: chmod +x ");
    con_put_buf(ramfs_name_ptr(slot), ramfs_nlen[slot]);
    con_puts(")\n");
    vga_set_color(0x0F);
    return false;
}

int kperm_parse_octal(u8* s, int len) {
    if (len != 3) { return -1; }
    let d0 = (int)s[0] - 48;
    let d1 = (int)s[1] - 48;
    let d2 = (int)s[2] - 48;
    if (d0 < 0 || d0 > 7 || d1 < 0 || d1 > 7 || d2 < 0 || d2 > 7) { return -1; }
    return (d0 << 6) | (d1 << 3) | d2;
}

void cmd_chmod(u8* args, int len) {
    let sp = cu_find_space(args, len);
    if (sp <= 0 || sp + 1 >= len) {
        con_puts("usage: chmod <+x|-x|755|644> <file>\n");
        return;
    }
    let fpath = (u8*)((int)args + sp + 1);
    let flen = len - sp - 1;
    let id = vfs_find_rel(fpath, flen);
    if (id < 0) { con_puts("chmod: file not found\n"); return; }
    if (sys_uid != 0 && (buf_starts_with(ramfs_name_ptr(id), ramfs_nlen[id], "/etc/") || buf_starts_with(ramfs_name_ptr(id), ramfs_nlen[id], "/bin/"))) {
        let _ok = kperm_is_root();
        return;
    }
    if (buf_eq(args, sp, "+x")) { ramfs_mode[id] |= 73; }
    else if (buf_eq(args, sp, "-x")) { ramfs_mode[id] &= 438; }
    else {
        let oct = kperm_parse_octal(args, sp);
        if (oct < 0) { con_puts("chmod: invalid mode (use +x, -x, 755, 644)\n"); return; }
        ramfs_mode[id] = oct;
    }
    kfs_sync_slot(id);
    vfs_print_mode(ramfs_isdir[id], ramfs_mode[id]);
    con_puts("  ");
    con_put_buf(ramfs_name_ptr(id), ramfs_nlen[id]);
    con_putc((u8)10);
}

void cmd_id() {
    con_puts("uid="); con_put_u64((u64)sys_uid);
    con_puts("("); con_put_buf(sys_user, sys_ulen);
    con_puts(") groups=");
    if (sys_uid == 0) { con_puts("0(root)\n"); } else { con_puts("1000(users),10(wheel)\n"); }
}
