const KTERM_ROWS = 128;
const KTERM_COLS = 96;

static u8 kt_buf[12288];
static u8 kt_attr[12288];
static int kt_row;
static int kt_col;
static int kt_scroll_off;
static u8 kt_in[96];
static int kt_in_len;
static int kt_in_cur;
static int kt_hpos;

void kterm_clear_row(int r) {
    let base = r * KTERM_COLS;
    let c = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (c >= KTERM_COLS) { return; }
        kt_buf[base + c] = (u8)32;
        kt_attr[base + c] = (u8)0x0F;
        c = c + 1;
    }
    k_warn_limit("kterm_clr_row");
}

void kterm_scroll_by(int delta) {
    kt_scroll_off = kt_scroll_off + delta;
    if (kt_scroll_off < 0) { kt_scroll_off = 0; }
    if (kt_scroll_off > kt_row) { kt_scroll_off = kt_row; }
}

void kterm_drag_scroll(int y, int h, int my) {
    let top = y + 54;
    let bot = y + h - 24;
    let track = bot - top;
    if (track < 16 || kt_row <= 0) { return; }
    let rel = my - top;
    if (rel < 0) { rel = 0; }
    if (rel > track) { rel = track; }
    kt_scroll_off = kt_row - (rel * kt_row) / track;
    if (kt_scroll_off < 0) { kt_scroll_off = 0; }
}

void kterm_clear() {
    let r = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps = steps + 1;
        if (r >= KTERM_ROWS) {
            kt_row = 0;
            kt_col = 0;
            kt_scroll_off = 0;
            kt_in_len = 0;
            kt_in_cur = 0;
            kt_hpos = ksh_hist_count;
            return;
        }
        kterm_clear_row(r);
        r = r + 1;
    }
    k_warn_limit("kterm_clear");
}

void kterm_shift_up() {
    let total = (KTERM_ROWS - 1) * KTERM_COLS;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= total) {
            kterm_clear_row(KTERM_ROWS - 1);
            kt_row = KTERM_ROWS - 1;
            return;
        }
        kt_buf[i] = kt_buf[i + KTERM_COLS];
        kt_attr[i] = kt_attr[i + KTERM_COLS];
        i = i + 1;
    }
    k_warn_limit("kterm_shift");
}

void kterm_putc(u8 ch) {
    if (ch == (u8)10) {
        kt_col = 0;
        kt_row = kt_row + 1;
        if (kt_row >= KTERM_ROWS) { kterm_shift_up(); }
        kt_scroll_off = 0;
        return;
    }
    if (ch == (u8)8) {
        if (kt_col > 0) {
            kt_col = kt_col - 1;
            kt_buf[kt_row * KTERM_COLS + kt_col] = (u8)32;
            kt_attr[kt_row * KTERM_COLS + kt_col] = (u8)0x0F;
        }
        return;
    }
    if (ch < (u8)32 || ch > (u8)126) { return; }
    let a = vga_attr;
    if (a == 0) { a = 0x0F; }
    kt_buf[kt_row * KTERM_COLS + kt_col] = ch;
    kt_attr[kt_row * KTERM_COLS + kt_col] = (u8)a;
    kt_col = kt_col + 1;
    if (kt_col >= KTERM_COLS) {
        kt_col = 0;
        kt_row = kt_row + 1;
        if (kt_row >= KTERM_ROWS) { kterm_shift_up(); }
    }
}

void kterm_puts(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if ((u8)s[i] == (u8)0) { return; }
        kterm_putc((u8)s[i]);
        i = i + 1;
    }
    k_warn_limit("kterm_puts");
}

void kterm_init() {
    kterm_clear();
    kterm_puts("kterm 0.2.0 - kOS bash-style terminal (Tab, Arrows, History, PgUp/PgDn)\n");
    kterm_puts("usb/xhci: ready=");
    kterm_putc((u8)(48 + xhci_ready));
    kterm_puts(" ports=");
    kterm_putc((u8)(48 + (xhci_ports_seen % 10)));
    kterm_puts(" kbd=");
    kterm_putc((u8)(48 + (xhci_kbd_slot % 10)));
    kterm_puts(" ms=");
    kterm_putc((u8)(48 + (xhci_ms_slot % 10)));
    kterm_puts(" cls=");
    kterm_putc((u8)(48 + (xhci_last_cls % 10)));
    kterm_puts(" cc=");
    kterm_putc((u8)(48 + ((xhci_last_evt_cc / 10) % 10)));
    kterm_putc((u8)(48 + (xhci_last_evt_cc % 10)));
    kterm_puts("\n");
}

