static u8 t_out[64];
static int t_out_len;
static u8 t_names[12288];
static int t_lens[256];
static int t_used[256];
static int t_idx[256];
static int t_count;

int t_len(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if ((u8)s[i] == (u8)0) { return i; }
        i = i + 1;
    }
    assert(false);
    return i;
}

bool t_eq(u8* a, int alen, char* b) {
    let blen = t_len(b);
    if (alen != blen) { return false; }
    return path_cmp(a, alen, (u8*)b, blen) == 0;
}

int t_norm(char* cwd, char* home, char* in) {
    t_out_len = -1;
    return path_normalize((u8*)cwd, t_len(cwd), (u8*)home, t_len(home), (u8*)in, t_len(in), t_out, &t_out_len);
}

void expect_norm(char* cwd, char* in, char* want) {
    let r = t_norm(cwd, "/home/kos", in);
    if (r != PATH_OK || !t_eq(t_out, t_out_len, want)) {
        print("FAIL normalize: ");
        print(in);
        print(" want ");
        print(want);
        print("\n");
        assert(false);
    }
}

bool t_child(char* dir, char* name) {
    return path_is_child((u8*)dir, t_len(dir), (u8*)name, t_len(name));
}

bool t_under(char* dir, char* name) {
    return path_is_under((u8*)dir, t_len(dir), (u8*)name, t_len(name));
}

void test_normalize() {
    expect_norm("/", "~", "/home/kos");
    expect_norm("/etc", "~/notes.txt", "/home/kos/notes.txt");
    expect_norm("/etc", "a/~/b", "/etc/a/~/b");
    expect_norm("/etc", "~x", "/etc/~x");
    expect_norm("/home/kos", "..", "/home");
    expect_norm("/home/kos", "../..", "/");
    expect_norm("/", "..", "/");
    expect_norm("/", "/..", "/");
    expect_norm("/etc", "/../../bin", "/bin");
    expect_norm("/", "//etc//motd", "/etc/motd");
    expect_norm("/", "/etc/", "/etc");
    expect_norm("/", "etc/./motd/", "/etc/motd");
    expect_norm("/src", "hello.c", "/src/hello.c");
    expect_norm("/src", ".", "/src");
    expect_norm("/", "/", "/");
    expect_norm("/", "/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/..", "/");

    assert(t_norm("/", "/root", "") == PATH_EMPTY);
    let ok47 = t_norm("/", "/root", "/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa");
    assert(ok47 == PATH_OK && t_out_len == 47);
    t_out_len = 99;
    let r48 = t_norm("/", "/root", "/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa");
    assert(r48 == PATH_TOO_LONG);
    let rel48 = t_norm("/aaaaaaaaaaaaaaaaaaaa", "/root", "bbbbbbbbbbbbbbbbbbbbbbbbbb");
    assert(rel48 == PATH_TOO_LONG);
    assert(t_out_len == -1);
}

void test_canonical() {
    assert(path_is_canonical((u8*)"/", 1));
    assert(path_is_canonical((u8*)"/etc/motd", 9));
    assert(!path_is_canonical((u8*)"etc", 3));
    assert(!path_is_canonical((u8*)"/etc/", 5));
    assert(!path_is_canonical((u8*)"//etc", 5));
    assert(!path_is_canonical((u8*)"/etc/./x", 8));
    assert(!path_is_canonical((u8*)"/etc/..", 7));
    assert(path_is_canonical((u8*)"/etc/.x", 7));
}

void test_child_under() {
    assert(t_child("/", "/etc"));
    assert(!t_child("/", "/"));
    assert(!t_child("/", "/etc/motd"));
    assert(t_child("/etc", "/etc/motd"));
    assert(!t_child("/etc", "/etc2"));
    assert(!t_child("/etc", "/etc2/motd"));
    assert(!t_child("/etc", "/etc"));
    assert(!t_child("/etc", "/etc/a/b"));
    assert(t_under("/etc", "/etc/a/b"));
    assert(t_under("/", "/etc/a/b"));
    assert(!t_under("/etc", "/etc2"));
    assert(!t_under("/etc", "/etc2/motd"));
    assert(!t_child("/etc", "/etcab"));
    assert(!t_under("/etc", "/etc"));
    assert(!t_under("/", "/"));
}

void test_base_dir() {
    assert(path_basename((u8*)"/", 1) == 0);
    assert(path_basename((u8*)"/etc", 4) == 1);
    assert(path_basename((u8*)"/etc/motd", 9) == 5);
    assert(path_dirname((u8*)"/", 1) == 1);
    assert(path_dirname((u8*)"/etc", 4) == 1);
    assert(path_dirname((u8*)"/etc/motd", 9) == 4);
    assert(path_dirname((u8*)"/a/b/c", 6) == 4);
}

void t_add(char* name, int used) {
    let n = t_len(name);
    path_copy((u8*)((int)t_names + t_count * PATH_NAME_STRIDE), (u8*)name, n);
    t_lens[t_count] = n;
    t_used[t_count] = used;
    t_count = t_count + 1;
}

bool t_idx_is(int pos, char* want) {
    let id = t_idx[pos];
    return t_eq((u8*)((int)t_names + id * PATH_NAME_STRIDE), t_lens[id], want);
}

void test_ls_select() {
    t_count = 0;
    t_add("/", 1);
    t_add("/etc", 1);
    t_add("/zeta.txt", 1);
    t_add("/etc/motd", 1);
    t_add("/bin", 1);
    t_add("/.hidden", 1);
    t_add("/gone", 0);
    t_add("/etc2", 1);
    t_add("/etc/.profile", 1);
    t_add("/alpha", 1);

    let n = ls_select((u8*)"/", 1, false, t_names, t_lens, t_used, t_count, t_idx, 256);
    assert(n == 5);
    assert(t_idx_is(0, "/alpha"));
    assert(t_idx_is(1, "/bin"));
    assert(t_idx_is(2, "/etc"));
    assert(t_idx_is(3, "/etc2"));
    assert(t_idx_is(4, "/zeta.txt"));

    let na = ls_select((u8*)"/", 1, true, t_names, t_lens, t_used, t_count, t_idx, 256);
    assert(na == 6);
    assert(t_idx_is(0, "/.hidden"));

    let ne = ls_select((u8*)"/etc", 4, false, t_names, t_lens, t_used, t_count, t_idx, 256);
    assert(ne == 1);
    assert(t_idx_is(0, "/etc/motd"));

    let nea = ls_select((u8*)"/etc", 4, true, t_names, t_lens, t_used, t_count, t_idx, 256);
    assert(nea == 2);
    assert(t_idx_is(0, "/etc/.profile"));
    assert(t_idx_is(1, "/etc/motd"));

    let ncap = ls_select((u8*)"/", 1, false, t_names, t_lens, t_used, t_count, t_idx, 2);
    assert(ncap == 2);
}

int main() {
    test_canonical();
    test_normalize();
    test_child_under();
    test_base_dir();
    test_ls_select();
    print("path_test: ok\n");
    return 0;
}
