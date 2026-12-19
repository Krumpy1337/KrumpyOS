static u32 kwm_bg_col;
static u8 kdm_user[32];
static int kdm_ulen;
static u8 kdm_pw[32];
static int kdm_plen;
static int kdm_focus;
static int kdm_err;
static int kdm_done;
static int kdm_text_mode;

static u8 ki_g_host[32];
static int ki_g_hlen;
static u8 ki_g_rpw[32];
static int ki_g_rplen;
static u8 ki_g_user[32];
static int ki_g_ulen;
static u8 ki_g_upw[32];
static int ki_g_uplen;
static int ki_g_field;
static int ki_g_state;

void kdm_draw_stars(int x, int y, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_name()) {
        steps += 1;
        if (i >= count) { return; }
        fb_back_char(x + i * 8, y, (u8)42, (u32)0x00141414, 1);
        i += 1;
    }
    k_warn_limit("kdm_stars");
}

void kdm_render() {
    let bg = kwm_bg_col;
    if (bg == (u32)0) { bg = (u32)0x009FB6D1; }
    fb_back_rect(0, 0, fb_w, fb_h, bg);
    let w = 380;
    let h = 276;
    let x = (fb_w - w) / 2;
    let y = (fb_h - h) / 2;
    fb_back_rect(x + 5, y + 5, w, h, (u32)0x004A5A70);
    fb_back_rect(x, y, w, h, (u32)0x00EAE6E2);
    fb_back_rect(x, y, w, 24, (u32)0x00222222);
    fb_back_outline(x, y, w, h, (u32)0x00111111);
    fb_back_text(x + 12, y + 8, "kOS 0.2.0 - Workspace Login (kdm)", (u32)0x00FFFFFF, 1);
    fb_back_rect(x + 18, y + 40, 44, 44, (u32)0x00141414);
    fb_back_text(x + 27, y + 54, "K", (u32)0x00FFFFFF, 2);
    fb_back_text(x + 76, y + 44, "Welcome to kOS", (u32)0x00141414, 2);
    fb_back_text(x + 76, y + 68, "kcore kernel", (u32)0x00555555, 1);
    fb_back_text(x + 180, y + 68, arch_name(), (u32)0x00555555, 1);
    fb_back_text(x + 18, y + 102, "Username:", (u32)0x00222222, 1);
    fb_back_rect(x + 18, y + 116, w - 36, 22, (u32)0x00FFFFFF);
    let uc = (u32)0x00666666;
    if (kdm_focus == 0) { uc = (u32)0x002255AA; }
    fb_back_outline(x + 18, y + 116, w - 36, 22, uc);
    let ux = kterm_draw_str_px(x + 24, y + 123, kdm_user, kdm_ulen, (u32)0x00141414);
    if (kdm_focus == 0) { fb_back_rect(ux + 1, y + 121, 2, 12, (u32)0x002255AA); }
    fb_back_text(x + 18, y + 148, "Password:", (u32)0x00222222, 1);
    fb_back_rect(x + 18, y + 162, w - 36, 22, (u32)0x00FFFFFF);
    let pc = (u32)0x00666666;
    if (kdm_focus == 1) { pc = (u32)0x002255AA; }
    fb_back_outline(x + 18, y + 162, w - 36, 22, pc);
    kdm_draw_stars(x + 24, y + 169, kdm_plen);
    if (kdm_focus == 1) { fb_back_rect(x + 25 + kdm_plen * 8, y + 167, 2, 12, (u32)0x002255AA); }
    if (kdm_err != 0) { fb_back_text(x + 18, y + 194, "Invalid username or password", (u32)0x00AA2222, 1); }
    kwm_bevel(x + 18, y + 216, 108, 26, (u32)0x00D4C4CC);
    fb_back_text(x + 42, y + 225, "Sign In", (u32)0x00141414, 1);
    kwm_bevel(x + 136, y + 216, 112, 26, (u32)0x00D8D4D0);
    fb_back_text(x + 148, y + 225, "Switch User", (u32)0x00141414, 1);
    kwm_bevel(x + 258, y + 216, 104, 26, (u32)0x00D8D4D0);
    fb_back_text(x + 276, y + 225, "Text ksh", (u32)0x00141414, 1);
    fb_present();
    fb_front_cursor(mouse_x, mouse_y);
}