void kterm_scroll_by(int delta, int vis_rows) {
    let max_off = kt_row - vis_rows + 1;
    if (max_off < 0) { max_off = 0; }
    kt_scroll_off = kt_scroll_off + delta;
    if (kt_scroll_off < 0) { kt_scroll_off = 0; }
    if (kt_scroll_off > max_off) { kt_scroll_off = max_off; }
}

void kterm_put_buf(u8* buf, int len) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= len) { return; }
        kterm_putc(buf[i]);
        i = i + 1;
    }
    k_warn_limit("kterm_pbuf");
}

void kterm_run_cmd(u8* cmd, int len) {
    vga_set_color(11, 0);
    kterm_put_buf(sys_user, sys_ulen);
    kterm_putc((u8)64);
    kterm_put_buf(sys_host, sys_hlen);
    vga_set_color(15, 0);
    kterm_putc((u8)58);
    vga_set_color(13, 0);
    if (vfs_cwd_len == 0) { kterm_putc((u8)47); }
    else { kterm_put_buf(vfs_cwd, vfs_cwd_len); }
    vga_set_color(15, 0);
    kterm_puts("# ");
    kterm_put_buf(cmd, len);
    kterm_putc((u8)10);
    ksh_hist_add(cmd, len);
    con_kterm_capture = 1;
    let q = false;
    if (buf_starts_with(cmd, len, "sudo ")) {
        let su = sys_uid;
        sys_uid = 0;
        q = ksh_exec_builtin((u8*)((int)cmd + 5), len - 5);
        sys_uid = su;
    } else {
        q = ksh_exec_builtin(cmd, len);
    }
    con_kterm_capture = 0;
    vga_set_color(15, 0);
    kt_hpos = ksh_hist_count;
    kt_scroll_off = 0;
    assert(!q || q);
}

void kterm_insert_char(u8 ch) {
    if (kt_in_len >= 90) { return; }
    let i = kt_in_len;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i <= kt_in_cur) {
            kt_in[kt_in_cur] = ch;
            kt_in_len = kt_in_len + 1;
            kt_in_cur = kt_in_cur + 1;
            return;
        }
        kt_in[i] = kt_in[i - 1];
        i = i - 1;
    }
    k_warn_limit("kterm_ins");
}

void kterm_del_at(int pos) {
    if (pos < 0 || pos >= kt_in_len) { return; }
    let i = pos;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i + 1 >= kt_in_len) {
            kt_in_len = kt_in_len - 1;
            return;
        }
        kt_in[i] = kt_in[i + 1];
        i = i + 1;
    }
    k_warn_limit("kterm_del");
}

bool kterm_try_cmd_comp(u8* pref, int plen, char* cand) {
    let clen = cstr_len(cand);
    if (clen <= plen) { return false; }
    if (!buf_eq_buf(pref, plen, (u8*)cand, plen)) { return false; }
    let add = clen - plen;
    if (kt_in_len + add >= 90) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= add) { return true; }
        kterm_insert_char((u8)cand[plen + i]);
        i = i + 1;
    }
    k_warn_limit("kterm_ccomp");
    return true;
}

bool kterm_tab_builtins(u8* pref, int plen) {
    if (kterm_try_cmd_comp(pref, plen, "help")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "echo")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "htop")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "tree")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "calc")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "hexdump")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "history")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "which")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "kfetch")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "neofetch")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "ifconfig")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "kpkg")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "kinstall")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "ksvc")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "ping")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "curl")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "clear")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "mkdir")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "lspci")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "dhcp")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "free")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "uptime")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "uname")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "grep")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "head")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "touch")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "reboot")) { return true; }
    if (kterm_try_cmd_comp(pref, plen, "poweroff")) { return true; }
    return false;
}

void kterm_insert_slice(u8* src, int start, int count) {
    let k = 0;
    let s2 = 0;
    while (s2 < limit_ramfs_name()) {
        s2 = s2 + 1;
        if (k >= count) { return; }
        kterm_insert_char(src[start + k]);
        k = k + 1;
    }
    k_warn_limit("kterm_ins_sl");
}

void kterm_tab_complete() {
    let sp = ksh_find_word_start(kt_in, kt_in_cur);
    let plen = kt_in_cur - sp;
    if (plen <= 0) { return; }
    let pref = (u8*)((int)kt_in + sp);
    if (sp == 0 && kterm_tab_builtins(pref, plen)) { return; }
    let f = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (f >= limit_ramfs_files()) { return; }
        let np = ramfs_name_ptr(f);
        let add = ramfs_nlen[f] - plen;
        if (ramfs_used[f] != 0 && add > 0 && kt_in_len + add < 90 && buf_eq_buf(np, plen, pref, plen)) {
            kterm_insert_slice(np, plen, add);
            return;
        }
        f = f + 1;
    }
    k_warn_limit("kterm_tab");
}

