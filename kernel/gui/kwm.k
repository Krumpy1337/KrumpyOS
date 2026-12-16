static int kwm_wopen[2];
static int kwm_wmin[2];
static int kwm_wx[2];
static int kwm_wy[2];
static int kwm_ww[2];
static int kwm_wh[2];
static int kwm_focus;
static int kwm_drag;
static int kwm_resize;
static int kwm_dox;
static int kwm_doy;
static int kwm_rmenu;
static int kwm_rmx;
static int kwm_rmy;
static int kwm_prev_btn;
static int kwm_quit;
static int kwm_full_dirty;
static int kwm_cur_x;
static int kwm_cur_y;
static int kwm_apps[8];
static int kwm_app_cnt;

void kwm_bevel(int x, int y, int w, int h, u32 fill) {
    fb_back_rect(x, y, w, h, fill);
    fb_back_rect(x, y, w, 1, (u32)0x00FFFFFF);
    fb_back_rect(x, y, 1, h, (u32)0x00FFFFFF);
    fb_back_rect(x, y + h - 1, w, 1, (u32)0x00666360);
    fb_back_rect(x + w - 1, y, 1, h, (u32)0x00666360);
    fb_back_outline(x - 1, y - 1, w + 2, h + 2, (u32)0x00111111);
}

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
    let tbg = (u32)0x009C9894;
    let tfg = (u32)0x001A1A1A;
    if (kwm_focus == idx) { tbg = (u32)0x00222222; tfg = (u32)0x00FFFFFF; }
    fb_back_rect(x + 4, y + 4, w, h, (u32)0x004A5A70);
    fb_back_rect(x, y, w, h, (u32)0x00EAE6E2);
    fb_back_rect(x, y, w, 22, tbg);
    fb_back_rect(x, y + 22, w, 18, (u32)0x00D8D4D0);
    fb_back_rect(x, y + 39, w, 1, (u32)0x008A8682);
    fb_back_outline(x, y, w, h, (u32)0x00111111);
    fb_back_text(x + 28, y + 7, title, tfg, 1);
    fb_back_text(x + 8, y + 27, "File   Window", (u32)0x00222222, 1);
    kwm_bevel(x + 4, y + 4, 14, 14, (u32)0x00C8C4C0);
    fb_back_rect(x + 7, y + 11, 8, 2, (u32)0x00111111);
    kwm_bevel(x + w - 18, y + 4, 14, 14, (u32)0x00C8C4C0);
    fb_back_text(x + w - 15, y + 7, "X", (u32)0x00111111, 1);
    // NeXTSTEP bottom resize bar with side grips
    fb_back_rect(x + 1, y + h - 9, w - 2, 8, (u32)0x00C8C4C0);
    fb_back_rect(x + 1, y + h - 10, w - 2, 1, (u32)0x00666360);
    fb_back_rect(x + 24, y + h - 9, 1, 8, (u32)0x00666360);
    fb_back_rect(x + w - 25, y + h - 9, 1, 8, (u32)0x00666360);
    fb_back_rect(x + w - 12, y + h - 5, 8, 1, (u32)0x00444444);
    fb_back_rect(x + w - 8, y + h - 7, 4, 1, (u32)0x00444444);
}