void kdm_try_login() {
    if (sys_check_login(kdm_user, kdm_ulen, kdm_pw, kdm_plen)) {
        kdm_done = 1;
        kdm_err = 0;
        return;
    }
    kdm_err = 1;
    kdm_plen = 0;
}

void kdm_key(u8 ch) {
    if (ch == (u8)9) { kdm_focus = 1 - kdm_focus; return; }
    if (ch == (u8)10) {
        if (kdm_focus == 0) { kdm_focus = 1; return; }
        kdm_try_login();
        return;
    }
    if (ch == (u8)8 || ch == (u8)127) {
        if (kdm_focus == 0 && kdm_ulen > 0) { kdm_ulen -= 1; }
        if (kdm_focus == 1 && kdm_plen > 0) { kdm_plen -= 1; }
        return;
    }
    if (ch >= (u8)32 && ch <= (u8)126) {
        if (kdm_focus == 0 && kdm_ulen < 28) { kdm_user[kdm_ulen] = ch; kdm_ulen += 1; }
        if (kdm_focus == 1 && kdm_plen < 28) { kdm_pw[kdm_plen] = ch; kdm_plen += 1; }
    }
}

void kdm_click(int mx, int my) {
    let x = (fb_w - 380) / 2;
    let y = (fb_h - 276) / 2;
    if (mx >= x + 18 && mx < x + 362 && my >= y + 116 && my < y + 138) { kdm_focus = 0; return; }
    if (mx >= x + 18 && mx < x + 362 && my >= y + 162 && my < y + 184) { kdm_focus = 1; return; }
    if (my >= y + 216 && my < y + 242) {
        if (mx >= x + 18 && mx < x + 126) { kdm_try_login(); return; }
        if (mx >= x + 136 && mx < x + 248) {
            if (buf_eq(kdm_user, kdm_ulen, "root")) {
                buf_copy(kdm_user, sys_std_user, sys_std_ulen); kdm_ulen = sys_std_ulen;
            } else {
                buf_copy(kdm_user, (u8*)"root", 4); kdm_ulen = 4;
            }
            kdm_plen = 0; kdm_focus = 1; return;
        }
        if (mx >= x + 258 && mx < x + 362) { kdm_text_mode = 1; kdm_done = 1; }
    }
}

bool kdm_run() {
    if (!fb_set_mode(1280, 720, 1)) { return false; }
    buf_copy(kdm_user, sys_std_user, sys_std_ulen);
    kdm_ulen = sys_std_ulen;
    kdm_plen = 0;
    kdm_focus = 1;
    kdm_err = 0;
    kdm_done = 0;
    kdm_text_mode = 0;
    let prev_b = 0;
    let dirty = 1;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (kdm_done != 0) {
            if (kdm_text_mode != 0) { let ok = fb_set_mode(1024, 768, 2); assert(ok); return false; }
            return true;
        }
        let ch = kboot_poll_key();
        if (ch != (u8)0) { kdm_key(ch); dirty = 1; }
        vmmouse_poll();
        mouse_tap_tick();
        let lb = mouse_btns & 1;
        if (lb != 0 && (prev_b & 1) == 0) { kdm_click(mouse_x, mouse_y); dirty = 1; }
        prev_b = mouse_btns;
        if (dirty != 0) { dirty = 0; mouse_dirty = 0; kdm_render(); }
        else if (mouse_dirty != 0) { mouse_dirty = 0; kwm_move_cursor(); }
        hlt();
    }
    k_warn_limit("kdm_run");
    return false;
}

void kinst_gui_init() {
    buf_copy(ki_g_host, (u8*)"kos", 3); ki_g_hlen = 3;
    buf_copy(ki_g_rpw, (u8*)"root", 4); ki_g_rplen = 4;
    buf_copy(ki_g_user, (u8*)"krumpy", 6); ki_g_ulen = 6;
    buf_copy(ki_g_upw, (u8*)"kos", 3); ki_g_uplen = 3;
    ki_g_field = 0;
    ki_g_state = 0;
}

