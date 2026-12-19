int cstr_len(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_str_len()) {
        steps += 1;
        if ((u8)s[i] == (u8)0) {
            return i;
        }
        i += 1;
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
        steps += 1;
        if (i >= alen) {
            return true;
        }
        if (a[i] != b[i]) {
            return false;
        }
        i += 1;
    }
    k_warn_limit("buf_eq_buf");
    return false;
}

void buf_copy(u8* dst, u8* src, int len) {
    assert(len >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (i >= len) {
            return;
        }
        dst[i] = src[i];
        i += 1;
    }
    k_warn_limit("buf_copy");
}

void con_put_buf_long(u8* buf, int len) {
    assert(len >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (i >= len) {
            return;
        }
        con_putc(buf[i]);
        i += 1;
    }
    k_warn_limit("con_put_buf_long");
}

bool buf_eq(u8* buf, int len, char* text) {
    assert(len >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len) {
            return (u8)text[i] == (u8)0;
        }
        if ((u8)text[i] == (u8)0) {
            return false;
        }
        if (buf[i] != (u8)text[i]) {
            return false;
        }
        i += 1;
    }
    k_warn_limit("buf_eq");
    return false;
}

bool buf_starts_with(u8* buf, int len, char* prefix) {
    assert(len >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if ((u8)prefix[i] == (u8)0) {
            return true;
        }
        if (i >= len) {
            return false;
        }
        if (buf[i] != (u8)prefix[i]) {
            return false;
        }
        i += 1;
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
    ksh_hist_count += 1;
}

void ksh_erase_chars(int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= count) { return; }
        con_putc((u8)8);
        con_putc((u8)32);
        con_putc((u8)8);
        i += 1;
    }
    k_warn_limit("ksh_erase");
}

int ksh_find_word_start(u8* buf, int len) {
    let i = len - 1;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i < 0) { return 0; }
        if (buf[i] == (u8)32) { return i + 1; }
        i -= 1;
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
        steps += 1;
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
        f += 1;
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
        steps += 1;
        if (len >= limit_line_bytes() - 1) { con_putc((u8)10); return len; }
        let ch = con_getc();
        if (ch == (u8)10) { con_putc((u8)10); return len; }
        if (ch == (u8)3) { con_puts("^C\n"); return 0; }
        if (ch == (u8)12) { cmd_clear(); ksh_print_prompt(); con_put_buf(out_buf, len); continue; }
        if (ch == (u8)9) { len = ksh_tab_complete(out_buf, len); continue; }
        if (ch == (u8)KEY_UP && hpos > 0 && hpos > ksh_hist_count - 16) {
            hpos -= 1;
            len = ksh_load_hist(out_buf, len, hpos);
            continue;
        }
        if (ch == (u8)KEY_DOWN && hpos < ksh_hist_count) {
            hpos += 1;
            if (hpos == ksh_hist_count) { ksh_erase_chars(len); len = 0; }
            else { len = ksh_load_hist(out_buf, len, hpos); }
            continue;
        }
        if (ch == (u8)8 || ch == (u8)127) {
            if (len > 0) { len -= 1; ksh_erase_chars(1); }
        } else if (ch >= (u8)32 && ch <= (u8)126) {
            out_buf[len] = ch;
            len += 1;
            con_putc(ch);
        }
    }
    k_warn_limit("ksh_read_line");
    return len;
}

const KSH_ENV_MAX = 16;
const KSH_ENV_NAME = 16;
const KSH_ENV_VAL = 64;
const KSH_FLAG_BAD_ARG = -1;

enum EnvResult { ENV_OK, ENV_FULL, ENV_BAD_NAME, ENV_TOO_LONG, ENV_READONLY }

static u8 ksh_env_names[256];
static int ksh_env_nlen[16];
static u8 ksh_env_vals[1024];
static int ksh_env_vlen[16];
static int ksh_status;

int ksh_next_arg(u8* s, int len, int pos, int* alen) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(pos >= 0);
    let i = pos;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len) { *alen = 0; return -1; }
        if (s[i] != (u8)32) { return ksh_arg_from(s, len, i, alen); }
        i += 1;
    }
    k_warn_limit("ksh_next_arg");
    *alen = 0;
    return -1;
}

int ksh_arg_from(u8* s, int len, int start, int* alen) {
    assert(start >= 0 && start < len);
    assert(s[start] != (u8)32);
    let i = start;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len || s[i] == (u8)32) { *alen = i - start; return start; }
        i += 1;
    }
    k_warn_limit("ksh_arg_from");
    *alen = i - start;
    return start;
}

bool ksh_flag_allowed(char* allowed, u8 c) {
    assert(c != (u8)0);
    assert(c != (u8)45);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if ((u8)allowed[i] == (u8)0) { return false; }
        if ((u8)allowed[i] == c) { return true; }
        i += 1;
    }
    k_warn_limit("ksh_flag_allowed");
    return false;
}