void kterm_load_hist(int hidx) {
    let slot = hidx % 16;
    let nlen = ksh_hist_len[slot];
    if (nlen > 90) { nlen = 90; }
    buf_copy(kt_in, (u8*)((int)ksh_hist + slot * 128), nlen);
    kt_in_len = nlen;
    kt_in_cur = nlen;
}

void kterm_kill_word_chars() {
    let s2 = 0;
    while (s2 < limit_line_bytes()) {
        s2 = s2 + 1;
        if (kt_in_cur <= 0 || kt_in[kt_in_cur - 1] == (u8)32) { return; }
        kt_in_cur = kt_in_cur - 1;
        kterm_del_at(kt_in_cur);
    }
    k_warn_limit("kterm_kwc");
}

void kterm_kill_word() {
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (kt_in_cur <= 0 || kt_in[kt_in_cur - 1] != (u8)32) {
            kterm_kill_word_chars();
            return;
        }
        kt_in_cur = kt_in_cur - 1;
        kterm_del_at(kt_in_cur);
    }
    k_warn_limit("kterm_kw");
}

void kterm_key_ctrl(u8 ch) {
    if (ch == (u8)1 || ch == (u8)KEY_HOME) { kt_in_cur = 0; return; }
    if (ch == (u8)5 || ch == (u8)KEY_END) { kt_in_cur = kt_in_len; return; }
    if (ch == (u8)3) { kterm_puts("^C\n"); kt_in_len = 0; kt_in_cur = 0; return; }
    if (ch == (u8)12) { kterm_clear(); return; }
    if (ch == (u8)11) { kt_in_len = kt_in_cur; return; }
    if (ch == (u8)21) { kt_in_len = 0; kt_in_cur = 0; return; }
    if (ch == (u8)23) { kterm_kill_word(); return; }
    if (ch == (u8)9) { kterm_tab_complete(); return; }
    if (ch == (u8)KEY_LEFT && kt_in_cur > 0) { kt_in_cur = kt_in_cur - 1; return; }
    if (ch == (u8)KEY_RIGHT && kt_in_cur < kt_in_len) { kt_in_cur = kt_in_cur + 1; return; }
    if (ch == (u8)KEY_DEL && kt_in_cur < kt_in_len) { kterm_del_at(kt_in_cur); return; }
    if (ch == (u8)KEY_PGUP) { kterm_scroll_by(6, 14); return; }
    if (ch == (u8)KEY_PGDN) { kterm_scroll_by(-6, 14); return; }
    if (ch == (u8)KEY_UP && kt_hpos > 0 && kt_hpos > ksh_hist_count - 16) {
        kt_hpos = kt_hpos - 1;
        kterm_load_hist(kt_hpos);
        return;
    }
    if (ch == (u8)KEY_DOWN && kt_hpos < ksh_hist_count) {
        kt_hpos = kt_hpos + 1;
        if (kt_hpos == ksh_hist_count) { kt_in_len = 0; kt_in_cur = 0; }
        else { kterm_load_hist(kt_hpos); }
    }
}

void kterm_key(u8 ch) {
    if (ch == (u8)10) {
        if (kt_in_len > 0) {
            if (buf_eq(kt_in, kt_in_len, "clear")) {
                kterm_clear();
                return;
            }
            kterm_run_cmd(kt_in, kt_in_len);
            kt_in_len = 0;
            kt_in_cur = 0;
        }
        return;
    }
    if (ch == (u8)8 || ch == (u8)127) {
        if (kt_in_cur > 0) {
            kt_in_cur = kt_in_cur - 1;
            kterm_del_at(kt_in_cur);
        }
        return;
    }
    if (ch >= (u8)32 && ch <= (u8)126) {
        kt_scroll_off = 0;
        kterm_insert_char(ch);
        return;
    }
    kterm_key_ctrl(ch);
}

void kterm_draw_line(int x, int y, int r, int vis_cols) {
    let c = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (c >= vis_cols || c >= KTERM_COLS) { return; }
        let idx = r * KTERM_COLS + c;
        let ch = kt_buf[idx];
        let at = (int)kt_attr[idx];
        let bg = (at >> 4) & 15;
        let fg = at & 15;
        if (bg != 0) {
            fb_back_rect(x + c * 8, y - 1, 8, 10, fb_palette(bg));
        }
        if (ch != (u8)32) {
            let col = fb_palette(fg);
            if (fg == 15 || fg == 7) { col = (u32)0x00E6EDF3; }
            fb_back_char(x + c * 8, y, ch, col, 1);
        }
        c = c + 1;
    }
    k_warn_limit("kterm_draw_line");
}