void kinst_gui_exec() {
    if (blk_mode == 0) { ki_g_state = 2; return; }
    if (!ki_write_boot_kernel()) { ki_g_state = 3; return; }
    kfs_mounted = 1;
    kfs3_format();
    ki_saved_nlen = 0;
    let nid = ramfs_find((u8*)"/etc/net.conf", 13);
    if (nid >= 0 && ramfs_dlen[nid] > 0) {
        ki_saved_nlen = ramfs_dlen[nid];
        if (ki_saved_nlen > 63) { ki_saved_nlen = 63; }
        buf_copy(ki_saved_net, ramfs_slot_ptr(nid), ki_saved_nlen);
    }
    vfs_init();
    buf_copy(sys_host, ki_g_host, ki_g_hlen); sys_hlen = ki_g_hlen;
    buf_copy(sys_root_pw, ki_g_rpw, ki_g_rplen); sys_root_pwlen = ki_g_rplen;
    buf_copy(sys_std_user, ki_g_user, ki_g_ulen); sys_std_ulen = ki_g_ulen;
    buf_copy(sys_std_pw, ki_g_upw, ki_g_uplen); sys_std_pwlen = ki_g_uplen;
    ki_write_config("/etc/hostname", sys_host, sys_hlen);
    ki_write_config("/etc/user", sys_std_user, sys_std_ulen);
    if (ki_saved_nlen > 0) { ki_write_config("/etc/net.conf", ki_saved_net, ki_saved_nlen); }
    ramfs_seed_file("/etc/fstab", "/dev/disk0  /  kfs3  rw  0 1\n");
    ramfs_seed_file("/etc/installed", "1\n");
    sys_save_passwd();
    kfs_sync_all();
    ki_g_state = 1;
}

void kinst_gui_draw_field(int x, int y, int w, char* lbl, u8* val, int vlen, int fidx, int masked) {
    fb_back_text(x + 14, y, lbl, (u32)0x00222222, 1);
    fb_back_rect(x + 132, y - 3, w - 148, 18, (u32)0x00FFFFFF);
    let bc = (u32)0x00666666;
    if (ki_g_field == fidx) { bc = (u32)0x002255AA; }
    fb_back_outline(x + 132, y - 3, w - 148, 18, bc);
    if (masked != 0) { kdm_draw_stars(x + 138, y + 2, vlen); }
    else { let _nx = kterm_draw_str_px(x + 138, y + 2, val, vlen, (u32)0x00141414); }
    if (ki_g_field == fidx) { fb_back_rect(x + 139 + vlen * 8, y, 2, 11, (u32)0x002255AA); }
}

void kinst_gui_draw(int x, int y, int w, int h) {
    fb_back_text(x + 14, y + 48, "Install kOS 0.2.0 to Disk (kfs3 + kboot)", (u32)0x00114488, 1);
    kinst_gui_draw_field(x, y + 72, w, "Hostname:", ki_g_host, ki_g_hlen, 0, 0);
    kinst_gui_draw_field(x, y + 98, w, "Root Pass:", ki_g_rpw, ki_g_rplen, 1, 1);
    kinst_gui_draw_field(x, y + 124, w, "User Name:", ki_g_user, ki_g_ulen, 2, 0);
    kinst_gui_draw_field(x, y + 150, w, "User Pass:", ki_g_upw, ki_g_uplen, 3, 1);
    kwm_bevel(x + 14, y + 180, 170, 24, (u32)0x00D4C4CC);
    fb_back_text(x + 28, y + 188, "Install kOS Now", (u32)0x00141414, 1);
    if (ki_g_state == 1) { fb_back_text(x + 14, y + 214, "Installed! Eject ISO & reboot for kdm login.", (u32)0x001A6633, 1); }
    if (ki_g_state == 2) { fb_back_text(x + 14, y + 214, "Error: no VirtIO-SCSI or ATA disk found.", (u32)0x00AA2222, 1); }
    if (ki_g_state == 3) { fb_back_text(x + 14, y + 214, "Error: boot sector write failed.", (u32)0x00AA2222, 1); }
}

void kinst_gui_key(u8 ch) {
    if (ch == (u8)9 || ch == (u8)10) { ki_g_field = (ki_g_field + 1) & 3; return; }
    let dst = ki_g_host;
    let cur = ki_g_hlen;
    if (ki_g_field == 1) { dst = ki_g_rpw; cur = ki_g_rplen; }
    if (ki_g_field == 2) { dst = ki_g_user; cur = ki_g_ulen; }
    if (ki_g_field == 3) { dst = ki_g_upw; cur = ki_g_uplen; }
    if (ch == (u8)8 || ch == (u8)127) { if (cur > 0) { cur -= 1; } }
    else if (ch >= (u8)32 && ch <= (u8)126 && cur < 24) { dst[cur] = ch; cur += 1; }
    if (ki_g_field == 0) { ki_g_hlen = cur; }
    if (ki_g_field == 1) { ki_g_rplen = cur; }
    if (ki_g_field == 2) { ki_g_ulen = cur; }
    if (ki_g_field == 3) { ki_g_uplen = cur; }
}

