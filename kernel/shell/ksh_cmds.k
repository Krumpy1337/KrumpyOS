const QEMU_EXIT_PORT = 0xF4;

void cmd_help() {
    assert(con_redir_slot >= -1 && con_redir_slot < RAMFS_MAX_FILES);
    assert(con_redir_slot == -1 || ramfs_used[con_redir_slot] != 0);
    vga_set_color(11); con_puts("Files:   "); vga_set_color(15);
    con_puts("ls [-al] cd pwd mkdir [-p] rmdir rm [-rf] touch cp mv cat stat find\n");
    con_puts("         head tail wc grep basename dirname tree write ked hexdump chmod\n");
    vga_set_color(13); con_puts("System:  "); vga_set_color(15);
    con_puts("kfetch htop ps df free mem uptime cpuinfo lspci uname whoami id su sudo date\n");
    vga_set_color(12); con_puts("Shell:   "); vga_set_color(15);
    con_puts("echo [-n] env export unset true false history which clear exit\n");
    vga_set_color(10); con_puts("Network: "); vga_set_color(15);
    con_puts("ifconfig dhcp ping curl kpkg (repo|update|upgrade|list|install|remove)\n");
    vga_set_color(14); con_puts("Apps:    "); vga_set_color(15);
    con_puts("calc cal beep hostname k (run|lex) kc exec elftest kinstall ksvc\n");
    vga_set_color(11); con_puts("Power:   "); vga_set_color(15);
    con_puts("kwm [1080p|1024] res scale poweroff shutdown [-h|-r now] reboot\n");
}

void cmd_uname() {
    kfetch_print_file_line("/etc/version", "kOS");
}

void cmd_cpuinfo() {
    con_puts("cpuid max leaf : ");
    con_put_u64((u64)cpuid_eax((u32)0));
    con_puts("\ncr0            : ");
    con_put_hex(read_cr0());
    con_puts("\nrsp            : ");
    con_put_hex(read_rsp());
    con_putc((u8)10);
}

void cmd_uptime() {
    arch_tick_poll();
    con_puts("pit ticks  : ");
    con_put_u64(pit_ticks);
    con_puts(" (");
    con_put_u64(pit_ticks / (u64)100);
    con_puts(" s @ 100Hz)\ntsc cycles : ");
    con_put_u64(rdtsc());
    con_putc((u8)10);
}

void cmd_mem() {
    con_puts("pmm total : 1048576 KiB (1 GiB, 262144 frames)\n");
    con_puts("pmm used  : ");
    con_put_u64((u64)(pmm_used_frames * 4));
    con_puts(" KiB\npmm free  : ");
    con_put_u64((u64)(pmm_free_frames() * 4));
    con_puts(" KiB\nvmm cr3   : ");
    con_put_hex(read_cr3());
    con_putc((u8)10);
    let f = pmm_alloc_frame();
    assert(f != (u64)0);
    let test_va = (u64)0x40000000;
    if (arch_ram_base() != (u64)0) { test_va = f; }
    assert(vmm_map_4k(test_va, f, (u64)PTE_WRITE));
    let ptr = (volatile u64*)test_va;
    ptr[0] = (u64)0xCAFEBABE12345678;
    assert(ptr[0] == (u64)0xCAFEBABE12345678);
    pmm_free_frame(f);
    con_puts("vmm 4k map test: ok (0x40000000 -> ");
    con_put_hex(f);
    con_puts(")\n");
}

void cmd_clear() {
    assert(con_redir_slot >= -1 && con_redir_slot < RAMFS_MAX_FILES);
    assert(con_redir_slot == -1 || ramfs_used[con_redir_slot] != 0);
    if (con_redir_slot >= 0) { return; }
    if (con_on_pty()) {
        con_putc((u8)27); con_puts("[2J");
        con_putc((u8)27); con_puts("[H");
        return;
    }
    vga_clear();
    serial_putc((u8)27);
    serial_putc((u8)91);
    serial_putc((u8)50);
    serial_putc((u8)74);
}

void cmd_reboot() {
    con_puts("rebooting...\n");
    arch_reboot();
}

void cmd_write_file(u8* name, int nlen) {
    assert(nlen >= 0 && nlen <= limit_line_bytes());
    assert(con_redir_slot >= -1 && con_redir_slot < RAMFS_MAX_FILES);
    if (con_redir_slot >= 0) { con_puts("write: cannot redirect an interactive command\n"); return; }
    if (nlen == 0) { con_puts("usage: write <file>\n"); return; }
    let id = sh_create_file("write", name, nlen);
    if (id < 0) { return; }
    con_puts("writing ");
    con_put_buf(name, nlen);
    con_puts(" (enter '.' on a blank line to save)\n");
    let dst = ramfs_slot_ptr(id);
    let total = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (total >= 1900) {
            ramfs_dlen[id] = total;
            return;
        }
        con_puts("> ");
        let llen = ksh_read_line(ksh_edit_line);
        if (llen == 1 && ksh_edit_line[0] == (u8)46) {
            ramfs_dlen[id] = total;
            kfs_sync_slot(id);
            con_puts("saved ");
            con_put_buf(name, nlen);
            con_puts(" (");
            con_put_u64((u64)total);
            con_puts(" B)\n");
            return;
        }
        buf_copy((u8*)((int)dst + total), ksh_edit_line, llen);
        dst[total + llen] = (u8)10;
        total = total + llen + 1;
    }
    k_warn_limit("cmd_write_file");
    ramfs_dlen[id] = total;
}

void cmd_k_tool(u8* args, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    let mode = 0;
    if (buf_starts_with(args, len, "run ")) { mode = 1; }
    if (buf_starts_with(args, len, "lex ")) { mode = 2; }
    if (mode == 0) { con_puts("usage: k run <file.k> | k lex <file.k>\n"); return; }
    let id = sh_open_file("k", "", (u8*)((int)args + 4), len - 4);
    if (id < 0) { return; }
    if (mode == 1) { k_cmd_run(ramfs_slot_ptr(id), ramfs_dlen[id]); }
    else { k_cmd_lex(ramfs_slot_ptr(id), ramfs_dlen[id]); }
}

void cmd_poweroff() {
    con_puts("halted.\n");
    arch_poweroff();
}
