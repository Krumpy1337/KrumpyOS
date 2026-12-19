static u64 pit_ticks;
static u64 arm64_t0;
static u64 arm64_freq_100;
static int vga_attr;
static u8 kbd_ring[64];
static int kbd_head;
static int kbd_tail;
static int mouse_x;
static int mouse_y;
static int mouse_btns;
static int mouse_wheel;
static int mouse_dirty;
static int mouse_speed;
static int mouse_tap_en;
static int mouse_tap_pulse;
static int mouse_ready;
static int vmmouse_active;
static int vmmouse_seen;
static int mouse_tap_active;
static u64 mouse_tap_t0;
static int mouse_tap_dist;
static int ata_present;
static u64 ata_sectors;
align(16) static u8 r3_enter_code[16];
align(16) static u8 r3_leave_code[16];

u64 arch_bootinfo_addr() { return (u64)0x50000000; }
u64 arch_backbuf_addr() { return (u64)0x52000000; }
u64 arch_ram_base() { return (u64)0x54000000; }
char* arch_name() { return "aarch64"; }
char* arch_version_line() { return "kOS 0.2.0 (kcore aarch64)\n"; }

void arch_gdt_syscall_init() {
    pit_ticks = (u64)0;
    arm64_t0 = rdtsc();
    vga_attr = 0x0F;
    kbd_head = 0;
    kbd_tail = 0;
    let freq = read_cntfrq();
    if (freq < (u64)100) { freq = (u64)62500000; }
    arm64_freq_100 = freq / (u64)100;
    r3_enter_code[0] = (u8)0xC0; r3_enter_code[1] = (u8)0x03;
    r3_enter_code[2] = (u8)0x5F; r3_enter_code[3] = (u8)0xD6;
    r3_leave_code[0] = (u8)0xC0; r3_leave_code[1] = (u8)0x03;
    r3_leave_code[2] = (u8)0x5F; r3_leave_code[3] = (u8)0xD6;
}

void arch_irq_init() {
    assert(arm64_freq_100 > (u64)0);
}

void arch_tick_poll() {
    if (arm64_freq_100 == (u64)0) { return; }
    let now = rdtsc();
    if (now >= arm64_t0) {
        pit_ticks = (now - arm64_t0) / arm64_freq_100;
    }
}

u8 kbd_ring_pop() {
    arch_tick_poll();
    if (kbd_tail == kbd_head) { return (u8)0; }
    let ch = kbd_ring[kbd_tail];
    kbd_tail = (kbd_tail + 1) & 63;
    return ch;
}

int vga_ansi_swap(int c) {
    let c3 = c & 7;
    if (c3 == 1) { return 4; }
    if (c3 == 3) { return 6; }
    if (c3 == 4) { return 1; }
    if (c3 == 6) { return 3; }
    return c3;
}

void vga_set_color(int attr) {
    assert(attr >= 0);
    vga_attr = attr;
}

void vga_update_cursor() {
}

void vga_clear() {
    if (fb_active != 0) { fb_clear(); }
}

void vga_putc(u8 ch) {
    if (fb_active != 0) { fb_putc(ch); }
}

void mouse_init() {
    mouse_x = 400;
    mouse_y = 300;
    mouse_btns = 0;
    mouse_wheel = 0;
    mouse_dirty = 0;
    mouse_speed = 2;
    mouse_tap_en = 1;
    mouse_tap_pulse = 0;
    mouse_ready = 0;
    vmmouse_active = 0;
    vmmouse_seen = 0;
    mouse_tap_active = 0;
    mouse_tap_t0 = (u64)0;
    mouse_tap_dist = 0;
}

void mouse_tap_tick() {
    arch_tick_poll();
    if (mouse_tap_active != 0 && pit_ticks - mouse_tap_t0 >= (u64)12) {
        mouse_tap_active = 0;
        if (mouse_tap_dist <= 4) { mouse_tap_pulse = 1; }
    }
}

void vmmouse_poll() {
    arch_tick_poll();
}

bool ata_probe() { return false; }
bool ata_read_sector(int lba, u8* buf) {
    assert(lba >= 0 && (u64)buf != (u64)0);
    return false;
}
bool ata_write_sector(int lba, u8* buf) {
    assert(lba >= 0 && (u64)buf != (u64)0);
    return false;
}

void arch_poweroff() {
    (void)psci_call((u64)0x84000008, (u64)0, (u64)0, (u64)0);
    wfi();
}

void arch_reboot() {
    (void)psci_call((u64)0x84000009, (u64)0, (u64)0, (u64)0);
    wfi();
}

void arch_print_cpu() {
    con_puts("aarch64 midr=");
    con_put_hex((u64)cpuid_eax((u32)0));
    con_putc((u8)10);
}
