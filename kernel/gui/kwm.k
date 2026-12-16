const KWM_MAX_WINS = 6;

static int kwm_wopen[6];
static int kwm_wmin[6];
static int kwm_wmax[6];
static int kwm_wws[6];
static int kwm_wx[6];
static int kwm_wy[6];
static int kwm_ww[6];
static int kwm_wh[6];
static int kwm_ox[6];
static int kwm_oy[6];
static int kwm_ow[6];
static int kwm_oh[6];
static int kwm_z[6];
static int kwm_ws;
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
        steps = steps + 1;
        if (i >= KWM_MAX_WINS) {
            if (pos >= 0) { kwm_z[KWM_MAX_WINS - 1] = idx; }
            return;
        }
        if (kwm_z[i] == idx) { pos = i; }
        else if (pos >= 0) { kwm_z[i - 1] = kwm_z[i]; }
        i = i + 1;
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
    kwm_draw_win_frame(1, "Welcome to kcore NeXTSTEP");
    fb_back_rect(x + 16, y + 52, 48, 48, (u32)0x00141414);
    fb_back_outline(x + 16, y + 52, 48, 48, (u32)0x00555555);
    fb_back_text(x + 26, y + 68, "K", (u32)0x00FFFFFF, 2);
    fb_back_rect(x + 16, y + 104, 48, 3, (u32)0x005BCEFA);
    fb_back_rect(x + 16, y + 107, 48, 3, (u32)0x00F5A9B8);
    fb_back_rect(x + 16, y + 110, 48, 3, (u32)0x00FFFFFF);
    fb_back_rect(x + 16, y + 113, 48, 3, (u32)0x00F5A9B8);
    fb_back_rect(x + 16, y + 116, 48, 3, (u32)0x005BCEFA);
    fb_back_text(x + 78, y + 54, "kcore 0.1.1", (u32)0x00141414, 2);
    fb_back_text(x + 78, y + 76, "A little pure-K OS.", (u32)0x00444444, 1);
    fb_back_text(x + 78, y + 92, "WM: kwm (Window Maker)", (u32)0x00444444, 1);
    fb_back_text(x + 16, y + 132, "Memory : 256 MiB PMM", (u32)0x00222222, 1);
    fb_back_text(x + 16, y + 148, "Disk   : kfs2 (64 x 32 KiB)", (u32)0x00222222, 1);
    fb_back_text(x + 16, y + 164, "Repo   : pkg.krumpy.xyz", (u32)0x00222222, 1);
    kwm_bevel(x + 16, y + 184, 100, 22, (u32)0x00D4C4CC);
    fb_back_text(x + 28, y + 191, "Browser", (u32)0x00141414, 1);
    kwm_bevel(x + 124, y + 184, 96, 22, (u32)0x00D4C4CC);
    fb_back_text(x + 144, y + 191, "Files", (u32)0x00141414, 1);
    kwm_bevel(x + 228, y + 184, 96, 22, (u32)0x00D4C4CC);
    fb_back_text(x + 242, y + 191, "Text ksh", (u32)0x00141414, 1);
}

