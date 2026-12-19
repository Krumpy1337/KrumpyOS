const KWM_MAX_WINS = 8;

static int kwm_wopen[8];
static int kwm_wmin[8];
static int kwm_wmax[8];
static int kwm_wws[8];
static int kwm_wx[8];
static int kwm_wy[8];
static int kwm_ww[8];
static int kwm_wh[8];
static int kwm_ox[8];
static int kwm_oy[8];
static int kwm_ow[8];
static int kwm_oh[8];
static int kwm_z[8];
static int kwm_ws;
static int kwm_focus;
static int kwm_drag;
static int kwm_resize;
static int kwm_sbar_win;
static int kwm_dox;
static int kwm_doy;
static int kwm_ox_prev;
static int kwm_oy_prev;
static int kwm_ow_prev;
static int kwm_oh_prev;
static int kwm_outline_on;
static int kwm_rmenu;
static int kwm_rmx;
static int kwm_rmy;
static int kwm_dd_type;
static int kwm_dd_win;
static int kwm_dd_x;
static int kwm_dd_y;
static int kwm_prev_btn;
static int kwm_quit;
static int kwm_full_dirty;
static int kwm_cur_x;
static int kwm_cur_y;
static u64 kwm_last_sec;
static u8 kwm_clk[8];

void kwm_bevel(int x, int y, int w, int h, u32 fill) {
    fb_back_rect(x, y, w, h, fill);
    fb_back_rect(x, y, w, 1, (u32)0x00FFFFFF);
    fb_back_rect(x, y, 1, h, (u32)0x00FFFFFF);
    fb_back_rect(x, y + h - 1, w, 1, (u32)0x00666360);
    fb_back_rect(x + w - 1, y, 1, h, (u32)0x00666360);
    fb_back_outline(x - 1, y - 1, w + 2, h + 2, (u32)0x00111111);
}

void kwm_raise(int idx) {
    kwm_focus = idx;
    let pos = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= KWM_MAX_WINS) {
            if (pos >= 0) { kwm_z[KWM_MAX_WINS - 1] = idx; }
            return;
        }
        if (kwm_z[i] == idx) { pos = i; }
        else if (pos >= 0) { kwm_z[i - 1] = kwm_z[i]; }
        i += 1;
    }
    k_warn_limit("kwm_raise");
}

void kwm_open_app(int idx) {
    kwm_wopen[idx] = 1;
    kwm_wmin[idx] = 0;
    kwm_wws[idx] = kwm_ws;
    kwm_raise(idx);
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
    fb_back_text(x + 26, y + 7, title, tfg, 1);
    fb_back_text(x + 8, y + 27, "File   Window", (u32)0x00222222, 1);
    kwm_bevel(x + 4, y + 4, 14, 14, (u32)0x00C8C4C0);
    fb_back_rect(x + 7, y + 11, 8, 2, (u32)0x00111111);
    kwm_bevel(x + w - 36, y + 4, 14, 14, (u32)0x00C8C4C0);
    fb_back_outline(x + w - 33, y + 7, 8, 8, (u32)0x00111111);
    kwm_bevel(x + w - 18, y + 4, 14, 14, (u32)0x00C8C4C0);
    fb_back_text(x + w - 15, y + 7, "X", (u32)0x00111111, 1);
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
    kwm_draw_win_frame(1, "Welcome to kOS");
    fb_back_rect(x + 16, y + 52, 48, 48, (u32)0x00141414);
    fb_back_outline(x + 16, y + 52, 48, 48, (u32)0x00555555);
    fb_back_text(x + 26, y + 68, "K", (u32)0x00FFFFFF, 2);
    fb_back_rect(x + 16, y + 104, 48, 3, (u32)0x005BCEFA);
    fb_back_rect(x + 16, y + 107, 48, 3, (u32)0x00F5A9B8);
    fb_back_rect(x + 16, y + 110, 48, 3, (u32)0x00FFFFFF);
    fb_back_rect(x + 16, y + 113, 48, 3, (u32)0x00F5A9B8);
    fb_back_rect(x + 16, y + 116, 48, 3, (u32)0x005BCEFA);
    fb_back_text(x + 78, y + 54, "kOS 0.2.0", (u32)0x00141414, 2);
    fb_back_text(x + 78, y + 76, "Kernel: kcore", (u32)0x00444444, 1);
    fb_back_text(x + 190, y + 76, arch_name(), (u32)0x00444444, 1);
    fb_back_text(x + 78, y + 92, "WM: kwm (Window Maker)", (u32)0x00444444, 1);
    let tot_frames = pmm_hw_frames;
    if (tot_frames <= 0) { tot_frames = PMM_TOTAL_FRAMES; }
    let used_mb = (pmm_used_frames * 4) / 1024;
    let tot_mb = (tot_frames * 4) / 1024;
    if (tot_mb <= 0) { tot_mb = 1024; }
    fb_back_text(x + 16, y + 132, "Memory : ", (u32)0x00222222, 1);
    fb_draw_ram_ratio(x + 88, y + 132, used_mb, tot_mb, "MB", (u32)0x00222222);
    fb_back_text(x + 16, y + 148, "Disk   : kfs3 (32 GiB+ cluster FS)", (u32)0x00222222, 1);
    fb_back_text(x + 16, y + 164, "Repo   : pkg.krumpy.xyz", (u32)0x00222222, 1);
    kwm_bevel(x + 16, y + 184, 96, 22, (u32)0x00D4C4CC);
    fb_back_text(x + 26, y + 191, "Browser", (u32)0x00141414, 1);
    kwm_bevel(x + 120, y + 184, 96, 22, (u32)0x00D4C4CC);
    fb_back_text(x + 132, y + 191, "Settings", (u32)0x00141414, 1);
    kwm_bevel(x + 224, y + 184, 100, 22, (u32)0x00D4C4CC);
    if (!sys_is_installed()) { fb_back_text(x + 234, y + 191, "Install", (u32)0x00141414, 1); }
    else { fb_back_text(x + 238, y + 191, "Text ksh", (u32)0x00141414, 1); }
}

