const KWEB_ROWS = 96;
const KWEB_COLS = 84;

static u8 kw_url[96];
static int kw_url_len;
static u8 kw_title[64];
static int kw_title_len;
static u8 kw_status[64];
static int kw_status_len;
static u8 kw_lines[8064];
static u8 kw_lcol[96];
static int kw_row;
static int kw_col;
static int kw_scroll;
static u8 kw_host[64];
static u8 kw_path[64];

void kweb_set_status(char* s) {
    let l = cstr_len(s);
    if (l > 63) { l = 63; }
    buf_copy(kw_status, (u8*)s, l);
    kw_status_len = l;
}

void kweb_clear_row(int r) {
    let base = r * KWEB_COLS;
    let c = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (c >= KWEB_COLS) { kw_lcol[r] = (u8)15; return; }
        kw_lines[base + c] = (u8)32;
        c = c + 1;
    }
    k_warn_limit("kweb_clr_row");
}

void kweb_clear_page() {
    let r = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (r >= KWEB_ROWS) {
            kw_row = 0;
            kw_col = 0;
            kw_scroll = 0;
            return;
        }
        kweb_clear_row(r);
        r = r + 1;
    }
    k_warn_limit("kweb_clr_pg");
}

void kweb_newline() {
    if (kw_row + 1 >= KWEB_ROWS) { return; }
    kw_row = kw_row + 1;
    kw_col = 0;
}

void kweb_putc(u8 ch, int col_idx) {
    if (kw_row >= KWEB_ROWS) { return; }
    if (ch == (u8)10) { kweb_newline(); return; }
    if (ch < (u8)32 || ch > (u8)126) { return; }
    if (kw_col == 0) { kw_lcol[kw_row] = (u8)col_idx; }
    kw_lines[kw_row * KWEB_COLS + kw_col] = ch;
    kw_col = kw_col + 1;
    if (kw_col >= KWEB_COLS - 2) { kweb_newline(); }
}

void kweb_puts(char* s, int col_idx) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if ((u8)s[i] == (u8)0) { return; }
        kweb_putc((u8)s[i], col_idx);
        i = i + 1;
    }
    k_warn_limit("kweb_puts");
}

void kweb_init() {
    let def_url = "10.0.0.73";
    kw_url_len = cstr_len(def_url);
    buf_copy(kw_url, (u8*)def_url, kw_url_len);
    kw_title_len = 0;
    kweb_set_status("Ready - enter host/path or click a bookmark");
    kweb_clear_page();
    kweb_puts("kweb 0.1.1 - Pure-K HTTP Web Browser", 11);
    kweb_newline();
    kweb_puts("------------------------------------------------", 7);
    kweb_newline();
    kweb_puts("Type a URL (e.g. 10.0.0.73, info.cern.ch, example.com)", 15);
    kweb_newline();
    kweb_puts("and press Enter, or click a bookmark button above.", 15);
    kweb_newline();
    kweb_newline();
    kweb_puts("* Powered by kcore TCP/IP + UDP DNS + HTTP/1.0", 13);
    kweb_newline();
    kweb_puts("* Supports HTML headings, paragraphs, links & lists", 10);
    kweb_newline();
}

int kweb_find_slash(u8* u, int len) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= len) { return -1; }
        if (u[i] == (u8)47) { return i; }
        i = i + 1;
    }
    k_warn_limit("kweb_slash");
    return -1;
}

bool kweb_tag_is(u8* body, int pos, int blen, char* tag) {
    let tlen = cstr_len(tag);
    if (pos + tlen > blen) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= tlen) { return true; }
        let a = (int)body[pos + i];
        let b = (int)(u8)tag[i];
        if (a >= 65 && a <= 90) { a = a + 32; }
        if (a != b) { return false; }
        i = i + 1;
    }
    k_warn_limit("kweb_tag_is");
    return false;
}

void kweb_ensure_nl() {
    if (kw_col > 0) { kweb_newline(); }
}