void kwm_draw_win(int idx) {
    if (kwm_wopen[idx] == 0 || kwm_wmin[idx] != 0 || kwm_wws[idx] != kwm_ws) { return; }
    if (idx == 0) { kwm_draw_win_frame(0, "kterm"); kterm_draw(kwm_wx[0], kwm_wy[0], kwm_ww[0], kwm_wh[0]); return; }
    if (idx == 1) { kwm_draw_info_win(); return; }
    if (idx == 2) { kwm_draw_win_frame(2, "Workspace Files"); kfm_draw(kwm_wx[2], kwm_wy[2], kwm_ww[2], kwm_wh[2]); return; }
    if (idx == 3) { kwm_draw_win_frame(3, "Calculator"); kcalc_gui_draw(kwm_wx[3], kwm_wy[3], kwm_ww[3], kwm_wh[3]); return; }
    if (idx == 4) { kwm_draw_win_frame(4, "kweb Browser"); kweb_draw(kwm_wx[4], kwm_wy[4], kwm_ww[4], kwm_wh[4]); return; }
    if (idx == 5) { kwm_draw_win_frame(5, "WMMon System"); kmon_draw(kwm_wx[5], kwm_wy[5], kwm_ww[5], kwm_wh[5]); }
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

void kwm_draw_desktop_icons() {
    // Classic NeXTSTEP left-side desktop icons below WSpace Clip
    kwm_bevel(14, 78, 56, 46, (u32)0x00D8D4D0);
    fb_back_rect(22, 84, 40, 20, (u32)0x00141414);
    fb_back_text(28, 90, ">_", (u32)0x005BCEFA, 1);
    fb_back_text(20, 110, "Term", (u32)0x00141414, 1);

    kwm_bevel(14, 134, 56, 46, (u32)0x00D8D4D0);
    fb_back_rect(22, 140, 40, 20, (u32)0x002255AA);
    fb_back_text(26, 146, "WWW", (u32)0x00FFFFFF, 1);
    fb_back_text(24, 166, "Web", (u32)0x00141414, 1);

    kwm_bevel(14, 190, 56, 46, (u32)0x00D8D4D0);
    fb_back_rect(24, 196, 36, 20, (u32)0x00EAE6E2);
    fb_back_outline(24, 196, 36, 20, (u32)0x00222222);
    fb_back_text(30, 202, "DIR", (u32)0x00141414, 1);
    fb_back_text(20, 222, "Home", (u32)0x00141414, 1);
}

void kwm_draw_clock_tile() {
    let dx = fb_w - 66;
    let secs = (int)(pit_ticks / (u64)100);
    let mins = (secs / 60) % 100;
    let rem = secs % 60;
    kwm_clk[0] = (u8)(48 + mins / 10); kwm_clk[1] = (u8)(48 + mins % 10);
    kwm_clk[2] = (u8)58;
    kwm_clk[3] = (u8)(48 + rem / 10); kwm_clk[4] = (u8)(48 + rem % 10);
    kwm_bevel(dx, 10, 56, 48, (u32)0x00D8D4D0);
    fb_back_rect(dx + 5, 15, 46, 20, (u32)0x0014181C);
    let _cx = kterm_draw_str_px(dx + 8, 21, kwm_clk, 5, (u32)0x005BCEFA);
    fb_back_text(dx + 6, 42, "WMClk", (u32)0x00444444, 1);
}

void kwm_update_clock_only() {
    kwm_draw_clock_tile();
    fb_present_rect(fb_w - 68, 8, 60, 52);
    fb_front_cursor(kwm_cur_x, kwm_cur_y);
}

void kwm_draw_dockapps() {
    let dx = fb_w - 66;
    kwm_draw_clock_tile();
    // WMMon Dockapp (mini RAM bar + NET LED)
    kwm_bevel(dx, 64, 56, 48, (u32)0x00D8D4D0);
    fb_back_rect(dx + 5, 69, 46, 20, (u32)0x0014181C);
    let used_bar = ((pmm_used_frames * 4) * 42) / 262144;
    if (used_bar < 4) { used_bar = 4; }
    fb_back_rect(dx + 7, 73, used_bar, 6, (u32)0x00F5A9B8);
    if (vnet_ready != 0) { fb_back_rect(dx + 7, 82, 8, 5, (u32)0x0055EE88); }
    else { fb_back_rect(dx + 7, 82, 8, 5, (u32)0x00CC4444); }
    fb_back_text(dx + 18, 81, "NET", (u32)0x00CCCCCC, 1);
    fb_back_text(dx + 6, 96, "WMMon", (u32)0x00444444, 1);
    // App tiles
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
    fb_back_text(dx + 8, 348, "1080p", (u32)0x00141414, 1);
    fb_back_text(dx + 10, 364, "mode", (u32)0x00555555, 1);

    kwm_bevel(dx, 388, 56, 48, (u32)0x00D4C4CC);
    fb_back_text(dx + 12, 402, "Exit", (u32)0x00141414, 1);
    fb_back_text(dx + 14, 418, "ksh", (u32)0x00555555, 1);
}

void kwm_draw_miniwin(int idx, int mx) {
    let my = fb_h - 68;
    kwm_bevel(mx, my, 66, 44, (u32)0x00D8D4D0);
    fb_back_rect(mx + 1, my + 1, 64, 12, (u32)0x00222222);
    if (idx == 0) {
        fb_back_text(mx + 8, my + 3, "kterm", (u32)0x00FFFFFF, 1);
        fb_back_rect(mx + 12, my + 17, 42, 22, (u32)0x00141414);
        fb_back_text(mx + 18, my + 24, ">_", (u32)0x005BCEFA, 1);
    }
    if (idx == 1) {
        fb_back_text(mx + 12, my + 3, "Info", (u32)0x00FFFFFF, 1);
        fb_back_rect(mx + 18, my + 17, 30, 22, (u32)0x00141414);
        fb_back_text(mx + 28, my + 24, "K", (u32)0x00FFFFFF, 1);
    }
    if (idx == 2) {
        fb_back_text(mx + 10, my + 3, "Files", (u32)0x00FFFFFF, 1);
        fb_back_rect(mx + 14, my + 17, 38, 22, (u32)0x00EAE6E2);
        fb_back_outline(mx + 14, my + 17, 38, 22, (u32)0x00222222);
        fb_back_text(mx + 20, my + 24, "DIR", (u32)0x00141414, 1);
    }
    if (idx == 3) {
        fb_back_text(mx + 12, my + 3, "Calc", (u32)0x00FFFFFF, 1);
        fb_back_rect(mx + 14, my + 17, 38, 22, (u32)0x0014181C);
        fb_back_text(mx + 18, my + 24, "1+2", (u32)0x00F5A9B8, 1);
    }
    if (idx == 4) {
        fb_back_text(mx + 12, my + 3, "kweb", (u32)0x00FFFFFF, 1);
        fb_back_rect(mx + 12, my + 17, 42, 22, (u32)0x002255AA);
        fb_back_text(mx + 16, my + 24, "WWW", (u32)0x00FFFFFF, 1);
    }
    if (idx == 5) {
        fb_back_text(mx + 8, my + 3, "WMMon", (u32)0x00FFFFFF, 1);
        fb_back_rect(mx + 12, my + 17, 42, 22, (u32)0x0014181C);
        fb_back_text(mx + 18, my + 24, "MON", (u32)0x0055EE88, 1);
    }
}

void kwm_draw_miniwindows() {
    let slot = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= KWM_MAX_WINS) { return; }
        if (kwm_wopen[i] != 0 && kwm_wmin[i] != 0 && kwm_wws[i] == kwm_ws) {
            kwm_draw_miniwin(i, 12 + slot * 74);
            slot = slot + 1;
        }
        i = i + 1;
    }
    k_warn_limit("kwm_minis");
}

