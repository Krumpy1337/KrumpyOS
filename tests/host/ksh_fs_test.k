extern int k_rt_write_file(u8* path, int plen, u8* buf, int len);

static int failures;
static u8 diag[65536];
static int diag_len;

void diag_buf(u8* b, int len) {
    let i = 0;
    while (i < len) {
        if (diag_len < 65535) { diag[diag_len] = b[i]; diag_len = diag_len + 1; }
        i = i + 1;
    }
}

void diag_str(char* s) { diag_buf((u8*)s, cstr_len(s)); }

void diag_fail(char* kind, char* cmd, char* want) {
    failures = failures + 1;
    diag_str(kind); diag_str(cmd);
    diag_str("\n  want: "); diag_str(want);
    diag_str("\n  got:  "); diag_buf(out_buf, out_len);
    diag_str("\n");
}

void run(char* cmd) {
    out_len = 0;
    let ok = ksh_exec_fs((u8*)cmd, cstr_len(cmd));
    assert(ok);
}

void expect(char* cmd, char* want) {
    run(cmd);
    if (buf_eq(out_buf, out_len, want)) { return; }
    diag_fail("FAIL: ", cmd, want);
}

void expect_has(char* cmd, char* want) {
    run(cmd);
    if (cu_line_has(out_buf, out_len, (u8*)want, cstr_len(want))) { return; }
    diag_fail("FAIL (missing): ", cmd, want);
}

void expect_lacks(char* cmd, char* bad) {
    run(cmd);
    if (!cu_line_has(out_buf, out_len, (u8*)bad, cstr_len(bad))) { return; }
    diag_fail("FAIL (unexpected): ", cmd, bad);
}

void login(char* user, int uid) {
    buf_copy(sys_user, (u8*)user, cstr_len(user));
    sys_ulen = cstr_len(user);
    sys_uid = uid;
    assert(ksh_ensure_home());
    run("cd");
}

void test_cd_tree() {
    expect("pwd", "/home/lexi\n");
    expect("mkdir -p a/b/c", "");
    expect("cd a/b/c", "");
    expect("pwd", "/home/lexi/a/b/c\n");
    expect("cd ..", "");
    expect("pwd", "/home/lexi/a/b\n");
    expect("cd ../..", "");
    expect("pwd", "/home/lexi\n");
    expect("cd /", "");
    expect("cd ..", "");
    expect("pwd", "/\n");
    expect("cd ~/a", "");
    expect("pwd", "/home/lexi/a\n");
    expect("cd", "");
    expect("pwd", "/home/lexi\n");
    expect("cd /etc/motd", "ksh: cd: /etc/motd: Not a directory\n");
    expect("cd /nope", "ksh: cd: /nope: No such file or directory\n");
    expect("cd a b", "ksh: cd: too many arguments\n");
    expect("cd /proc", "");
    expect("pwd", "/proc\n");
    expect("cd", "");
}

void test_ls() {
    expect("ls /", "bin  etc  hello.k  home  root  src  dev  proc  \n");
    expect("ls", "a  \n");
    expect("ls -a", ".  ..  a  \n");
    expect("ls /proc", "cpuinfo  \n");
    expect("ls /dev", "ptmx  pts  \n");
    expect("ls /dev/pts", "0  \n");
    expect_has("ls -l /etc", "-rw-r--r--      25 motd\n");
    expect_has("ls -l /", "drwxr-xr-x       0 bin\n");
    expect("ls /etc2", "ls: cannot access '/etc2': No such file or directory\n");
    expect("ls -z", "ls: invalid option -- 'z'\n");
    expect("ls /etc/motd", "/etc/motd  \n");
    expect("ls a /proc", "a:\nb  \n/proc:\ncpuinfo  \n");
    expect_lacks("ls /home", "lexi/");
}

void test_files() {
    expect("touch f", "");
    expect("ls", "a  f  \n");
    expect("cat f", "");
    expect("cp /etc/motd m", "");
    expect("cat m", "kOS 0.2.0 (kcore x86_64)\n");
    expect("wc m", "1 4 25 m\n");
    expect("head -n 1 m", "kOS 0.2.0 (kcore x86_64)\n");
    expect("tail -n 0 m", "");
    expect("cp m m", "cp: 'm' and 'm' are the same file\n");
    expect("cp a x", "cp: -r not specified; omitting directory 'a'\n");
    expect("cp nope x", "cp: cannot stat 'nope': No such file or directory\n");
    expect("cp m", "cp: missing file operand\n");
    expect("cp m a", "");
    expect("ls a", "b  m  \n");
    expect("cat /proc/cpuinfo", "cpuinfo!\n");
    expect("cat /proc", "cat: /proc: Is a directory\n");
    expect("cat nope", "cat: nope: No such file or directory\n");
    expect("cat a", "cat: a: Is a directory\n");
    expect("touch /proc/x", "touch: cannot touch '/proc/x': Read-only file system\n");
    expect("touch nodir/x", "touch: cannot touch 'nodir/x': No such file or directory\n");
    expect("touch m/x", "touch: cannot touch 'm/x': Not a directory\n");
    expect("head -n x m", "head: invalid number of lines\n");
    expect("head nope", "head: cannot open 'nope': No such file or directory\n");
}

