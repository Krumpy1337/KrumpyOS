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
static u8 kvi_pending;
static u8 kvi_yank[128];
static int kvi_ylen;
static u8 kvi_undo[4096];
static int kvi_ulen;
static int kvi_ucur;
static int kvi_uhas;

void kvi_save_undo() {
    buf_copy(kvi_undo, kvi_buf, kvi_len);
    kvi_ulen = kvi_len;
    kvi_ucur = kvi_cur;
    kvi_uhas = 1;
}

void kvi_do_undo() {
    if (kvi_uhas == 0) { return; }
    buf_copy(kvi_buf, kvi_undo, kvi_ulen);
    kvi_len = kvi_ulen;
    kvi_cur = kvi_ucur;
    kvi_dirty = 1;
}

void kvi_insert_char(u8 ch) {
    if (kvi_len >= 4000) { return; }
    let i = kvi_len;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (i <= kvi_cur) {
            kvi_buf[kvi_cur] = ch;
            kvi_len += 1;
            kvi_cur += 1;
            kvi_dirty = 1;
            return;
        }
        kvi_buf[i] = kvi_buf[i - 1];
        i -= 1;
    }
    k_warn_limit("kvi_insert");
}

void kvi_delete_at(int pos) {
    if (pos < 0 || pos >= kvi_len) { return; }
    let i = pos;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (i + 1 >= kvi_len) {
            kvi_len -= 1;
            if (kvi_cur > kvi_len) { kvi_cur = kvi_len; }
            kvi_dirty = 1;
            return;
        }
        kvi_buf[i] = kvi_buf[i + 1];
        i += 1;
    }
    k_warn_limit("kvi_delete");
}

int kvi_find_line_start(int cur) {
    let ls = cur;
    let s1 = 0;
    while (s1 < limit_ramfs_bytes()) {
        s1 += 1;
        if (ls <= 0 || kvi_buf[ls - 1] == (u8)10) { return ls; }
        ls -= 1;
    }
    k_warn_limit("kvi_fls");
    return ls;
}

int kvi_find_line_end(int cur) {
    let p = cur;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (p >= kvi_len || kvi_buf[p] == (u8)10) { return p; }
        p += 1;
    }
    k_warn_limit("kvi_fle");
    return p;
}

void kvi_yank_line() {
    let ls = kvi_find_line_start(kvi_cur);
    let le = kvi_find_line_end(kvi_cur);
    let n = le - ls;
    if (n > 126) { n = 126; }
    buf_copy(kvi_yank, (u8*)((int)kvi_buf + ls), n);
    kvi_ylen = n;
}

void kvi_paste_below() {
    if (kvi_ylen <= 0) { return; }
    kvi_save_undo();
    kvi_cur = kvi_find_line_end(kvi_cur);
    kvi_insert_char((u8)10);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= kvi_ylen) { return; }
        kvi_insert_char(kvi_yank[i]);
        i += 1;
    }
    k_warn_limit("kvi_paste");
}

void kvi_delete_to_eol() {
    kvi_save_undo();
    let s = 0;
    while (s < limit_line_bytes()) {
        s += 1;
        if (kvi_cur >= kvi_len || kvi_buf[kvi_cur] == (u8)10) { return; }
        kvi_delete_at(kvi_cur);
    }
    k_warn_limit("kvi_deol");
}

void kvi_word_next() {
    let p = kvi_cur;
    let seen_sp = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (p >= kvi_len) { kvi_cur = kvi_len; return; }
        let c = kvi_buf[p];
        let is_sp = (c == (u8)32 || c == (u8)10 || c == (u8)9);
        if (is_sp) { seen_sp = 1; }
        else if (seen_sp != 0) { kvi_cur = p; return; }
        p += 1;
    }
    k_warn_limit("kvi_wnext");
}

void kvi_word_prev() {
    let p = kvi_cur;
    if (p > 0) { p -= 1; }
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (p <= 0) { kvi_cur = 0; return; }
        let c = kvi_buf[p - 1];
        if (c == (u8)32 || c == (u8)10 || c == (u8)9) {
            if (kvi_buf[p] != (u8)32 && kvi_buf[p] != (u8)10) { kvi_cur = p; return; }
        }
        p -= 1;
    }
    k_warn_limit("kvi_wprev");
}