void kwm_draw_win(int idx) {
    if (kwm_wopen[idx] == 0 || kwm_wmin[idx] != 0 || kwm_wws[idx] != kwm_ws) { return; }
    if (idx == 0) { kwm_draw_win_frame(0, "kterm"); kterm_draw(kwm_wx[0], kwm_wy[0], kwm_ww[0], kwm_wh[0]); return; }
    if (idx == 1) { kwm_draw_info_win(); return; }
    if (idx == 2) { kwm_draw_win_frame(2, "Workspace Files"); kfm_draw(kwm_wx[2], kwm_wy[2], kwm_ww[2], kwm_wh[2]); return; }
    if (idx == 3) { kwm_draw_win_frame(3, "Calculator"); kcalc_gui_draw(kwm_wx[3], kwm_wy[3], kwm_ww[3], kwm_wh[3]); return; }
    if (idx == 4) { kwm_draw_win_frame(4, "kweb Browser"); kweb_draw(kwm_wx[4], kwm_wy[4], kwm_ww[4], kwm_wh[4]); return; }
    if (idx == 5) { kwm_draw_win_frame(5, "WMMon System"); kmon_draw(kwm_wx[5], kwm_wy[5], kwm_ww[5], kwm_wh[5]); return; }
    if (idx == 6) { kwm_draw_win_frame(6, "Install kOS"); kinst_gui_draw(kwm_wx[6], kwm_wy[6], kwm_ww[6], kwm_wh[6]); return; }
    if (idx == 7) { kwm_draw_win_frame(7, "kOS Settings"); kset_draw(kwm_wx[7], kwm_wy[7], kwm_ww[7], kwm_wh[7]); }
}

void kwm_redraw_kterm_now() {
    if (kwm_wopen[0] == 0 || kwm_wmin[0] != 0) { return; }
    kwm_draw_win_frame(0, "kterm");
    kterm_draw(kwm_wx[0], kwm_wy[0], kwm_ww[0], kwm_wh[0]);
    fb_present_rect(kwm_wx[0], kwm_wy[0], kwm_ww[0] + 4, kwm_wh[0] + 4);
}

void kwm_draw_clip() {
    kwm_bevel(12, 12, 60, 52, (u32)0x00D8D4D0);
    fb_back_rect(14, 14, 56, 13, (u32)0x00222222);
    fb_back_text(20, 17, "WSpace", (u32)0x00FFFFFF, 1);
    fb_back_text(18, 34, "<", (u32)0x00141414, 1);
    fb_back_char(38, 34, (u8)(49 + kwm_ws), (u32)0x002255AA, 1);
    fb_back_text(58, 34, ">", (u32)0x00141414, 1);
    fb_back_text(18, 50, "Menu", (u32)0x00555555, 1);
}

void kwm_draw_clock_tile() {
    let dx = fb_w - 66;
    let hr = rtc_hour();
    let mn = rtc_min();
    kwm_clk[0] = (u8)(48 + hr / 10); kwm_clk[1] = (u8)(48 + hr % 10);
    kwm_clk[2] = (u8)58;
    kwm_clk[3] = (u8)(48 + mn / 10); kwm_clk[4] = (u8)(48 + mn % 10);
    kwm_bevel(dx, 10, 56, 48, (u32)0x00D8D4D0);
    fb_back_rect(dx + 5, 15, 46, 20, (u32)0x0014181C);
    let _cx = kterm_draw_str_px(dx + 8, 21, kwm_clk, 5, (u32)0x005BCEFA);
    fb_back_text(dx + 6, 42, "WMClk", (u32)0x00444444, 1);
}

void kwm_update_clock_only() {
    kwm_draw_clock_tile();
    fb_back_cursor_save(kwm_cur_x, kwm_cur_y);
    fb_present_rect(fb_w - 68, 8, 60, 52);
    fb_back_cursor_restore(kwm_cur_x, kwm_cur_y);
}

