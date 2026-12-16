const VGA_ADDR = 0xB8000;
const VGA_COLS = 80;
const VGA_ROWS = 25;
const VGA_ATTR = 0x0F;

static int vga_col;
static int vga_row;
static int vga_attr;

void vga_set_color(int attr) {
    vga_attr = attr;
}

void vga_update_cursor() {
    assert(vga_row >= 0 && vga_row < VGA_ROWS);
    assert(vga_col >= 0 && vga_col < VGA_COLS);
    let pos = vga_row * VGA_COLS + vga_col;
    outb((u16)0x3D4, (u8)0x0F);
    outb((u16)0x3D5, (u8)(pos & 0xFF));
    outb((u16)0x3D4, (u8)0x0E);
    outb((u16)0x3D5, (u8)((pos >> 8) & 0xFF));
}

void vga_clear() {
    if (fb_active != 0) {
        fb_clear();
        return;
    }
    if (vga_attr == 0) { vga_attr = VGA_ATTR; }
    let buf = (volatile u16*)VGA_ADDR;
    let blank = (u16)(32 | (vga_attr << 8));
    let i = 0;
    let steps = 0;
    while (steps < limit_vga_cells()) {
        steps = steps + 1;
        if (i >= VGA_COLS * VGA_ROWS) {
            vga_col = 0;
            vga_row = 0;
            vga_update_cursor();
            return;
        }
        buf[i] = blank;
        i = i + 1;
    }
    k_warn_limit("vga_clear");
}

void vga_clear_last_row() {
    let buf = (volatile u16*)VGA_ADDR;
    let blank = (u16)(32 | (VGA_ATTR << 8));
    let i = VGA_COLS * (VGA_ROWS - 1);
    let steps = 0;
    while (steps < limit_vga_cells()) {
        steps = steps + 1;
        if (i >= VGA_COLS * VGA_ROWS) {
            vga_row = VGA_ROWS - 1;
            return;
        }
        buf[i] = blank;
        i = i + 1;
    }
    k_warn_limit("vga_clear_last_row");
}

void vga_scroll() {
    let buf = (volatile u16*)VGA_ADDR;
    let i = 0;
    let steps = 0;
    while (steps < limit_vga_cells()) {
        steps = steps + 1;
        if (i >= VGA_COLS * (VGA_ROWS - 1)) {
            vga_clear_last_row();
            return;
        }
        buf[i] = buf[i + VGA_COLS];
        i = i + 1;
    }
    k_warn_limit("vga_scroll");
}

void vga_newline() {
    vga_col = 0;
    vga_row = vga_row + 1;
    if (vga_row >= VGA_ROWS) {
        vga_scroll();
    }
    vga_update_cursor();
}

void vga_backspace() {
    if (vga_col <= 0) {
        return;
    }
    let buf = (volatile u16*)VGA_ADDR;
    vga_col = vga_col - 1;
    buf[vga_row * VGA_COLS + vga_col] = (u16)(32 | (VGA_ATTR << 8));
    vga_update_cursor();
}

void vga_putc(u8 ch) {
    if (fb_active != 0) {
        fb_putc(ch);
        return;
    }
    if (ch == (u8)10) {
        vga_newline();
        return;
    }
    if (ch == (u8)8) {
        vga_backspace();
        return;
    }
    if (ch < (u8)32) {
        return;
    }
    let buf = (volatile u16*)VGA_ADDR;
    let attr = vga_attr;
    if (attr == 0) { attr = VGA_ATTR; }
    buf[vga_row * VGA_COLS + vga_col] = (u16)((int)ch | (attr << 8));
    vga_col = vga_col + 1;
    if (vga_col >= VGA_COLS) {
        vga_newline();
        return;
    }
    vga_update_cursor();
}
