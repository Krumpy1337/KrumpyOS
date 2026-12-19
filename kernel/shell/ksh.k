enum ShellAction { SH_CONTINUE, SH_EXIT }

const KSH_MAX_SESSIONS = 1000000;

static u8 ksh_line[128];
static u8 ksh_edit_line[128];
static u8 ksh_bin_path[64];

void ksh_print_prompt() {
    assert(sys_ulen >= 0 && sys_ulen <= 31);
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    con_put_buf(sys_user, sys_ulen);
    con_putc((u8)64);
    con_put_buf(sys_host, sys_hlen);
    con_putc((u8)58);
    ksh_put_cwd_short();
    if (sys_uid == 0) { con_puts("# "); } else { con_puts("$ "); }
}

void ksh_put_cwd_short() {
    ksh_home_refresh();
    assert(path_is_canonical(ksh_home, ksh_home_len));
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    if (buf_eq_buf(vfs_cwd, vfs_cwd_len, ksh_home, ksh_home_len)) { con_putc((u8)126); return; }
    if (path_is_under(ksh_home, ksh_home_len, vfs_cwd, vfs_cwd_len)) {
        con_putc((u8)126);
        con_put_buf((u8*)((int)vfs_cwd + ksh_home_len), vfs_cwd_len - ksh_home_len);
        return;
    }
    con_put_buf(vfs_cwd, vfs_cwd_len);
}

bool ksh_exec_misc(u8* line, int len) {
    assert(len > 0 && len <= limit_line_bytes());
    assert(line[0] != (u8)32);
    if (buf_starts_with(line, len, "grep ")) { cmd_grep((u8*)((int)line + 5), len - 5); return true; }
    if (buf_starts_with(line, len, "su ")) { cmd_su((u8*)((int)line + 3), len - 3); return true; }
    if (buf_eq(line, len, "su")) { cmd_su((u8*)"root", 4); return true; }
    if (buf_eq(line, len, "sudo")) { con_puts("usage: sudo <command>\n"); return true; }
    if (buf_eq(line, len, "chmod")) { con_puts("usage: chmod <mode|+x|-x> <file>\n"); return true; }
    if (buf_starts_with(line, len, "hostname ")) { cmd_set_hostname((u8*)((int)line + 9), len - 9); return true; }
    if (buf_starts_with(line, len, "calc ")) { cmd_calc((u8*)((int)line + 5), len - 5); return true; }
    if (buf_starts_with(line, len, "hexdump ")) { cmd_hexdump((u8*)((int)line + 8), len - 8); return true; }
    if (buf_starts_with(line, len, "which ")) { cmd_which((u8*)((int)line + 6), len - 6); return true; }
    if (buf_starts_with(line, len, "chmod ")) { cmd_chmod((u8*)((int)line + 6), len - 6); return true; }
    if (buf_eq(line, len, "id")) { cmd_id(); return true; }
    if (buf_eq(line, len, "htop") || buf_eq(line, len, "top")) { cmd_htop(); return true; }
    if (buf_eq(line, len, "tree")) { cmd_tree(); return true; }
    if (buf_eq(line, len, "history")) { cmd_history(); return true; }
    if (buf_starts_with(line, len, "beep ")) { cmd_beep((u8*)((int)line + 5), len - 5); return true; }
    if (buf_eq(line, len, "beep")) { cmd_beep(line, 0); return true; }
    if (buf_eq(line, len, "date")) { cmd_date(); return true; }
    if (buf_eq(line, len, "cal")) { cmd_cal(); return true; }
    if (buf_eq(line, len, "df")) { cmd_df(); return true; }
    if (buf_eq(line, len, "free")) { cmd_free(); return true; }
    return false;
}