int kterm_draw_str_px(int px, int py, u8* buf, int len, u32 col) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= len) { return px + i * 8; }
        fb_back_char(px + i * 8, py, buf[i], col, 1);
        i = i + 1;
    }
    k_warn_limit("kterm_str_px");
    return px;
}

void kterm_draw_prompt(int x, int py, int vis_cols) {
    let px = kterm_draw_str_px(x + 8, py, sys_user, sys_ulen, (u32)0x005BCEFA);
    fb_back_char(px, py, (u8)64, (u32)0x005BCEFA, 1);
    px = kterm_draw_str_px(px + 8, py, sys_host, sys_hlen, (u32)0x005BCEFA);
    fb_back_char(px, py, (u8)58, (u32)0x00FFFFFF, 1);
    px = px + 8;
    if (vfs_cwd_len == 0) {
        fb_back_char(px, py, (u8)47, (u32)0x00F5A9B8, 1);
        px = px + 8;
    } else {
        px = kterm_draw_str_px(px, py, vfs_cwd, vfs_cwd_len, (u32)0x00F5A9B8);
    }
    fb_back_text(px, py, "# ", (u32)0x00FFFFFF, 1);
    px = px + 16;
    let used_cols = (px - (x + 8)) / 8;
    let max_show = vis_cols - used_cols - 1;
    if (max_show < 6) { max_show = 6; }
    let i = 0;
    let s2 = 0;
    while (s2 < limit_line_bytes()) {
        s2 = s2 + 1;
        if (i >= kt_in_len || i >= max_show) {
            let cx = kt_in_cur;
            if (cx > max_show) { cx = max_show; }
            fb_back_rect(px + cx * 8, py - 1, 7, 10, (u32)0x00F5A9B8);
            if (kt_in_cur < kt_in_len && kt_in_cur < max_show) {
                fb_back_char(px + cx * 8, py, kt_in[kt_in_cur], (u32)0x00101218, 1);
            }
            return;
        }
        fb_back_char(px + i * 8, py, kt_in[i], (u32)0x00FFFFFF, 1);
        i = i + 1;
    }
    k_warn_limit("kterm_prompt");
}

void kterm_draw_scrollbar(int x, int y, int w, int h, int vis_rows) {
    let sx = x + w - 16;
    let sy = y + 40;
    let sh = h - 50;
    if (sh < 44) { return; }
    fb_back_rect(sx, sy, 14, sh, (u32)0x00C8C4C0);
    fb_back_outline(sx, sy, 14, sh, (u32)0x00444444);
    kwm_bevel(sx + 1, sy + 1, 12, 14, (u32)0x00D8D4D0);
    fb_back_text(sx + 3, sy + 4, "^", (u32)0x00141414, 1);
    kwm_bevel(sx + 1, sy + sh - 15, 12, 14, (u32)0x00D8D4D0);
    fb_back_text(sx + 3, sy + sh - 12, "v", (u32)0x00141414, 1);
    let track_h = sh - 32;
    if (track_h < 12) { return; }
    let max_off = kt_row - vis_rows + 1;
    if (max_off < 1) { max_off = 1; }
    let thumb_h = (track_h * vis_rows) / (kt_row + 1);
    if (thumb_h < 14) { thumb_h = 14; }
    if (thumb_h > track_h) { thumb_h = track_h; }
    let pos_frac = max_off - kt_scroll_off;
    if (pos_frac < 0) { pos_frac = 0; }
    let thumb_y = sy + 16 + ((track_h - thumb_h) * pos_frac) / max_off;
    kwm_bevel(sx + 2, thumb_y, 10, thumb_h, (u32)0x00EAE6E2);
}

void kterm_draw(int x, int y, int w, int h) {
    fb_back_rect(x + 2, y + 40, w - 18, h - 50, (u32)0x00101218);
    let pad = 70;
    if (kvi_active != 0) { pad = 54; }
    let vis_rows = (h - pad) / 12;
    if (vis_rows < 3) { vis_rows = 3; }
    kvi_view_rows = (h - 54) / 12;
    let vis_cols = (w - 30) / 8;
    if (vis_cols < 12) { vis_cols = 12; }
    kterm_draw_scrollbar(x, y, w, h, vis_rows);
    let bottom_row = kt_row - kt_scroll_off;
    let start_row = bottom_row - vis_rows + 1;
    if (start_row < 0) { start_row = 0; }
    let r = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (r >= vis_rows) {
            if (kvi_active == 0) { kterm_draw_prompt(x, y + 46 + vis_rows * 12, vis_cols); }
            return;
        }
        let buf_r = start_row + r;
        if (buf_r >= 0 && buf_r < KTERM_ROWS) {
            kterm_draw_line(x + 8, y + 44 + r * 12, buf_r, vis_cols);
        }
        r = r + 1;
    }
    k_warn_limit("kterm_draw");
}
