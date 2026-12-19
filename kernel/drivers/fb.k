const VBE_INDEX = 0x01CE;
const VBE_DATA = 0x01CF;
const FB_BACKBUF_ADDR = 0x01000000;

static u32* fb_ptr;
static u64 fb_phys;
static int fb_active;
static int fb_is_gop;
static int fb_rgbx;
static int fb_hidpi;
static int fb_w;
static int fb_h;
static int fb_pitch;
static int fb_scale;
static int fb_cols;
static int fb_rows;
static int fb_col;
static int fb_row;
static u32 fb_cur_save[160];
static int fb_cur_saved;
static int fb_load_active;
static int fb_load_x;
static int fb_load_y;
static int fb_load_w;
static u64 fb_load_last;
static int fb_load_phase;

void fb_back_row(u32* bb, int row_off, int w, u32 col) {
    assert((u64)bb != (u64)0);
    assert(row_off >= 0 && w >= 0);
    let pcol = fb_px(col);
    let pair = ((u64)pcol << (u64)32) | (u64)pcol;
    let dx = 0;
    let sx = 0;
    while (sx < limit_fb_dim()) {
        sx += 1;
        if (dx + 1 >= w) {
            if (dx < w) { bb[row_off + dx] = pcol; }
            return;
        }
        let dst64 = (u64*)(&bb[row_off + dx]);
        *dst64 = pair;
        dx += 2;
    }
    k_warn_limit("fb_back_row");
}

void fb_back_rect(int x, int y, int w, int h, u32 col) {
    if (w <= 0 || h <= 0) { return; }
    let x0 = x;
    let y0 = y;
    let rw = w;
    let rh = h;
    if (x0 < 0) { rw += x0; x0 = 0; }
    if (y0 < 0) { rh += y0; y0 = 0; }
    if (x0 + rw > fb_w) { rw = fb_w - x0; }
    if (y0 + rh > fb_h) { rh = fb_h - y0; }
    if (rw <= 0 || rh <= 0) { return; }
    let bb = (u32*)arch_backbuf_addr();
    let dy = 0;
    let steps = 0;
    while (steps < limit_fb_dim()) {
        steps += 1;
        if (dy >= rh) { return; }
        fb_back_row(bb, (y0 + dy) * fb_w + x0, rw, col);
        dy += 1;
    }
    k_warn_limit("fb_back_rect");
}

void fb_back_outline(int x, int y, int w, int h, u32 col) {
    fb_back_rect(x, y, w, 1, col);
    fb_back_rect(x, y + h - 1, w, 1, col);
    fb_back_rect(x, y, 1, h, col);
    fb_back_rect(x + w - 1, y, 1, h, col);
}

void fb_back_glyph_row(int px, int py, int bits, u32 fg, int sc) {
    let c = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (c >= 8) { return; }
        if ((bits & (128 >> c)) != 0) {
            fb_back_rect(px + c * sc, py, sc, sc, fg);
        }
        c += 1;
    }
    k_warn_limit("fb_bglyph_row");
}

void fb_back_char(int px, int py, u8 ch, u32 fg, int sc) {
    let g = font8x8_glyph((int)ch);
    let r = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (r >= 8) { return; }
        let bits = (int)((g >> (u64)((7 - r) * 8)) & (u64)0xFF);
        fb_back_glyph_row(px, py + r * sc, bits, fg, sc);
        r += 1;
    }
    k_warn_limit("fb_back_char");
}

void fb_back_text(int x, int y, char* s, u32 fg, int sc) {
    assert((u64)s != (u64)0);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if ((u8)s[i] == (u8)0) { return; }
        fb_back_char(x + i * 8 * sc, y, (u8)s[i], fg, sc);
        i += 1;
    }
    k_warn_limit("fb_back_text");
}

