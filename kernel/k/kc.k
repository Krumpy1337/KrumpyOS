// Built-in kc (C -> K transpiler) inside kOS: translates .c -> .k on kfs3 and runs via k_cmd_run

static u8 kck_out[16384];
static int kck_olen;
static int kck_pos;
static int kck_depth;
static int kck_parens;
static u8 kck_tok[64];
static int kck_tlen;
static u8 kck_kpath[64];

void kck_emit(u8 c) {
    if (kck_olen < 16300) { kck_out[kck_olen] = c; kck_olen = kck_olen + 1; }
}

void kck_emit_str(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if ((int)s[i] == 0) { return; }
        kck_emit((u8)s[i]);
        i = i + 1;
    }
    k_warn_limit("kck_estr");
}

void kck_emit_buf(u8* b, int n) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= n) { return; }
        kck_emit(b[i]);
        i = i + 1;
    }
    k_warn_limit("kck_ebuf");
}

bool kck_is_alpha(int c) {
    if (c >= 65 && c <= 90) { return true; }
    if (c >= 97 && c <= 122) { return true; }
    return c == 95;
}

bool kck_is_alnum(int c) {
    if (kck_is_alpha(c)) { return true; }
    return c >= 48 && c <= 57;
}

void kck_read_ident(u8* src, int slen) {
    kck_tlen = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (kck_pos >= slen || !kck_is_alnum((int)src[kck_pos])) { return; }
        if (kck_tlen < 60) { kck_tok[kck_tlen] = src[kck_pos]; kck_tlen = kck_tlen + 1; }
        kck_pos = kck_pos + 1;
    }
    k_warn_limit("kck_ident");
}

void kck_skip_ws(u8* src, int slen) {
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (kck_pos >= slen) { return; }
        let c = (int)src[kck_pos];
        if (c != 32 && c != 9) { return; }
        kck_pos = kck_pos + 1;
    }
    k_warn_limit("kck_ws");
}

void kck_skip_eol(u8* src, int slen) {
    let steps = 0;
    while (steps < limit_str_len()) {
        steps = steps + 1;
        if (kck_pos >= slen) { return; }
        let c = (int)src[kck_pos];
        kck_pos = kck_pos + 1;
        if (c == 10) { return; }
    }
    k_warn_limit("kck_eol");
}

bool kck_is_type() {
    if (buf_eq(kck_tok, kck_tlen, "int") || buf_eq(kck_tok, kck_tlen, "char")) { return true; }
    if (buf_eq(kck_tok, kck_tlen, "long") || buf_eq(kck_tok, kck_tlen, "short")) { return true; }
    return buf_eq(kck_tok, kck_tlen, "u8") || buf_eq(kck_tok, kck_tlen, "u32") || buf_eq(kck_tok, kck_tlen, "u64");
}

void kck_handle_ident(u8* src, int slen) {
    kck_read_ident(src, slen);
    if (buf_eq(kck_tok, kck_tlen, "const")) { kck_skip_ws(src, slen); return; }
    if (buf_eq(kck_tok, kck_tlen, "printf") || buf_eq(kck_tok, kck_tlen, "puts")) {
        kck_emit_str("print");
        return;
    }
    if (kck_depth > 0 && kck_parens == 0 && kck_is_type()) {
        kck_skip_ws(src, slen);
        if (kck_pos < slen && src[kck_pos] == (u8)42) { kck_pos = kck_pos + 1; kck_skip_ws(src, slen); }
        kck_emit_str("let ");
        kck_read_ident(src, slen);
        kck_emit_buf(kck_tok, kck_tlen);
        return;
    }
    kck_emit_buf(kck_tok, kck_tlen);
    if (kck_pos + 1 < slen && src[kck_pos] == (u8)43 && src[kck_pos + 1] == (u8)43) {
        kck_pos = kck_pos + 2;
        kck_emit_str(" = "); kck_emit_buf(kck_tok, kck_tlen); kck_emit_str(" + 1");
        return;
    }
    if (kck_pos + 1 < slen && src[kck_pos] == (u8)45 && src[kck_pos + 1] == (u8)45) {
        kck_pos = kck_pos + 2;
        kck_emit_str(" = "); kck_emit_buf(kck_tok, kck_tlen); kck_emit_str(" - 1");
    }
}

void kck_copy_str(u8* src, int slen, u8 q) {
    kck_emit(q);
    kck_pos = kck_pos + 1;
    let steps = 0;
    while (steps < limit_str_len()) {
        steps = steps + 1;
        if (kck_pos >= slen) { return; }
        let c = src[kck_pos];
        kck_emit(c);
        kck_pos = kck_pos + 1;
        if (c == (u8)92 && kck_pos < slen) { kck_emit(src[kck_pos]); kck_pos = kck_pos + 1; }
        else if (c == q) { return; }
    }
    k_warn_limit("kck_str");
}

void kck_step(u8* src, int slen) {
    let c = (int)src[kck_pos];
    if (c == 35) { kck_skip_eol(src, slen); return; }
    if (c == 47 && kck_pos + 1 < slen && src[kck_pos + 1] == (u8)47) { kck_skip_eol(src, slen); return; }
    if (c == 34 || c == 39) { kck_copy_str(src, slen, (u8)c); return; }
    if (kck_is_alpha(c)) { kck_handle_ident(src, slen); return; }
    if (c == 123) { kck_depth = kck_depth + 1; }
    if (c == 125 && kck_depth > 0) { kck_depth = kck_depth - 1; }
    if (c == 40) { kck_parens = kck_parens + 1; }
    if (c == 41 && kck_parens > 0) { kck_parens = kck_parens - 1; }
    kck_emit((u8)c);
    kck_pos = kck_pos + 1;
}

void kck_transpile(u8* src, int slen) {
    kck_olen = 0;
    kck_pos = 0;
    kck_depth = 0;
    kck_parens = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (kck_pos >= slen) { return; }
        kck_step(src, slen);
    }
    k_warn_limit("kck_transpile");
}

void cmd_kc(u8* path, int len) {
    if (len <= 0) {
        con_puts("usage: kc <file.c>  (transpiles C -> K on kfs3 and runs)\n");
        return;
    }
    let id = vfs_find_rel(path, len);
    if (id < 0) {
        con_puts("kc: file not found: ");
        con_put_buf(path, len);
        con_putc((u8)10);
        return;
    }
    kck_transpile(ramfs_slot_ptr(id), ramfs_dlen[id]);
    let klen = len;
    if (klen > 44) { klen = 44; }
    buf_copy(kck_kpath, path, klen);
    if (klen >= 2 && kck_kpath[klen - 2] == (u8)46 && kck_kpath[klen - 1] == (u8)99) {
        kck_kpath[klen - 1] = (u8)107;
    } else {
        kck_kpath[klen] = (u8)46; kck_kpath[klen + 1] = (u8)107; klen = klen + 2;
    }
    let oid = ramfs_alloc_slot(kck_kpath, klen);
    if (oid >= 0) {
        buf_copy(ramfs_slot_ptr(oid), kck_out, kck_olen);
        ramfs_dlen[oid] = kck_olen;
        kfs_sync_slot(oid);
    }
    con_puts("[kc] C -> K: ");
    con_put_buf(kck_kpath, klen);
    con_puts(" (");
    con_put_u64((u64)kck_olen);
    con_puts(" B)\n");
    k_cmd_run(kck_out, kck_olen);
}