void kvi_open_line_above() {
    kvi_save_undo();
    kvi_cur = kvi_find_line_start(kvi_cur);
    kvi_insert_char((u8)10);
    if (kvi_cur > 0) { kvi_cur -= 1; }
    kvi_mode = 1;
}

void kvi_delete_line() {
    kvi_save_undo();
    kvi_yank_line();
    kvi_cur = kvi_find_line_start(kvi_cur);
    let s2 = 0;
    while (s2 < limit_line_bytes()) {
        s2 += 1;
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
        steps += 1;
        if (p >= kvi_len) { kvi_cur = kvi_len; return; }
        if (kvi_buf[p] == (u8)10) { kvi_cur = p + 1; return; }
        p += 1;
    }
    k_warn_limit("kvi_down");
}

void kvi_move_up() {
    let p = kvi_cur;
    if (p > 0) { p -= 1; }
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (p <= 0) { kvi_cur = 0; return; }
        if (kvi_buf[p] == (u8)10) { kvi_cur = p; return; }
        p -= 1;
    }
    k_warn_limit("kvi_up");
}

void kvi_open_line_below() {
    let p = kvi_cur;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (p >= kvi_len || kvi_buf[p] == (u8)10) {
            kvi_cur = p;
            kvi_insert_char((u8)10);
            kvi_mode = 1;
            return;
        }
        p += 1;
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
        steps += 1;
        if (i >= kvi_len) { *out_ln = ln; *out_tot = tot; *out_col = col; return; }
        if (kvi_buf[i] == (u8)10) {
            tot += 1;
            if (i < kvi_cur) { ln += 1; col = 1; }
        } else if (i < kvi_cur) {
            col += 1;
        }
        i += 1;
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
        con_puts("i/a/I/A/o/O  dd yy p u  w/b 0/$ gg/G  D/C x  ZZ :w :q :wq");
        vga_set_color(0x0F);
    }
}

void kvi_pad_rows(int used_rows) {
    let target = kvi_view_rows;
    if (!con_on_pty() || target < 8) { target = 22; }
    let need = target - 2 - used_rows;
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= need) { return; }
        con_putc((u8)10);
        vga_set_color(0x07);
        con_putc((u8)126);
        vga_set_color(0x0F);
        i += 1;
    }
    k_warn_limit("kvi_pad");
}

void kvi_clear_screen() {
    if (!con_on_pty()) {
        vga_clear();
        return;
    }
    con_putc((u8)27);
    con_puts("[2J");
    con_putc((u8)27);
    con_puts("[H");
}

void kvi_render(u8* name, int nlen) {
    kvi_clear_screen();
    let ln = 1;
    kvi_print_lnum(ln);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (i >= kvi_len) {
            if (kvi_cur == kvi_len) { vga_set_color(0x0D); con_putc((u8)95); vga_set_color(0x0F); }
            kvi_pad_rows(ln);
            kvi_draw_status(name, nlen);
            return;
        }
        if (i == kvi_cur) { vga_set_color(0x0D); con_putc((u8)91); vga_set_color(0x0F); }
        con_putc(kvi_buf[i]);
        if (i == kvi_cur) { vga_set_color(0x0D); con_putc((u8)93); vga_set_color(0x0F); }
        if (kvi_buf[i] == (u8)10) { ln += 1; kvi_print_lnum(ln); }
        i += 1;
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
        if (kvi_clen > 0) { kvi_clen -= 1; }
        return false;
    }
    if (ch >= (u8)32 && kvi_clen < 30) {
        kvi_cmd[kvi_clen] = ch;
        kvi_clen += 1;
    }
    return false;
}

bool kvi_handle_pending(u8 ch) {
    let p = kvi_pending;
    kvi_pending = (u8)0;
    if (p == (u8)100 && ch == (u8)100) { kvi_delete_line(); return false; }
    if (p == (u8)121 && ch == (u8)121) { kvi_yank_line(); return false; }
    if (p == (u8)103 && ch == (u8)103) { kvi_cur = 0; return false; }
    if (p == (u8)90 && ch == (u8)90) { kvi_save(); return true; }
    if (p == (u8)90 && ch == (u8)81) { return true; }
    return false;
}