void kwm_draw_info_win() {
    let x = kwm_wx[1];
    let y = kwm_wy[1];
    kwm_draw_win_frame(1, "Welcome to kcore NeXTSTEP");
    fb_back_rect(x + 16, y + 54, 48, 48, (u32)0x00141414);
    fb_back_outline(x + 16, y + 54, 48, 48, (u32)0x00555555);
    fb_back_text(x + 26, y + 70, "K", (u32)0x00FFFFFF, 2);
    fb_back_rect(x + 16, y + 106, 48, 3, (u32)0x005BCEFA);
    fb_back_rect(x + 16, y + 109, 48, 3, (u32)0x00F5A9B8);
    fb_back_rect(x + 16, y + 112, 48, 3, (u32)0x00FFFFFF);
    fb_back_rect(x + 16, y + 115, 48, 3, (u32)0x00F5A9B8);
    fb_back_rect(x + 16, y + 118, 48, 3, (u32)0x005BCEFA);
    fb_back_text(x + 78, y + 56, "kcore 0.1.1", (u32)0x00141414, 2);
    fb_back_text(x + 78, y + 78, "A little pure-K OS.", (u32)0x00444444, 1);
    fb_back_text(x + 78, y + 94, "WM: kwm (NeXTSTEP)", (u32)0x00444444, 1);
    fb_back_text(x + 16, y + 134, "Memory : 256 MiB PMM", (u32)0x00222222, 1);
    fb_back_text(x + 16, y + 150, "Disk   : kfs2 (64 x 32 KiB)", (u32)0x00222222, 1);
    fb_back_text(x + 16, y + 166, "Repo   : pkg.krumpy.xyz", (u32)0x00222222, 1);
    kwm_bevel(x + 16, y + 186, 132, 22, (u32)0x00D4C4CC);
    fb_back_text(x + 26, y + 193, "Open kterm", (u32)0x00141414, 1);
    kwm_bevel(x + 158, y + 186, 112, 22, (u32)0x00D4C4CC);
    fb_back_text(x + 172, y + 193, "Text ksh", (u32)0x00141414, 1);
}

void kwm_draw_dock() {
    let dx = fb_w - 66;
    kwm_bevel(dx, 12, 54, 48, (u32)0x00D8D4D0);
    fb_back_text(dx + 8, 22, "kcore", (u32)0x00141414, 1);
    fb_back_text(dx + 10, 38, "0.1.1", (u32)0x00555555, 1);

    kwm_bevel(dx, 68, 54, 52, (u32)0x00C8C4C0);
    fb_back_rect(dx + 8, 76, 38, 24, (u32)0x00141414);
    fb_back_text(dx + 14, 84, ">_", (u32)0x005BCEFA, 1);
    fb_back_text(dx + 8, 106, "kterm", (u32)0x00141414, 1);

    kwm_bevel(dx, 128, 54, 52, (u32)0x00C8C4C0);
    fb_back_rect(dx + 10, 136, 34, 24, (u32)0x00EAE6E2);
    fb_back_outline(dx + 10, 136, 34, 24, (u32)0x00222222);
    fb_back_text(dx + 18, 144, "K", (u32)0x00141414, 1);
    fb_back_text(dx + 12, 166, "info", (u32)0x00141414, 1);

    kwm_bevel(dx, 188, 54, 52, (u32)0x00C8C4C0);
    fb_back_text(dx + 8, 206, "1080p", (u32)0x00141414, 1);
    fb_back_text(dx + 10, 222, "mode", (u32)0x00555555, 1);

    kwm_bevel(dx, 248, 54, 52, (u32)0x00D4C4CC);
    fb_back_text(dx + 12, 266, "exit", (u32)0x00141414, 1);
    fb_back_text(dx + 14, 282, "ksh", (u32)0x00555555, 1);
}