bool ksh_exec_prefix_net(u8* line, int len) {
    assert(len > 0 && len <= limit_line_bytes());
    assert(line[0] != (u8)32);
    if (buf_starts_with(line, len, "curl ")) { cmd_curl((u8*)((int)line + 5), len - 5); return true; }
    if (buf_starts_with(line, len, "exec ")) { cmd_exec_file((u8*)((int)line + 5), len - 5); return true; }
    if (buf_starts_with(line, len, "ping ")) { cmd_ping_ip((u8*)((int)line + 5), len - 5); return true; }
    if (buf_starts_with(line, len, "ifconfig ")) { cmd_ifconfig_set((u8*)((int)line + 9), len - 9); return true; }
    if (buf_starts_with(line, len, "res ")) { cmd_res((u8*)((int)line + 4), len - 4); return true; }
    if (buf_starts_with(line, len, "scale ")) { cmd_scale((u8*)((int)line + 6), len - 6); return true; }
    if (buf_starts_with(line, len, "kpkg ")) { cmd_kpkg((u8*)((int)line + 5), len - 5); return true; }
    if (buf_starts_with(line, len, "ksvc ")) { cmd_ksvc((u8*)((int)line + 5), len - 5); return true; }
    if (buf_eq(line, len, "ksvc")) { cmd_ksvc(line, 0); return true; }
    if (buf_eq(line, len, "kpkg")) { kpkg_list(); return true; }
    if (buf_eq(line, len, "k")) { con_puts("usage: k run <file.k> | k lex <file.k>\n"); return true; }
    if (buf_starts_with(line, len, "uname")) { cmd_uname(); return true; }
    return ksh_exec_misc(line, len);
}

bool ksh_exec_prefix(u8* line, int len) {
    assert(len > 0 && len <= limit_line_bytes());
    assert(line[0] != (u8)32);
    if (buf_starts_with(line, len, "write ")) { cmd_write_file((u8*)((int)line + 6), len - 6); return true; }
    if (buf_starts_with(line, len, "ked ")) { cmd_kvi((u8*)((int)line + 4), len - 4); return true; }
    if (buf_eq(line, len, "ked")) { cmd_kvi((u8*)"untitled.k", 10); return true; }
    if (buf_starts_with(line, len, "k ")) { cmd_k_tool((u8*)((int)line + 2), len - 2); return true; }
    if (buf_starts_with(line, len, "kc ")) { cmd_kc((u8*)((int)line + 3), len - 3); return true; }
    if (buf_eq(line, len, "kc")) { cmd_kc(line, 0); return true; }
    return ksh_exec_prefix_net(line, len);
}

bool ksh_try_path_exec(u8* line, int len) {
    assert(len > 0 && len <= limit_line_bytes());
    assert(line[0] != (u8)32);
    let wlen = 0;
    let w = ksh_next_arg(line, len, 0, &wlen);
    let id = -1;
    if (cu_has_slash(line, wlen)) { id = sh_lookup(line, wlen); }
    else if (wlen < 50) {
        buf_copy(ksh_bin_path, (u8*)"/bin/", 5);
        buf_copy((u8*)((int)ksh_bin_path + 5), line, wlen);
        id = ramfs_find(ksh_bin_path, 5 + wlen);
    }
    if (id < 0 || ramfs_isdir[id] != 0) { return false; }
    if (!kperm_can_exec(id)) { return true; }
    let data = ramfs_slot_ptr(id);
    if (!elf_validate(data, ramfs_dlen[id])) { return false; }
    let rc = elf_load_and_run(ramfs_name_ptr(id), ramfs_nlen[id], data, ramfs_dlen[id]);
    assert(rc >= -999999);
    return true;
}

bool ksh_exec_power(u8* line, int len) {
    assert(len > 0 && len <= limit_line_bytes());
    assert(line[0] != (u8)32);
    if (buf_eq(line, len, "poweroff") || buf_eq(line, len, "halt") || buf_eq(line, len, "shutdown") || buf_eq(line, len, "shutdown -h now")) {
        cmd_poweroff();
        return true;
    }
    if (buf_eq(line, len, "reboot") || buf_eq(line, len, "shutdown -r now")) { cmd_reboot(); return true; }
    return false;
}

