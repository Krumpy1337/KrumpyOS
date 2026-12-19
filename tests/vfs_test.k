int t_slen(char* s) { return cstr_len(s); }

int t_create(char* p) {
    let id = -1;
    return vfs_open_create((u8*)p, t_slen(p), &id);
}

int t_mkdir(char* p) { return vfs_mkdir((u8*)p, t_slen(p)); }

int t_find(char* p) { return ramfs_find((u8*)p, t_slen(p)); }

bool t_is_dir(char* p) {
    let id = t_find(p);
    return id >= 0 && ramfs_isdir[id] != 0;
}

bool t_cwd_is(char* p) { return buf_eq(vfs_cwd, vfs_cwd_len, p); }

int t_used_count() {
    let n = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= RAMFS_MAX_FILES) { return n; }
        if (ramfs_used[i] != 0) { n = n + 1; }
        i = i + 1;
    }
    k_warn_limit("t_used_count");
    return n;
}

void t_plant(char* name, int isdir, char* content) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= RAMFS_MAX_FILES) { assert(false); return; }
        if (ramfs_used[i] == 0) {
            ramfs_used[i] = 1;
            ramfs_isdir[i] = isdir;
            ramfs_nlen[i] = t_slen(name);
            buf_copy(ramfs_name_ptr(i), (u8*)name, t_slen(name));
            ramfs_dlen[i] = t_slen(content);
            buf_copy(ramfs_slot_ptr(i), (u8*)content, t_slen(content));
            return;
        }
        i = i + 1;
    }
    k_warn_limit("t_plant");
}

void t_clear() {
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= RAMFS_MAX_FILES) { return; }
        ramfs_used[i] = 0;
        i = i + 1;
    }
    k_warn_limit("t_clear");
}

void test_seed() {
    t_clear();
    vfs_init();
    assert(t_cwd_is("/"));
    assert(t_is_dir("/"));
    assert(t_is_dir("/bin"));
    assert(t_is_dir("/etc"));
    assert(t_is_dir("/src"));
    assert(t_is_dir("/home"));
    assert(t_is_dir("/root"));
    assert(t_find("/hello.k") >= 0);
    assert(t_find("hello.k") < 0);
    let before = t_used_count();
    vfs_seed();
    vfs_init();
    assert(t_used_count() == before);
}

void test_create() {
    let id = -1;
    assert(vfs_open_create((u8*)"/etc/a", 6, &id) == VFS_OK);
    assert(id >= 0);
    ramfs_dlen[id] = 5;
    let id2 = -1;
    assert(vfs_open_create((u8*)"/etc/a", 6, &id2) == VFS_OK);
    assert(id2 == id && ramfs_dlen[id] == 0);
    assert(t_create("/nope/a") == NO_PARENT);
    assert(t_create("/etc") == IS_DIR);
    assert(t_create("/") == IS_DIR);
    assert(t_create("/etc/motd/x") == NOT_DIR);
    assert(t_create("/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa") == VFS_OK);
    assert(t_create("/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa") == BAD_PATH);
    assert(t_create("/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa") == BAD_PATH);
    assert(t_create("") == BAD_PATH);
    assert(t_create("~/notes") == VFS_OK);
    assert(t_find("/root/notes") >= 0);
}

void test_mkdir() {
    assert(t_mkdir("/etc") == EXISTS);
    assert(t_mkdir("/etc/a") == EXISTS);
    assert(t_mkdir("/") == EXISTS);
    assert(t_mkdir("/etc/sub") == VFS_OK);
    assert(t_is_dir("/etc/sub"));
    assert(t_mkdir("/x/y") == NO_PARENT);
    assert(t_mkdir("/etc/a/y") == NOT_DIR);
}

void test_virtual() {
    assert(vfs_virtual_kind((u8*)"/proc", 5) == VNODE_PROC);
    assert(vfs_virtual_kind((u8*)"/proc/cpuinfo", 13) == VNODE_CPUINFO);
    assert(vfs_virtual_kind((u8*)"/dev", 4) == VNODE_DEV);
    assert(vfs_virtual_kind((u8*)"/dev/ptmx", 9) == VNODE_PTMX);
    assert(vfs_virtual_kind((u8*)"/dev/pts/3", 10) == VNODE_PTS_N);
    assert(vfs_virtual_kind((u8*)"/dev/pts/x", 10) == VNODE_NONE);
    assert(vfs_virtual_kind((u8*)"/proc2", 6) == VNODE_NONE);
    assert(t_mkdir("/proc") == READ_ONLY);
    assert(t_mkdir("/dev/new") == READ_ONLY);
    assert(t_create("/proc/cpuinfo") == READ_ONLY);
    assert(t_create("/dev/pts/0") == READ_ONLY);
    assert(t_create("/proc/new") == READ_ONLY);
    assert(vfs_unlink((u8*)"/dev/ptmx", 9) == READ_ONLY);
    assert(vfs_rmdir((u8*)"/proc", 5) == READ_ONLY);
    assert(t_mkdir("/proc2") == VFS_OK);
    vfs_cat((u8*)"/proc/cpuinfo", 13);
    assert(stub_cpuinfo_calls == 1);
}