void kwm_draw_dockapps() {
    let dx = fb_w - 66;
    kwm_draw_clock_tile();
    kwm_bevel(dx, 64, 56, 48, (u32)0x00D8D4D0);
    fb_back_rect(dx + 5, 69, 46, 20, (u32)0x0014181C);
    let tot_frames = pmm_hw_frames;
    if (tot_frames <= 0) { tot_frames = PMM_TOTAL_FRAMES; }
    let used_bar = (pmm_used_frames * 42) / tot_frames;
    if (used_bar < 4) { used_bar = 4; }
    if (used_bar > 42) { used_bar = 42; }
    fb_back_rect(dx + 7, 73, used_bar, 6, (u32)0x00F5A9B8);
    if (vnet_ready != 0) { fb_back_rect(dx + 7, 82, 8, 5, (u32)0x0055EE88); }
    else { fb_back_rect(dx + 7, 82, 8, 5, (u32)0x00CC4444); }
    fb_back_text(dx + 18, 81, "NET", (u32)0x00CCCCCC, 1);
    fb_back_text(dx + 6, 96, "WMMon", (u32)0x00444444, 1);

    kwm_bevel(dx, 118, 56, 48, (u32)0x00C8C4C0);
    fb_back_rect(dx + 8, 124, 40, 22, (u32)0x00141414);
    fb_back_text(dx + 14, 131, ">_", (u32)0x005BCEFA, 1);
    fb_back_text(dx + 8, 152, "kterm", (u32)0x00141414, 1);

    kwm_bevel(dx, 172, 56, 48, (u32)0x00C8C4C0);
    fb_back_rect(dx + 8, 178, 40, 22, (u32)0x002255AA);
    fb_back_text(dx + 12, 185, "WWW", (u32)0x00FFFFFF, 1);
    fb_back_text(dx + 12, 206, "kweb", (u32)0x00141414, 1);

    kwm_bevel(dx, 226, 56, 48, (u32)0x00C8C4C0);
    fb_back_rect(dx + 10, 232, 36, 22, (u32)0x00EAE6E2);
    fb_back_outline(dx + 10, 232, 36, 22, (u32)0x00222222);
    fb_back_text(dx + 16, 239, "DIR", (u32)0x00141414, 1);
    fb_back_text(dx + 8, 260, "Files", (u32)0x00141414, 1);

    kwm_bevel(dx, 280, 56, 48, (u32)0x00C8C4C0);
    fb_back_rect(dx + 10, 286, 36, 22, (u32)0x0014181C);
    fb_back_text(dx + 14, 293, "1+2", (u32)0x00F5A9B8, 1);
    fb_back_text(dx + 12, 314, "Calc", (u32)0x00141414, 1);

    kwm_bevel(dx, 334, 56, 48, (u32)0x00C8C4C0);
    fb_back_text(dx + 8, 348, "Prefs", (u32)0x00141414, 1);
    fb_back_text(dx + 8, 364, "setup", (u32)0x00555555, 1);

    if (!sys_is_installed()) {
        kwm_bevel(dx, 388, 56, 48, (u32)0x00D4C4CC);
        fb_back_text(dx + 8, 402, "Inst", (u32)0x00141414, 1);
        fb_back_text(dx + 12, 418, "kOS", (u32)0x002255AA, 1);
    }
    kwm_bevel(dx, 442, 56, 48, (u32)0x00D4C4CC);
    fb_back_text(dx + 12, 456, "Exit", (u32)0x00141414, 1);
    fb_back_text(dx + 14, 472, "ksh", (u32)0x00555555, 1);
}

void kwm_draw_miniwin(int idx, int mx) {
    let my = fb_h - 68;
    kwm_bevel(mx, my, 66, 44, (u32)0x00D8D4D0);
    fb_back_rect(mx + 1, my + 1, 64, 12, (u32)0x00222222);
    if (idx == 0) { fb_back_text(mx + 8, my + 3, "kterm", (u32)0x00FFFFFF, 1); fb_back_text(mx + 18, my + 24, ">_", (u32)0x00114488, 1); }
    if (idx == 1) { fb_back_text(mx + 12, my + 3, "Info", (u32)0x00FFFFFF, 1); fb_back_text(mx + 26, my + 24, "K", (u32)0x00141414, 1); }
    if (idx == 2) { fb_back_text(mx + 10, my + 3, "Files", (u32)0x00FFFFFF, 1); fb_back_text(mx + 18, my + 24, "DIR", (u32)0x00141414, 1); }
    if (idx == 3) { fb_back_text(mx + 12, my + 3, "Calc", (u32)0x00FFFFFF, 1); fb_back_text(mx + 18, my + 24, "1+2", (u32)0x00882266, 1); }
    if (idx == 4) { fb_back_text(mx + 12, my + 3, "kweb", (u32)0x00FFFFFF, 1); fb_back_text(mx + 18, my + 24, "WWW", (u32)0x002255AA, 1); }
    if (idx == 5) { fb_back_text(mx + 8, my + 3, "WMMon", (u32)0x00FFFFFF, 1); fb_back_text(mx + 18, my + 24, "MON", (u32)0x001A6633, 1); }
    if (idx == 6) { fb_back_text(mx + 10, my + 3, "Inst", (u32)0x00FFFFFF, 1); fb_back_text(mx + 18, my + 24, "kOS", (u32)0x002255AA, 1); }
    if (idx == 7) { fb_back_text(mx + 10, my + 3, "Prefs", (u32)0x00FFFFFF, 1); fb_back_text(mx + 14, my + 24, "SET", (u32)0x00141414, 1); }
}