void kweb_parse_html(u8* body, int blen) {
    kweb_clear_page();
    let in_tag = 0;
    let skip_blk = 0;
    let cur_col = 15;
    let last_sp = 1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= blen || kw_row >= KWEB_ROWS - 1) { return; }
        let ch = body[i];
        if (ch == (u8)60) {
            in_tag = 1;
            if (kweb_tag_is(body, i + 1, blen, "script") || kweb_tag_is(body, i + 1, blen, "style")) { skip_blk = 1; }
            if (kweb_tag_is(body, i + 1, blen, "/script") || kweb_tag_is(body, i + 1, blen, "/style")) { skip_blk = 0; }
            if (kweb_tag_is(body, i + 1, blen, "h1") || kweb_tag_is(body, i + 1, blen, "h2")) { kweb_newline(); cur_col = 11; }
            if (kweb_tag_is(body, i + 1, blen, "/h1") || kweb_tag_is(body, i + 1, blen, "/h2")) { kweb_newline(); cur_col = 15; }
            if (kweb_tag_is(body, i + 1, blen, "a ") || kweb_tag_is(body, i + 1, blen, "a>")) { cur_col = 13; }
            if (kweb_tag_is(body, i + 1, blen, "/a")) { cur_col = 15; }
            if (kweb_tag_is(body, i + 1, blen, "br") || kweb_tag_is(body, i + 1, blen, "p>") || kweb_tag_is(body, i + 1, blen, "/p") || kweb_tag_is(body, i + 1, blen, "/div") || kweb_tag_is(body, i + 1, blen, "/tr")) {
                kweb_ensure_nl();
                last_sp = 1;
            }
            if (kweb_tag_is(body, i + 1, blen, "li")) {
                kweb_ensure_nl();
                kweb_puts("* ", 10);
                last_sp = 1;
            }
        } else if (ch == (u8)62) {
            in_tag = 0;
        }
        if (ch != (u8)60 && ch != (u8)62 && in_tag == 0 && skip_blk == 0) {
            let is_ws = (ch == (u8)10 || ch == (u8)13 || ch == (u8)9 || ch == (u8)32);
            if (is_ws && last_sp == 0) { kweb_putc((u8)32, cur_col); last_sp = 1; }
            if (!is_ws) { kweb_putc(ch, cur_col); last_sp = 0; }
        }
        i = i + 1;
    }
    k_warn_limit("kweb_html");
}

void kweb_navigate() {
    if (kw_url_len <= 0) { return; }
    let u = kw_url;
    let ulen = kw_url_len;
    if (buf_starts_with(u, ulen, "http://")) { u = (u8*)((int)u + 7); ulen = ulen - 7; }
    if (buf_starts_with(u, ulen, "https://")) { u = (u8*)((int)u + 8); ulen = ulen - 8; }
    let sl = kweb_find_slash(u, ulen);
    let hlen = ulen;
    let plen = 1;
    kw_path[0] = (u8)47;
    if (sl >= 0) {
        hlen = sl;
        plen = ulen - sl;
        if (plen > 63) { plen = 63; }
        buf_copy(kw_path, (u8*)((int)u + sl), plen);
    }
    if (hlen > 63) { hlen = 63; }
    buf_copy(kw_host, u, hlen);
    kweb_set_status("Connecting...");
    let n = http_get_port(kw_host, hlen, 80, kw_path, plen);
    if (n <= 0) {
        kweb_set_status("Error: HTTP fetch failed (check network/host)");
        kweb_clear_page();
        kweb_puts("Could not load page over HTTP (port 80).", 4);
        kweb_newline();
        kweb_puts("Note: kweb supports plain HTTP (not HTTPS yet).", 14);
        return;
    }
    let boff = http_body_offset(http_buf, n);
    if (boff < 0) { boff = 0; }
    kweb_parse_html((u8*)((int)http_buf + boff), n - boff);
    kweb_set_status("Loaded HTTP page OK");
}

void kweb_load_preset(char* url) {
    let l = cstr_len(url);
    if (l > 90) { l = 90; }
    buf_copy(kw_url, (u8*)url, l);
    kw_url_len = l;
    kweb_navigate();
}

void kweb_scroll_by(int delta, int vis_rows) {
    let max_s = kw_row - vis_rows + 1;
    if (max_s < 0) { max_s = 0; }
    kw_scroll = kw_scroll + delta;
    if (kw_scroll < 0) { kw_scroll = 0; }
    if (kw_scroll > max_s) { kw_scroll = max_s; }
}

void kweb_key(u8 ch) {
    if (ch == (u8)10) { kweb_navigate(); return; }
    if (ch == (u8)KEY_PGUP || ch == (u8)KEY_UP) { kweb_scroll_by(-4, 14); return; }
    if (ch == (u8)KEY_PGDN || ch == (u8)KEY_DOWN) { kweb_scroll_by(4, 14); return; }
    if (ch == (u8)8 || ch == (u8)127) {
        if (kw_url_len > 0) { kw_url_len = kw_url_len - 1; }
        return;
    }
    if (ch == (u8)21) { kw_url_len = 0; return; }
    if (ch >= (u8)32 && ch <= (u8)126 && kw_url_len < 86) {
        kw_url[kw_url_len] = ch;
        kw_url_len = kw_url_len + 1;
    }
}

