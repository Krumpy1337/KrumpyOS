static int kwm_wopen[2];
static int kwm_wx[2];
static int kwm_wy[2];
static int kwm_ww[2];
static int kwm_wh[2];
static int kwm_focus;
static int kwm_drag;
static int kwm_dox;
static int kwm_doy;
static int kwm_rmenu;
static int kwm_rmx;
static int kwm_rmy;
static int kwm_prev_btn;
static int kwm_quit;
static int kwm_apps[8];
static int kwm_app_cnt;

void kwm_scan_apps() {
    kwm_app_cnt = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) { return; }
        if (ramfs_used[i] != 0 && ramfs_isdir[i] == 0 && kwm_app_cnt < 8) {
            if (buf_starts_with(ramfs_name_ptr(i), ramfs_nlen[i], "/bin/")) {
                kwm_apps[kwm_app_cnt] = i;
                kwm_app_cnt = kwm_app_cnt + 1;
            }
        }
        i = i + 1;
    }
    k_warn_limit("kwm_scan_apps");
}

void kwm_draw_win_frame(int idx, char* title) {
    let x = kwm_wx[idx];
    let y = kwm_wy[idx];
    let w = kwm_ww[idx];
    let h = kwm_wh[idx];
    let border = (u32)0x002B3A55;
    if (kwm_focus == idx) { border = (u32)0x005BCEFA; }
    fb_back_rect(x + 5, y + 5, w, h, (u32)0x0005070C);
    fb_back_rect(x, y, w, h, (u32)0x00131924);
    fb_back_rect(x, y, w, 26, (u32)0x001B2436);
    fb_back_outline(x, y, w, h, border);
    fb_back_text(x + 10, y + 9, title, (u32)0x00FFFFFF, 1);
    fb_back_rect(x + w - 24, y + 4, 18, 18, (u32)0x00E11D48);
    fb_back_text(x + w - 19, y + 9, "X", (u32)0x00FFFFFF, 1);
}

void kwm_draw_info_win() {
    let x = kwm_wx[1];
    let y = kwm_wy[1];
    kwm_draw_win_frame(1, "kcore System Info");
    fb_back_rect(x + 14, y + 38, 84, 5, (u32)0x005BCEFA);
    fb_back_rect(x + 14, y + 43, 84, 5, (u32)0x00F5A9B8);
    fb_back_rect(x + 14, y + 48, 84, 5, (u32)0x00FFFFFF);
    fb_back_rect(x + 14, y + 53, 84, 5, (u32)0x00F5A9B8);
    fb_back_rect(x + 14, y + 58, 84, 5, (u32)0x005BCEFA);
    fb_back_text(x + 112, y + 40, "kcore 0.1.0 (x86_64)", (u32)0x00FFFFFF, 1);
    fb_back_text(x + 112, y + 54, "WM: kwm (Window Maker)", (u32)0x005BCEFA, 1);
    fb_back_text(x + 14, y + 80, "Memory : 256 MiB PMM + 10 MiB Backbuf", (u32)0x00CBD5E1, 1);
    fb_back_text(x + 14, y + 98, "Disk   : kfs2 (64 x 32 KiB)", (u32)0x00CBD5E1, 1);
    fb_back_text(x + 14, y + 116, "Repo   : 10.0.0.73 (pkg.krumpy.xyz)", (u32)0x00CBD5E1, 1);
    fb_back_text(x + 14, y + 144, "Right-click desktop for Apps menu", (u32)0x00F5A9B8, 1);
    fb_back_text(x + 14, y + 162, "Click [X] to close any window", (u32)0x0094A3B8, 1);
}

void kwm_draw_dock() {
    let dx = fb_w - 74;
    fb_back_rect(dx, 36, 66, 224, (u32)0x00111827);
    fb_back_outline(dx, 36, 66, 224, (u32)0x00243047);
    fb_back_rect(dx + 6, 44, 54, 44, (u32)0x001E293B);
    fb_back_outline(dx + 6, 44, 54, 44, (u32)0x005BCEFA);
    fb_back_text(dx + 13, 62, "kterm", (u32)0x005BCEFA, 1);
    fb_back_rect(dx + 6, 96, 54, 44, (u32)0x001E293B);
    fb_back_outline(dx + 6, 96, 54, 44, (u32)0x00F5A9B8);
    fb_back_text(dx + 17, 114, "info", (u32)0x00F5A9B8, 1);
    fb_back_rect(dx + 6, 148, 54, 44, (u32)0x001E293B);
    fb_back_outline(dx + 6, 148, 54, 44, (u32)0x00FFFFFF);
    fb_back_text(dx + 13, 166, "1080p", (u32)0x00FFFFFF, 1);
    fb_back_rect(dx + 6, 200, 54, 44, (u32)0x003F1D2E);
    fb_back_outline(dx + 6, 200, 54, 44, (u32)0x00E11D48);
    fb_back_text(dx + 17, 218, "exit", (u32)0x00FCA5A5, 1);
}