void kwm_draw_miniwindows() {
    let slot = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= KWM_MAX_WINS) { return; }
        if (kwm_wopen[i] != 0 && kwm_wmin[i] != 0 && kwm_wws[i] == kwm_ws) {
            kwm_draw_miniwin(i, 12 + slot * 74);
            slot += 1;
        }
        i += 1;
    }
    k_warn_limit("kwm_minis");
}

void kwm_draw_dropdown() {
    if (kwm_dd_type == 0) { return; }
    let x = kwm_dd_x;
    let y = kwm_dd_y;
    let h = 68;
    if (kwm_dd_type == 2) { h = 88; }
    fb_back_rect(x + 3, y + 3, 148, h, (u32)0x004A5A70);
    fb_back_rect(x, y, 148, h, (u32)0x00EAE6E2);
    fb_back_outline(x, y, 148, h, (u32)0x00111111);
    if (kwm_dd_type == 1) {
        fb_back_text(x + 10, y + 8, "New / Clear", (u32)0x00141414, 1);
        fb_back_text(x + 10, y + 28, "Open kterm", (u32)0x00141414, 1);
        fb_back_text(x + 10, y + 48, "Close", (u32)0x00881122, 1);
        return;
    }
    fb_back_text(x + 10, y + 8, "Minimize", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 28, "Maximize", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 48, "Other WSpace", (u32)0x002255AA, 1);
    fb_back_text(x + 10, y + 68, "Close", (u32)0x00881122, 1);
}

void kwm_draw_rmenu() {
    let x = kwm_rmx;
    let y = kwm_rmy;
    let h = 24 + 8 * 22;
    if (x + 200 > fb_w) { x = fb_w - 204; }
    if (y + h > fb_h) { y = fb_h - h - 4; }
    kwm_rmx = x; kwm_rmy = y;
    fb_back_rect(x + 4, y + 4, 200, h, (u32)0x004A5A70);
    fb_back_rect(x, y, 200, h, (u32)0x00D8D4D0);
    fb_back_rect(x, y, 200, 22, (u32)0x00222222);
    fb_back_outline(x, y, 200, h, (u32)0x00111111);
    fb_back_text(x + 8, y + 7, "kOS Workspace", (u32)0x00FFFFFF, 1);
    fb_back_text(x + 10, y + 28, "kterm (Terminal)", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 50, "kweb (Browser)", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 72, "Workspace Files", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 94, "Calculator", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 116, "Settings / Prefs", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 138, "WMMon System", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 160, "Install kOS", (u32)0x002255AA, 1);
    fb_back_text(x + 10, y + 182, "Exit to ksh", (u32)0x00881122, 1);
}

void kwm_render() {
    let bg = kwm_bg_col;
    if (bg == (u32)0) { bg = (u32)0x009FB6D1; }
    fb_back_rect(0, 0, fb_w, fb_h, bg);
    kwm_draw_clip();
    fb_back_text(14, fb_h - 16, "kOS 0.2.0 (kcore kernel) - Window Maker", (u32)0x00E6EEF8, 1);
    kwm_draw_dockapps();
    kwm_draw_miniwindows();
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= KWM_MAX_WINS) {
            kwm_draw_dropdown();
            if (kwm_rmenu != 0) { kwm_draw_rmenu(); }
            kwm_cur_x = mouse_x;
            kwm_cur_y = mouse_y;
            fb_back_cursor_save(kwm_cur_x, kwm_cur_y);
            fb_present();
            fb_back_cursor_restore(kwm_cur_x, kwm_cur_y);
            return;
        }
        kwm_draw_win(kwm_z[i]);
        i += 1;
    }
    k_warn_limit("kwm_render");
}

void kwm_erase_outline() {
    if (kwm_outline_on == 0) { return; }
    let x = kwm_ox_prev;
    let y = kwm_oy_prev;
    let w = kwm_ow_prev;
    let h = kwm_oh_prev;
    fb_present_rect(x, y, w, 2);
    fb_present_rect(x, y + h - 2, w, 2);
    fb_present_rect(x, y, 2, h);
    fb_present_rect(x + w - 2, y, 2, h);
    kwm_outline_on = 0;
}

void kwm_draw_outline(int x, int y, int w, int h) {
    kwm_erase_outline();
    fb_present_rect(kwm_cur_x, kwm_cur_y, 10, 16);
    fb_fill_rect(x, y, w, 2, (u32)0x00222222);
    fb_fill_rect(x, y + h - 2, w, 2, (u32)0x00222222);
    fb_fill_rect(x, y, 2, h, (u32)0x00222222);
    fb_fill_rect(x + w - 2, y, 2, h, (u32)0x00222222);
    kwm_ox_prev = x; kwm_oy_prev = y; kwm_ow_prev = w; kwm_oh_prev = h;
    kwm_outline_on = 1;
    kwm_cur_x = mouse_x; kwm_cur_y = mouse_y;
    fb_front_cursor(kwm_cur_x, kwm_cur_y);
}

