static u8 kvi_buf[4096];
static int kvi_len;
static int kvi_cur;
static int kvi_active;
static int kvi_view_rows;
static int kvi_mode;
static int kvi_dirty;
static u8 kvi_cmd[32];
static int kvi_clen;
static int kvi_slot;

void kvi_insert_char(u8 ch) {
    if (kvi_len >= 4000) { return; }
    let i = kvi_len;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i <= kvi_cur) {
            kvi_buf[kvi_cur] = ch;
            kvi_len = kvi_len + 1;
            kvi_cur = kvi_cur + 1;
            kvi_dirty = 1;
            return;
        }
        kvi_buf[i] = kvi_buf[i - 1];
        i = i - 1;
    }
    k_warn_limit("kvi_insert");
}

void kvi_delete_at(int pos) {
    if (pos < 0 || pos >= kvi_len) { return; }
    let i = pos;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i + 1 >= kvi_len) {
            kvi_len = kvi_len - 1;
            if (kvi_cur > kvi_len) { kvi_cur = kvi_len; }
            kvi_dirty = 1;
            return;
        }
        kvi_buf[i] = kvi_buf[i + 1];
        i = i + 1;
    }
    k_warn_limit("kvi_delete");
}

int kvi_find_line_start(int cur) {
    let ls = cur;
    let s1 = 0;
    while (s1 < limit_ramfs_bytes()) {
        s1 = s1 + 1;
        if (ls <= 0 || kvi_buf[ls - 1] == (u8)10) { return ls; }
        ls = ls - 1;
    }
    k_warn_limit("kvi_fls");
    return ls;
}

void kvi_delete_line() {
    kvi_cur = kvi_find_line_start(kvi_cur);
    let s2 = 0;
    while (s2 < limit_line_bytes()) {
        s2 = s2 + 1;
        if (kvi_cur >= kvi_len) { return; }
        let ch = kvi_buf[kvi_cur];
        kvi_delete_at(kvi_cur);
        if (ch == (u8)10) { return; }
    }
    k_warn_limit("kvi_delline");
}

void kvi_move_down() {
    let p = kvi_cur;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (p >= kvi_len) { kvi_cur = kvi_len; return; }
        if (kvi_buf[p] == (u8)10) { kvi_cur = p + 1; return; }
        p = p + 1;
    }
    k_warn_limit("kvi_down");
}

void kvi_move_up() {
    let p = kvi_cur;
    if (p > 0) { p = p - 1; }
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (p <= 0) { kvi_cur = 0; return; }
        if (kvi_buf[p] == (u8)10) { kvi_cur = p; return; }
        p = p - 1;
    }
    k_warn_limit("kvi_up");
}

void kvi_open_line_below() {
    let p = kvi_cur;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (p >= kvi_len || kvi_buf[p] == (u8)10) {
            kvi_cur = p;
            kvi_insert_char((u8)10);
            kvi_mode = 1;
            return;
        }
        p = p + 1;
    }
    k_warn_limit("kvi_open_ln");
}

void kvi_count_pos(int* out_ln, int* out_tot, int* out_col) {
    let ln = 1;
    let tot = 1;
    let col = 1;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= kvi_len) { *out_ln = ln; *out_tot = tot; *out_col = col; return; }
        if (kvi_buf[i] == (u8)10) {
            tot = tot + 1;
            if (i < kvi_cur) { ln = ln + 1; col = 1; }
        } else if (i < kvi_cur) {
            col = col + 1;
        }
        i = i + 1;
    }
    k_warn_limit("kvi_cpos");
}

void kvi_print_lnum(int ln) {
    vga_set_color(0x0B);
    if (ln < 10) { con_putc((u8)32); }
    con_put_u64((u64)ln);
    vga_set_color(0x07);
    con_puts("| ");
    vga_set_color(0x0F);
}

void kvi_draw_status(u8* name, int nlen) {
    let ln = 1;
    let tot = 1;
    let col = 1;
    kvi_count_pos(&ln, &tot, &col);
    con_puts("\n");
    vga_set_color(0x0D);
    if (kvi_mode == 0) { con_puts("-- NORMAL -- "); }
    if (kvi_mode == 1) { con_puts("-- INSERT -- "); }
    if (kvi_mode == 2) { con_puts("-- COMMAND -- "); }
    vga_set_color(0x0B);
    con_put_buf(name, nlen);
    if (kvi_dirty != 0) { con_puts(" [+]"); }
    vga_set_color(0x0F);
    con_puts(" | Ln "); con_put_u64((u64)ln);
    con_putc((u8)47); con_put_u64((u64)tot);
    con_puts(", Col "); con_put_u64((u64)col);
    con_puts(" | "); con_put_u64((u64)kvi_len); con_puts("B\n");
    if (kvi_mode == 2) {
        vga_set_color(0x0E);
        con_putc((u8)58);
        con_put_buf(kvi_cmd, kvi_clen);
        con_putc((u8)95);
        vga_set_color(0x0F);
    } else {
        vga_set_color(0x07);
        con_puts("i:ins o:newline d:delline g/G:top/end :w :q :wq");
        vga_set_color(0x0F);
    }
}

void kvi_pad_rows(int used_rows) {
    let target = kvi_view_rows;
    if (con_kterm_capture == 0 || target < 8) { target = 22; }
    let need = target - 2 - used_rows;
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= need) { return; }
        con_putc((u8)10);
        vga_set_color(0x07);
        con_putc((u8)126);
        vga_set_color(0x0F);
        i = i + 1;
    }
    k_warn_limit("kvi_pad");
}