void kwm_draw_app_label(int x, int y, int slot) {
    let np = ramfs_name_ptr(slot);
    let nl = ramfs_nlen[slot];
    let j = 0;
    let s2 = 0;
    while (s2 < limit_ramfs_name()) {
        s2 = s2 + 1;
        if (j >= nl || j >= 22) { return; }
        fb_back_char(x + j * 8, y, np[j], (u32)0x00E6EDF3, 1);
        j = j + 1;
    }
    k_warn_limit("kwm_app_lbl");
}

void kwm_draw_rmenu() {
    let x = kwm_rmx;
    let y = kwm_rmy;
    let h = 24 + (3 + kwm_app_cnt) * 22;
    if (x + 210 > fb_w) { x = fb_w - 214; }
    if (y + h > fb_h) { y = fb_h - h - 4; }
    kwm_rmx = x;
    kwm_rmy = y;
    fb_back_rect(x + 4, y + 4, 210, h, (u32)0x0004060A);
    fb_back_rect(x, y, 210, h, (u32)0x00131924);
    fb_back_rect(x, y, 210, 22, (u32)0x001E293B);
    fb_back_outline(x, y, 210, h, (u32)0x005BCEFA);
    fb_back_text(x + 8, y + 7, "Applications", (u32)0x00FFFFFF, 1);
    fb_back_rect(x + 190, y + 3, 16, 16, (u32)0x00E11D48);
    fb_back_text(x + 194, y + 7, "X", (u32)0x00FFFFFF, 1);
    fb_back_text(x + 10, y + 28, "kterm (terminal)", (u32)0x005BCEFA, 1);
    fb_back_text(x + 10, y + 50, "System Info", (u32)0x00F5A9B8, 1);
    fb_back_text(x + 10, y + 72, "Exit to ksh", (u32)0x00FCA5A5, 1);
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= kwm_app_cnt) { return; }
        kwm_draw_app_label(x + 10, y + 94 + i * 22, kwm_apps[i]);
        i = i + 1;
    }
    k_warn_limit("kwm_draw_rmenu");
}

void kwm_render() {
    fb_back_rect(0, 0, fb_w, fb_h, (u32)0x000B0F17);
    fb_back_rect(0, 0, fb_w, 28, (u32)0x00131924);
    fb_back_rect(0, 28, fb_w, 1, (u32)0x00243047);
    fb_back_text(12, 10, "kwm  |  kcore 0.1.0  |  Right-click for Apps", (u32)0x005BCEFA, 1);
    kwm_draw_dock();
    let other = 1 - kwm_focus;
    if (kwm_wopen[other] != 0) {
        if (other == 0) { kwm_draw_win_frame(0, "kterm"); kterm_draw(kwm_wx[0], kwm_wy[0], kwm_ww[0], kwm_wh[0]); }
        else { kwm_draw_info_win(); }
    }
    if (kwm_wopen[kwm_focus] != 0) {
        if (kwm_focus == 0) { kwm_draw_win_frame(0, "kterm"); kterm_draw(kwm_wx[0], kwm_wy[0], kwm_ww[0], kwm_wh[0]); }
        else { kwm_draw_info_win(); }
    }
    if (kwm_rmenu != 0) { kwm_draw_rmenu(); }
    fb_back_cursor(mouse_x, mouse_y);
    fb_present();
}

void kwm_click_rmenu(int mx, int my) {
    let x = kwm_rmx;
    let y = kwm_rmy;
    let h = 24 + (3 + kwm_app_cnt) * 22;
    kwm_rmenu = 0;
    if (mx < x || mx >= x + 210 || my < y || my >= y + h) { return; }
    if (my < y + 22) { return; }
    let row = (my - (y + 22)) / 22;
    if (row == 0) { kwm_wopen[0] = 1; kwm_focus = 0; return; }
    if (row == 1) { kwm_wopen[1] = 1; kwm_focus = 1; return; }
    if (row == 2) { kwm_quit = 1; return; }
    let aidx = row - 3;
    if (aidx >= 0 && aidx < kwm_app_cnt) {
        let s = kwm_apps[aidx];
        kwm_wopen[0] = 1;
        kwm_focus = 0;
        kterm_run_cmd(ramfs_name_ptr(s), ramfs_nlen[s]);
    }
}