void kwm_move_cursor() {
    if (mouse_x == kwm_cur_x && mouse_y == kwm_cur_y) { return; }
    let ox = kwm_cur_x;
    let oy = kwm_cur_y;
    let nx = mouse_x;
    let ny = mouse_y;
    let x0 = ox;
    if (nx < x0) { x0 = nx; }
    let y0 = oy;
    if (ny < y0) { y0 = ny; }
    let x1 = ox + 10;
    if (nx + 10 > x1) { x1 = nx + 10; }
    let y1 = oy + 16;
    if (ny + 16 > y1) { y1 = ny + 16; }
    fb_back_cursor_save(nx, ny);
    if (x1 - x0 <= 96 && y1 - y0 <= 96) {
        fb_present_rect(x0, y0, x1 - x0, y1 - y0);
    } else {
        fb_present_rect(ox, oy, 10, 16);
        fb_present_rect(nx, ny, 10, 16);
    }
    fb_back_cursor_restore(nx, ny);
    kwm_cur_x = nx;
    kwm_cur_y = ny;
}

void kwm_toggle_max(int idx) {
    if (kwm_wmax[idx] == 0) {
        kwm_ox[idx] = kwm_wx[idx]; kwm_oy[idx] = kwm_wy[idx];
        kwm_ow[idx] = kwm_ww[idx]; kwm_oh[idx] = kwm_wh[idx];
        kwm_wx[idx] = 82; kwm_wy[idx] = 10;
        kwm_ww[idx] = fb_w - 156; kwm_wh[idx] = fb_h - 84;
        kwm_wmax[idx] = 1;
    } else {
        kwm_wx[idx] = kwm_ox[idx]; kwm_wy[idx] = kwm_oy[idx];
        kwm_ww[idx] = kwm_ow[idx]; kwm_wh[idx] = kwm_oh[idx];
        kwm_wmax[idx] = 0;
    }
}

bool kwm_click_dropdown(int mx, int my) {
    if (kwm_dd_type == 0) { return false; }
    let t = kwm_dd_type;
    let widx = kwm_dd_win;
    let x = kwm_dd_x;
    let y = kwm_dd_y;
    kwm_dd_type = 0;
    let h = 68;
    if (t == 2) { h = 88; }
    if (mx < x || mx >= x + 148 || my < y || my >= y + h) { return false; }
    let row = (my - y) / 20;
    if (t == 1) {
        if (row == 0 && widx == 0) { kterm_clear(); }
        if (row == 0 && widx == 2) { kfm_create_note(); }
        if (row == 0 && widx == 3) { kcalc_gui_init(); }
        if (row == 0 && widx == 4) { kweb_navigate(); }
        if (row == 1) { kwm_open_app(0); }
        if (row == 2) { kwm_wopen[widx] = 0; }
        return true;
    }
    if (row == 0) { kwm_wmin[widx] = 1; }
    if (row == 1) { kwm_toggle_max(widx); }
    if (row == 2) { kwm_wws[widx] = 1 - kwm_wws[widx]; }
    if (row == 3) { kwm_wopen[widx] = 0; }
    return true;
}

void kwm_click_rmenu(int mx, int my) {
    let x = kwm_rmx;
    let y = kwm_rmy;
    let h = 24 + 8 * 22;
    kwm_rmenu = 0;
    if (mx < x || mx >= x + 200 || my < y + 22 || my >= y + h) { return; }
    let row = (my - (y + 22)) / 22;
    if (row == 0) { kwm_open_app(0); return; }
    if (row == 1) { kwm_open_app(4); return; }
    if (row == 2) { kwm_open_app(2); return; }
    if (row == 3) { kwm_open_app(3); return; }
    if (row == 4) { kwm_open_app(7); return; }
    if (row == 5) { kwm_open_app(5); return; }
    if (row == 6) { kwm_open_app(6); return; }
    if (row == 7) { kwm_quit = 1; }
}

void kwm_click_dock(int mx, int my) {
    let dx = fb_w - 66;
    if (mx < dx || mx >= dx + 56) { return; }
    if (my >= 64 && my < 112) { kwm_open_app(5); return; }
    if (my >= 118 && my < 166) { kwm_open_app(0); return; }
    if (my >= 172 && my < 220) { kwm_open_app(4); return; }
    if (my >= 226 && my < 274) { kwm_open_app(2); return; }
    if (my >= 280 && my < 328) { kwm_open_app(3); return; }
    if (my >= 334 && my < 382) { kwm_open_app(7); return; }
    if (my >= 388 && my < 436 && !sys_is_installed()) { kwm_open_app(6); return; }
    if (my >= 442 && my < 490) { kwm_quit = 1; }
}

