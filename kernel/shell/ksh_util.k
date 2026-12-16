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

int ksh_read_line(u8* out_buf) {
    let len = 0;
    let steps = 0;
    while (steps < limit_str_len()) {
        steps = steps + 1;
        if (len >= limit_line_bytes() - 1) {
            con_putc((u8)10);
            return len;
        }
        let ch = con_getc();
        if (ch == (u8)10) {
            con_putc((u8)10);
            return len;
        }
        if (ch == (u8)8 || ch == (u8)127) {
            if (len > 0) {
                len = len - 1;
                con_putc((u8)8);
                con_putc((u8)32);
                con_putc((u8)8);
            }
        } else if (ch >= (u8)32 && ch <= (u8)126) {
            out_buf[len] = ch;
            len = len + 1;
            con_putc(ch);
        }
    }
    k_warn_limit("ksh_read_line");
    return len;
}
