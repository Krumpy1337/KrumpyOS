const PL011_DR = 0x09000000;
const PL011_FR = 0x09000018;
const PL011_CR = 0x09000030;

static int serial_present;

void k_warn_limit(char* what) {
    print("k_limit: ");
    print(what);
    print("\n");
}

void serial_init() {
    mmio_write32((u64)PL011_CR, (u32)0x0301);
    serial_present = 1;
}

void serial_putc(u8 ch) {
    if (serial_present == 0) { return; }
    for (_ in 0..limit_serial_spin()) {
        if ((mmio_read32((u64)PL011_FR) & (u32)0x20) == (u32)0) {
            mmio_write32((u64)PL011_DR, (u32)ch);
            return;
        }
        pause();
    }
    mmio_write32((u64)PL011_DR, (u32)ch);
}

bool serial_has_byte() {
    arch_tick_poll();
    if (serial_present == 0) { return false; }
    return (mmio_read32((u64)PL011_FR) & (u32)0x10) == (u32)0;
}

u8 serial_getc_now() {
    if (serial_has_byte() == false) { return (u8)0; }
    return (u8)(mmio_read32((u64)PL011_DR) & (u32)0xFF);
}
