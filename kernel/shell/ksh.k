static u8 ksh_line[128];
static u8 ksh_edit_line[128];
static u8 ksh_bin_path[64];

void ksh_print_prompt() {
    con_put_buf(sys_user, sys_ulen);
    con_putc((u8)64);
    con_put_buf(sys_host, sys_hlen);
    con_putc((u8)58);
    if (vfs_cwd_len == 0) { con_putc((u8)47); }
    else { con_put_buf(vfs_cwd, vfs_cwd_len); }
    con_puts("# ");
}

bool ksh_exec_coreutils(u8* line, int len) {
    if (buf_starts_with(line, len, "touch ")) { cmd_touch((u8*)((int)line + 6), len - 6); return true; }
    if (buf_starts_with(line, len, "cp ")) { cmd_cp((u8*)((int)line + 3), len - 3); return true; }
    if (buf_starts_with(line, len, "mv ")) { cmd_mv((u8*)((int)line + 3), len - 3); return true; }
    if (buf_starts_with(line, len, "wc ")) { cmd_wc((u8*)((int)line + 3), len - 3); return true; }
    if (buf_starts_with(line, len, "head ")) { cmd_head((u8*)((int)line + 5), len - 5); return true; }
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
    if (buf_eq(line, len, "env")) { cmd_env(); return true; }
    if (buf_starts_with(line, len, "beep ")) { cmd_beep((u8*)((int)line + 5), len - 5); return true; }
    if (buf_eq(line, len, "beep")) { cmd_beep(line, 0); return true; }
    if (buf_eq(line, len, "date")) { cmd_date(); return true; }
    if (buf_eq(line, len, "cal")) { cmd_cal(); return true; }
    if (buf_eq(line, len, "echo")) { con_putc((u8)10); return true; }
    if (buf_eq(line, len, "df")) { cmd_df(); return true; }
    if (buf_eq(line, len, "free")) { cmd_free(); return true; }
    return false;
}

bool ksh_exec_prefix_net(u8* line, int len) {
    if (buf_starts_with(line, len, "curl ")) { cmd_curl((u8*)((int)line + 5), len - 5); return true; }
    if (buf_starts_with(line, len, "mkdir ")) { vfs_mkdir((u8*)((int)line + 6), len - 6); return true; }
    if (buf_starts_with(line, len, "cd ")) { vfs_cd((u8*)((int)line + 3), len - 3); return true; }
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
    return ksh_exec_coreutils(line, len);
}

bool ksh_exec_prefix(u8* line, int len) {
    assert(len >= 0);
    if (buf_starts_with(line, len, "echo ")) {
        con_put_buf((u8*)((int)line + 5), len - 5);
        con_putc((u8)10);
        return true;
    }
    if (buf_starts_with(line, len, "cat ")) { vfs_cat((u8*)((int)line + 4), len - 4); return true; }
    if (buf_starts_with(line, len, "write ")) { cmd_write_file((u8*)((int)line + 6), len - 6); return true; }
    if (buf_starts_with(line, len, "ked ")) { cmd_kvi((u8*)((int)line + 4), len - 4); return true; }
    if (buf_eq(line, len, "ked")) { cmd_kvi((u8*)"untitled.k", 10); return true; }
    if (buf_starts_with(line, len, "rm ")) { vfs_rm((u8*)((int)line + 3), len - 3); return true; }
    if (buf_starts_with(line, len, "k ")) { cmd_k_tool((u8*)((int)line + 2), len - 2); return true; }
    if (buf_starts_with(line, len, "kc ")) { cmd_kc((u8*)((int)line + 3), len - 3); return true; }
    if (buf_eq(line, len, "kc")) { cmd_kc(line, 0); return true; }
    return ksh_exec_prefix_net(line, len);
}

bool ksh_try_path_exec(u8* line, int len) {
    let id = ramfs_find(line, len);
    if (id < 0 && len < 50) {
        buf_copy(ksh_bin_path, (u8*)"/bin/", 5);
        buf_copy((u8*)((int)ksh_bin_path + 5), line, len);
        id = ramfs_find(ksh_bin_path, 5 + len);
    }
    if (id < 0) { return false; }
    if (!kperm_can_exec(id)) { return true; }
    let data = ramfs_slot_ptr(id);
    if (!elf_validate(data, ramfs_dlen[id])) { return false; }
    let rc = elf_load_and_run(ramfs_name_ptr(id), ramfs_nlen[id], data, ramfs_dlen[id]);
    assert(rc >= -999999);
    return true;
}