void kvi_render(u8* name, int nlen) {
    if (con_kterm_capture != 0) { kterm_clear(); }
    else { vga_clear(); }
    let ln = 1;
    kvi_print_lnum(ln);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= kvi_len) {
            if (kvi_cur == kvi_len) { vga_set_color(0x0D); con_putc((u8)95); vga_set_color(0x0F); }
            kvi_pad_rows(ln);
            kvi_draw_status(name, nlen);
            if (con_kterm_capture != 0) { kwm_redraw_kterm_now(); }
            return;
        }
        if (i == kvi_cur) { vga_set_color(0x0D); con_putc((u8)91); vga_set_color(0x0F); }
        con_putc(kvi_buf[i]);
        if (i == kvi_cur) { vga_set_color(0x0D); con_putc((u8)93); vga_set_color(0x0F); }
        if (kvi_buf[i] == (u8)10) { ln = ln + 1; kvi_print_lnum(ln); }
        i = i + 1;
    }
    k_warn_limit("kvi_render");
}

void kvi_save() {
    let dst = ramfs_slot_ptr(kvi_slot);
    buf_copy(dst, kvi_buf, kvi_len);
    ramfs_dlen[kvi_slot] = kvi_len;
    kfs_sync_slot(kvi_slot);
    kvi_dirty = 0;
}

bool kvi_handle_cmd(u8 ch) {
    if (ch == (u8)27) { kvi_mode = 0; kvi_clen = 0; return false; }
    if (ch == (u8)10) {
        let quit = false;
        if (buf_eq(kvi_cmd, kvi_clen, "w")) { kvi_save(); }
        if (buf_eq(kvi_cmd, kvi_clen, "q") || buf_eq(kvi_cmd, kvi_clen, "q!")) { quit = true; }
        if (buf_eq(kvi_cmd, kvi_clen, "wq") || buf_eq(kvi_cmd, kvi_clen, "x")) { kvi_save(); quit = true; }
        kvi_mode = 0;
        kvi_clen = 0;
        return quit;
    }
    if (ch == (u8)8 || ch == (u8)127) {
        if (kvi_clen > 0) { kvi_clen = kvi_clen - 1; }
        return false;
    }
    if (ch >= (u8)32 && kvi_clen < 30) {
        kvi_cmd[kvi_clen] = ch;
        kvi_clen = kvi_clen + 1;
    }
    return false;
}

bool kvi_step(u8 ch) {
    if (kvi_mode == 2) { return kvi_handle_cmd(ch); }
    if (kvi_mode == 1) {
        if (ch == (u8)27) { kvi_mode = 0; return false; }
        if (ch == (u8)8 || ch == (u8)127) { kvi_delete_at(kvi_cur - 1); return false; }
        if (ch == (u8)10 || ch >= (u8)32) { kvi_insert_char(ch); }
        return false;
    }
    if (ch == (u8)105) { kvi_mode = 1; return false; }
    if (ch == (u8)97) { if (kvi_cur < kvi_len) { kvi_cur = kvi_cur + 1; } kvi_mode = 1; return false; }
    if (ch == (u8)111) { kvi_open_line_below(); return false; }
    if (ch == (u8)100) { kvi_delete_line(); return false; }
    if (ch == (u8)103) { kvi_cur = 0; return false; }
    if (ch == (u8)71) { kvi_cur = kvi_len; return false; }
    if (ch == (u8)104 || ch == (u8)KEY_LEFT) { if (kvi_cur > 0) { kvi_cur = kvi_cur - 1; } return false; }
    if (ch == (u8)108 || ch == (u8)KEY_RIGHT) { if (kvi_cur < kvi_len) { kvi_cur = kvi_cur + 1; } return false; }
    if (ch == (u8)106 || ch == (u8)KEY_DOWN) { kvi_move_down(); return false; }
    if (ch == (u8)107 || ch == (u8)KEY_UP) { kvi_move_up(); return false; }
    if (ch == (u8)120 || ch == (u8)KEY_DEL) { kvi_delete_at(kvi_cur); return false; }
    if (ch == (u8)58) { kvi_mode = 2; kvi_clen = 0; return false; }
    return false;
}

void cmd_kvi(u8* name, int nlen) {
    let existing = ramfs_find(name, nlen);
    if (existing >= 0) {
        kvi_slot = existing;
        kvi_len = ramfs_dlen[existing];
        if (kvi_len > 4000) { kvi_len = 4000; }
        buf_copy(kvi_buf, ramfs_slot_ptr(existing), kvi_len);
    } else {
        kvi_slot = ramfs_alloc_slot(name, nlen);
        if (kvi_slot < 0) { con_puts("ked: filesystem full\n"); return; }
        kvi_len = 0;
    }
    kvi_cur = 0;
    kvi_mode = 0;
    kvi_clen = 0;
    kvi_dirty = 0;
    kvi_active = 1;
    let done = false;
    let steps = 0;
    while (steps < limit_k_steps()) {
        steps = steps + 1;
        if (done) {
            kvi_active = 0;
            if (con_kterm_capture != 0) { kterm_clear(); }
            else { vga_clear(); }
            return;
        }
        kvi_render(name, nlen);
        done = kvi_step(con_getc());
    }
    k_warn_limit("cmd_kvi");
    kvi_active = 0;
}
