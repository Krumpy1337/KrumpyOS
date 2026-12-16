const KTERM_ROWS = 16;
const KTERM_COLS = 60;

static u8 kt_buf[960];
static int kt_row;
static int kt_col;
static u8 kt_in[64];
static int kt_in_len;

void kterm_clear() {
    let i = 0;
    let steps = 0;
    while (steps < limit_vga_cells()) {
        steps = steps + 1;
        if (i >= KTERM_ROWS * KTERM_COLS) {
            kt_row = 0;
            kt_col = 0;
            kt_in_len = 0;
            return;
        }
        kt_buf[i] = (u8)32;
        i = i + 1;
    }
    k_warn_limit("kterm_clear");
}

void kterm_clear_last_row(int total) {
    let c = 0;
    let s2 = 0;
    while (s2 < limit_line_bytes()) {
        s2 = s2 + 1;
        if (c >= KTERM_COLS) { kt_row = KTERM_ROWS - 1; return; }
        kt_buf[total + c] = (u8)32;
        c = c + 1;
    }
    k_warn_limit("kterm_scroll_clr");
}

void kterm_scroll() {
    let total = (KTERM_ROWS - 1) * KTERM_COLS;
    let i = 0;
    let steps = 0;
    while (steps < limit_vga_cells()) {
        steps = steps + 1;
        if (i >= total) {
            kterm_clear_last_row(total);
            return;
        }
        kt_buf[i] = kt_buf[i + KTERM_COLS];
        i = i + 1;
    }
    k_warn_limit("kterm_scroll");
}

void kterm_putc(u8 ch) {
    if (ch == (u8)10) {
        kt_col = 0;
        kt_row = kt_row + 1;
        if (kt_row >= KTERM_ROWS) { kterm_scroll(); }
        return;
    }
    if (ch == (u8)8) {
        if (kt_col > 0) {
            kt_col = kt_col - 1;
            kt_buf[kt_row * KTERM_COLS + kt_col] = (u8)32;
        }
        return;
    }
    if (ch < (u8)32 || ch > (u8)126) { return; }
    kt_buf[kt_row * KTERM_COLS + kt_col] = ch;
    kt_col = kt_col + 1;
    if (kt_col >= KTERM_COLS) {
        kt_col = 0;
        kt_row = kt_row + 1;
        if (kt_row >= KTERM_ROWS) { kterm_scroll(); }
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
    kterm_puts("kterm 0.1.0 - kcore terminal\n");
    kterm_puts("type any command (ls, kfetch, free, df, kpkg):\n");
}

void kterm_run_cmd(u8* cmd, int len) {
    kterm_puts("> ");
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= len) {
            kterm_putc((u8)10);
            con_kterm_capture = 1;
            let q = ksh_exec_builtin(cmd, len);
            con_kterm_capture = 0;
            assert(!q || q);
            return;
        }
        kterm_putc(cmd[i]);
        i = i + 1;
    }
    k_warn_limit("kterm_run_cmd");
}

void kterm_key(u8 ch) {
    if (ch == (u8)10) {
        if (kt_in_len > 0) {
            if (buf_eq(kt_in, kt_in_len, "clear")) {
                kterm_clear();
                kt_in_len = 0;
                return;
            }
            kterm_run_cmd(kt_in, kt_in_len);
            kt_in_len = 0;
        }
        return;
    }
    if (ch == (u8)8 || ch == (u8)127) {
        if (kt_in_len > 0) { kt_in_len = kt_in_len - 1; }
        return;
    }
    if (ch >= (u8)32 && ch <= (u8)126 && kt_in_len < 54) {
        kt_in[kt_in_len] = ch;
        kt_in_len = kt_in_len + 1;
    }
}

void kterm_draw_line(int x, int y, int r) {
    let c = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (c >= KTERM_COLS) { return; }
        let ch = kt_buf[r * KTERM_COLS + c];
        if (ch != (u8)32) {
            fb_back_char(x + c * 8, y, ch, (u32)0x00E6EDF3, 1);
        }
        c = c + 1;
    }
    k_warn_limit("kterm_draw_line");
}

void kterm_draw_prompt(int x, int py) {
    fb_back_text(x + 10, py, ">", (u32)0x005BCEFA, 1);
    let i = 0;
    let s2 = 0;
    while (s2 < limit_line_bytes()) {
        s2 = s2 + 1;
        if (i >= kt_in_len) {
            fb_back_rect(x + 24 + kt_in_len * 8, py, 7, 10, (u32)0x00F5A9B8);
            return;
        }
        fb_back_char(x + 24 + i * 8, py, kt_in[i], (u32)0x00FFFFFF, 1);
        i = i + 1;
    }
    k_warn_limit("kterm_prompt");
}

void kterm_draw(int x, int y, int w, int h) {
    fb_back_rect(x + 2, y + 40, w - 4, h - 42, (u32)0x00101218);
    let r = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (r >= KTERM_ROWS) {
            kterm_draw_prompt(x, y + 48 + KTERM_ROWS * 12);
            return;
        }
        kterm_draw_line(x + 10, y + 46 + r * 12, r);
        r = r + 1;
    }
    k_warn_limit("kterm_draw");
}