int ksh_flag_word(u8* w, int wlen, char* allowed, int* flags) {
    assert(wlen >= 2 && w[0] == (u8)45);
    assert(*flags >= 0);
    let i = 1;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= wlen) { return 0; }
        let c = w[i];
        if (c < (u8)97 || c > (u8)122 || !ksh_flag_allowed(allowed, c)) { return (int)c; }
        *flags = *flags | (1 << ((int)c - 97));
        i += 1;
    }
    k_warn_limit("ksh_flag_word");
    return 0;
}

int ksh_parse_flags(u8* s, int len, char* allowed, int* flags, int* rest) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(allowed != (char*)0);
    *flags = 0;
    let alen = 0;
    let a = ksh_next_arg(s, len, 0, &alen);
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (a < 0 || alen < 2 || s[a] != (u8)45) { *rest = ksh_rest_at(len, a); return 0; }
        if (alen == 2 && s[a + 1] == (u8)45) { *rest = ksh_rest_at(len, ksh_next_arg(s, len, a + 2, &alen)); return 0; }
        let bad = ksh_flag_word((u8*)((int)s + a), alen, allowed, flags);
        if (bad != 0) { *rest = a; return bad; }
        a = ksh_next_arg(s, len, a + alen, &alen);
    }
    k_warn_limit("ksh_parse_flags");
    *rest = len;
    return 0;
}

int ksh_rest_at(int len, int a) {
    assert(len >= 0);
    assert(a < len);
    if (a < 0) { return len; }
    return a;
}

bool ksh_flag(int flags, char* name) {
    assert(flags >= 0);
    assert((u8)name[0] >= (u8)97 && (u8)name[0] <= (u8)122);
    return (flags & (1 << ((int)(u8)name[0] - 97))) != 0;
}

int ksh_parse_count(u8* s, int len, int* count, int* rest) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(*count >= 0);
    let alen = 0;
    let a = ksh_next_arg(s, len, 0, &alen);
    *rest = ksh_rest_at(len, a);
    if (a < 0 || alen < 2 || s[a] != (u8)45) { return 0; }
    let npos = a + 1;
    if (s[a + 1] == (u8)110) {
        npos = a + 2;
        if (alen == 2) { npos = ksh_next_arg(s, len, a + 2, &alen); a = npos; }
        if (npos < 0) { return KSH_FLAG_BAD_ARG; }
    }
    let nend = 0;
    let v = ksh_parse_uint(s, len, npos, &nend);
    if (v < 0 || (nend < len && s[nend] != (u8)32)) { return KSH_FLAG_BAD_ARG; }
    *count = v;
    *rest = ksh_rest_at(len, ksh_next_arg(s, len, nend, &alen));
    return 0;
}

int ksh_parse_uint(u8* s, int len, int start, int* end) {
    assert(start >= 0 && start <= len);
    assert(len <= limit_line_bytes());
    let i = start;
    let v = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len || s[i] < (u8)48 || s[i] > (u8)57) {
            *end = i;
            if (i == start) { return -1; }
            return v;
        }
        if (v < 100000000) { v = v * 10 + ((int)s[i] - 48); }
        i += 1;
    }
    k_warn_limit("ksh_parse_uint");
    *end = i;
    return v;
}

int ksh_trim(u8* s, int len, int start, int* out_start) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(start >= 0);
    let alen = 0;
    let a = ksh_next_arg(s, len, start, &alen);
    if (a < 0) { *out_start = len; return 0; }
    *out_start = a;
    let e = len;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (e <= a || s[e - 1] != (u8)32) { return e - a; }
        e -= 1;
    }
    k_warn_limit("ksh_trim");
    return e - a;
}

int ksh_segment_end(u8* line, int len, int start) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(start >= 0 && start <= len);
    let i = start;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len || line[i] == (u8)59) { return i; }
        i += 1;
    }
    k_warn_limit("ksh_segment_end");
    return len;
}

int ksh_find_redir(u8* line, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(len == 0 || line[0] != (u8)32);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i + 2 >= len) { return -1; }
        if (line[i] == (u8)32 && line[i + 1] == (u8)62 && line[i + 2] == (u8)32) { return i; }
        i += 1;
    }
    k_warn_limit("ksh_find_redir");
    return -1;
}

int ksh_last_slash(u8* s, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(s != (u8*)0);
    let i = len - 1;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i < 0 || s[i] == (u8)47) { return i; }
        i -= 1;
    }
    k_warn_limit("ksh_last_slash");
    return -1;
}

int ksh_strip_slashes(u8* s, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(s != (u8*)0);
    let e = len;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (e <= 1 || s[e - 1] != (u8)47) { return e; }
        e -= 1;
    }
    k_warn_limit("ksh_strip_slashes");
    return e;
}

int ksh_head_end(u8* data, int n, int lines) {
    assert(n >= 0 && n <= RAMFS_SLOT_BYTES);
    assert(lines >= 0);
    let seen = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (i >= n || seen >= lines) { return i; }
        if (data[i] == (u8)10) { seen += 1; }
        i += 1;
    }
    k_warn_limit("ksh_head_end");
    return n;
}