void kwm_draw_rmenu() {
    let x = kwm_rmx;
    let y = kwm_rmy;
    let h = 24 + 8 * 22;
    if (x + 200 > fb_w) { x = fb_w - 204; }
    if (y + h > fb_h) { y = fb_h - h - 4; }
    kwm_rmx = x;
    kwm_rmy = y;
    fb_back_rect(x + 4, y + 4, 200, h, (u32)0x004A5A70);
    fb_back_rect(x, y, 200, h, (u32)0x00D8D4D0);
    fb_back_rect(x, y, 200, 22, (u32)0x00222222);
    fb_back_outline(x, y, 200, h, (u32)0x00111111);
    fb_back_text(x + 8, y + 7, "Workspace Menu", (u32)0x00FFFFFF, 1);
    kwm_bevel(x + 180, y + 4, 14, 14, (u32)0x00C8C4C0);
    fb_back_text(x + 183, y + 7, "X", (u32)0x00111111, 1);
    fb_back_text(x + 10, y + 28, "kterm (Terminal)", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 50, "kweb (Browser)", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 72, "Workspace Files", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 94, "Calculator", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 116, "WMMon System", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 138, "Welcome / Info", (u32)0x00141414, 1);
    fb_back_text(x + 10, y + 160, "Switch Workspace", (u32)0x002255AA, 1);
    fb_back_text(x + 10, y + 182, "Exit to ksh", (u32)0x00881122, 1);
}

