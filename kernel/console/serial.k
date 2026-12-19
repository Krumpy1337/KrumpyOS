const COM1_PORT = 0x3F8;
const COM1_LSR = 0x3FD;
const COM1_SCR = 0x3FF;

static int serial_present;

void k_warn_limit(char* what) {
    print("k_limit: ");
    print(what);
    print("\n");
}

void serial_init() {
    serial_present = 0;
    outb((u16)COM1_SCR, (u8)0xA5);
    if (inb((u16)COM1_SCR) != (u8)0xA5) {
        return;
    }
    if (inb((u16)COM1_LSR) == (u8)0xFF) {
        return;
    }
    outb((u16)(COM1_PORT + 1), (u8)0x00);
    outb((u16)(COM1_PORT + 3), (u8)0x80);
    outb((u16)(COM1_PORT + 0), (u8)0x03);
    outb((u16)(COM1_PORT + 1), (u8)0x00);
    outb((u16)(COM1_PORT + 3), (u8)0x03);
    outb((u16)(COM1_PORT + 2), (u8)0xC7);
    outb((u16)(COM1_PORT + 4), (u8)0x0B);
    serial_present = 1;
}

void serial_putc(u8 ch) {
    if (serial_present == 0) { return; }
    let steps = 0;
    while (steps < limit_serial_spin()) {
        steps += 1;
        if (((int)inb((u16)COM1_LSR) & 0x20) != 0) {
            outb((u16)COM1_PORT, ch);
            return;
        }
        pause();
    }
    outb((u16)COM1_PORT, ch);
}

bool serial_has_byte() {
    if (serial_present == 0) { return false; }
    let lsr = (int)inb((u16)COM1_LSR);
    if (lsr == 0xFF) { return false; }
    return (lsr & 0x01) != 0;
}

u8 serial_getc_now() {
    return inb((u16)COM1_PORT);
}