void kwm_click_dock(int mx, int my) {
    let dx = fb_w - 74;
    if (mx < dx + 6 || mx >= dx + 60) { return; }
    if (my >= 44 && my < 88) { kwm_wopen[0] = 1; kwm_focus = 0; return; }
    if (my >= 96 && my < 140) { kwm_wopen[1] = 1; kwm_focus = 1; return; }
    if (my >= 148 && my < 192) {
        if (fb_w == 1920) { let ok = fb_set_mode(1280, 720, 1); assert(ok); }
        else { let ok = fb_set_mode(1920, 1080, 1); assert(ok); }
        return;
    }
    if (my >= 200 && my < 244) { kwm_quit = 1; }
}

bool kwm_try_win_click(int idx, int mx, int my) {
    if (kwm_wopen[idx] == 0) { return false; }
    let x = kwm_wx[idx];
    let y = kwm_wy[idx];
    let w = kwm_ww[idx];
    let h = kwm_wh[idx];
    if (mx < x || mx >= x + w || my < y || my >= y + h) { return false; }
    kwm_focus = idx;
    if (my < y + 26) {
        if (mx >= x + w - 24) { kwm_wopen[idx] = 0; return true; }
        kwm_drag = idx;
        kwm_dox = mx - x;
        kwm_doy = my - y;
    }
    return true;
}

void kwm_handle_mouse() {
    let ldown = mouse_btns & 1;
    let rdown = mouse_btns & 2;
    let lclick = ldown != 0 && (kwm_prev_btn & 1) == 0;
    let rclick = rdown != 0 && (kwm_prev_btn & 2) == 0;
    kwm_prev_btn = mouse_btns;
    if (rclick) {
        kwm_scan_apps();
        kwm_rmenu = 1;
        kwm_rmx = mouse_x;
        kwm_rmy = mouse_y;
        mouse_dirty = 1;
        return;
    }
    if (lclick) {
        mouse_dirty = 1;
        if (kwm_rmenu != 0) { kwm_click_rmenu(mouse_x, mouse_y); return; }
        if (mouse_x >= fb_w - 74 && mouse_y >= 36 && mouse_y < 260) { kwm_click_dock(mouse_x, mouse_y); return; }
        if (kwm_try_win_click(kwm_focus, mouse_x, mouse_y)) { return; }
        let o = 1 - kwm_focus;
        let hit = kwm_try_win_click(o, mouse_x, mouse_y);
        assert(!hit || hit);
        return;
    }
    if (ldown != 0 && kwm_drag >= 0) {
        kwm_wx[kwm_drag] = mouse_x - kwm_dox;
        kwm_wy[kwm_drag] = mouse_y - kwm_doy;
        if (kwm_wy[kwm_drag] < 30) { kwm_wy[kwm_drag] = 30; }
        mouse_dirty = 1;
    }
    if (ldown == 0) { kwm_drag = -1; }
}

void kwm_run(int w, int h) {
    if (!fb_set_mode(w, h, 1)) {
        con_puts("kwm: Bochs VBE framebuffer not found\n");
        return;
    }
    kterm_init();
    kwm_scan_apps();
    kwm_wopen[0] = 1; kwm_wx[0] = 60; kwm_wy[0] = 56; kwm_ww[0] = 520; kwm_wh[0] = 280;
    kwm_wopen[1] = 1; kwm_wx[1] = 610; kwm_wy[1] = 56; kwm_ww[1] = 380; kwm_wh[1] = 200;
    kwm_focus = 0; kwm_drag = -1; kwm_rmenu = 0; kwm_prev_btn = 0; kwm_quit = 0;
    mouse_dirty = 1;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps = steps + 1;
        if (kwm_quit != 0) {
            let ok = fb_set_mode(1024, 768, 2);
            assert(ok);
            return;
        }
        let ch = kboot_poll_key();
        if (ch == (u8)27) { kwm_quit = 1; }
        if (ch != (u8)0 && ch != (u8)27 && kwm_wopen[0] != 0 && kwm_focus == 0) {
            kterm_key(ch);
            mouse_dirty = 1;
        }
        kwm_handle_mouse();
        if (mouse_dirty != 0 && kwm_quit == 0) {
            mouse_dirty = 0;
            kwm_render();
        }
        pause();
    }
    k_warn_limit("kwm_run");
}
