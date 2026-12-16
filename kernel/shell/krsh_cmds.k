const QEMU_EXIT_PORT = 0xF4;

void cmd_help() {
    con_puts("krsh (Krumpy Shell) built-in commands:\n");
    con_puts("  help          Show this help message\n");
    con_puts("  uname         Print kernel and architecture info\n");
    con_puts("  whoami        Print current user\n");
    con_puts("  hostname      Print system hostname\n");
    con_puts("  pwd           Print working directory\n");
    con_puts("  ls            List root filesystem entries\n");
    con_puts("  cat <file>    Display file contents\n");
    con_puts("  echo <text>   Print text to console\n");
    con_puts("  clear         Clear screen\n");
    con_puts("  uptime        Print CPU cycle counter (rdtsc)\n");
    con_puts("  cpuinfo       Print CPUID, CR0, and RSP\n");
    con_puts("  reboot        Reset machine via 8042 controller\n");
    con_puts("  poweroff      Halt kernel cleanly\n");
}

void cmd_uname() {
    con_puts("KrumpyOS 0.1.0 x86_64 krsh (pure-K NASA Power-of-10 kernel)\n");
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
    con_puts("tsc cycles: ");
    con_put_u64(rdtsc());
    con_putc((u8)10);
}

void cmd_clear() {
    vga_clear();
    serial_putc((u8)27);
    serial_putc((u8)91);
    serial_putc((u8)50);
    serial_putc((u8)74);
}

void cmd_reboot() {
    con_puts("Rebooting KrumpyOS...\n");
    outb((u16)0x64, (u8)0xFE);
    hlt();
}

void cmd_poweroff() {
    con_puts("KrumpyOS halted.\n");
    outb((u16)QEMU_EXIT_PORT, (u8)0x10);
    cli();
    hlt();
}