void fb_back_cursor(int x, int y) {
    fb_back_rect(x, y, 2, 14, (u32)0x00000000);
    fb_back_rect(x + 2, y + 2, 2, 10, (u32)0x00000000);
    fb_back_rect(x + 4, y + 4, 2, 7, (u32)0x00000000);
    fb_back_rect(x + 6, y + 6, 2, 4, (u32)0x00000000);
    fb_back_rect(x + 1, y + 2, 1, 10, (u32)0x00FFFFFF);
    fb_back_rect(x + 2, y + 3, 2, 7, (u32)0x00FFFFFF);
    fb_back_rect(x + 4, y + 5, 2, 4, (u32)0x00FFFFFF);
    fb_back_rect(x + 6, y + 7, 1, 2, (u32)0x00FFFFFF);
}

u32 fb_px(u32 col) {
    if (fb_rgbx == 0) { return col; }
    let r = (col >> (u32)16) & (u32)0xFF;
    let g = col & (u32)0x0000FF00;
    let b = col & (u32)0xFF;
    return (b << (u32)16) | g | r;
}

void fb_present_row_2x(u32* src, int soff, int y) {
    assert((u64)src != (u64)0 && (u64)fb_ptr != (u64)0);
    let d0 = (y * 2) * fb_pitch;
    let d1 = (y * 2 + 1) * fb_pitch;
    let x = 0;
    let sx = 0;
    while (sx < limit_fb_dim()) {
        sx += 1;
        if (x >= fb_w) { return; }
        let p = src[soff + x];
        let pair = ((u64)p << (u64)32) | (u64)p;
        let p0 = (u64*)(&fb_ptr[d0 + x * 2]);
        let p1 = (u64*)(&fb_ptr[d1 + x * 2]);
        *p0 = pair;
        *p1 = pair;
        x += 1;
    }
    k_warn_limit("fb_prow_2x");
}

void fb_present_row(u32* src, int soff, int doff) {
    assert((u64)src != (u64)0 && (u64)fb_ptr != (u64)0);
    let x = 0;
    let sx = 0;
    while (sx < limit_fb_dim()) {
        sx += 1;
        if (x + 1 >= fb_w) {
            if (x < fb_w) { fb_ptr[doff + x] = src[soff + x]; }
            return;
        }
        let s64 = (u64*)(&src[soff + x]);
        let d64 = (u64*)(&fb_ptr[doff + x]);
        *d64 = *s64;
        x += 2;
    }
    k_warn_limit("fb_present_row");
}

void fb_present_rect_row(u32* src, int x0, int rw, int y) {
    assert((u64)src != (u64)0 && (u64)fb_ptr != (u64)0);
    let soff = y * fb_w + x0;
    if (fb_hidpi == 2) {
        let d0 = (y * 2) * fb_pitch + x0 * 2;
        let d1 = (y * 2 + 1) * fb_pitch + x0 * 2;
        let dx = 0;
        let sx = 0;
        while (sx < limit_fb_dim()) {
            sx += 1;
            if (dx >= rw) { return; }
            let p = src[soff + dx];
            let pair = ((u64)p << (u64)32) | (u64)p;
            let p0 = (u64*)(&fb_ptr[d0 + dx * 2]);
            let p1 = (u64*)(&fb_ptr[d1 + dx * 2]);
            *p0 = pair;
            *p1 = pair;
            dx += 1;
        }
        k_warn_limit("fb_prect_2x");
        return;
    }
    let doff = y * fb_pitch + x0;
    let dx = 0;
    let sx = 0;
    while (sx < limit_fb_dim()) {
        sx += 1;
        if (dx >= rw) { return; }
        fb_ptr[doff + dx] = src[soff + dx];
        dx += 1;
    }
    k_warn_limit("fb_prect_row");
}