bool kwm_click_miniwin(int mx, int my) {
    let ty = fb_h - 68;
    if (my < ty || my >= ty + 44) { return false; }
    let slot = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= KWM_MAX_WINS) { return false; }
        if (kwm_wopen[i] != 0 && kwm_wmin[i] != 0 && kwm_wws[i] == kwm_ws) {
            let bx = 12 + slot * 74;
            if (mx >= bx && mx < bx + 66) { kwm_wmin[i] = 0; kwm_raise(i); return true; }
            slot += 1;
        }
        i += 1;
    }
    k_warn_limit("kwm_cmini");
    return false;
}

void kwm_click_kterm_scroll(int y, int h, int my) {
    let sy = y + 40;
    let sh = h - 50;
    if (my < sy + 16) { kterm_scroll_by(3); return; }
    if (my >= sy + sh - 16) { kterm_scroll_by(-3); return; }
    if (my < sy + sh / 2) { kterm_scroll_by(6); }
    else { kterm_scroll_by(-6); }
}

void kwm_click_win_body(int idx, int x, int y, int w, int h, int mx, int my) {
    if (idx == 0 && mx >= x + w - 18) { kwm_click_kterm_scroll(y, h, my); return; }
    if (idx == 2) { kfm_click(x, y, w, h, mx, my); return; }
    if (idx == 3) { kcalc_gui_click(x, y, mx, my); return; }
    if (idx == 4) { kweb_click(x, y, w, h, mx, my); return; }
    if (idx == 6) { kinst_gui_click(x, y, mx, my); return; }
    if (idx == 7) { kset_click(x, y, mx, my); return; }
    if (idx == 1 && my >= y + 184 && my < y + 206) {
        if (mx >= x + 16 && mx < x + 112) { kwm_open_app(4); return; }
        if (mx >= x + 120 && mx < x + 216) { kwm_open_app(7); return; }
        if (mx >= x + 224 && mx < x + 324) {
            if (!sys_is_installed()) { kwm_open_app(6); } else { kwm_quit = 1; }
        }
    }
}

void kwm_anim_zoom(int x0, int y0, int w0, int h0, int x1, int y1, int w1, int h1) {
    let f = 1;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (f > 4) { kwm_erase_outline(); return; }
        let cx = x0 + ((x1 - x0) * f) / 4;
        let cy = y0 + ((y1 - y0) * f) / 4;
        let cw = w0 + ((w1 - w0) * f) / 4;
        let ch = h0 + ((h1 - h0) * f) / 4;
        kwm_draw_outline(cx, cy, cw, ch);
        xhci_sleep_ticks(1);
        f += 1;
    }
    k_warn_limit("kwm_zoom");
}

void kwm_close_win(int idx) {
    assert(idx >= 0 && idx < KWM_MAX_WINS);
    let x = kwm_wx[idx];
    let y = kwm_wy[idx];
    let w = kwm_ww[idx];
    let h = kwm_wh[idx];
    if (kwm_wopen[idx] != 0 && kwm_wmin[idx] == 0 && kwm_wws[idx] == kwm_ws) {
        kwm_anim_zoom(x, y, w, h, x + w / 2 - 20, y + h / 2 - 12, 40, 24);
    }
    kwm_wopen[idx] = 0;
    kwm_full_dirty = 1;
}

void kwm_boot_splash() {
    let bg = kwm_bg_col;
    if (bg == (u32)0) { bg = (u32)0x009FB6D1; }
    fb_back_rect(0, 0, fb_w, fb_h, bg);
    let w = 320;
    let h = 110;
    let x = (fb_w - w) / 2;
    let y = (fb_h - h) / 2;
    fb_back_rect(x + 4, y + 4, w, h, (u32)0x004A5A70);
    fb_back_rect(x, y, w, h, (u32)0x00EAE6E2);
    fb_back_rect(x, y, w, 20, (u32)0x00222222);
    fb_back_outline(x, y, w, h, (u32)0x00111111);
    fb_back_text(x + 10, y + 6, "kOS 0.2.0 - Workspace", (u32)0x00FFFFFF, 1);
    fb_back_text(x + 20, y + 36, "Starting Window Maker...", (u32)0x00141414, 1);
    fb_back_rect(x + 20, y + 62, w - 40, 14, (u32)0x00FFFFFF);
    fb_back_outline(x + 20, y + 62, w - 40, 14, (u32)0x00444444);
    fb_present();
    let p = 1;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (p > 8) { return; }
        let pw = ((w - 44) * p) / 8;
        fb_back_rect(x + 22, y + 64, pw, 10, (u32)0x002255AA);
        fb_back_rect(x + 22, y + 64, pw, 3, (u32)0x005BCEFA);
        fb_present_rect(x + 20, y + 62, w - 40, 14);
        xhci_sleep_ticks(2);
        p += 1;
    }
    k_warn_limit("kwm_splash");
}