void kweb_click(int x, int y, int w, int h, int mx, int my) {
    if (my >= y + 44 && my < y + 64 && mx >= x + w - 46 && mx < x + w - 8) {
        kweb_navigate();
        return;
    }
    if (my >= y + 68 && my < y + 86) {
        if (mx >= x + 8 && mx < x + 104) { kweb_load_preset("10.0.0.73"); return; }
        if (mx >= x + 110 && mx < x + 214) { kweb_load_preset("info.cern.ch"); return; }
        if (mx >= x + 220 && mx < x + 324) { kweb_load_preset("example.com"); return; }
    }
    let vis_rows = (h - 116) / 12;
    if (vis_rows < 3) { vis_rows = 3; }
    if (mx >= x + w - 18 && my >= y + 90 && my < y + h - 24) {
        if (my < y + 108) { kweb_scroll_by(-3, vis_rows); return; }
        if (my >= y + h - 42) { kweb_scroll_by(3, vis_rows); return; }
        if (my < y + 90 + (h - 114) / 2) { kweb_scroll_by(-6, vis_rows); return; }
        kweb_scroll_by(6, vis_rows);
    }
}

void kweb_draw_line(int x, int y, int r, int vis_cols) {
    let base = r * KWEB_COLS;
    let col = fb_palette((int)kw_lcol[r]);
    if (kw_lcol[r] == (u8)15) { col = (u32)0x00181A20; }
    if (kw_lcol[r] == (u8)11) { col = (u32)0x00114488; }
    if (kw_lcol[r] == (u8)13) { col = (u32)0x00882266; }
    if (kw_lcol[r] == (u8)10) { col = (u32)0x001A6633; }
    let c = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (c >= vis_cols || c >= KWEB_COLS) { return; }
        let ch = kw_lines[base + c];
        if (ch != (u8)32) { fb_back_char(x + c * 8, y, ch, col, 1); }
        c = c + 1;
    }
    k_warn_limit("kweb_dline");
}

void kweb_draw(int x, int y, int w, int h) {
    // URL bar + Go button
    fb_back_rect(x + 8, y + 44, w - 60, 20, (u32)0x00FFFFFF);
    fb_back_outline(x + 8, y + 44, w - 60, 20, (u32)0x00444444);
    let max_u = (w - 72) / 8;
    if (max_u > kw_url_len) { max_u = kw_url_len; }
    let ux = kterm_draw_str_px(x + 14, y + 50, kw_url, max_u, (u32)0x00141414);
    fb_back_rect(ux + 1, y + 48, 2, 12, (u32)0x002255AA);
    kwm_bevel(x + w - 46, y + 44, 38, 20, (u32)0x00D4C4CC);
    fb_back_text(x + w - 36, y + 50, "Go", (u32)0x00141414, 1);
    // Bookmark buttons
    kwm_bevel(x + 8, y + 68, 96, 18, (u32)0x00D8D4D0);
    fb_back_text(x + 14, y + 73, "pkg.krumpy", (u32)0x00141414, 1);
    kwm_bevel(x + 110, y + 68, 104, 18, (u32)0x00D8D4D0);
    fb_back_text(x + 116, y + 73, "info.cern", (u32)0x00141414, 1);
    kwm_bevel(x + 220, y + 68, 104, 18, (u32)0x00D8D4D0);
    fb_back_text(x + 226, y + 73, "example.com", (u32)0x00141414, 1);
    // Page viewport
    let vh = h - 116;
    if (vh < 40) { vh = 40; }
    fb_back_rect(x + 8, y + 90, w - 28, vh, (u32)0x00FAF8F5);
    fb_back_outline(x + 8, y + 90, w - 28, vh, (u32)0x00666360);
    // Scrollbar
    let sx = x + w - 18;
    fb_back_rect(sx, y + 90, 12, vh, (u32)0x00C8C4C0);
    kwm_bevel(sx + 1, y + 91, 10, 14, (u32)0x00D8D4D0);
    fb_back_text(sx + 2, y + 94, "^", (u32)0x00141414, 1);
    kwm_bevel(sx + 1, y + 90 + vh - 15, 10, 14, (u32)0x00D8D4D0);
    fb_back_text(sx + 2, y + 90 + vh - 12, "v", (u32)0x00141414, 1);
    // Status bar
    fb_back_rect(x + 8, y + h - 24, w - 16, 13, (u32)0x00D8D4D0);
    let _st = kterm_draw_str_px(x + 12, y + h - 21, kw_status, kw_status_len, (u32)0x00333333);
    let vis_rows = vh / 12;
    let vis_cols = (w - 40) / 8;
    let r = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (r >= vis_rows) { return; }
        let br = kw_scroll + r;
        if (br < KWEB_ROWS) { kweb_draw_line(x + 14, y + 96 + r * 12, br, vis_cols); }
        r = r + 1;
    }
    k_warn_limit("kweb_draw");
}