bool ksh_exec_builtin(u8* line, int len) {
    if (len == 0) { return false; }
    if (buf_eq(line, len, "help")) { cmd_help(); return false; }
    if (buf_eq(line, len, "whoami")) { con_put_buf(sys_user, sys_ulen); con_putc((u8)10); return false; }
    if (buf_eq(line, len, "hostname")) { con_put_buf(sys_host, sys_hlen); con_putc((u8)10); return false; }
    if (buf_eq(line, len, "kinstall")) { cmd_kinstall(); return false; }
    if (buf_eq(line, len, "pwd")) { con_put_buf(vfs_cwd, vfs_cwd_len); con_putc((u8)10); return false; }
    if (buf_eq(line, len, "ls")) { vfs_ls(); return false; }
    if (buf_eq(line, len, "clear")) { cmd_clear(); return false; }
    if (buf_eq(line, len, "kfetch") || buf_eq(line, len, "neofetch") || buf_eq(line, len, "fastfetch")) { cmd_kfetch(); return false; }
    if (buf_eq(line, len, "ps")) { cmd_ps(); return false; }
    if (buf_eq(line, len, "elftest")) { cmd_elftest(); return false; }
    if (buf_eq(line, len, "lspci")) { cmd_lspci(); return false; }
    if (buf_eq(line, len, "ifconfig")) { cmd_ifconfig(); return false; }
    if (buf_eq(line, len, "dhcp")) { cmd_dhcp(); return false; }
    if (buf_eq(line, len, "ping")) { cmd_ping_ip(line, 0); return false; }
    if (buf_eq(line, len, "res")) { cmd_res(line, 0); return false; }
    if (buf_eq(line, len, "scale")) { cmd_scale(line, 0); return false; }
    if (buf_eq(line, len, "mem")) { cmd_mem(); return false; }
    if (buf_eq(line, len, "uptime")) { cmd_uptime(); return false; }
    if (buf_eq(line, len, "cpuinfo")) { cmd_cpuinfo(); return false; }
    if (buf_eq(line, len, "reboot")) { cmd_reboot(); return true; }
    if (buf_eq(line, len, "poweroff") || buf_eq(line, len, "exit")) { cmd_poweroff(); return true; }
    if (ksh_exec_prefix(line, len)) { return false; }
    if (ksh_try_path_exec(line, len)) { return false; }
    con_puts("ksh: command not found: ");
    con_put_buf(line, len);
    con_putc((u8)10);
    return false;
}

int ksh_find_redir(u8* line, int len) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i + 2 >= len) { return -1; }
        if (line[i] == (u8)32 && line[i + 1] == (u8)62 && line[i + 2] == (u8)32) { return i; }
        i = i + 1;
    }
    k_warn_limit("ksh_find_redir");
    return -1;
}

bool ksh_exec_one(u8* line, int len) {
    let s = 0;
    let e = len;
    if (s < e && line[s] == (u8)32) { s = s + 1; }
    if (e > s && line[e - 1] == (u8)32) { e = e - 1; }
    let nlen = e - s;
    if (nlen <= 0) { return false; }
    let sub = (u8*)((int)line + s);
    let rpos = ksh_find_redir(sub, nlen);
    if (rpos < 0) {
        if (buf_eq(sub, nlen, "kwm")) { cmd_kwm(sub, 0); return false; }
        if (buf_starts_with(sub, nlen, "kwm ")) { cmd_kwm((u8*)((int)sub + 4), nlen - 4); return false; }
        if (buf_starts_with(sub, nlen, "sudo ")) {
            let su = sys_uid;
            sys_uid = 0;
            let q = ksh_exec_builtin((u8*)((int)sub + 5), nlen - 5);
            sys_uid = su;
            return q;
        }
        return ksh_exec_builtin(sub, nlen);
    }
    let fpath = (u8*)((int)sub + rpos + 3);
    let flen = nlen - rpos - 3;
    let rlen = vfs_resolve_path(fpath, flen, vfs_tmp_path);
    let slot = ramfs_alloc_slot(vfs_tmp_path, rlen);
    if (slot < 0) { con_puts("redir: filesystem full\n"); return false; }
    ramfs_dlen[slot] = 0;
    con_redir_slot = slot;
    let quit = ksh_exec_builtin(sub, rpos);
    con_redir_slot = -1;
    kfs_sync_slot(slot);
    return quit;
}

bool ksh_exec_line(u8* line, int len) {
    if (len <= 0) { return false; }
    ksh_hist_add(line, len);
    let start = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= len) {
            return ksh_exec_one((u8*)((int)line + start), len - start);
        }
        if (line[i] == (u8)59) {
            if (ksh_exec_one((u8*)((int)line + start), i - start)) { return true; }
            start = i + 1;
        }
        i = i + 1;
    }
    k_warn_limit("ksh_exec_line");
    return false;
}

void ksh_banner() {
    con_puts("kOS 0.2.0 (kcore x86_64)\n\n");
}

void ksh_run() {
    let done = false;
    let steps = 0;
    while (steps < limit_shell_cmds()) {
        steps = steps + 1;
        if (done) { return; }
        ksh_print_prompt();
        let len = ksh_read_line(ksh_line);
        done = ksh_exec_line(ksh_line, len);
    }
    k_warn_limit("ksh_run");
}

void kmain() {
    cli();
    con_redir_slot = -1;
    con_kterm_capture = 0;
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
    if (want_gui != 0 && ramfs_find((u8*)"/bin/kwm", 8) >= 0) {
        if (sys_is_installed()) {
            if (kdm_run()) { kwm_run(1280, 720); }
        } else {
            kwm_run(1280, 720);
        }
    }
    ksh_banner();
    ksh_run();
    cmd_poweroff();
}
