static int mouse_x;
static int mouse_y;
static int mouse_btns;
static int mouse_dirty;
static int mouse_ready;
static int mouse_cycle;
static int mouse_p0;
static int mouse_p1;

void mouse_wait_write() {
    let steps = 0;
    while (steps < limit_serial_spin()) {
        steps = steps + 1;
        if (((int)inb((u16)0x64) & 2) == 0) { return; }
        pause();
    }
    k_warn_limit("mouse_wait_w");
}

void mouse_wait_read() {
    let steps = 0;
    while (steps < limit_serial_spin()) {
        steps = steps + 1;
        if (((int)inb((u16)0x64) & 1) != 0) { return; }
        pause();
    }
    k_warn_limit("mouse_wait_r");
}

void mouse_write(u8 val) {
    mouse_wait_write();
    outb((u16)0x64, (u8)0xD4);
    mouse_wait_write();
    outb((u16)0x60, val);
}

u8 mouse_read() {
    mouse_wait_read();
    return inb((u16)0x60);
}

void mouse_drain() {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (((int)inb((u16)0x64) & 1) == 0) { return; }
        let d = inb((u16)0x60);
        assert(d >= (u8)0);
        i = i + 1;
    }
    k_warn_limit("mouse_drain");
}

void mouse_init() {
    mouse_x = 512;
    mouse_y = 384;
    mouse_btns = 0;
    mouse_dirty = 1;
    mouse_cycle = 0;
    mouse_drain();
    mouse_wait_write();
    outb((u16)0x64, (u8)0xA8);
    mouse_wait_write();
    outb((u16)0x64, (u8)0x20);
    let st = (int)mouse_read();
    st = (st | 2) & 0xDF;
    mouse_wait_write();
    outb((u16)0x64, (u8)0x60);
    mouse_wait_write();
    outb((u16)0x60, (u8)st);
    mouse_write((u8)0xF6);
    let a1 = mouse_read();
    mouse_write((u8)0xF4);
    let a2 = mouse_read();
    assert(a1 >= (u8)0 && a2 >= (u8)0);
    mouse_ready = 1;
}

void mouse_handle_byte(int b) {
    if (mouse_cycle == 0) {
        if ((b & 0x08) == 0) { return; }
        mouse_p0 = b;
        mouse_cycle = 1;
        return;
    }
    if (mouse_cycle == 1) {
        mouse_p1 = b;
        mouse_cycle = 2;
        return;
    }
    mouse_cycle = 0;
    if ((mouse_p0 & 0xC0) != 0) { return; }
    let dx = mouse_p1;
    if ((mouse_p0 & 0x10) != 0) { dx = dx - 256; }
    let dy = b;
    if ((mouse_p0 & 0x20) != 0) { dy = dy - 256; }
    if (dx > 48) { dx = 48; }
    if (dx < -48) { dx = -48; }
    if (dy > 48) { dy = 48; }
    if (dy < -48) { dy = -48; }
    let mx = fb_w;
    let my = fb_h;
    if (mx < 640) { mx = 1024; }
    if (my < 480) { my = 768; }
    mouse_x = mouse_x + dx;
    mouse_y = mouse_y - dy;
    if (mouse_x < 0) { mouse_x = 0; }
    if (mouse_y < 0) { mouse_y = 0; }
    if (mouse_x >= mx - 1) { mouse_x = mx - 1; }
    if (mouse_y >= my - 1) { mouse_y = my - 1; }
    mouse_btns = mouse_p0 & 7;
    mouse_dirty = 1;
}