void fb_present_rect(int x, int y, int w, int h) {
    if (fb_active == 0 || w <= 0 || h <= 0) { return; }
    let x0 = x;
    let y0 = y;
    let rw = w;
    let rh = h;
    if (x0 < 0) { rw += x0; x0 = 0; }
    if (y0 < 0) { rh += y0; y0 = 0; }
    if (x0 + rw > fb_w) { rw = fb_w - x0; }
    if (y0 + rh > fb_h) { rh = fb_h - y0; }
    if (rw <= 0 || rh <= 0) { return; }
    let src = (u32*)arch_backbuf_addr();
    let dy = 0;
    let steps = 0;
    while (steps < limit_fb_dim()) {
        steps += 1;
        if (dy >= rh) { return; }
        fb_present_rect_row(src, x0, rw, y0 + dy);
        dy += 1;
    }
    k_warn_limit("fb_present_rect");
}

void fb_front_cursor(int x, int y) {
    if (fb_active == 0 || x < 0 || y < 0 || x + 8 >= fb_w || y + 14 >= fb_h) { return; }
    fb_fill_rect(x, y, 2, 14, (u32)0x00000000);
    fb_fill_rect(x + 2, y + 2, 2, 10, (u32)0x00000000);
    fb_fill_rect(x + 4, y + 4, 2, 7, (u32)0x00000000);
    fb_fill_rect(x + 6, y + 6, 2, 4, (u32)0x00000000);
    fb_fill_rect(x + 1, y + 2, 1, 10, (u32)0x00FFFFFF);
    fb_fill_rect(x + 2, y + 3, 2, 7, (u32)0x00FFFFFF);
    fb_fill_rect(x + 4, y + 5, 2, 4, (u32)0x00FFFFFF);
    fb_fill_rect(x + 6, y + 7, 1, 2, (u32)0x00FFFFFF);
}

void fb_cur_save_row(u32* bb, int x, int y, int r) {
    assert((u64)bb != (u64)0);
    assert(r >= 0 && r < 16);
    let c = 0;
    let sc = 0;
    while (sc < limit_procs()) {
        sc += 1;
        if (c >= 10) { return; }
        fb_cur_save[r * 10 + c] = bb[(y + r) * fb_w + x + c];
        c += 1;
    }
    k_warn_limit("fb_cs_r");
}

void fb_cur_rest_row(u32* bb, int x, int y, int r) {
    assert((u64)bb != (u64)0);
    assert(r >= 0 && r < 16);
    let c = 0;
    let sc = 0;
    while (sc < limit_procs()) {
        sc += 1;
        if (c >= 10) { return; }
        bb[(y + r) * fb_w + x + c] = fb_cur_save[r * 10 + c];
        c += 1;
    }
    k_warn_limit("fb_cr_r");
}

void fb_back_cursor_save(int x, int y) {
    fb_cur_saved = 0;
    if (fb_active == 0 || x < 0 || y < 0 || x + 10 > fb_w || y + 16 > fb_h) { return; }
    let bb = (u32*)arch_backbuf_addr();
    let r = 0;
    let sr = 0;
    while (sr < limit_procs()) {
        sr += 1;
        if (r >= 16) {
            fb_cur_saved = 1;
            fb_back_rect(x, y, 2, 14, (u32)0x00000000);
            fb_back_rect(x + 2, y + 2, 2, 10, (u32)0x00000000);
            fb_back_rect(x + 4, y + 4, 2, 7, (u32)0x00000000);
            fb_back_rect(x + 6, y + 6, 2, 4, (u32)0x00000000);
            fb_back_rect(x + 1, y + 2, 1, 10, (u32)0x00FFFFFF);
            fb_back_rect(x + 2, y + 3, 2, 7, (u32)0x00FFFFFF);
            fb_back_rect(x + 4, y + 5, 2, 4, (u32)0x00FFFFFF);
            fb_back_rect(x + 6, y + 7, 1, 2, (u32)0x00FFFFFF);
            return;
        }
        fb_cur_save_row(bb, x, y, r);
        r += 1;
    }
    k_warn_limit("fb_cur_save");
}