int ksh_tail_start(u8* data, int n, int lines) {
    assert(n >= 0 && n <= RAMFS_SLOT_BYTES);
    assert(lines >= 0);
    if (n == 0 || lines == 0) { return n; }
    let seen = 0;
    let i = n - 1;
    if (data[i] == (u8)10) { i -= 1; }
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (i < 0) { return 0; }
        if (data[i] == (u8)10) {
            seen += 1;
            if (seen >= lines) { return i + 1; }
        }
        i -= 1;
    }
    k_warn_limit("ksh_tail_start");
    return 0;
}

int ksh_wc_words(u8* data, int n, int* lines) {
    assert(n >= 0 && n <= RAMFS_SLOT_BYTES);
    assert(*lines == 0);
    let words = 0;
    let in_w = false;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (i >= n) { return words; }
        let c = data[i];
        if (c == (u8)10) { *lines = *lines + 1; }
        if (c == (u8)32 || c == (u8)9 || c == (u8)10 || c == (u8)13) { in_w = false; }
        else if (!in_w) { in_w = true; words += 1; }
        i += 1;
    }
    k_warn_limit("ksh_wc_words");
    return words;
}

bool ksh_env_name_ok(u8* name, int nlen) {
    assert(nlen >= 0);
    assert(name != (u8*)0);
    if (nlen == 0 || nlen >= KSH_ENV_NAME) { return false; }
    if (name[0] >= (u8)48 && name[0] <= (u8)57) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= nlen) { return true; }
        let c = name[i];
        let ok = (c >= (u8)65 && c <= (u8)90) || (c >= (u8)97 && c <= (u8)122) || (c >= (u8)48 && c <= (u8)57) || c == (u8)95;
        if (!ok) { return false; }
        i += 1;
    }
    k_warn_limit("ksh_env_name_ok");
    return false;
}

bool ksh_env_readonly(u8* name, int nlen) {
    assert(nlen >= 0);
    assert(name != (u8*)0);
    return buf_eq(name, nlen, "USER") || buf_eq(name, nlen, "HOSTNAME") || buf_eq(name, nlen, "PWD") || buf_eq(name, nlen, "HOME");
}

u8* ksh_env_name_ptr(int idx) {
    assert(idx >= 0 && idx < KSH_ENV_MAX);
    assert(ksh_env_nlen[idx] >= 0 && ksh_env_nlen[idx] < KSH_ENV_NAME);
    return (u8*)((int)ksh_env_names + idx * KSH_ENV_NAME);
}

u8* ksh_env_val_ptr(int idx) {
    assert(idx >= 0 && idx < KSH_ENV_MAX);
    assert(ksh_env_vlen[idx] >= 0 && ksh_env_vlen[idx] <= KSH_ENV_VAL);
    return (u8*)((int)ksh_env_vals + idx * KSH_ENV_VAL);
}

int ksh_env_find(u8* name, int nlen) {
    assert(nlen >= 0);
    assert(name != (u8*)0);
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= KSH_ENV_MAX) { return -1; }
        if (ksh_env_nlen[i] > 0 && buf_eq_buf(ksh_env_name_ptr(i), ksh_env_nlen[i], name, nlen)) { return i; }
        i += 1;
    }
    k_warn_limit("ksh_env_find");
    return -1;
}

int ksh_env_free_slot() {
    assert(KSH_ENV_MAX * KSH_ENV_NAME <= 256);
    assert(KSH_ENV_MAX * KSH_ENV_VAL <= 1024);
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= KSH_ENV_MAX) { return -1; }
        if (ksh_env_nlen[i] == 0) { return i; }
        i += 1;
    }
    k_warn_limit("ksh_env_free_slot");
    return -1;
}

int ksh_env_set(u8* name, int nlen, u8* val, int vlen) {
    assert(nlen >= 0 && vlen >= 0);
    assert(name != (u8*)0);
    if (!ksh_env_name_ok(name, nlen)) { return ENV_BAD_NAME; }
    if (ksh_env_readonly(name, nlen)) { return ENV_READONLY; }
    if (vlen > KSH_ENV_VAL) { return ENV_TOO_LONG; }
    let idx = ksh_env_find(name, nlen);
    if (idx < 0) { idx = ksh_env_free_slot(); }
    if (idx < 0) { return ENV_FULL; }
    buf_copy(ksh_env_name_ptr(idx), name, nlen);
    ksh_env_nlen[idx] = nlen;
    buf_copy(ksh_env_val_ptr(idx), val, vlen);
    ksh_env_vlen[idx] = vlen;
    return ENV_OK;
}

int ksh_env_unset(u8* name, int nlen) {
    assert(nlen >= 0);
    assert(name != (u8*)0);
    if (ksh_env_readonly(name, nlen)) { return ENV_READONLY; }
    let idx = ksh_env_find(name, nlen);
    if (idx >= 0) {
        ksh_env_nlen[idx] = 0;
        ksh_env_vlen[idx] = 0;
    }
    return ENV_OK;
}