bool ksh_exec_info(u8* line, int len) {
    assert(len > 0 && len <= limit_line_bytes());
    assert(line[0] != (u8)32);
    if (buf_eq(line, len, "help")) { cmd_help(); return true; }
    if (buf_eq(line, len, "whoami")) { con_put_buf(sys_user, sys_ulen); con_putc((u8)10); return true; }
    if (buf_eq(line, len, "hostname")) { con_put_buf(sys_host, sys_hlen); con_putc((u8)10); return true; }
    if (buf_eq(line, len, "kinstall")) { cmd_kinstall(); return true; }
    if (buf_eq(line, len, "clear")) { cmd_clear(); return true; }
    if (buf_eq(line, len, "kfetch") || buf_eq(line, len, "neofetch") || buf_eq(line, len, "fastfetch")) { cmd_kfetch(); return true; }
    if (buf_eq(line, len, "ps")) { cmd_ps(); return true; }
    if (buf_eq(line, len, "elftest")) { cmd_elftest(); return true; }
    if (buf_eq(line, len, "lspci")) { cmd_lspci(); return true; }
    if (buf_eq(line, len, "ifconfig")) { cmd_ifconfig(); return true; }
    if (buf_eq(line, len, "dhcp")) { cmd_dhcp(); return true; }
    if (buf_eq(line, len, "ping")) { cmd_ping_ip(line, 0); return true; }
    if (buf_eq(line, len, "res")) { cmd_res(line, 0); return true; }
    if (buf_eq(line, len, "scale")) { cmd_scale(line, 0); return true; }
    if (buf_eq(line, len, "mem")) { cmd_mem(); return true; }
    if (buf_eq(line, len, "uptime")) { cmd_uptime(); return true; }
    if (buf_eq(line, len, "cpuinfo")) { cmd_cpuinfo(); return true; }
    return false;
}

int ksh_dispatch(u8* line, int len) {
    assert(len > 0 && len <= limit_line_bytes());
    assert(line[0] != (u8)32 && line[len - 1] != (u8)32);
    ksh_status = 0;
    if (buf_eq(line, len, "exit") || buf_eq(line, len, "logout")) { return SH_EXIT; }
    if (ksh_exec_power(line, len)) { return SH_CONTINUE; }
    if (ksh_exec_info(line, len)) { return SH_CONTINUE; }
    if (ksh_exec_fs(line, len)) { return SH_CONTINUE; }
    if (ksh_exec_prefix(line, len)) { return SH_CONTINUE; }
    if (ksh_try_path_exec(line, len)) { return SH_CONTINUE; }
    con_puts("ksh: command not found: ");
    con_put_buf(line, len);
    con_putc((u8)10);
    ksh_status = 127;
    return SH_CONTINUE;
}

int ksh_dispatch_sudo(u8* line, int len) {
    assert(len > 0 && len <= limit_line_bytes());
    assert(sys_uid >= 0);
    if (!buf_starts_with(line, len, "sudo ")) { return ksh_dispatch(line, len); }
    let s = 0;
    let n = ksh_trim(line, len, 5, &s);
    if (n == 0) { con_puts("usage: sudo <command>\n"); return SH_CONTINUE; }
    let saved = sys_uid;
    sys_uid = 0;
    let act = ksh_dispatch((u8*)((int)line + s), n);
    sys_uid = saved;
    return act;
}

int ksh_exec_redirect(u8* line, int rpos, int len) {
    assert(rpos > 0 && rpos + 2 < len);
    assert(con_redir_slot == -1);
    let fs = 0;
    let flen = ksh_trim(line, len, rpos + 3, &fs);
    let slot = sh_create_file("ksh", (u8*)((int)line + fs), flen);
    if (slot < 0) { return SH_CONTINUE; }
    let cs = 0;
    let clen = ksh_trim(line, rpos, 0, &cs);
    con_redir_slot = slot;
    let act = SH_CONTINUE;
    if (clen > 0) { act = ksh_dispatch_sudo((u8*)((int)line + cs), clen); }
    con_redir_slot = -1;
    kfs_sync_slot(slot);
    return act;
}

int ksh_exec_segment(u8* line, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(con_redir_slot == -1);
    let s = 0;
    let n = ksh_trim(line, len, 0, &s);
    if (n == 0) { return SH_CONTINUE; }
    let sub = (u8*)((int)line + s);
    let rpos = ksh_find_redir(sub, n);
    if (rpos < 0) { return ksh_dispatch_sudo(sub, n); }
    return ksh_exec_redirect(sub, rpos, n);
}