void fb_back_cursor_restore(int x, int y) {
    if (fb_cur_saved == 0 || fb_active == 0 || x < 0 || y < 0 || x + 10 > fb_w || y + 16 > fb_h) { return; }
    let bb = (u32*)arch_backbuf_addr();
    let r = 0;
    let sr = 0;
    while (sr < limit_procs()) {
        sr += 1;
        if (r >= 16) { fb_cur_saved = 0; return; }
        fb_cur_rest_row(bb, x, y, r);
        r += 1;
    }
    k_warn_limit("fb_cur_rest");
}

void fb_loading_pulse() {
    arch_tick_poll();
    if (fb_load_active == 0 || fb_active == 0 || fb_load_w < 32) { return; }
    if (pit_ticks - fb_load_last < (u64)4) { return; }
    fb_load_last = pit_ticks;
    fb_load_phase = (fb_load_phase + 14) % (fb_load_w - 28);
    fb_back_rect(fb_load_x, fb_load_y, fb_load_w, 4, (u32)0x00D8D4D0);
    fb_back_rect(fb_load_x + fb_load_phase, fb_load_y, 28, 4, (u32)0x002255AA);
    fb_back_rect(fb_load_x + fb_load_phase + 6, fb_load_y + 1, 16, 2, (u32)0x005BCEFA);
    fb_present_rect(fb_load_x, fb_load_y, fb_load_w, 4);
}

void fb_present() {
    if (fb_active == 0) { return; }
    let src = (u32*)arch_backbuf_addr();
    let y = 0;
    let steps = 0;
    while (steps < limit_fb_dim()) {
        steps += 1;
        if (y >= fb_h) { return; }
        if (fb_hidpi == 2) { fb_present_row_2x(src, y * fb_w, y); }
        else { fb_present_row(src, y * fb_w, y * fb_pitch); }
        y += 1;
    }
    k_warn_limit("fb_present");
}

void vbe_write(int idx, int val) {
    outw((u16)VBE_INDEX, (u16)idx);
    outw((u16)VBE_DATA, (u16)val);
}

u32 fb_palette(int idx) {
    let c = idx & 15;
    if (c == 0) { return (u32)0x00101218; }
    if (c == 1) { return (u32)0x002255AA; }
    if (c == 2) { return (u32)0x0033AA55; }
    if (c == 3) { return (u32)0x0033AAAA; }
    if (c == 4) { return (u32)0x00CC4444; }
    if (c == 5) { return (u32)0x00AA44AA; }
    if (c == 6) { return (u32)0x00CC8833; }
    if (c == 7) { return (u32)0x00CCCCCC; }
    if (c == 10) { return (u32)0x0055EE88; }
    if (c == 11) { return (u32)0x005BCEFA; }
    if (c == 13) { return (u32)0x00F5A9B8; }
    if (c == 14) { return (u32)0x00FFDD55; }
    return (u32)0x00FFFFFF;
}

void fb_fill_row(int row_off, int w, u32 col) {
    assert((u64)fb_ptr != (u64)0);
    let px = fb_px(col);
    let dx = 0;
    let sx = 0;
    while (sx < limit_fb_dim()) {
        sx += 1;
        if (dx >= w) { return; }
        fb_ptr[row_off + dx] = px;
        dx += 1;
    }
    k_warn_limit("fb_fill_row");
}

void fb_fill_rect(int x, int y, int w, int h, u32 col) {
    let m = fb_hidpi;
    if (m < 1) { m = 1; }
    let rx = x * m;
    let ry = y * m;
    let rw = w * m;
    let rh = h * m;
    let dy = 0;
    let steps = 0;
    while (steps < limit_fb_dim()) {
        steps += 1;
        if (dy >= rh) { return; }
        fb_fill_row((ry + dy) * fb_pitch + rx, rw, col);
        dy += 1;
    }
    k_warn_limit("fb_fill_rect");
}

void fb_clear() {
    fb_fill_rect(0, 0, fb_w, fb_h, fb_palette(0));
    fb_col = 0;
    fb_row = 0;
}