void test_mkdir_rm() {
    expect("mkdir a", "mkdir: cannot create directory 'a': File exists\n");
    expect("mkdir x/y", "mkdir: cannot create directory 'x/y': No such file or directory\n");
    expect("mkdir -p a/b", "");
    expect("mkdir -p m/q", "mkdir: cannot create directory 'm/q': Not a directory\n");
    expect("mkdir /dev/x", "mkdir: cannot create directory '/dev/x': Read-only file system\n");
    expect("mkdir aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "mkdir: cannot create directory 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa': File name too long\n");
    expect("mkdir", "mkdir: missing operand\n");
    expect("rmdir a", "rmdir: failed to remove 'a': Directory not empty\n");
    expect("rmdir m", "rmdir: failed to remove 'm': Not a directory\n");
    expect("rmdir /proc", "rmdir: failed to remove '/proc': Read-only file system\n");
    expect("rm a", "rm: cannot remove 'a': Is a directory\n");
    expect("rm nope", "rm: cannot remove 'nope': No such file or directory\n");
    expect("rm -f nope", "");
    expect("rm /proc/cpuinfo", "rm: cannot remove '/proc/cpuinfo': Read-only file system\n");
    expect("mkdir e", "");
    expect("rmdir e", "");
    expect("rm -r a", "");
    expect("ls", "f  m  \n");
    expect("rm f", "");
    expect("ls", "m  \n");
}

void test_mv() {
    expect("mkdir d", "");
    expect("mv m d", "");
    expect("ls d", "m  \n");
    expect("mkdir d/sub", "");
    expect("mv d e", "");
    expect("ls", "e  \n");
    expect("ls e", "m  sub  \n");
    expect("mv e e/sub", "mv: cannot move to 'e/sub': Invalid argument\n");
    expect("mv nope x", "mv: cannot stat 'nope': No such file or directory\n");
    expect("mv e/m /proc", "mv: cannot move to '/proc': Read-only file system\n");
    expect("mv e/m n", "");
    expect("cat n", "kOS 0.2.0 (kcore x86_64)\n");
    expect("mv n nodir/n", "mv: cannot move to 'nodir/n': No such file or directory\n");
    expect("mv n /aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "");
    expect("mv /aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa n", "");
    expect("mv n /bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", "mv: cannot move to '/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb': Invalid argument\n");
    expect("mkdir q", "");
    expect("touch q/xyz", "");
    expect("mv q /cccccccccccccccccccccccccccccccccccccccc", "mv: cannot move to '/cccccccccccccccccccccccccccccccccccccccc': Invalid argument\n");
    expect("ls q", "xyz  \n");
}

void test_stat_find() {
    expect_has("stat /proc/cpuinfo", "Type: virtual file");
    expect_has("stat /proc/cpuinfo", "Access: (0444/-r--r--r--)");
    expect_has("stat /etc", "Type: directory");
    expect("stat nope", "stat: cannot statx 'nope': No such file or directory\n");
    expect("find e", "/home/lexi/e\n/home/lexi/e/sub\n");
    expect("find / -name cpuinfo", "/proc/cpuinfo\n");
    expect("find /proc", "/proc\n/proc/cpuinfo\n");
    expect("find nope", "find: nope: No such file or directory\n");
}

void test_text() {
    expect("basename /a/b.k .k", "b\n");
    expect("basename a/b/", "b\n");
    expect("basename /", "/\n");
    expect("dirname /a/b", "/a\n");
    expect("dirname a", ".\n");
    expect("dirname /a", "/\n");
    expect("dirname a//b/", "a\n");
    expect("echo -n hi there", "hi there");
    expect("echo hi", "hi\n");
    expect("echo", "\n");
    expect("export FOO=bar", "");
    expect_has("env", "FOO=bar\n");
    expect_has("env", "HOME=/home/lexi\n");
    expect_has("env", "PWD=/home/lexi\n");
    expect("export HOME=/x", "ksh: HOME: readonly variable\n");
    expect("export 1X=y", "ksh: export: `1X': not a valid identifier\n");
    expect("export", "declare -x FOO=\"bar\"\n");
    expect("unset FOO", "");
    expect("export", "");
    expect("unset USER", "ksh: USER: readonly variable\n");
    run("false");
    assert(ksh_status == 1);
    run("true");
    assert(ksh_status == 0);
}

void test_root_home() {
    login("root", 0);
    expect("pwd", "/root\n");
    login("bad/name", 1000);
    expect("pwd", "/home\n");
}

int main() {
    con_redir_slot = -1;
    vfs_init();
    login("lexi", 1000);
    test_cd_tree();
    test_ls();
    test_files();
    test_mkdir_rm();
    test_mv();
    test_stat_find();
    test_text();
    test_root_home();
    if (failures != 0) {
        let n = k_rt_write_file((u8*)"/dev/stderr", 11, diag, diag_len);
        print("ksh fs host tests: FAILED\n");
        return 1;
    }
    print("ksh fs host tests: ok\n");
    return 0;
}