void kinst_gui_click(int x, int y, int mx, int my) {
    if (my >= y + 68 && my < y + 92) { ki_g_field = 0; return; }
    if (my >= y + 94 && my < y + 118) { ki_g_field = 1; return; }
    if (my >= y + 120 && my < y + 144) { ki_g_field = 2; return; }
    if (my >= y + 146 && my < y + 170) { ki_g_field = 3; return; }
    if (mx >= x + 14 && mx < x + 184 && my >= y + 180 && my < y + 204) { kinst_gui_exec(); }
}

void kset_draw_input(int x, int y) {
    fb_back_text(x + 14, y + 156, "Mouse Speed:", (u32)0x00114488, 1);
    let c1 = (u32)0x00D8D4D0;
    let c2 = (u32)0x00D8D4D0;
    let c3 = (u32)0x00D8D4D0;
    let c4 = (u32)0x00D8D4D0;
    if (mouse_speed == 1) { c1 = (u32)0x00D4C4CC; }
    if (mouse_speed == 2) { c2 = (u32)0x00D4C4CC; }
    if (mouse_speed == 3) { c3 = (u32)0x00D4C4CC; }
    if (mouse_speed == 4) { c4 = (u32)0x00D4C4CC; }
    kwm_bevel(x + 14, y + 172, 64, 22, c1);
    fb_back_text(x + 36, y + 179, "1x", (u32)0x00141414, 1);
    kwm_bevel(x + 86, y + 172, 64, 22, c2);
    fb_back_text(x + 108, y + 179, "2x", (u32)0x00141414, 1);
    kwm_bevel(x + 158, y + 172, 64, 22, c3);
    fb_back_text(x + 180, y + 179, "3x", (u32)0x00141414, 1);
    kwm_bevel(x + 230, y + 172, 64, 22, c4);
    fb_back_text(x + 252, y + 179, "4x", (u32)0x00141414, 1);

    fb_back_text(x + 14, y + 208, "Trackpad:", (u32)0x00114488, 1);
    let tc = (u32)0x00D8D4D0;
    if (mouse_tap_en != 0) { tc = (u32)0x00D4C4CC; }
    kwm_bevel(x + 14, y + 224, 172, 22, tc);
    if (mouse_tap_en != 0) { fb_back_text(x + 26, y + 231, "Tap-to-Click: ON", (u32)0x00141414, 1); }
    else { fb_back_text(x + 26, y + 231, "Tap-to-Click: OFF", (u32)0x00141414, 1); }

    fb_back_text(x + 14, y + 260, "Network (DHCP):", (u32)0x00114488, 1);
    kwm_bevel(x + 14, y + 276, 128, 22, (u32)0x00D4C4CC);
    fb_back_text(x + 26, y + 283, "Renew DHCP", (u32)0x00141414, 1);
}

void kset_draw(int x, int y, int w, int h) {
    fb_back_text(x + 14, y + 48, "Display Resolution:", (u32)0x00114488, 1);
    kwm_bevel(x + 14, y + 64, 92, 22, (u32)0x00D8D4D0);
    fb_back_text(x + 26, y + 71, "1024x768", (u32)0x00141414, 1);
    kwm_bevel(x + 114, y + 64, 92, 22, (u32)0x00D8D4D0);
    fb_back_text(x + 126, y + 71, "1280x720", (u32)0x00141414, 1);
    kwm_bevel(x + 214, y + 64, 100, 22, (u32)0x00D8D4D0);
    fb_back_text(x + 224, y + 71, "1920x1080", (u32)0x00141414, 1);

    fb_back_text(x + 14, y + 102, "Desktop Wallpaper Theme:", (u32)0x00114488, 1);
    kwm_bevel(x + 14, y + 118, 76, 22, (u32)0x009FB6D1);
    fb_back_text(x + 22, y + 125, "NeXT", (u32)0x00141414, 1);
    kwm_bevel(x + 98, y + 118, 76, 22, (u32)0x003B4A5E);
    fb_back_text(x + 112, y + 125, "Slate", (u32)0x00FFFFFF, 1);
    kwm_bevel(x + 182, y + 118, 76, 22, (u32)0x0052655A);
    fb_back_text(x + 198, y + 125, "Sage", (u32)0x00FFFFFF, 1);
    kwm_bevel(x + 266, y + 118, 76, 22, (u32)0x00242230);
    fb_back_text(x + 282, y + 125, "Dark", (u32)0x00FFFFFF, 1);
    kset_draw_input(x, y);
}