void fb_scroll_copy_row(int doff, int soff, int pw) {
    assert((u64)fb_ptr != (u64)0);
    let x = 0;
    let sx = 0;
    while (sx < limit_fb_dim()) {
        sx += 1;
        if (x >= pw) { return; }
        fb_ptr[doff + x] = fb_ptr[soff + x];
        x += 1;
    }
    k_warn_limit("fb_scroll_row");
}

void fb_scroll() {
    let m = fb_hidpi;
    if (m < 1) { m = 1; }
    let cell_h = 8 * fb_scale;
    let ph = fb_h * m;
    let pw = fb_w * m;
    let pcell = cell_h * m;
    let y = 0;
    let steps = 0;
    while (steps < limit_fb_dim()) {
        steps += 1;
        if (y >= ph - pcell) {
            fb_fill_rect(0, fb_h - cell_h, fb_w, cell_h, fb_palette(0));
            fb_row = fb_rows - 1;
            return;
        }
        fb_scroll_copy_row(y * fb_pitch, (y + pcell) * fb_pitch, pw);
        y += 1;
    }
    k_warn_limit("fb_scroll");
}

void fb_draw_row(int px, int py, int row_bits, u32 fg, u32 bg) {
    let c = 0;
    let cs = 0;
    while (cs < limit_swatch()) {
        cs += 1;
        if (c >= 8) { return; }
        let col = bg;
        if ((row_bits & (128 >> c)) != 0) { col = fg; }
        fb_fill_rect(px + c * fb_scale, py, fb_scale, fb_scale, col);
        c += 1;
    }
    k_warn_limit("fb_draw_row");
}

void fb_draw_char(int cx, int cy, u8 ch, int attr) {
    let g = font8x8_glyph((int)ch);
    let fg = fb_palette(attr & 15);
    let bg = fb_palette((attr >> 4) & 15);
    let px = cx * 8 * fb_scale;
    let py = cy * 8 * fb_scale;
    let r = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (r >= 8) { return; }
        let row_bits = (int)((g >> (u64)((7 - r) * 8)) & (u64)0xFF);
        fb_draw_row(px, py + r * fb_scale, row_bits, fg, bg);
        r += 1;
    }
    k_warn_limit("fb_draw_char");
}

void fb_putc(u8 ch) {
    if (ch == (u8)10) {
        fb_col = 0;
        fb_row += 1;
        if (fb_row >= fb_rows) { fb_scroll(); }
        return;
    }
    if (ch == (u8)8) {
        if (fb_col > 0) {
            fb_col -= 1;
            fb_draw_char(fb_col, fb_row, (u8)32, 0x0F);
        }
        return;
    }
    if (ch < (u8)32) { return; }
    let attr = vga_attr;
    if (attr == 0) { attr = 0x0F; }
    fb_draw_char(fb_col, fb_row, ch, attr);
    fb_col += 1;
    if (fb_col >= fb_cols) {
        fb_col = 0;
        fb_row += 1;
        if (fb_row >= fb_rows) { fb_scroll(); }
    }
}

void fb_init_uefi_gop() {
    fb_is_gop = 0;
    fb_rgbx = 0;
    fb_hidpi = 1;
    let bi = (u64*)arch_bootinfo_addr();
    if (bi[0] != (u64)0x4B424931) { return; }
    let base = bi[1];
    let rw = (int)bi[2];
    let rh = (int)bi[3];
    let pitch = (int)bi[4];
    if (base == (u64)0 || rw < 320 || rh < 200) { return; }
    if (pitch < rw) { pitch = rw; }
    let w = rw;
    let h = rh;
    if (rw >= 2000 || rh >= 1200) {
        fb_hidpi = 2;
        w = rw / 2;
        h = rh / 2;
    }
    if (w > 1920) { w = 1920; }
    if (h > 1080) { h = 1080; }
    let fb_bytes = (int)bi[5];
    let calc_bytes = pitch * rh * 4;
    if (calc_bytes > fb_bytes) { fb_bytes = calc_bytes; }
    let pages2m = (fb_bytes + 2097151) / 2097152 + 1;
    if (pages2m < 2) { pages2m = 2; }
    if (pages2m > 32) { pages2m = 32; }
    vmm_map_mmio_2m(base, pages2m);
    if (bi[6] == (u64)0) { fb_rgbx = 1; }
    fb_phys = base;
    fb_ptr = (u32*)base;
    fb_w = w;
    fb_h = h;
    fb_pitch = pitch;
    fb_scale = 2;
    fb_cols = w / 16;
    fb_rows = h / 16;
    fb_active = 1;
    fb_is_gop = 1;
    fb_clear();
}

