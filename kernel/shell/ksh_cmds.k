const QEMU_EXIT_PORT = 0xF4;

void cmd_help() {
    vga_set_color(11, 0); con_puts("Files:   "); vga_set_color(15, 0);
    con_puts("ls tree pwd cd mkdir cat touch write ked rm cp mv wc head grep hexdump chmod\n");
    vga_set_color(13, 0); con_puts("System:  "); vga_set_color(15, 0);
    con_puts("kfetch htop ps df free mem uptime cpuinfo lspci uname env whoami id su sudo hostname date\n");
    vga_set_color(10, 0); con_puts("Network: "); vga_set_color(15, 0);
    con_puts("ifconfig dhcp ping curl kpkg (repo|update|upgrade|list|install|remove)\n");
    vga_set_color(14, 0); con_puts("Apps:    "); vga_set_color(15, 0);
    con_puts("echo calc cal beep history which k (run|lex) kc exec elftest kinstall ksvc\n");
    vga_set_color(11, 0); con_puts("Desktop: "); vga_set_color(15, 0);
    con_puts("kwm [1080p|1024] res scale clear reboot poweroff\n");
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