bool kvi_normal_edit(u8 ch) {
    if (ch == (u8)105) { kvi_save_undo(); kvi_mode = 1; return true; }
    if (ch == (u8)73) { kvi_save_undo(); kvi_cur = kvi_find_line_start(kvi_cur); kvi_mode = 1; return true; }
    if (ch == (u8)97) { kvi_save_undo(); if (kvi_cur < kvi_len) { kvi_cur += 1; } kvi_mode = 1; return true; }
    if (ch == (u8)65) { kvi_save_undo(); kvi_cur = kvi_find_line_end(kvi_cur); kvi_mode = 1; return true; }
    if (ch == (u8)111) { kvi_save_undo(); kvi_open_line_below(); return true; }
    if (ch == (u8)79) { kvi_open_line_above(); return true; }
    if (ch == (u8)68) { kvi_delete_to_eol(); return true; }
    if (ch == (u8)67) { kvi_delete_to_eol(); kvi_mode = 1; return true; }
    if (ch == (u8)120 || ch == (u8)KEY_DEL) { kvi_save_undo(); kvi_delete_at(kvi_cur); return true; }
    if (ch == (u8)112) { kvi_paste_below(); return true; }
    if (ch == (u8)117) { kvi_do_undo(); return true; }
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
    if (kvi_pending != (u8)0) { return kvi_handle_pending(ch); }
    if (ch == (u8)100 || ch == (u8)121 || ch == (u8)103 || ch == (u8)90) { kvi_pending = ch; return false; }
    if (kvi_normal_edit(ch)) { return false; }
    if (ch == (u8)48 || ch == (u8)94 || ch == (u8)KEY_HOME) { kvi_cur = kvi_find_line_start(kvi_cur); return false; }
    if (ch == (u8)36 || ch == (u8)KEY_END) { kvi_cur = kvi_find_line_end(kvi_cur); return false; }
    if (ch == (u8)119) { kvi_word_next(); return false; }
    if (ch == (u8)98) { kvi_word_prev(); return false; }
    if (ch == (u8)71) { kvi_cur = kvi_len; return false; }
    if (ch == (u8)104 || ch == (u8)KEY_LEFT) { if (kvi_cur > 0) { kvi_cur -= 1; } return false; }
    if (ch == (u8)108 || ch == (u8)KEY_RIGHT) { if (kvi_cur < kvi_len) { kvi_cur += 1; } return false; }
    if (ch == (u8)106 || ch == (u8)KEY_DOWN) { kvi_move_down(); return false; }
    if (ch == (u8)107 || ch == (u8)KEY_UP) { kvi_move_up(); return false; }
    if (ch == (u8)58) { kvi_mode = 2; kvi_clen = 0; return false; }
    return false;
}

bool kvi_open_err(u8* name, int nlen, int r) {
    assert(nlen >= 0);
    assert(r >= VFS_OK && r <= NOT_FOUND);
    if (r == VFS_OK) { return false; }
    con_puts("ked: ");
    con_put_buf(name, nlen);
    con_puts(": ");
    con_puts(vfs_strerror(r));
    con_putc((u8)10);
    return true;
}

void cmd_kvi(u8* name, int nlen) {
    let existing = vfs_find_rel(name, nlen);
    if (existing >= 0 && ramfs_isdir[existing] != 0) {
        let _e = kvi_open_err(name, nlen, IS_DIR);
        return;
    }
    if (existing >= 0) {
        kvi_slot = existing;
        kvi_len = ramfs_dlen[existing];
        if (kvi_len > 4000) { kvi_len = 4000; }
        buf_copy(kvi_buf, ramfs_slot_ptr(existing), kvi_len);
    } else {
        let slot = -1;
        if (kvi_open_err(name, nlen, vfs_open_create(name, nlen, &slot))) { return; }
        kvi_slot = slot;
        kvi_len = 0;
    }
    kvi_cur = 0;
    kvi_mode = 0;
    kvi_clen = 0;
    kvi_dirty = 0;
    kvi_pending = (u8)0;
    kvi_uhas = 0;
    kvi_active = 1;
    let done = false;
    let steps = 0;
    while (steps < limit_k_steps()) {
        steps += 1;
        if (done) {
            kvi_active = 0;
            kvi_clear_screen();
            return;
        }
        kvi_render(name, nlen);
        done = kvi_step(con_getc());
    }
    k_warn_limit("cmd_kvi");
    kvi_active = 0;
}