void kwm_render() {
    fb_back_rect(0, 0, fb_w, fb_h, (u32)0x009FB6D1);
    kwm_draw_clip();
    kwm_draw_desktop_icons();
    fb_back_text(14, fb_h - 16, "Window Maker / kwm on kcore 0.1.1", (u32)0x00E6EEF8, 1);
    kwm_draw_dockapps();
    kwm_draw_miniwindows();
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= KWM_MAX_WINS) {
            if (kwm_rmenu != 0) { kwm_draw_rmenu(); }
            fb_present();
            kwm_cur_x = mouse_x;
            kwm_cur_y = mouse_y;
            fb_front_cursor(kwm_cur_x, kwm_cur_y);
            return;
        }
        kwm_draw_win(kwm_z[i]);
        i = i + 1;
    }
    k_warn_limit("kwm_render");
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
    let h = 24 + 8 * 22;
    kwm_rmenu = 0;
    if (mx < x || mx >= x + 200 || my < y + 22 || my >= y + h) { return; }
    let row = (my - (y + 22)) / 22;
    if (row == 0) { kwm_open_app(0); return; }
    if (row == 1) { kwm_open_app(4); return; }
    if (row == 2) { kwm_open_app(2); return; }
    if (row == 3) { kwm_open_app(3); return; }
    if (row == 4) { kwm_open_app(5); return; }
    if (row == 5) { kwm_open_app(1); return; }
    if (row == 6) { kwm_ws = 1 - kwm_ws; return; }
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
    if (my >= 334 && my < 382) {
        if (fb_w == 1920) { let ok = fb_set_mode(1280, 720, 1); assert(ok); }
        else { let ok = fb_set_mode(1920, 1080, 1); assert(ok); }
        return;
    }
    if (my >= 388 && my < 436) { kwm_quit = 1; }
}

bool kwm_click_miniwin(int mx, int my) {
    let ty = fb_h - 68;
    if (my < ty || my >= ty + 44) { return false; }
    let slot = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= KWM_MAX_WINS) { return false; }
        if (kwm_wopen[i] != 0 && kwm_wmin[i] != 0 && kwm_wws[i] == kwm_ws) {
            let bx = 12 + slot * 74;
            if (mx >= bx && mx < bx + 66) {
                kwm_wmin[i] = 0;
                kwm_raise(i);
                return true;
            }
            slot = slot + 1;
        }
        i = i + 1;
    }
    k_warn_limit("kwm_cmini");
    return false;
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
    if (kwm_wopen[idx] == 0 || kwm_wmin[idx] != 0 || kwm_wws[idx] != kwm_ws) { return false; }
    let x = kwm_wx[idx];
    let y = kwm_wy[idx];
    let w = kwm_ww[idx];
    let h = kwm_wh[idx];
    if (mx < x || mx >= x + w || my < y || my >= y + h) { return false; }
    kwm_raise(idx);
    if (my < y + 22) {
        if (mx < x + 22) { kwm_wmin[idx] = 1; return true; }
        if (mx >= x + w - 20) { kwm_wopen[idx] = 0; return true; }
        if (mx >= x + w - 38) { kwm_toggle_max(idx); return true; }
        kwm_drag = idx; kwm_dox = mx - x; kwm_doy = my - y; return true;
    }
    if (my >= y + h - 12) {
        kwm_resize = idx; kwm_dox = mx - w; kwm_doy = my - h; return true;
    }
    if (my < y + 40) {
        if (mx < x + 44 && idx == 0) { kterm_clear(); return true; }
        if (mx >= x + 44 && mx < x + 110) { kwm_wmin[idx] = 1; return true; }
        return true;
    }
    if (idx == 0 && mx >= x + w - 18) { kwm_click_kterm_scroll(x, y, w, h, mx, my); return true; }
    if (idx == 2) { kfm_click(x, y, w, h, mx, my); return true; }
    if (idx == 3) { kcalc_gui_click(x, y, mx, my); return true; }
    if (idx == 4) { kweb_click(x, y, w, h, mx, my); return true; }
    if (idx == 1 && my >= y + 184 && my < y + 206) {
        if (mx >= x + 16 && mx < x + 116) { kwm_open_app(4); }
        if (mx >= x + 124 && mx < x + 220) { kwm_open_app(2); }
        if (mx >= x + 228 && mx < x + 324) { kwm_quit = 1; }
    }
    return true;
}

void kwm_click_windows(int mx, int my) {
    let i = KWM_MAX_WINS - 1;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i < 0) { return; }
        if (kwm_try_win_click(kwm_z[i], mx, my)) { return; }
        i = i - 1;
    }
    k_warn_limit("kwm_cwin");
}