int ksh_session_exec(u8* line, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    let start = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (start > len) { return SH_CONTINUE; }
        let end = ksh_segment_end(line, len, start);
        if (ksh_exec_segment((u8*)((int)line + start), end - start) == SH_EXIT) { return SH_EXIT; }
        start = end + 1;
    }
    k_warn_limit("ksh_session_exec");
    return SH_CONTINUE;
}

bool ksh_console_kwm(u8* seg, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(con_redir_slot == -1);
    let s = 0;
    let n = ksh_trim(seg, len, 0, &s);
    let sub = (u8*)((int)seg + s);
    if (buf_eq(sub, n, "kwm")) { cmd_kwm(sub, 0); return true; }
    if (buf_starts_with(sub, n, "kwm ")) { cmd_kwm((u8*)((int)sub + 4), n - 4); return true; }
    return false;
}

int ksh_console_exec(u8* line, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(!con_on_pty());
    let start = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (start > len) { return SH_CONTINUE; }
        let end = ksh_segment_end(line, len, start);
        let seg = (u8*)((int)line + start);
        if (!ksh_console_kwm(seg, end - start) && ksh_exec_segment(seg, end - start) == SH_EXIT) { return SH_EXIT; }
        start = end + 1;
    }
    k_warn_limit("ksh_console_exec");
    return SH_CONTINUE;
}

void ksh_banner() {
    assert(con_redir_slot == -1);
    assert(!con_on_pty());
    con_puts("kOS 0.2.0 (kcore "); con_puts(arch_name()); con_puts(")\n\n");
}

void ksh_reset_session() {
    ksh_home_refresh();
    assert(path_is_canonical(ksh_home, ksh_home_len));
    assert(ksh_home_len < 64);
    ksh_status = 0;
    vfs_cwd[0] = (u8)47;
    vfs_cwd_len = 1;
    if (ksh_ensure_home()) {
        buf_copy(vfs_cwd, ksh_home, ksh_home_len);
        vfs_cwd_len = ksh_home_len;
    }
}

void ksh_run() {
    assert(con_redir_slot == -1);
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    let act = SH_CONTINUE;
    let steps = 0;
    while (steps < limit_shell_cmds()) {
        steps += 1;
        if (act == SH_EXIT) { return; }
        ksh_print_prompt();
        let len = ksh_read_line(ksh_line);
        if (len > 0) { ksh_hist_add(ksh_line, len); }
        act = ksh_console_exec(ksh_line, len);
    }
    k_warn_limit("ksh_run");
}

void ksh_sessions(int max) {
    assert(max > 0);
    assert(!con_on_pty());
    let steps = 0;
    while (steps < max) {
        steps += 1;
        if (steps == max) { k_warn_limit("ksh_sessions"); return; }
        ksh_reset_session();
        ksh_run();
        con_puts("logout\n");
    }
    k_warn_limit("ksh_sessions");
}

void kmain() {
    cli();
    con_redir_slot = -1;
    assert(!con_on_pty());
    serial_init();
    vga_clear();
    pmm_init();
    vmm_init();
    fb_init_uefi_gop();
    arch_gdt_syscall_init();
    arch_irq_init();
    mouse_init();
    sti();
    xhci_init();
    kfs_init();
    sys_load_identity();
    sys_load_passwd();
    proc_init();
    net_set_defaults();
    net_load_conf();
    if (vnet_init()) {
        if (ramfs_find((u8*)"/etc/net.conf", 13) < 0) {
            let got = net_dhcp_acquire();
        }
    }
    let want_gui = kboot_wait_banner();
    vga_clear();
    ksh_reset_session();
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    if (want_gui != 0 && ramfs_find((u8*)"/bin/kwm", 8) >= 0) {
        if (sys_is_installed()) {
            if (kdm_run()) { kwm_run(1280, 720); }
        } else {
            kwm_run(1280, 720);
        }
    }
    ksh_banner();
    ksh_sessions(KSH_MAX_SESSIONS);
    cmd_poweroff();
}