bool kwm_try_win_click(int idx, int mx, int my) {
    if (kwm_wopen[idx] == 0 || kwm_wmin[idx] != 0 || kwm_wws[idx] != kwm_ws) { return false; }
    let x = kwm_wx[idx];
    let y = kwm_wy[idx];
    let w = kwm_ww[idx];
    let h = kwm_wh[idx];
    if (mx < x || mx >= x + w || my < y || my >= y + h) { return false; }
    kwm_raise(idx);
    if (my < y + 22) {
        if (mx < x + 22) { kwm_anim_zoom(x, y, w, h, 12, fb_h - 62, 60, 46); kwm_wmin[idx] = 1; return true; }
        if (mx >= x + w - 20) { kwm_close_win(idx); return true; }
        if (mx >= x + w - 38) { kwm_toggle_max(idx); return true; }
        kwm_drag = idx; kwm_dox = mx - x; kwm_doy = my - y; return true;
    }
    if (my >= y + h - 12) {
        kwm_resize = idx; kwm_dox = mx - w; kwm_doy = my - h; return true;
    }
    if (my < y + 40) {
        if (mx < x + 46) { kwm_dd_type = 1; kwm_dd_win = idx; kwm_dd_x = x + 4; kwm_dd_y = y + 40; return true; }
        if (mx < x + 114) { kwm_dd_type = 2; kwm_dd_win = idx; kwm_dd_x = x + 52; kwm_dd_y = y + 40; return true; }
        return true;
    }
    if (idx == 0 && mx >= x + w - 16 && my >= y + 54 && my < y + h - 24) {
        kwm_sbar_win = 0;
        kterm_drag_scroll(y, h, my);
        return true;
    }
    if (idx == 4 && mx >= x + w - 18 && my >= y + 106 && my < y + h - 42) {
        kwm_sbar_win = 4;
        kweb_drag_scroll(y, h, my);
        return true;
    }
    kwm_click_win_body(idx, x, y, w, h, mx, my);
    return true;
}

void kwm_click_windows(int mx, int my) {
    let i = KWM_MAX_WINS - 1;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i < 0) { return; }
        if (kwm_try_win_click(kwm_z[i], mx, my)) { return; }
        i -= 1;
    }
    k_warn_limit("kwm_cwin");
}

void kwm_handle_wheel() {
    if (mouse_wheel == 0) { return; }
    let w = mouse_wheel;
    mouse_wheel = 0;
    if (kwm_focus == 4 && kwm_wopen[4] != 0) {
        let vr = (kwm_wh[4] - 116) / 16;
        if (vr < 3) { vr = 3; }
        kweb_scroll_by(w * 3, vr);
        kwm_full_dirty = 1;
        return;
    }
    if (kwm_focus == 0 && kwm_wopen[0] != 0) {
        kterm_scroll_by(0 - w * 3);
        kwm_full_dirty = 1;
        return;
    }
    if (kwm_focus == 2 && kwm_wopen[2] != 0) {
        kfm_scroll += w * 2;
        if (kfm_scroll < 0) { kfm_scroll = 0; }
        if (kfm_scroll >= kfm_cnt && kfm_cnt > 0) { kfm_scroll = kfm_cnt - 1; }
        kwm_full_dirty = 1;
    }
}

void kwm_handle_mouse() {
    kwm_handle_wheel();
    let ldown = mouse_btns & 1;
    let rdown = mouse_btns & 2;
    let lclick = ldown != 0 && (kwm_prev_btn & 1) == 0;
    let rclick = rdown != 0 && (kwm_prev_btn & 2) == 0;
    kwm_prev_btn = mouse_btns;
    if (rclick) {
        kwm_dd_type = 0; kwm_rmenu = 1; kwm_rmx = mouse_x; kwm_rmy = mouse_y; kwm_full_dirty = 1; return;
    }
    if (lclick) {
        kwm_full_dirty = 1;
        if (kwm_rmenu != 0) { kwm_click_rmenu(mouse_x, mouse_y); return; }
        if (kwm_click_dropdown(mouse_x, mouse_y)) { return; }
        if (kwm_click_miniwin(mouse_x, mouse_y)) { return; }
        if (mouse_x >= 12 && mouse_x < 72 && mouse_y >= 12 && mouse_y < 64) {
            if (mouse_y < 46) { kwm_ws = 1 - kwm_ws; return; }
            kwm_rmenu = 1; kwm_rmx = 12; kwm_rmy = 68; return;
        }
        if (mouse_x >= fb_w - 66 && mouse_y >= 64 && mouse_y < 492) { kwm_click_dock(mouse_x, mouse_y); return; }
        kwm_click_windows(mouse_x, mouse_y);
        return;
    }
    if (ldown != 0 && kwm_sbar_win >= 0) {
        if (kwm_sbar_win == 4) { kweb_drag_scroll(kwm_wy[4], kwm_wh[4], mouse_y); kwm_full_dirty = 1; }
        if (kwm_sbar_win == 0) { kterm_drag_scroll(kwm_wy[0], kwm_wh[0], mouse_y); kwm_full_dirty = 1; }
        return;
    }
    if (ldown != 0 && kwm_drag >= 0) {
        let nx = mouse_x - kwm_dox;
        let ny = mouse_y - kwm_doy;
        if (nx < 2) { nx = 2; }
        if (ny < 6) { ny = 6; }
        if (nx + kwm_ww[kwm_drag] > fb_w - 2) { nx = fb_w - 2 - kwm_ww[kwm_drag]; }
        if (ny + kwm_wh[kwm_drag] > fb_h - 2) { ny = fb_h - 2 - kwm_wh[kwm_drag]; }
        kwm_draw_outline(nx, ny, kwm_ww[kwm_drag], kwm_wh[kwm_drag]);
        return;
    }
    if (ldown != 0 && kwm_resize >= 0) {
        let nw = mouse_x - kwm_dox; let nh = mouse_y - kwm_doy;
        let min_w = 340;
        if (kwm_resize == 3) { min_w = 204; }
        if (nw < min_w) { nw = min_w; }
        if (nh < 180) { nh = 180; }
        if (kwm_wx[kwm_resize] + nw > fb_w - 72) { nw = fb_w - 72 - kwm_wx[kwm_resize]; }
        if (kwm_wy[kwm_resize] + nh > fb_h - 24) { nh = fb_h - 24 - kwm_wy[kwm_resize]; }
        kwm_draw_outline(kwm_wx[kwm_resize], kwm_wy[kwm_resize], nw, nh);
        return;
    }
    if (ldown == 0) {
        if (kwm_outline_on != 0) {
            if (kwm_drag >= 0) { kwm_wx[kwm_drag] = kwm_ox_prev; kwm_wy[kwm_drag] = kwm_oy_prev; }
            if (kwm_resize >= 0) { kwm_ww[kwm_resize] = kwm_ow_prev; kwm_wh[kwm_resize] = kwm_oh_prev; }
            kwm_outline_on = 0;
            kwm_full_dirty = 1;
        }
        kwm_drag = -1; kwm_resize = -1; kwm_sbar_win = -1;
    }
}