bool fb_set_mode(int w, int h, int sc) {
    if (fb_is_gop != 0) {
        if (sc >= 1 && sc <= 3) {
            fb_scale = sc;
            fb_cols = fb_w / (8 * sc);
            fb_rows = fb_h / (8 * sc);
            fb_clear();
        }
        return true;
    }
    if (w == 0) {
        vbe_write(4, 0);
        fb_active = 0;
        vga_clear();
        return true;
    }
    if (fb_phys == (u64)0) {
        let bar = pci_find_mmio_bar0(0x1234, 0x1111);
        if (bar == 0) { return false; }
        fb_phys = (u64)bar & (u64)0xFFFFFFFF;
        vmm_map_mmio_2m(fb_phys, 5);
        fb_ptr = (u32*)fb_phys;
    }
    vbe_write(4, 0);
    vbe_write(1, w);
    vbe_write(2, h);
    vbe_write(3, 32);
    vbe_write(4, 0x41);
    fb_w = w;
    fb_h = h;
    fb_pitch = w;
    fb_scale = sc;
    fb_cols = w / (8 * sc);
    fb_rows = h / (8 * sc);
    fb_active = 1;
    fb_clear();
    return true;
}

void cmd_res(u8* arg, int alen) {
    if (alen == 0) {
        if (fb_active == 0) {
            con_puts("display: text (80x25 VGA)\n");
        } else {
            con_puts("display: ");
            con_put_u64((u64)fb_w); con_putc((u8)120); con_put_u64((u64)fb_h);
            con_puts(" scale="); con_put_u64((u64)fb_scale); con_putc((u8)10);
        }
        con_puts("modes: res text | 640x480 | 800x600 | 1024x768 | 1280x720 | 1920x1080\n");
        return;
    }
    let sc = fb_scale;
    if (sc < 1) { sc = 1; }
    if (buf_eq(arg, alen, "text")) { let ok = fb_set_mode(0, 0, 1); return; }
    if (buf_eq(arg, alen, "640x480")) { let ok = fb_set_mode(640, 480, sc); return; }
    if (buf_eq(arg, alen, "800x600")) { let ok = fb_set_mode(800, 600, sc); return; }
    if (buf_eq(arg, alen, "1024x768")) { let ok = fb_set_mode(1024, 768, sc); return; }
    if (buf_eq(arg, alen, "1280x720")) { let ok = fb_set_mode(1280, 720, sc); return; }
    if (buf_eq(arg, alen, "1920x1080")) { let ok = fb_set_mode(1920, 1080, sc); return; }
    con_puts("res: unknown mode (use 640x480, 800x600, 1024x768, 1280x720, 1920x1080)\n");
}

void cmd_scale(u8* arg, int alen) {
    if (fb_active == 0) {
        con_puts("scale: switch to a framebuffer mode first (e.g. res 1024x768)\n");
        return;
    }
    if (buf_eq(arg, alen, "1")) { let ok = fb_set_mode(fb_w, fb_h, 1); return; }
    if (buf_eq(arg, alen, "2")) { let ok = fb_set_mode(fb_w, fb_h, 2); return; }
    if (buf_eq(arg, alen, "3")) { let ok = fb_set_mode(fb_w, fb_h, 3); return; }
    con_puts("usage: scale 1 | scale 2 | scale 3\n");
}
