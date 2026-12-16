static u8 ksh_line[128];
static u8 ksh_edit_line[128];

bool ksh_exec_prefix_net(u8* line, int len) {
    if (buf_starts_with(line, len, "curl ")) {
        cmd_curl((u8*)((int)line + 5), len - 5);
        return true;
    }
    if (buf_starts_with(line, len, "mkdir ")) {
        vfs_mkdir((u8*)((int)line + 6), len - 6);
        return true;
    }
    if (buf_starts_with(line, len, "cd ")) {
        vfs_cd((u8*)((int)line + 3), len - 3);
        return true;
    }
    if (buf_starts_with(line, len, "exec ")) {
        cmd_exec_file((u8*)((int)line + 5), len - 5);
        return true;
    }
    if (buf_starts_with(line, len, "ping ")) {
        cmd_ping_ip((u8*)((int)line + 5), len - 5);
        return true;
    }
    if (buf_starts_with(line, len, "res ")) {
        cmd_res((u8*)((int)line + 4), len - 4);
        return true;
    }
    if (buf_starts_with(line, len, "scale ")) {
        cmd_scale((u8*)((int)line + 6), len - 6);
        return true;
    }
    if (buf_starts_with(line, len, "kpkg ")) {
        cmd_kpkg((u8*)((int)line + 5), len - 5);
        return true;
    }
    if (buf_eq(line, len, "kpkg")) { kpkg_list(); return true; }
    if (buf_eq(line, len, "k")) { con_puts("usage: k run <file.k> | k lex <file.k>\n"); return true; }
    if (buf_starts_with(line, len, "uname")) { cmd_uname(); return true; }
    return false;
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
    return ksh_exec_prefix_net(line, len);
}

bool ksh_exec_line(u8* line, int len) {
    if (len == 0) { return false; }
    if (buf_eq(line, len, "help")) { cmd_help(); return false; }
    if (buf_eq(line, len, "whoami")) { con_put_buf(sys_user, sys_ulen); con_putc((u8)10); return false; }
    if (buf_eq(line, len, "hostname")) { con_put_buf(sys_host, sys_hlen); con_putc((u8)10); return false; }
    if (buf_eq(line, len, "kinstall")) { cmd_kinstall(); return false; }
    if (buf_eq(line, len, "pwd")) {
        if (vfs_cwd_len == 0) { con_puts("/\n"); }
        else { con_put_buf(vfs_cwd, vfs_cwd_len); con_putc((u8)10); }
        return false;
    }
    if (buf_eq(line, len, "ls")) { vfs_ls(); return false; }
    if (buf_eq(line, len, "clear")) { vga_clear(); return false; }
    if (buf_eq(line, len, "kfetch")) { cmd_kfetch(); return false; }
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
    if (buf_eq(line, len, "poweroff") || buf_eq(line, len, "exit")) {
        cmd_poweroff();
        return true;
    }
    if (ksh_exec_prefix(line, len)) { return false; }
    con_puts("ksh: command not found: ");
    con_put_buf(line, len);
    con_putc((u8)10);
    return false;
}

void ksh_banner() {
    con_puts("kcore 0.1.0 (x86_64)\n\n");
}

void ksh_run() {
    let done = false;
    let steps = 0;
    while (steps < limit_shell_cmds()) {
        steps = steps + 1;
        if (done) {
            return;
        }
        con_put_buf(sys_user, sys_ulen);
        con_putc((u8)64);
        con_put_buf(sys_host, sys_hlen);
        con_puts(":/# ");
        let len = ksh_read_line(ksh_line);
        done = ksh_exec_line(ksh_line, len);
    }
    k_warn_limit("ksh_run");
}

void kmain() {
    cli();
    serial_init();
    vga_clear();
    pmm_init();
    vmm_init();
    arch_gdt_syscall_init();
    arch_irq_init();
    net_set_defaults();
    if (vnet_init()) {
        let got = net_dhcp_acquire();
    }
    kfs_init();
    sys_load_identity();
    proc_init();
    sti();
    ksh_banner();
    ksh_run();
    cmd_poweroff();
}
