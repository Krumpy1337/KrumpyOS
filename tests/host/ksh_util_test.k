int arg_at(char* s, int pos, int* alen) {
    return ksh_next_arg((u8*)s, cstr_len(s), pos, alen);
}

void test_next_arg() {
    let n = 0;
    assert(arg_at("  ls  -la /etc", 0, &n) == 2 && n == 2);
    assert(arg_at("  ls  -la /etc", 4, &n) == 6 && n == 3);
    assert(arg_at("  ls  -la /etc", 9, &n) == 10 && n == 4);
    assert(arg_at("ls   ", 2, &n) == -1 && n == 0);
}

int flags_of(char* s, char* allowed, int* flags, int* rest) {
    return ksh_parse_flags((u8*)s, cstr_len(s), allowed, flags, rest);
}

void test_parse_flags() {
    let f = 0;
    let r = 0;
    assert(flags_of("-la /etc", "al", &f, &r) == 0);
    assert(ksh_flag(f, "a") && ksh_flag(f, "l") && r == 4);
    assert(flags_of("-a -l", "al", &f, &r) == 0);
    assert(ksh_flag(f, "a") && ksh_flag(f, "l") && r == 5);
    assert(flags_of("/etc", "al", &f, &r) == 0 && f == 0 && r == 0);
    assert(flags_of("-x foo", "al", &f, &r) == 120 && r == 0);
    assert(flags_of("-- -p", "p", &f, &r) == 0 && f == 0 && r == 3);
    assert(flags_of("- x", "p", &f, &r) == 0 && f == 0 && r == 0);
    assert(flags_of("", "p", &f, &r) == 0 && r == 0);
    assert(flags_of("-p", "p", &f, &r) == 0 && ksh_flag(f, "p") && r == 2);
}

int count_of(char* s, int* count, int* rest) {
    *count = 10;
    return ksh_parse_count((u8*)s, cstr_len(s), count, rest);
}

void test_parse_count() {
    let c = 0;
    let r = 0;
    assert(count_of("file", &c, &r) == 0 && c == 10 && r == 0);
    assert(count_of("-n 3 file", &c, &r) == 0 && c == 3 && r == 5);
    assert(count_of("-n3 file", &c, &r) == 0 && c == 3 && r == 4);
    assert(count_of("-5 file", &c, &r) == 0 && c == 5 && r == 3);
    assert(count_of("-n", &c, &r) == KSH_FLAG_BAD_ARG);
    assert(count_of("-nx file", &c, &r) == KSH_FLAG_BAD_ARG);
    assert(count_of("-3x file", &c, &r) == KSH_FLAG_BAD_ARG);
}

void test_trim() {
    let st = 0;
    assert(ksh_trim((u8*)"  ls -l  ", 9, 0, &st) == 5 && st == 2);
    assert(ksh_trim((u8*)"sudo   pwd ", 11, 5, &st) == 3 && st == 7);
    assert(ksh_trim((u8*)"    ", 4, 0, &st) == 0 && st == 4);
    assert(ksh_trim((u8*)"", 0, 0, &st) == 0);
}

void test_segments_and_redir() {
    let line = "ls; exit;pwd";
    let len = cstr_len(line);
    assert(ksh_segment_end((u8*)line, len, 0) == 2);
    assert(ksh_segment_end((u8*)line, len, 3) == 8);
    assert(ksh_segment_end((u8*)line, len, 9) == len);
    assert(ksh_find_redir((u8*)"ls > out", 8) == 2);
    assert(ksh_find_redir((u8*)"ls>out", 6) == -1);
}

void test_slashes() {
    assert(ksh_last_slash((u8*)"/a/bc", 5) == 2);
    assert(ksh_last_slash((u8*)"abc", 3) == -1);
    assert(ksh_last_slash((u8*)"/", 1) == 0);
    assert(ksh_strip_slashes((u8*)"a/b//", 5) == 3);
    assert(ksh_strip_slashes((u8*)"///", 3) == 1);
    assert(ksh_strip_slashes((u8*)"ab", 2) == 2);
}

void test_head_tail_wc() {
    let d = "a\nbb\nccc\n";
    let n = cstr_len(d);
    assert(ksh_head_end((u8*)d, n, 0) == 0);
    assert(ksh_head_end((u8*)d, n, 1) == 2);
    assert(ksh_head_end((u8*)d, n, 2) == 5);
    assert(ksh_head_end((u8*)d, n, 10) == n);
    assert(ksh_tail_start((u8*)d, n, 1) == 5);
    assert(ksh_tail_start((u8*)d, n, 2) == 2);
    assert(ksh_tail_start((u8*)d, n, 10) == 0);
    assert(ksh_tail_start((u8*)d, n, 0) == n);
    assert(ksh_tail_start((u8*)"x\ny", 3, 1) == 2);
    let lines = 0;
    assert(ksh_wc_words((u8*)"hi there\n you\n", 14, &lines) == 3 && lines == 2);
}

int env_set(char* k, char* v) {
    return ksh_env_set((u8*)k, cstr_len(k), (u8*)v, cstr_len(v));
}

void test_env() {
    assert(env_set("FOO", "bar") == ENV_OK);
    let i = ksh_env_find((u8*)"FOO", 3);
    assert(i >= 0 && buf_eq(ksh_env_val_ptr(i), ksh_env_vlen[i], "bar"));
    assert(env_set("FOO", "baz") == ENV_OK);
    assert(ksh_env_find((u8*)"FOO", 3) == i && buf_eq(ksh_env_val_ptr(i), ksh_env_vlen[i], "baz"));
    assert(env_set("HOME", "/x") == ENV_READONLY);
    assert(env_set("PWD", "/x") == ENV_READONLY);
    assert(env_set("1X", "y") == ENV_BAD_NAME);
    assert(env_set("A-B", "y") == ENV_BAD_NAME);
    assert(env_set("", "y") == ENV_BAD_NAME);
    assert(ksh_env_unset((u8*)"FOO", 3) == ENV_OK);
    assert(ksh_env_find((u8*)"FOO", 3) == -1);
    assert(ksh_env_unset((u8*)"USER", 4) == ENV_READONLY);
    let names = "ABCDEFGHIJKLMNOPQ";
    let k = 0;
    while (k < 16) {
        assert(ksh_env_set((u8*)((int)names + k), 1, (u8*)"v", 1) == ENV_OK);
        k = k + 1;
    }
    assert(ksh_env_set((u8*)((int)names + 16), 1, (u8*)"v", 1) == ENV_FULL);
    assert(ksh_env_set((u8*)"A", 1, (u8*)"w", 1) == ENV_OK);
}

int main() {
    test_next_arg();
    test_parse_flags();
    test_parse_count();
    test_trim();
    test_segments_and_redir();
    test_slashes();
    test_head_tail_wc();
    test_env();
    print("ksh_util host tests: ok\n");
    return 0;
}