void kwm_set_win(int i, int open, int x, int y, int w, int h) {
    kwm_wopen[i] = open;
    kwm_wmin[i] = 0;
    kwm_wmax[i] = 0;
    kwm_wws[i] = 0;
    kwm_wx[i] = x;
    kwm_wy[i] = y;
    kwm_ww[i] = w;
    kwm_wh[i] = h;
    kwm_z[i] = 7 - i;
}

void kwm_init_windows() {
    kwm_ws = 0;
    kwm_bg_col = (u32)0x009FB6D1;
    kwm_load_conf();
    kwm_set_win(0, 1, 86, 48, 560, 320);
    kwm_set_win(1, 1, 668, 48, 344, 232);
    kwm_set_win(2, 0, 140, 90, 520, 340);
    kwm_set_win(3, 0, 700, 300, 206, 228);
    kwm_set_win(4, 0, 110, 64, 640, 430);
    kwm_set_win(5, 0, 320, 180, 360, 210);
    kwm_set_win(6, 0, 260, 120, 400, 256);
    kwm_set_win(7, 0, 280, 100, 370, 320);
    kwm_focus = 0;
    kwm_drag = -1;
    kwm_resize = -1;
    kwm_sbar_win = -1;
    kwm_outline_on = 0;
    kwm_rmenu = 0;
    kwm_dd_type = 0;
    kwm_prev_btn = 0;
    kwm_quit = 0;
    kwm_last_sec = pit_ticks / (u64)100;
}

void kwm_route_key(u8 ch) {
    if (kwm_wopen[kwm_focus] == 0 || kwm_wmin[kwm_focus] != 0) { return; }
    if (kwm_focus == 0) { kterm_key(ch); kwm_full_dirty = 1; return; }
    if (kwm_focus == 3) { kcalc_gui_key(ch); kwm_full_dirty = 1; return; }
    if (kwm_focus == 4) { kweb_key(ch); kwm_full_dirty = 1; return; }
    if (kwm_focus == 6) { kinst_gui_key(ch); kwm_full_dirty = 1; }
}

void kwm_run(int w, int h) {
    if (!fb_set_mode(w, h, 1)) {
        con_puts("kwm: Bochs VBE framebuffer not found\n");
        return;
    }
    kterm_init();
    kweb_init();
    kcalc_gui_init();
    kinst_gui_init();
    kwm_init_windows();
    kwm_boot_splash();
    kwm_full_dirty = 1;
    mouse_dirty = 0;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (kwm_quit != 0) { let ok = fb_set_mode(1024, 768, 2); assert(ok); return; }
        let ch = kboot_poll_key();
        if (ch == (u8)27) { kwm_quit = 1; }
        if (ch != (u8)0 && ch != (u8)27) { kwm_route_key(ch); }
        vmmouse_poll();
        mouse_tap_tick();
        kwm_handle_mouse();
        let cur_sec = pit_ticks / (u64)100;
        if (cur_sec != kwm_last_sec && kwm_drag < 0 && kwm_resize < 0 && kwm_full_dirty == 0) {
            kwm_last_sec = cur_sec;
            kwm_update_clock_only();
        }
        if (kwm_full_dirty != 0 && kwm_quit == 0) {
            kwm_full_dirty = 0; mouse_dirty = 0; kwm_render();
        } else if (mouse_dirty != 0 && kwm_quit == 0) {
            mouse_dirty = 0; kwm_move_cursor();
        }
        hlt();
    }
    k_warn_limit("kwm_run");
}