void test_cd() {
    vfs_cd((u8*)"etc", 3);
    assert(t_cwd_is("/etc"));
    assert(t_create("rel.txt") == VFS_OK);
    assert(t_find("/etc/rel.txt") >= 0);
    vfs_cd((u8*)"sub", 3);
    assert(t_cwd_is("/etc/sub"));
    vfs_cd((u8*)"../..", 5);
    assert(t_cwd_is("/"));
    vfs_cd((u8*)"..", 2);
    assert(t_cwd_is("/"));
    vfs_cd((u8*)"/hello.k", 8);
    assert(t_cwd_is("/"));
    vfs_cd((u8*)"/missing", 8);
    assert(t_cwd_is("/"));
    vfs_cd((u8*)"/dev/pts", 8);
    assert(t_cwd_is("/dev/pts"));
    vfs_cd((u8*)"", 0);
    assert(t_cwd_is("/root"));
    sys_uid = 1000;
    buf_copy(sys_user, (u8*)"kos", 3);
    sys_ulen = 3;
    vfs_cd((u8*)"~", 1);
    assert(t_cwd_is("/root"));
    assert(t_mkdir("/home/kos") == VFS_OK);
    vfs_cd((u8*)"~", 1);
    assert(t_cwd_is("/home/kos"));
    sys_uid = 0;
    vfs_cd((u8*)"/", 1);
}

void test_remove() {
    assert(vfs_rmdir((u8*)"/etc", 4) == NOT_EMPTY);
    assert(vfs_unlink((u8*)"/etc/sub", 8) == IS_DIR);
    assert(vfs_rmdir((u8*)"/etc/a", 6) == NOT_DIR);
    assert(vfs_unlink((u8*)"/etc/zzz", 8) == NOT_FOUND);
    assert(vfs_rmdir((u8*)"/", 1) == READ_ONLY);
    assert(vfs_rmdir((u8*)"/etc/sub", 8) == VFS_OK);
    assert(t_find("/etc/sub") < 0);
    assert(vfs_unlink((u8*)"/etc/a", 6) == VFS_OK);
    assert(t_find("/etc/a") < 0);
}

void test_normalize_pass() {
    t_clear();
    t_plant("/hello.k", 0, "mine");
    t_plant("hello.k", 0, "legacy");
    t_plant("notes.txt", 0, "n");
    t_plant("./a//b/", 0, "ab");
    t_plant("/deep/a/b.txt", 0, "orphan");
    t_plant("..", 0, "junk");
    kfs_normalize_tree();
    assert(t_cwd_is("/"));
    let h = t_find("/hello.k");
    assert(h >= 0 && ramfs_dlen[h] == 4);
    assert(t_find("hello.k") < 0);
    assert(t_find("/notes.txt") >= 0);
    assert(t_find("notes.txt") < 0);
    assert(t_find("/a/b") >= 0);
    assert(t_is_dir("/a"));
    assert(t_is_dir("/deep"));
    assert(t_is_dir("/deep/a"));
    assert(t_find("/deep/a/b.txt") >= 0);
    assert(t_find("..") < 0);
    assert(t_is_dir("/etc") && t_is_dir("/root"));
    assert(t_is_dir("/lost+found"));
    let legacy = t_find("/lost+found/1");
    assert(legacy >= 0 && ramfs_dlen[legacy] == 6 && ramfs_isdir[legacy] == 0);
    let junk = t_find("/lost+found/5");
    assert(junk >= 0 && ramfs_dlen[junk] == 4);
    let before = t_used_count();
    assert(before == 6 + 6 + 3 + 1);
    kfs_normalize_tree();
    assert(t_used_count() == before);
}

void test_orphan_rescue() {
    t_clear();
    t_plant("/f", 0, "file");
    t_plant("/f/c", 0, "under-file");
    t_plant("/dev/x", 0, "under-dev");
    kfs_normalize_tree();
    assert(t_find("/f") >= 0 && !t_is_dir("/f"));
    assert(t_find("/f/c") < 0);
    assert(t_find("/dev/x") < 0);
    let c = t_find("/lost+found/1");
    assert(c >= 0 && ramfs_dlen[c] == 10);
    let x = t_find("/lost+found/2");
    assert(x >= 0 && ramfs_dlen[x] == 9);
}

int main() {
    test_seed();
    test_create();
    test_mkdir();
    test_virtual();
    test_cd();
    test_remove();
    test_normalize_pass();
    test_orphan_rescue();
    print("vfs_test: ok\n");
    return 0;
}
