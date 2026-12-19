static int kt_kind[512];
static int kt_start[512];
static int kt_end[512];
static int kt_val[512];
static int kt_len;
static u8* kt_src;
static int kt_slen;

bool kt_is_alpha(int b) {
    if (b >= 65 && b <= 90) { return true; }
    if (b >= 97 && b <= 122) { return true; }
    return b == 95;
}

bool kt_is_digit(int b) {
    return b >= 48 && b <= 57;
}

bool kt_is_hex(int b) {
    if (kt_is_digit(b)) { return true; }
    if (b >= 65 && b <= 70) { return true; }
    return b >= 97 && b <= 102;
}

int kt_hex_val(int b) {
    assert(kt_is_hex(b));
    if (b >= 48 && b <= 57) { return b - 48; }
    if (b >= 65 && b <= 70) { return b - 55; }
    return b - 87;
}

void kt_push(int kind, int s, int e, int val) {
    assert(kt_len >= 0 && kt_len <= 512);
    if (kt_len >= limit_k_tokens()) {
        return;
    }
    kt_kind[kt_len] = kind;
    kt_start[kt_len] = s;
    kt_end[kt_len] = e;
    kt_val[kt_len] = val;
    kt_len += 1;
}

int kt_skip_ws(u8* src, int len, int at) {
    assert((u64)src != (u64)0 && len >= 0 && at >= 0 && at <= len);
    let p = at;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (p >= len) { return p; }
        let b = (int)src[p];
        if (b == 32 || b == 9 || b == 10 || b == 13) {
            p += 1;
        } else {
            return p;
        }
    }
    k_warn_limit("kt_skip_ws");
    return p;
}

int kt_scan_ident(u8* src, int len, int at) {
    assert((u64)src != (u64)0 && len >= 0 && at >= 0 && at <= len);
    let p = at;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (p >= len) { return p; }
        let b = (int)src[p];
        if (!kt_is_alpha(b) && !kt_is_digit(b)) { return p; }
        p += 1;
    }
    k_warn_limit("kt_scan_ident");
    return p;
}

int kt_scan_num(u8* src, int len, int at) {
    assert((u64)src != (u64)0 && len >= 0 && at >= 0 && at <= len);
    let p = at;
    let base = 10;
    if (p + 1 < len && (int)src[p] == 48 && ((int)src[p + 1] == 120 || (int)src[p + 1] == 88)) {
        base = 16;
        p += 2;
    }
    let val = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (p >= len) {
            kt_push(2, at, p, val);
            return p;
        }
        let b = (int)src[p];
        if (base == 16 && kt_is_hex(b)) {
            val = val * 16 + kt_hex_val(b);
            p += 1;
        } else if (base == 10 && kt_is_digit(b)) {
            val = val * 10 + (b - 48);
            p += 1;
        } else {
            kt_push(2, at, p, val);
            return p;
        }
    }
    k_warn_limit("kt_scan_num");
    return p;
}

int kt_scan_str(u8* src, int len, int at) {
    assert((u64)src != (u64)0 && len >= 0 && at >= 0 && at <= len);
    let p = at + 1;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (p >= len) {
            kt_push(3, at + 1, p, 0);
            return p;
        }
        if ((int)src[p] == 92 && p + 1 < len) {
            p += 2;
        } else if ((int)src[p] == 34) {
            kt_push(3, at + 1, p, 0);
            return p + 1;
        } else {
            p += 1;
        }
    }
    k_warn_limit("kt_scan_str");
    return p;
}

int kt_scan_punct(u8* src, int len, int at) {
    assert((u64)src != (u64)0 && len >= 0 && at >= 0 && at < len);
    let b = (int)src[at];
    let nx = 0;
    if (at + 1 < len) { nx = (int)src[at + 1]; }
    if (b == 61 && nx == 61) { kt_push(4, at, at + 2, 0); return at + 2; }
    if (b == 33 && nx == 61) { kt_push(5, at, at + 2, 0); return at + 2; }
    if (b == 60 && nx == 61) { kt_push(6, at, at + 2, 0); return at + 2; }
    if (b == 62 && nx == 61) { kt_push(7, at, at + 2, 0); return at + 2; }
    if (b == 38 && nx == 38) { kt_push(8, at, at + 2, 0); return at + 2; }
    if (b == 124 && nx == 124) { kt_push(9, at, at + 2, 0); return at + 2; }
    kt_push(b, at, at + 1, 0);
    return at + 1;
}

int kt_lex_one(u8* src, int len, int at) {
    assert((u64)src != (u64)0 && len >= 0 && at >= 0 && at <= len);
    let p = kt_skip_ws(src, len, at);
    if (p >= len) {
        return len;
    }
    let b = (int)src[p];
    if (kt_is_alpha(b)) {
        let e = kt_scan_ident(src, len, p);
        kt_push(1, p, e, 0);
        return e;
    }
    if (kt_is_digit(b)) {
        return kt_scan_num(src, len, p);
    }
    if (b == 34) {
        return kt_scan_str(src, len, p);
    }
    return kt_scan_punct(src, len, p);
}

void kt_lex_all(u8* src, int len) {
    assert((u64)src != (u64)0 && len >= 0);
    kt_src = src;
    kt_slen = len;
    kt_len = 0;
    let p = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (p >= len) {
            kt_push(0, p, p, 0);
            return;
        }
        p = kt_lex_one(src, len, p);
    }
    k_warn_limit("kt_lex_all");
}

bool kt_is(int idx, char* text) {
    assert((u64)text != (u64)0);
    if (idx < 0 || idx >= kt_len) { return false; }
    if (kt_kind[idx] != 1) { return false; }
    let s = kt_start[idx];
    return buf_eq((u8*)((int)kt_src + s), kt_end[idx] - s, text);
}

void k_cmd_lex(u8* src, int len) {
    kt_lex_all(src, len);
    let i = 0;
    let steps = 0;
    while (steps < limit_k_tokens()) {
        steps += 1;
        if (i >= kt_len) { return; }
        con_put_u64((u64)i);
        con_puts(": ");
        let s = kt_start[i];
        con_put_buf((u8*)((int)kt_src + s), kt_end[i] - s);
        con_putc((u8)10);
        i += 1;
    }
    k_warn_limit("k_cmd_lex");
}