void kwm_save_conf() {
    let id = -1;
    if (vfs_open_create((u8*)"/etc/kwm.conf", 13, &id) != VFS_OK) { return; }
    assert(id >= 0 && id < RAMFS_MAX_FILES);
    assert(ramfs_isdir[id] == 0 && ramfs_dlen[id] == 0);
    let p = ramfs_slot_ptr(id);
    let ti = 0;
    if (kwm_bg_col == (u32)0x003B4A5E) { ti = 1; }
    if (kwm_bg_col == (u32)0x0052655A) { ti = 2; }
    if (kwm_bg_col == (u32)0x00242230) { ti = 3; }
    let spd = mouse_speed;
    if (spd < 1 || spd > 4) { spd = 2; }
    let tap = 0;
    if (mouse_tap_en != 0) { tap = 1; }
    p[0] = (u8)(48 + ti);
    p[1] = (u8)(48 + spd);
    p[2] = (u8)(48 + tap);
    p[3] = (u8)10;
    ramfs_dlen[id] = 4;
    kfs_sync_slot(id);
}

void kwm_load_conf() {
    let id = ramfs_find((u8*)"/etc/kwm.conf", 13);
    if (id < 0 || ramfs_dlen[id] < 3) { return; }
    let p = ramfs_slot_ptr(id);
    let ti = (int)p[0] - 48;
    if (ti == 0) { kwm_bg_col = (u32)0x009FB6D1; }
    if (ti == 1) { kwm_bg_col = (u32)0x003B4A5E; }
    if (ti == 2) { kwm_bg_col = (u32)0x0052655A; }
    if (ti == 3) { kwm_bg_col = (u32)0x00242230; }
    let spd = (int)p[1] - 48;
    if (spd >= 1 && spd <= 4) { mouse_speed = spd; }
    let tap = (int)p[2] - 48;
    if (tap == 0 || tap == 1) { mouse_tap_en = tap; }
}

void kset_click(int x, int y, int mx, int my) {
    if (my >= y + 64 && my < y + 86) {
        if (mx >= x + 14 && mx < x + 106) { let ok = fb_set_mode(1024, 768, 1); assert(ok); return; }
        if (mx >= x + 114 && mx < x + 206) { let ok = fb_set_mode(1280, 720, 1); assert(ok); return; }
        if (mx >= x + 214 && mx < x + 314) { let ok = fb_set_mode(1920, 1080, 1); assert(ok); return; }
    }
    if (my >= y + 118 && my < y + 140) {
        if (mx >= x + 14 && mx < x + 90) { kwm_bg_col = (u32)0x009FB6D1; kwm_save_conf(); return; }
        if (mx >= x + 98 && mx < x + 174) { kwm_bg_col = (u32)0x003B4A5E; kwm_save_conf(); return; }
        if (mx >= x + 182 && mx < x + 258) { kwm_bg_col = (u32)0x0052655A; kwm_save_conf(); return; }
        if (mx >= x + 266 && mx < x + 342) { kwm_bg_col = (u32)0x00242230; kwm_save_conf(); return; }
    }
    if (my >= y + 172 && my < y + 194) {
        if (mx >= x + 14 && mx < x + 78) { mouse_speed = 1; kwm_save_conf(); return; }
        if (mx >= x + 86 && mx < x + 150) { mouse_speed = 2; kwm_save_conf(); return; }
        if (mx >= x + 158 && mx < x + 222) { mouse_speed = 3; kwm_save_conf(); return; }
        if (mx >= x + 230 && mx < x + 294) { mouse_speed = 4; kwm_save_conf(); return; }
    }
    if (my >= y + 224 && my < y + 246 && mx >= x + 14 && mx < x + 186) {
        mouse_tap_en = 1 - mouse_tap_en;
        mouse_tap_active = 0;
        kwm_save_conf();
        return;
    }
    if (my >= y + 276 && my < y + 298 && mx >= x + 14 && mx < x + 142) {
        let _got = net_dhcp_acquire();
    }
}
