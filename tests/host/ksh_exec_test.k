extern int k_rt_write_file(u8* path, int plen, u8* buf, int len);

static int failures;
static u8 diag[16384];
static int diag_len;

void diag_buf(u8* b, int len) {
    let i = 0;
    while (i < len) {
        if (diag_len < 16383) { diag[diag_len] = b[i]; diag_len = diag_len + 1; }
        i = i + 1;
    }
}

void diag_str(char* s) { diag_buf((u8*)s, cstr_len(s)); }

int session(char* line) {
    out_len = 0;
    return ksh_session_exec((u8*)line, cstr_len(line));
}

int console(char* line) {
    out_len = 0;
    return ksh_console_exec((u8*)line, cstr_len(line));
}

void check(char* line, int act, int want_act, char* want_out) {
    if (act == want_act && buf_eq(out_buf, out_len, want_out)) { return; }
    failures = failures + 1;
    diag_str("FAIL: "); diag_str(line);
    if (act != want_act) { diag_str(" (wrong ShellAction)"); }
    diag_str("\n  want: "); diag_str(want_out);
    diag_str("\n  got:  "); diag_buf(out_buf, out_len);
    diag_str("\n");
}

void expect(char* line, int want_act, char* want_out) {
    check(line, session(line), want_act, want_out);
}

void test_exit() {
    expect("exit", SH_EXIT, "");
    expect("logout", SH_EXIT, "");
    expect("  exit  ", SH_EXIT, "");
    expect("pwd; exit; echo no", SH_EXIT, "/home/lexi\n");
    expect("sudo exit", SH_EXIT, "");
    expect("echo a;echo b", SH_CONTINUE, "a\nb\n");
    expect("", SH_CONTINUE, "");
    expect(" ; ;", SH_CONTINUE, "");
    expect("exitx", SH_CONTINUE, "ksh: command not found: exitx\n");
    assert(ksh_status == 127);
}

void test_redirect() {
    expect("echo hi > out", SH_CONTINUE, "");
    expect("cat out", SH_CONTINUE, "hi\n");
    expect("pwd   >   out2 ; cat out2", SH_CONTINUE, "/home/lexi\n");
    expect("echo x > /proc/x", SH_CONTINUE, "ksh: /proc/x: Read-only file system\n");
    expect("echo x > nodir/x", SH_CONTINUE, "ksh: nodir/x: No such file or directory\n");
    expect("clear > out", SH_CONTINUE, "");
    expect("cat out", SH_CONTINUE, "");
    expect("write a > out", SH_CONTINUE, "");
    expect("cat out", SH_CONTINUE, "write: cannot redirect an interactive command\n");
    expect("cat a", SH_CONTINUE, "cat: a: No such file or directory\n");
    assert(con_redir_slot == -1);
}

void test_sudo_and_kwm() {
    expect("sudo whoami", SH_CONTINUE, "lexi\n");
    assert(sys_uid == 1000);
    expect("sudo pwd", SH_CONTINUE, "/home/lexi\n");
    expect("sudo", SH_CONTINUE, "usage: sudo <command>\n");
    expect("kwm", SH_CONTINUE, "ksh: command not found: kwm\n");
    assert(stub_kwm_calls == 0);
    check("kwm", console("kwm"), SH_CONTINUE, "");
    assert(stub_kwm_calls == 1);
    check("pwd; kwm 1080p; exit", console("pwd; kwm 1080p; exit"), SH_EXIT, "/home/lexi\n");
    assert(stub_kwm_calls == 2);
}

void test_clear_and_prompt() {
    stub_pty = true;
    let act = session("clear");
    stub_pty = false;
    assert(act == SH_CONTINUE && out_len == 7);
    assert(out_buf[0] == (u8)27 && buf_eq((u8*)((int)out_buf + 1), 3, "[2J"));
    assert(out_buf[4] == (u8)27 && buf_eq((u8*)((int)out_buf + 5), 2, "[H"));
    out_len = 0;
    ksh_print_prompt();
    check("prompt", SH_CONTINUE, SH_CONTINUE, "lexi@kos:~$ ");
    expect("mkdir sub; cd sub", SH_CONTINUE, "");
    out_len = 0;
    ksh_print_prompt();
    check("prompt sub", SH_CONTINUE, SH_CONTINUE, "lexi@kos:~/sub$ ");
    expect("cd /etc", SH_CONTINUE, "");
    ksh_reset_session();
    expect("pwd", SH_CONTINUE, "/home/lexi\n");
    expect("k run /etc/motd", SH_CONTINUE, "k ran\n");
    expect("k run nope", SH_CONTINUE, "k: nope: No such file or directory\n");
}

int main() {
    con_redir_slot = -1;
    vfs_init();
    buf_copy(sys_user, (u8*)"lexi", 4);
    sys_ulen = 4;
    buf_copy(sys_host, (u8*)"kos", 3);
    sys_hlen = 3;
    sys_uid = 1000;
    ksh_reset_session();
    test_exit();
    test_redirect();
    test_sudo_and_kwm();
    test_clear_and_prompt();
    if (failures != 0) {
        let n = k_rt_write_file((u8*)"/dev/stderr", 11, diag, diag_len);
        print("ksh exec host tests: FAILED\n");
        return 1;
    }
    print("ksh exec host tests: ok\n");
    return 0;
}
