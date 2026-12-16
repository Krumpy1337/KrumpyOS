const QEMU_EXIT_PORT = 0xF4;

void cmd_help() {
    con_puts("commands:\n");
    con_puts("  help          show commands\n");
    con_puts("  uname         kernel info\n");
    con_puts("  whoami        current user\n");
    con_puts("  hostname      system hostname\n");
    con_puts("  pwd           working directory\n");
    con_puts("  ls            list files\n");
    con_puts("  mkdir <dir>   create directory\n");
    con_puts("  cd <dir>      change directory\n");
    con_puts("  exec <elf>    execute ELF64 from disk\n");
    con_puts("  curl <host>   HTTP GET over TCP/DNS\n");
    con_puts("  cat <file>    print file\n");
    con_puts("  write <file>  write file (end with '.')\n");
    con_puts("  ked <file>    edit file\n");
    con_puts("  rm <file>     remove file\n");
    con_puts("  touch <file>  create empty file\n");
    con_puts("  cp <s > <d>   copy file\n");
    con_puts("  mv <s> <d>    rename/move file\n");
    con_puts("  wc <file>     lines/words/bytes count\n");
    con_puts("  head <file>   first 10 lines of file\n");
    con_puts("  grep <p> <f>  search lines in file\n");
    con_puts("  df / free     disk & RAM usage\n");
    con_puts("  su <user>     switch user\n");
    con_puts("  k run <file>  run K source\n");
    con_puts("  k lex <file>  tokenize K source\n");
    con_puts("  kpkg <cmd>    package manager (list|install|remove)\n");
    con_puts("  kinstall      install kcore base system to ATA disk\n");
    con_puts("  echo <text>   print text\n");
    con_puts("  clear         clear screen\n");
    con_puts("  kfetch        system info\n");
    con_puts("  ps            list processes\n");
    con_puts("  elftest       load & run ELF64 binary\n");
    con_puts("  lspci         list PCI devices\n");
    con_puts("  ifconfig      network interface status\n");
    con_puts("  dhcp          acquire IPv4 lease via DHCP\n");
    con_puts("  ping [ip]     ICMP ping gateway or IP\n");
    con_puts("  res [mode]    change display resolution\n");
    con_puts("  scale <1|2|3> change framebuffer font scaling\n");
    con_puts("  mem           memory & paging status\n");
    con_puts("  uptime        pit ticks & tsc cycles\n");
    con_puts("  cpuinfo       cpuid, cr0, rsp\n");
    con_puts("  reboot        reset machine\n");
    con_puts("  poweroff      halt system\n");
}

void cmd_uname() {
    con_puts("kcore 0.1.0 x86_64\n");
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
    con_puts("pit ticks  : ");
    con_put_u64(pit_ticks);
    con_puts(" (");
    con_put_u64(pit_ticks / (u64)100);
    con_puts(" s @ 100Hz)\ntsc cycles : ");
    con_put_u64(rdtsc());
    con_putc((u8)10);
}

void cmd_mem() {
    con_puts("pmm total : 262144 KiB (256 MiB, 65536 frames)\n");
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
    vga_clear();
    serial_putc((u8)27);
    serial_putc((u8)91);
    serial_putc((u8)50);
    serial_putc((u8)74);
}

void cmd_reboot() {
    con_puts("rebooting...\n");
    outb((u16)0x64, (u8)0xFE);
    hlt();
}

void cmd_write_file(u8* name, int nlen) {
    let id = ramfs_alloc_slot(name, nlen);
    if (id < 0) {
        con_puts("write: filesystem full\n");
        return;
    }
    con_puts("writing ");
    con_put_buf(name, nlen);
    con_puts(" (enter '.' on a blank line to save)\n");
    let dst = ramfs_slot_ptr(id);
    let total = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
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
    if (buf_starts_with(args, len, "run ")) {
        let fn = (u8*)((int)args + 4);
        let flen = len - 4;
        let id = ramfs_find(fn, flen);
        if (id < 0) {
            con_puts("k: file not found: ");
            con_put_buf(fn, flen);
            con_putc((u8)10);
            return;
        }
        k_cmd_run(ramfs_slot_ptr(id), ramfs_dlen[id]);
        return;
    }
    if (buf_starts_with(args, len, "lex ")) {
        let fn = (u8*)((int)args + 4);
        let flen = len - 4;
        let id = ramfs_find(fn, flen);
        if (id < 0) {
            con_puts("k: file not found: ");
            con_put_buf(fn, flen);
            con_putc((u8)10);
            return;
        }
        k_cmd_lex(ramfs_slot_ptr(id), ramfs_dlen[id]);
        return;
    }
    con_puts("usage: k run <file.k> | k lex <file.k>\n");
}

void cmd_poweroff() {
    con_puts("halted.\n");
    outb((u16)QEMU_EXIT_PORT, (u8)0x10);
    cli();
    hlt();
}
