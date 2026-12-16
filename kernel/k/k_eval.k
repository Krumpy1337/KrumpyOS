static u8 kv_names[1024];
static int kv_nlen[32];
static int kv_vals[32];
static int kv_len;
static int ke_pos;
static int ke_ret;
static int ke_done;
static int ke_err;

int kv_find(u8* name, int nlen) {
    let i = 0;
    let steps = 0;
    while (steps < limit_k_vars()) {
        steps = steps + 1;
        if (i >= kv_len) { return -1; }
        if (kv_nlen[i] == nlen && buf_eq_buf((u8*)((int)kv_names + i * 32), nlen, name, nlen)) {
            return i;
        }
        i = i + 1;
    }
    k_warn_limit("kv_find");
    return -1;
}

void kv_set(u8* name, int nlen, int val) {
    let id = kv_find(name, nlen);
    if (id >= 0) {
        kv_vals[id] = val;
        return;
    }
    if (kv_len >= 32) {
        ke_err = 1;
        return;
    }
    let clen = nlen;
    if (clen > 31) { clen = 31; }
    buf_copy((u8*)((int)kv_names + kv_len * 32), name, clen);
    kv_nlen[kv_len] = clen;
    kv_vals[kv_len] = val;
    kv_len = kv_len + 1;
}

void ke_print_escape(int nx) {
    if (nx == 110) { con_putc((u8)10); return; }
    if (nx == 116) { con_putc((u8)9); return; }
    con_putc((u8)nx);
}

void ke_print_str(int s, int e) {
    let p = s;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (p >= e) { return; }
        let b = (int)kt_src[p];
        if (b == 92 && p + 1 < e) {
            ke_print_escape((int)kt_src[p + 1]);
            p = p + 2;
        } else {
            con_putc((u8)b);
            p = p + 1;
        }
    }
    k_warn_limit("ke_print_str");
}

int ke_eval_atom() {
    let k = kt_kind[ke_pos];
    if (k == 2) {
        let v = kt_val[ke_pos];
        ke_pos = ke_pos + 1;
        return v;
    }
    if (k == 45) {
        ke_pos = ke_pos + 1;
        let v = kt_val[ke_pos];
        ke_pos = ke_pos + 1;
        return 0 - v;
    }
    if (kt_is(ke_pos, "true")) { ke_pos = ke_pos + 1; return 1; }
    if (kt_is(ke_pos, "false")) { ke_pos = ke_pos + 1; return 0; }
    if (kt_is(ke_pos, "rdtsc")) {
        ke_pos = ke_pos + 3;
        return (int)rdtsc();
    }
    if (kt_is(ke_pos, "cpuid_eax")) {
        ke_pos = ke_pos + 4;
        return (int)cpuid_eax((u32)0);
    }
    if (k == 1) {
        let s = kt_start[ke_pos];
        let id = kv_find((u8*)((int)kt_src + s), kt_end[ke_pos] - s);
        ke_pos = ke_pos + 1;
        if (id >= 0) { return kv_vals[id]; }
        return 0;
    }
    ke_pos = ke_pos + 1;
    return 0;
}

int ke_eval_mul() {
    let lhs = ke_eval_atom();
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (kt_kind[ke_pos] != 42 && kt_kind[ke_pos] != 47 && kt_kind[ke_pos] != 37) { return lhs; }
        let k = kt_kind[ke_pos];
        ke_pos = ke_pos + 1;
        let rhs = ke_eval_atom();
        if (k == 42) { lhs = lhs * rhs; }
        if (k == 47 && rhs != 0) { lhs = lhs / rhs; }
        if (k == 37 && rhs != 0) { lhs = lhs % rhs; }
    }
    k_warn_limit("ke_eval_mul");
    return lhs;
}

int ke_eval_add() {
    let lhs = ke_eval_mul();
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (kt_kind[ke_pos] != 43 && kt_kind[ke_pos] != 45) { return lhs; }
        let k = kt_kind[ke_pos];
        ke_pos = ke_pos + 1;
        let rhs = ke_eval_mul();
        if (k == 43) { lhs = lhs + rhs; }
        if (k == 45) { lhs = lhs - rhs; }
    }
    k_warn_limit("ke_eval_add");
    return lhs;
}

int ke_eval_expr() {
    let lhs = ke_eval_add();
    let k = kt_kind[ke_pos];
    if (k != 4 && k != 5 && k != 6 && k != 7 && k != 60 && k != 62) {
        return lhs;
    }
    ke_pos = ke_pos + 1;
    let rhs = ke_eval_add();
    if (k == 4) { if (lhs == rhs) { return 1; } return 0; }
    if (k == 5) { if (lhs != rhs) { return 1; } return 0; }
    if (k == 6) { if (lhs <= rhs) { return 1; } return 0; }
    if (k == 7) { if (lhs >= rhs) { return 1; } return 0; }
    if (k == 60) { if (lhs < rhs) { return 1; } return 0; }
    if (lhs > rhs) { return 1; }
    return 0;
}