void kwm_draw_app_label(int x, int y, int slot) {
    let np = ramfs_name_ptr(slot);
    let nl = ramfs_nlen[slot];
    let j = 0;
    let s2 = 0;
    while (s2 < limit_ramfs_name()) {
        s2 = s2 + 1;
        if (j >= nl || j >= 22) { return; }
        fb_back_char(x + j * 8, y, np[j], (u32)0x00141414, 1);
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
    fb_back_rect(x + 4, y + 4, 210, h, (u32)0x004A5A70);
    fb_back_rect(x, y, 210, h, (u32)0x00D8D4D0);
    fb_back_rect(x, y, 210, 22, (u32)0x00222222);
    fb_back_outline(x, y, 210, h, (u32)0x00111111);
    fb_back_text(x + 8, y + 7, "Workspace Apps", (u32)0x00FFFFFF, 1);
    kwm_bevel(x + 190, y + 4, 14, 14, (u32)0x00C8C4C0);
    fb_back_text(x + 193, y + 7, "X", (u32)0x00111111, 1);
    fb_back_text(x + 10, y + 28, "kterm (terminal)", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 50, "Welcome / Info", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 72, "Exit to ksh", (u32)0x00881122, 1);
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

void kwm_draw_miniwindows() {
    let my = fb_h - 68;
    if (kwm_wopen[0] != 0 && kwm_wmin[0] != 0) {
        kwm_bevel(12, my, 68, 44, (u32)0x00D8D4D0);
        fb_back_rect(13, my + 1, 66, 12, (u32)0x00222222);
        fb_back_text(18, my + 3, "kterm", (u32)0x00FFFFFF, 1);
        fb_back_rect(22, my + 17, 48, 22, (u32)0x00141414);
        fb_back_text(28, my + 24, ">_", (u32)0x005BCEFA, 1);
    }
    if (kwm_wopen[1] != 0 && kwm_wmin[1] != 0) {
        kwm_bevel(88, my, 68, 44, (u32)0x00D8D4D0);
        fb_back_rect(89, my + 1, 66, 12, (u32)0x00222222);
        fb_back_text(98, my + 3, "Info", (u32)0x00FFFFFF, 1);
        fb_back_rect(104, my + 17, 36, 22, (u32)0x00EAE6E2);
        fb_back_outline(104, my + 17, 36, 22, (u32)0x00222222);
        fb_back_text(118, my + 24, "K", (u32)0x00141414, 1);
    }
}

void kwm_render() {
    fb_back_rect(0, 0, fb_w, fb_h, (u32)0x009FB6D1);
    kwm_bevel(12, 12, 92, 22, (u32)0x00D8D4D0);
    fb_back_text(20, 19, "Workspace", (u32)0x00141414, 1);
    fb_back_text(14, fb_h - 18, "NeXTSTEP / kwm on kcore 0.1.1", (u32)0x00E6EEF8, 1);
    kwm_draw_dock();
    kwm_draw_miniwindows();
    let other = 1 - kwm_focus;
    if (kwm_wopen[other] != 0 && kwm_wmin[other] == 0) {
        if (other == 0) { kwm_draw_win_frame(0, "kterm"); kterm_draw(kwm_wx[0], kwm_wy[0], kwm_ww[0], kwm_wh[0]); }
        else { kwm_draw_info_win(); }
    }
    if (kwm_wopen[kwm_focus] != 0 && kwm_wmin[kwm_focus] == 0) {
        if (kwm_focus == 0) { kwm_draw_win_frame(0, "kterm"); kterm_draw(kwm_wx[0], kwm_wy[0], kwm_ww[0], kwm_wh[0]); }
        else { kwm_draw_info_win(); }
    }
    if (kwm_rmenu != 0) { kwm_draw_rmenu(); }
    fb_present();
    kwm_cur_x = mouse_x;
    kwm_cur_y = mouse_y;
    fb_front_cursor(kwm_cur_x, kwm_cur_y);
}

void kwm_move_cursor() {
    if (mouse_x == kwm_cur_x && mouse_y == kwm_cur_y) { return; }
    fb_present_rect(kwm_cur_x, kwm_cur_y, 10, 16);
    kwm_cur_x = mouse_x;
    kwm_cur_y = mouse_y;
    fb_front_cursor(kwm_cur_x, kwm_cur_y);
}

void kwm_click_rmenu(int mx, int my) {
    let x = kwm_rmx;
    let y = kwm_rmy;
    let h = 24 + (3 + kwm_app_cnt) * 22;
    kwm_rmenu = 0;
    if (mx < x || mx >= x + 210 || my < y || my >= y + h) { return; }
    if (my < y + 22) { return; }
    let row = (my - (y + 22)) / 22;
    if (row == 0) { kwm_wopen[0] = 1; kwm_wmin[0] = 0; kwm_focus = 0; return; }
    if (row == 1) { kwm_wopen[1] = 1; kwm_wmin[1] = 0; kwm_focus = 1; return; }
    if (row == 2) { kwm_quit = 1; return; }
    let aidx = row - 3;
    if (aidx >= 0 && aidx < kwm_app_cnt) {
        let s = kwm_apps[aidx];
        kwm_wopen[0] = 1;
        kwm_wmin[0] = 0;
        kwm_focus = 0;
        kterm_run_cmd(ramfs_name_ptr(s), ramfs_nlen[s]);
    }
}

void kwm_click_dock(int mx, int my) {
    let dx = fb_w - 66;
    if (mx < dx || mx >= dx + 54) { return; }
    if (my >= 68 && my < 120) { kwm_wopen[0] = 1; kwm_wmin[0] = 0; kwm_focus = 0; return; }
    if (my >= 128 && my < 180) { kwm_wopen[1] = 1; kwm_wmin[1] = 0; kwm_focus = 1; return; }
    if (my >= 188 && my < 240) {
        if (fb_w == 1920) { let ok = fb_set_mode(1280, 720, 1); assert(ok); }
        else { let ok = fb_set_mode(1920, 1080, 1); assert(ok); }
        return;
    }
    if (my >= 248 && my < 300) { kwm_quit = 1; }
}

bool kwm_click_miniwin(int mx, int my) {
    let ty = fb_h - 68;
    if (my < ty || my >= ty + 44) { return false; }
    if (kwm_wopen[0] != 0 && kwm_wmin[0] != 0 && mx >= 12 && mx < 80) {
        kwm_wmin[0] = 0; kwm_focus = 0; return true;
    }
    if (kwm_wopen[1] != 0 && kwm_wmin[1] != 0 && mx >= 88 && mx < 156) {
        kwm_wmin[1] = 0; kwm_focus = 1; return true;
    }
    return false;
}

void kwm_click_kterm_scroll(int x, int y, int w, int h, int mx, int my) {
    let vis_rows = (h - 70) / 12;
    if (vis_rows < 3) { vis_rows = 3; }
    let sy = y + 40;
    let sh = h - 50;
    if (my < sy + 16) { kterm_scroll_by(3, vis_rows); return; }
    if (my >= sy + sh - 16) { kterm_scroll_by(-3, vis_rows); return; }
    if (my < sy + sh / 2) { kterm_scroll_by(6, vis_rows); }
    else { kterm_scroll_by(-6, vis_rows); }
}

bool kwm_try_win_click(int idx, int mx, int my) {
    if (kwm_wopen[idx] == 0 || kwm_wmin[idx] != 0) { return false; }
    let x = kwm_wx[idx];
    let y = kwm_wy[idx];
    let w = kwm_ww[idx];
    let h = kwm_wh[idx];
    if (mx < x || mx >= x + w || my < y || my >= y + h) { return false; }
    kwm_focus = idx;
    if (my < y + 22) {
        if (mx < x + 22) { kwm_wmin[idx] = 1; return true; }
        if (mx >= x + w - 22) { kwm_wopen[idx] = 0; return true; }
        kwm_drag = idx;
        kwm_dox = mx - x;
        kwm_doy = my - y;
        return true;
    }
    if (my >= y + h - 12) {
        kwm_resize = idx;
        kwm_dox = mx - w;
        kwm_doy = my - h;
        return true;
    }
    if (my < y + 40) {
        if (mx < x + 44 && idx == 0) { kterm_clear(); return true; }
        if (mx >= x + 44 && mx < x + 110) { kwm_wmin[idx] = 1; return true; }
        return true;
    }
    if (idx == 0 && mx >= x + w - 18) {
        kwm_click_kterm_scroll(x, y, w, h, mx, my);
        return true;
    }
    if (idx == 1 && my >= y + 186 && my < y + 208) {
        if (mx >= x + 16 && mx < x + 148) { kwm_wopen[0] = 1; kwm_wmin[0] = 0; kwm_focus = 0; }
        if (mx >= x + 158 && mx < x + 270) { kwm_quit = 1; }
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
        kwm_full_dirty = 1;
        return;
    }
    if (lclick) {
        kwm_full_dirty = 1;
        if (kwm_rmenu != 0) { kwm_click_rmenu(mouse_x, mouse_y); return; }
        if (kwm_click_miniwin(mouse_x, mouse_y)) { return; }
        if (mouse_x >= 12 && mouse_x < 104 && mouse_y >= 12 && mouse_y < 34) {
            kwm_scan_apps(); kwm_rmenu = 1; kwm_rmx = 12; kwm_rmy = 38; return;
        }
        if (mouse_x >= fb_w - 66 && mouse_y >= 68 && mouse_y < 302) { kwm_click_dock(mouse_x, mouse_y); return; }
        if (kwm_try_win_click(kwm_focus, mouse_x, mouse_y)) { return; }
        let o = 1 - kwm_focus;
        let hit = kwm_try_win_click(o, mouse_x, mouse_y);
        assert(!hit || hit);
        return;
    }
    if (ldown != 0 && kwm_drag >= 0) {
        kwm_wx[kwm_drag] = mouse_x - kwm_dox;
        kwm_wy[kwm_drag] = mouse_y - kwm_doy;
        if (kwm_wy[kwm_drag] < 6) { kwm_wy[kwm_drag] = 6; }
        kwm_full_dirty = 1;
    }
    if (ldown != 0 && kwm_resize >= 0) {
        let nw = mouse_x - kwm_dox;
        let nh = mouse_y - kwm_doy;
        if (nw < 340) { nw = 340; }
        if (nh < 180) { nh = 180; }
        if (kwm_wx[kwm_resize] + nw > fb_w - 72) { nw = fb_w - 72 - kwm_wx[kwm_resize]; }
        if (kwm_wy[kwm_resize] + nh > fb_h - 24) { nh = fb_h - 24 - kwm_wy[kwm_resize]; }
        kwm_ww[kwm_resize] = nw;
        kwm_wh[kwm_resize] = nh;
        kwm_full_dirty = 1;
    }
    if (ldown == 0) { kwm_drag = -1; kwm_resize = -1; }
}

void kwm_run(int w, int h) {
    if (!fb_set_mode(w, h, 1)) {
        con_puts("kwm: Bochs VBE framebuffer not found\n");
        return;
    }
    kterm_init();
    kwm_scan_apps();
    kwm_wopen[0] = 1; kwm_wmin[0] = 0; kwm_wx[0] = 48; kwm_wy[0] = 54; kwm_ww[0] = 560; kwm_wh[0] = 320;
    kwm_wopen[1] = 1; kwm_wmin[1] = 0; kwm_wx[1] = 636; kwm_wy[1] = 54; kwm_ww[1] = 350; kwm_wh[1] = 236;
    kwm_focus = 0; kwm_drag = -1; kwm_resize = -1; kwm_rmenu = 0; kwm_prev_btn = 0; kwm_quit = 0;
    kwm_full_dirty = 1;
    mouse_dirty = 0;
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
            kwm_full_dirty = 1;
        }
        vmmouse_poll();
        kwm_handle_mouse();
        if (kwm_full_dirty != 0 && kwm_quit == 0) {
            kwm_full_dirty = 0;
            mouse_dirty = 0;
            kwm_render();
        } else if (mouse_dirty != 0 && kwm_quit == 0) {
            mouse_dirty = 0;
            kwm_move_cursor();
        }
        hlt();
    }
    k_warn_limit("kwm_run");
}
