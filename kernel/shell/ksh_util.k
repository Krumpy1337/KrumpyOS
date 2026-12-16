int cstr_len(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_str_len()) {
        steps = steps + 1;
        if ((u8)s[i] == (u8)0) {
            return i;
        }
        i = i + 1;
    }
    k_warn_limit("cstr_len");
    return i;
}

bool buf_eq_buf(u8* a, int alen, u8* b, int blen) {
    if (alen != blen) {
        return false;
    }
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= alen) {
            return true;
        }
        if (a[i] != b[i]) {
            return false;
        }
        i = i + 1;
    }
    k_warn_limit("buf_eq_buf");
    return false;
}

void buf_copy(u8* dst, u8* src, int len) {
    assert(len >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= len) {
            return;
        }
        dst[i] = src[i];
        i = i + 1;
    }
    k_warn_limit("buf_copy");
}

void con_put_buf_long(u8* buf, int len) {
    assert(len >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= len) {
            return;
        }
        con_putc(buf[i]);
        i = i + 1;
    }
    k_warn_limit("con_put_buf_long");
}

bool buf_eq(u8* buf, int len, char* text) {
    assert(len >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= len) {
            return (u8)text[i] == (u8)0;
        }
        if ((u8)text[i] == (u8)0) {
            return false;
        }
        if (buf[i] != (u8)text[i]) {
            return false;
        }
        i = i + 1;
    }
    k_warn_limit("buf_eq");
    return false;
}

bool buf_starts_with(u8* buf, int len, char* prefix) {
    assert(len >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if ((u8)prefix[i] == (u8)0) {
            return true;
        }
        if (i >= len) {
            return false;
        }
        if (buf[i] != (u8)prefix[i]) {
            return false;
        }
        i = i + 1;
    }
    k_warn_limit("buf_starts_with");
    return false;
}

static u8 ksh_hist[2048];
static int ksh_hist_len[16];
static int ksh_hist_count;

void ksh_hist_add(u8* line, int len) {
    if (len <= 0) { return; }
    let idx = ksh_hist_count % 16;
    let clen = len;
    if (clen > 127) { clen = 127; }
    buf_copy((u8*)((int)ksh_hist + idx * 128), line, clen);
    ksh_hist_len[idx] = clen;
    ksh_hist_count = ksh_hist_count + 1;
}

void ksh_erase_chars(int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= count) { return; }
        con_putc((u8)8);
        con_putc((u8)32);
        con_putc((u8)8);
        i = i + 1;
    }
    k_warn_limit("ksh_erase");
}

int ksh_find_word_start(u8* buf, int len) {
    let i = len - 1;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i < 0) { return 0; }
        if (buf[i] == (u8)32) { return i + 1; }
        i = i - 1;
    }
    k_warn_limit("ksh_word_start");
    return 0;
}

int ksh_tab_complete(u8* buf, int len) {
    let sp = ksh_find_word_start(buf, len);
    let plen = len - sp;
    if (plen <= 0) { return len; }
    let pref = (u8*)((int)buf + sp);
    let f = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (f >= limit_ramfs_files()) { return len; }
        let np = ramfs_name_ptr(f);
        let add = ramfs_nlen[f] - plen;
        if (ramfs_used[f] != 0 && add > 0 && len + add < limit_line_bytes() - 1) {
            if (buf_eq_buf(np, plen, pref, plen)) {
                buf_copy((u8*)((int)buf + len), (u8*)((int)np + plen), add);
                con_put_buf((u8*)((int)np + plen), add);
                return len + add;
            }
        }
        f = f + 1;
    }
    k_warn_limit("ksh_tab");
    return len;
}

int ksh_load_hist(u8* out_buf, int cur_len, int hidx) {
    ksh_erase_chars(cur_len);
    let slot = hidx % 16;
    let nlen = ksh_hist_len[slot];
    buf_copy(out_buf, (u8*)((int)ksh_hist + slot * 128), nlen);
    con_put_buf(out_buf, nlen);
    return nlen;
}

int ksh_read_line(u8* out_buf) {
    let len = 0;
    let hpos = ksh_hist_count;
    let steps = 0;
    while (steps < limit_str_len()) {
        steps = steps + 1;
        if (len >= limit_line_bytes() - 1) { con_putc((u8)10); return len; }
        let ch = con_getc();
        if (ch == (u8)10) { con_putc((u8)10); return len; }
        if (ch == (u8)3) { con_puts("^C\n"); return 0; }
        if (ch == (u8)12) { cmd_clear(); ksh_print_prompt(); con_put_buf(out_buf, len); continue; }
        if (ch == (u8)9) { len = ksh_tab_complete(out_buf, len); continue; }
        if (ch == (u8)KEY_UP && hpos > 0 && hpos > ksh_hist_count - 16) {
            hpos = hpos - 1;
            len = ksh_load_hist(out_buf, len, hpos);
            continue;
        }
        if (ch == (u8)KEY_DOWN && hpos < ksh_hist_count) {
            hpos = hpos + 1;
            if (hpos == ksh_hist_count) { ksh_erase_chars(len); len = 0; }
            else { len = ksh_load_hist(out_buf, len, hpos); }
            continue;
        }
        if (ch == (u8)8 || ch == (u8)127) {
            if (len > 0) { len = len - 1; ksh_erase_chars(1); }
        } else if (ch >= (u8)32 && ch <= (u8)126) {
            out_buf[len] = ch;
            len = len + 1;
            con_putc(ch);
        }
    }
    k_warn_limit("ksh_read_line");
    return len;
}
