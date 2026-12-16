void kboot_draw_menu(int secs_left) {
    vga_clear();
    con_puts("kboot 0.1.0 (x86_64)\n");
    con_puts("==========================================\n\n");
    con_puts("  > [1] kcore 0.1.0 (Text Mode - ksh)\n");
    if (ksvc_is_enabled("kwm")) {
        con_puts("        display service: kwm (enabled)\n");
    } else {
        con_puts("        display service: none (live/text)\n");
    }
    con_puts("\nPress Enter to boot now (auto-boot in ");
    con_put_u64((u64)secs_left);
    con_puts("s)...\n");
}

u8 kboot_poll_key() {
    if (serial_has_byte()) {
        let b = serial_getc_now();
        if (b == (u8)13) { return (u8)10; }
        if (b == (u8)27) { return con_decode_serial_esc(); }
        return b;
    }
    return kbd_ring_pop();
}

void kboot_wait_banner() {
    let t0 = pit_ticks;
    let last_sec = 5;
    kboot_draw_menu(5);
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps = steps + 1;
        if ((int)((pit_ticks - t0) / (u64)100) >= 5) { return; }
        let rem = 5 - (int)((pit_ticks - t0) / (u64)100);
        if (rem != last_sec) {
            last_sec = rem;
            kboot_draw_menu(rem);
        }
        let ch = kboot_poll_key();
        if (ch == (u8)10 || ch == (u8)49 || ch == (u8)32) { return; }
        pause();
    }
    k_warn_limit("kboot_wait");
}

bool ksvc_is_enabled(char* svc) {
    let id = ramfs_find((u8*)"/etc/services", 13);
    if (id < 0 || ramfs_dlen[id] <= 0) { return false; }
    let slen = cstr_len(svc);
    return cu_line_has(ramfs_slot_ptr(id), ramfs_dlen[id], (u8*)svc, slen);
}

void cmd_ksvc(u8* args, int len) {
    if (buf_eq(args, len, "status") || len == 0) {
        con_puts("services (/etc/services):\n");
        if (ksvc_is_enabled("kwm")) { con_puts("  kwm   enabled (auto-start desktop)\n"); }
        else { con_puts("  kwm   disabled (boot to text ksh)\n"); }
        return;
    }
    if (buf_eq(args, len, "enable kwm")) {
        if (ramfs_find((u8*)"/bin/kwm", 8) < 0) {
            con_puts("ksvc: kwm is not installed (run: kpkg install kwm)\n");
            return;
        }
        kpkg_save_file((u8*)"/etc/services", 13, (u8*)"kwm\n", 4);
        con_puts("ksvc: enabled kwm display manager on boot\n");
        return;
    }
    if (buf_eq(args, len, "disable kwm")) {
        kpkg_save_file((u8*)"/etc/services", 13, (u8*)"\n", 1);
        con_puts("ksvc: disabled kwm (boot to text ksh)\n");
        return;
    }
    con_puts("usage: ksvc status | ksvc enable kwm | ksvc disable kwm\n");
}

void cmd_kwm(u8* args, int len) {
    if (ramfs_find((u8*)"/bin/kwm", 8) < 0) {
        con_puts("kwm: not installed. Run:\n  kpkg install kwm\n  kpkg install kterm\n");
        return;
    }
    if (buf_eq(args, len, "1080p") || buf_eq(args, len, "1920x1080")) {
        kwm_run(1920, 1080);
        return;
    }
    if (buf_eq(args, len, "1024")) {
        kwm_run(1024, 768);
        return;
    }
    kwm_run(1280, 720);
}