int ke_skip_block(int open_pos) {
    let p = open_pos + 1;
    let depth = 1;
    let steps = 0;
    while (steps < limit_k_tokens()) {
        steps = steps + 1;
        if (p >= kt_len || depth <= 0) { return p; }
        if (kt_kind[p] == 123) { depth = depth + 1; }
        if (kt_kind[p] == 125) { depth = depth - 1; }
        p = p + 1;
    }
    k_warn_limit("ke_skip_block");
    return p;
}

void ke_exec_builtin() {
    if (kt_is(ke_pos, "print")) {
        ke_pos = ke_pos + 2;
        if (kt_kind[ke_pos] == 3) {
            ke_print_str(kt_start[ke_pos], kt_end[ke_pos]);
            ke_pos = ke_pos + 1;
        }
        ke_pos = ke_pos + 2;
        return;
    }
    if (kt_is(ke_pos, "print_int")) {
        ke_pos = ke_pos + 2;
        let v = ke_eval_expr();
        if (v < 0) { con_putc((u8)45); con_put_u64((u64)(0 - v)); }
        else { con_put_u64((u64)v); }
        ke_pos = ke_pos + 2;
        return;
    }
    ke_pos = ke_pos + 2;
    let cond = ke_eval_expr();
    ke_pos = ke_pos + 2;
    if (cond == 0) {
        con_puts("[k] assertion failed!\n");
        ke_ret = 101;
        ke_done = 1;
    }
}

void ke_exec_stmt() {
    if (kt_is(ke_pos, "let")) {
        ke_pos = ke_pos + 1;
        let s = kt_start[ke_pos];
        let l = kt_end[ke_pos] - s;
        ke_pos = ke_pos + 2;
        let v = ke_eval_expr();
        kv_set((u8*)((int)kt_src + s), l, v);
        if (kt_kind[ke_pos] == 59) { ke_pos = ke_pos + 1; }
        return;
    }
    if (kt_is(ke_pos, "return")) {
        ke_pos = ke_pos + 1;
        if (kt_kind[ke_pos] != 59) { ke_ret = ke_eval_expr(); }
        ke_done = 1;
        return;
    }
    if (kt_is(ke_pos, "print") || kt_is(ke_pos, "print_int") || kt_is(ke_pos, "assert")) {
        ke_exec_builtin();
        return;
    }
    if (kt_is(ke_pos, "if")) {
        ke_pos = ke_pos + 2;
        let cond = ke_eval_expr();
        ke_pos = ke_pos + 1;
        if (cond == 0) { ke_pos = ke_skip_block(ke_pos); return; }
        ke_pos = ke_pos + 1;
        return;
    }
    if (kt_kind[ke_pos] == 1 && kt_kind[ke_pos + 1] == 61) {
        let s = kt_start[ke_pos];
        let l = kt_end[ke_pos] - s;
        ke_pos = ke_pos + 2;
        let v = ke_eval_expr();
        kv_set((u8*)((int)kt_src + s), l, v);
        if (kt_kind[ke_pos] == 59) { ke_pos = ke_pos + 1; }
        return;
    }
    ke_pos = ke_pos + 1;
}

int ke_find_main_body() {
    let i = 0;
    let steps = 0;
    while (steps < limit_k_tokens()) {
        steps = steps + 1;
        if (i + 3 >= kt_len) { return -1; }
        if (kt_is(i, "main") && kt_kind[i + 1] == 40 && kt_kind[i + 2] == 41 && kt_kind[i + 3] == 123) {
            return i + 4;
        }
        i = i + 1;
    }
    k_warn_limit("ke_find_main");
    return -1;
}

void k_cmd_run(u8* src, int len) {
    kt_lex_all(src, len);
    kv_len = 0;
    ke_ret = 0;
    ke_done = 0;
    ke_err = 0;
    let start = ke_find_main_body();
    if (start < 0) {
        con_puts("[k] error: missing `int main() { ... }`\n");
        return;
    }
    ke_pos = start;
    let w_cond = -1;
    let w_end = -1;
    let steps = 0;
    while (steps < limit_k_steps()) {
        steps = steps + 1;
        if (ke_done != 0 || ke_err != 0 || ke_pos >= kt_len) {
            con_puts("[k] exited with ");
            con_put_u64((u64)ke_ret);
            con_putc((u8)10);
            return;
        }
        if (kt_is(ke_pos, "while")) {
            w_cond = ke_pos + 2;
            ke_pos = w_cond;
            let c = ke_eval_expr();
            ke_pos = ke_pos + 1;
            if (c == 0) {
                ke_pos = ke_skip_block(ke_pos);
                w_cond = -1;
            } else {
                w_end = ke_skip_block(ke_pos) - 1;
                ke_pos = ke_pos + 1;
            }
        } else if (kt_kind[ke_pos] == 125 && w_cond >= 0 && ke_pos == w_end) {
            ke_pos = w_cond - 2;
        } else {
            ke_exec_stmt();
        }
    }
    k_warn_limit("k_cmd_run");
}
