static u8 kvi_buf[2048];
static int kvi_len;
static int kvi_cur;
static int kvi_mode;
static u8 kvi_cmd[32];
static int kvi_clen;
static int kvi_slot;

void kvi_insert_char(u8 ch) {
    if (kvi_len >= 2000) { return; }
    let i = kvi_len;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i <= kvi_cur) {
            kvi_buf[kvi_cur] = ch;
            kvi_len = kvi_len + 1;
            kvi_cur = kvi_cur + 1;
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
            return;
        }
        kvi_buf[i] = kvi_buf[i + 1];
        i = i + 1;
    }
    k_warn_limit("kvi_delete");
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

void kvi_render(u8* name, int nlen) {
    if (con_kterm_capture != 0) { kterm_clear(); }
    else { vga_clear(); }
    con_puts("ked: ");
    con_put_buf(name, nlen);
    if (kvi_mode == 0) { con_puts(" [NORMAL] (:w :q :wq)\n"); }
    if (kvi_mode == 1) { con_puts(" [INSERT] (ESC)\n"); }
    if (kvi_mode == 2) { con_puts(" [COMMAND]\n"); }
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= kvi_len) {
            if (kvi_cur == kvi_len) { con_putc((u8)95); }
            con_putc((u8)10);
            if (kvi_mode == 2) {
                con_putc((u8)58);
                con_put_buf(kvi_cmd, kvi_clen);
            }
            if (con_kterm_capture != 0) { kwm_redraw_kterm_now(); }
            return;
        }
        if (i == kvi_cur) { con_putc((u8)91); }
        con_putc(kvi_buf[i]);
        if (i == kvi_cur) { con_putc((u8)93); }
        i = i + 1;
    }
    k_warn_limit("kvi_render");
}

void kvi_save() {
    let dst = ramfs_slot_ptr(kvi_slot);
    buf_copy(dst, kvi_buf, kvi_len);
    ramfs_dlen[kvi_slot] = kvi_len;
    kfs_sync_slot(kvi_slot);
}

bool kvi_handle_cmd(u8 ch) {
    if (ch == (u8)27) { kvi_mode = 0; kvi_clen = 0; return false; }
    if (ch == (u8)10) {
        let quit = false;
        if (buf_eq(kvi_cmd, kvi_clen, "w")) { kvi_save(); }
        if (buf_eq(kvi_cmd, kvi_clen, "q")) { quit = true; }
        if (buf_eq(kvi_cmd, kvi_clen, "wq")) { kvi_save(); quit = true; }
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
    if (ch == (u8)97) {
        if (kvi_cur < kvi_len) { kvi_cur = kvi_cur + 1; }
        kvi_mode = 1;
        return false;
    }
    if (ch == (u8)104 || ch == (u8)KEY_LEFT) { if (kvi_cur > 0) { kvi_cur = kvi_cur - 1; } return false; }
    if (ch == (u8)108 || ch == (u8)KEY_RIGHT) { if (kvi_cur < kvi_len) { kvi_cur = kvi_cur + 1; } return false; }
    if (ch == (u8)106 || ch == (u8)KEY_DOWN) { kvi_move_down(); return false; }
    if (ch == (u8)107 || ch == (u8)KEY_UP) { kvi_move_up(); return false; }
    if (ch == (u8)120) { kvi_delete_at(kvi_cur); return false; }
    if (ch == (u8)58) { kvi_mode = 2; kvi_clen = 0; return false; }
    return false;
}

void cmd_kvi(u8* name, int nlen) {
    let existing = ramfs_find(name, nlen);
    if (existing >= 0) {
        kvi_slot = existing;
        kvi_len = ramfs_dlen[existing];
        buf_copy(kvi_buf, ramfs_slot_ptr(existing), kvi_len);
    } else {
        kvi_slot = ramfs_alloc_slot(name, nlen);
        if (kvi_slot < 0) { con_puts("vi: filesystem full\n"); return; }
        kvi_len = 0;
    }
    kvi_cur = 0;
    kvi_mode = 0;
    kvi_clen = 0;
    let done = false;
    let steps = 0;
    while (steps < limit_k_steps()) {
        steps = steps + 1;
        if (done) {
            if (con_kterm_capture != 0) { kterm_clear(); }
            else { vga_clear(); }
            return;
        }
        kvi_render(name, nlen);
        done = kvi_step(con_getc());
    }
    k_warn_limit("cmd_kvi");
}