void kwm_handle_mouse() {
    let ldown = mouse_btns & 1;
    let rdown = mouse_btns & 2;
    let lclick = ldown != 0 && (kwm_prev_btn & 1) == 0;
    let rclick = rdown != 0 && (kwm_prev_btn & 2) == 0;
    kwm_prev_btn = mouse_btns;
    if (rclick) {
        kwm_rmenu = 1; kwm_rmx = mouse_x; kwm_rmy = mouse_y; kwm_full_dirty = 1; return;
    }
    if (lclick) {
        kwm_full_dirty = 1;
        if (kwm_rmenu != 0) { kwm_click_rmenu(mouse_x, mouse_y); return; }
        if (kwm_click_miniwin(mouse_x, mouse_y)) { return; }
        if (mouse_x >= 12 && mouse_x < 72 && mouse_y >= 12 && mouse_y < 64) {
            if (mouse_y < 46) { kwm_ws = 1 - kwm_ws; return; }
            kwm_rmenu = 1; kwm_rmx = 12; kwm_rmy = 68; return;
        }
        if (mouse_x >= 14 && mouse_x < 70 && mouse_y >= 78 && mouse_y < 238) {
            if (mouse_y < 126) { kwm_open_app(0); return; }
            if (mouse_y < 182) { kwm_open_app(4); return; }
            kwm_open_app(2); return;
        }
        if (mouse_x >= fb_w - 66 && mouse_y >= 64 && mouse_y < 438) { kwm_click_dock(mouse_x, mouse_y); return; }
        kwm_click_windows(mouse_x, mouse_y);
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
        let min_w = 340;
        if (kwm_resize == 3) { min_w = 204; }
        if (nw < min_w) { nw = min_w; }
        if (nh < 180) { nh = 180; }
        if (kwm_wx[kwm_resize] + nw > fb_w - 72) { nw = fb_w - 72 - kwm_wx[kwm_resize]; }
        if (kwm_wy[kwm_resize] + nh > fb_h - 24) { nh = fb_h - 24 - kwm_wy[kwm_resize]; }
        kwm_ww[kwm_resize] = nw; kwm_wh[kwm_resize] = nh; kwm_full_dirty = 1;
    }
    if (ldown == 0) { kwm_drag = -1; kwm_resize = -1; }
}

void kwm_init_windows() {
    kwm_ws = 0;
    kwm_wopen[0] = 1; kwm_wmin[0] = 0; kwm_wws[0] = 0; kwm_wx[0] = 86; kwm_wy[0] = 48; kwm_ww[0] = 560; kwm_wh[0] = 320;
    kwm_wopen[1] = 1; kwm_wmin[1] = 0; kwm_wws[1] = 0; kwm_wx[1] = 668; kwm_wy[1] = 48; kwm_ww[1] = 344; kwm_wh[1] = 232;
    kwm_wopen[2] = 0; kwm_wmin[2] = 0; kwm_wws[2] = 0; kwm_wx[2] = 140; kwm_wy[2] = 120; kwm_ww[2] = 420; kwm_wh[2] = 300;
    kwm_wopen[3] = 0; kwm_wmin[3] = 0; kwm_wws[3] = 0; kwm_wx[3] = 700; kwm_wy[3] = 300; kwm_ww[3] = 206; kwm_wh[3] = 228;
    kwm_wopen[4] = 0; kwm_wmin[4] = 0; kwm_wws[4] = 0; kwm_wx[4] = 120; kwm_wy[4] = 74; kwm_ww[4] = 620; kwm_wh[4] = 420;
    kwm_wopen[5] = 0; kwm_wmin[5] = 0; kwm_wws[5] = 0; kwm_wx[5] = 320; kwm_wy[5] = 180; kwm_ww[5] = 360; kwm_wh[5] = 210;
    kwm_z[0] = 5; kwm_z[1] = 4; kwm_z[2] = 3; kwm_z[3] = 2; kwm_z[4] = 1; kwm_z[5] = 0;
    kwm_focus = 0; kwm_drag = -1; kwm_resize = -1; kwm_rmenu = 0; kwm_prev_btn = 0; kwm_quit = 0;
    kwm_last_sec = pit_ticks / (u64)100;
}

void kwm_route_key(u8 ch) {
    if (kwm_wopen[kwm_focus] == 0 || kwm_wmin[kwm_focus] != 0) { return; }
    if (kwm_focus == 0) { kterm_key(ch); kwm_full_dirty = 1; return; }
    if (kwm_focus == 3) { kcalc_gui_key(ch); kwm_full_dirty = 1; return; }
    if (kwm_focus == 4) { kweb_key(ch); kwm_full_dirty = 1; }
}

void kwm_run(int w, int h) {
    if (!fb_set_mode(w, h, 1)) {
        con_puts("kwm: Bochs VBE framebuffer not found\n");
        return;
    }
    kterm_init();
    kweb_init();
    kcalc_gui_init();
    kwm_init_windows();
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
        if (ch != (u8)0 && ch != (u8)27) { kwm_route_key(ch); }
        vmmouse_poll();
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
