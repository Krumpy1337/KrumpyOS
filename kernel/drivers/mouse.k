static int mouse_x;
static int mouse_y;
static int mouse_btns;
static int mouse_wheel;
static int mouse_dirty;
static int mouse_ready;
static int mouse_cycle;
static int mouse_p0;
static int mouse_p1;
static int vmmouse_active;
static int vmmouse_seen;
static int mouse_speed;
static int mouse_tap_en;
static int mouse_tap_active;
static u64 mouse_tap_t0;
static int mouse_tap_dist;
static int mouse_tap_pulse;
align(16) static u8 vmm_code[48];
static u32 vmm_out[4];

void vmm_build_stub() {
    let p = 0;
    p = tr_u8(vmm_code, p, 0x53);
    p = tr_u8(vmm_code, p, 0x49); p = tr_u8(vmm_code, p, 0x89); p = tr_u8(vmm_code, p, 0xD0);
    p = tr_u8(vmm_code, p, 0xB8); p = tr_u8(vmm_code, p, 0x68); p = tr_u8(vmm_code, p, 0x58);
    p = tr_u8(vmm_code, p, 0x4D); p = tr_u8(vmm_code, p, 0x56);
    p = tr_u8(vmm_code, p, 0x48); p = tr_u8(vmm_code, p, 0x89); p = tr_u8(vmm_code, p, 0xF3);
    p = tr_u8(vmm_code, p, 0x48); p = tr_u8(vmm_code, p, 0x89); p = tr_u8(vmm_code, p, 0xF9);
    p = tr_u8(vmm_code, p, 0xBA); p = tr_u8(vmm_code, p, 0x58); p = tr_u8(vmm_code, p, 0x56);
    p = tr_u8(vmm_code, p, 0x00); p = tr_u8(vmm_code, p, 0x00);
    p = tr_u8(vmm_code, p, 0xED);
    p = tr_u8(vmm_code, p, 0x41); p = tr_u8(vmm_code, p, 0x89); p = tr_u8(vmm_code, p, 0x00);
    p = tr_u8(vmm_code, p, 0x41); p = tr_u8(vmm_code, p, 0x89); p = tr_u8(vmm_code, p, 0x58); p = tr_u8(vmm_code, p, 0x04);
    p = tr_u8(vmm_code, p, 0x41); p = tr_u8(vmm_code, p, 0x89); p = tr_u8(vmm_code, p, 0x48); p = tr_u8(vmm_code, p, 0x08);
    p = tr_u8(vmm_code, p, 0x41); p = tr_u8(vmm_code, p, 0x89); p = tr_u8(vmm_code, p, 0x50); p = tr_u8(vmm_code, p, 0x0C);
    p = tr_u8(vmm_code, p, 0x5B);
    p = tr_u8(vmm_code, p, 0xC3);
}

void vmmouse_enable_abs() {
    let r1 = call_fn((u64)vmm_code, (u64)41, (u64)0x45414552, (u64)vmm_out);
    let r2 = call_fn((u64)vmm_code, (u64)39, (u64)1, (u64)vmm_out);
    assert(r1 >= (u64)0 && r2 >= (u64)0);
    if ((int)vmm_out[0] != 0x3442554A) { return; }
    let r3 = call_fn((u64)vmm_code, (u64)41, (u64)0x53424152, (u64)vmm_out);
    assert(r3 >= (u64)0);
    vmmouse_active = 1;
}

void vmmouse_init() {
    vmmouse_active = 0;
    vmm_build_stub();
    let r0 = call_fn((u64)vmm_code, (u64)10, (u64)0, (u64)vmm_out);
    assert(r0 >= (u64)0);
    if ((int)vmm_out[1] != 0x564D5868) { return; }
    vmmouse_enable_abs();
}

bool vmmouse_read_one() {
    let r0 = call_fn((u64)vmm_code, (u64)40, (u64)0, (u64)vmm_out);
    assert(r0 >= (u64)0);
    let hi = (int)((vmm_out[0] >> (u32)16) & (u32)0xFFFF);
    let avail = (int)vmm_out[0] & 0xFFFF;
    if (hi == 0xFFFF || avail == 0xFFFF) {
        vmmouse_enable_abs();
        return false;
    }
    if (avail < 4) { return false; }
    let r1 = call_fn((u64)vmm_code, (u64)39, (u64)4, (u64)vmm_out);
    assert(r1 >= (u64)0);
    let st = (int)vmm_out[0];
    let ax = (int)vmm_out[1] & 0xFFFF;
    let ay = (int)vmm_out[2] & 0xFFFF;
    let mx = fb_w;
    let my = fb_h;
    if (mx < 640) { mx = 1280; }
    if (my < 480) { my = 720; }
    mouse_x = (ax * mx) / 65536;
    mouse_y = (ay * my) / 65536;
    if (mouse_x >= mx - 9) { mouse_x = mx - 9; }
    if (mouse_y >= my - 15) { mouse_y = my - 15; }
    let b = 0;
    if ((st & 0x20) != 0) { b = b | 1; }
    if ((st & 0x10) != 0) { b = b | 2; }
    if ((st & 0x08) != 0) { b = b | 4; }
    let dz = (int)(vmm_out[3] & (u32)0xFF);
    if (dz >= 128) { dz = dz - 256; }
    if (dz != 0) { mouse_wheel = mouse_wheel + dz; }
    mouse_btns = b;
    vmmouse_seen = 1;
    mouse_dirty = 1;
    return true;
}

void vmmouse_poll() {
    if (vmmouse_active == 0) { return; }
    let steps = 0;
    while (steps < limit_procs()) {
        steps = steps + 1;
        if (!vmmouse_read_one()) { return; }
    }
    k_warn_limit("vmmouse_poll");
}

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
    mouse_wheel = 0;
    mouse_dirty = 1;
    mouse_cycle = 0;
    mouse_speed = 2;
    mouse_tap_en = 1;
    mouse_tap_active = 0;
    mouse_tap_pulse = 0;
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
    vmmouse_init();
    mouse_ready = 1;
}

void mouse_handle_byte(int b) {
    if (vmmouse_active != 0) {
        mouse_dirty = 1;
        return;
    }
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
    let spd = mouse_speed;
    if (spd < 1) { spd = 2; }
    mouse_x = mouse_x + dx * spd;
    mouse_y = mouse_y - dy * spd;
    if (mouse_x < 0) { mouse_x = 0; }
    if (mouse_y < 0) { mouse_y = 0; }
    if (mouse_x >= mx - 1) { mouse_x = mx - 1; }
    if (mouse_y >= my - 1) { mouse_y = my - 1; }
    mouse_btns = mouse_p0 & 7;
    mouse_dirty = 1;
}

void mouse_tap_tick() {
    if (mouse_tap_pulse > 0) {
        mouse_tap_pulse = mouse_tap_pulse - 1;
        if (mouse_tap_pulse == 0) {
            mouse_btns = mouse_btns & 6;
            mouse_dirty = 1;
        }
        return;
    }
    if (mouse_tap_en == 0 || mouse_tap_active == 0) { return; }
    if (pit_ticks - mouse_tap_t0 >= (u64)12) {
        mouse_tap_active = 0;
        mouse_btns = mouse_btns | 1;
        mouse_tap_pulse = 2;
        mouse_dirty = 1;
    }
}
