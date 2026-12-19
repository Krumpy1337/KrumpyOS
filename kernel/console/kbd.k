const KBD_DATA = 0x60;
const KBD_STAT = 0x64;
const KEY_UP = 0x80;
const KEY_DOWN = 0x81;
const KEY_LEFT = 0x82;
const KEY_RIGHT = 0x83;
const KEY_HOME = 0x84;
const KEY_END = 0x85;
const KEY_PGUP = 0x86;
const KEY_PGDN = 0x87;
const KEY_DEL = 0x88;

static int kbd_shift;
static int kbd_ctrl;
static int kbd_e0;
static int con_redir_slot;

enum ConSink {
    SINK_CONSOLE = 0,
    SINK_PTY = 1,
}

static int con_sink;
static int con_pty_id;

bool con_on_pty() {
    return con_sink == SINK_PTY;
}

void con_attach_pty(int id) {
    con_sink = SINK_PTY;
    con_pty_id = id;
}

void con_detach_pty() {
    con_sink = SINK_CONSOLE;
    con_pty_id = 0;
}

u8 kbd_scancode_low(int sc) {
    if (sc == 1) { return (u8)27; }
    if (sc == 2) { return (u8)49; }
    if (sc == 3) { return (u8)50; }
    if (sc == 4) { return (u8)51; }
    if (sc == 5) { return (u8)52; }
    if (sc == 6) { return (u8)53; }
    if (sc == 7) { return (u8)54; }
    if (sc == 8) { return (u8)55; }
    if (sc == 9) { return (u8)56; }
    if (sc == 10) { return (u8)57; }
    if (sc == 11) { return (u8)48; }
    if (sc == 12) { return (u8)45; }
    if (sc == 13) { return (u8)61; }
    if (sc == 14) { return (u8)8; }
    if (sc == 15) { return (u8)9; }
    if (sc == 16) { return (u8)113; }
    if (sc == 17) { return (u8)119; }
    if (sc == 18) { return (u8)101; }
    if (sc == 19) { return (u8)114; }
    if (sc == 20) { return (u8)116; }
    if (sc == 21) { return (u8)121; }
    if (sc == 22) { return (u8)117; }
    if (sc == 23) { return (u8)105; }
    if (sc == 24) { return (u8)111; }
    if (sc == 25) { return (u8)112; }
    if (sc == 26) { return (u8)91; }
    if (sc == 27) { return (u8)93; }
    if (sc == 28) { return (u8)10; }
    if (sc == 30) { return (u8)97; }
    if (sc == 31) { return (u8)115; }
    if (sc == 32) { return (u8)100; }
    if (sc == 33) { return (u8)102; }
    if (sc == 34) { return (u8)103; }
    if (sc == 35) { return (u8)104; }
    if (sc == 36) { return (u8)106; }
    if (sc == 37) { return (u8)107; }
    if (sc == 38) { return (u8)108; }
    if (sc == 39) { return (u8)59; }
    if (sc == 40) { return (u8)39; }
    if (sc == 43) { return (u8)92; }
    if (sc == 44) { return (u8)122; }
    if (sc == 45) { return (u8)120; }
    if (sc == 46) { return (u8)99; }
    if (sc == 47) { return (u8)118; }
    if (sc == 48) { return (u8)98; }
    if (sc == 49) { return (u8)110; }
    if (sc == 50) { return (u8)109; }
    if (sc == 51) { return (u8)44; }
    if (sc == 52) { return (u8)46; }
    if (sc == 53) { return (u8)47; }
    if (sc == 57) { return (u8)32; }
    return (u8)0;
}

u8 kbd_apply_shift(u8 ch) {
    if (ch >= (u8)97 && ch <= (u8)122) { return (u8)((int)ch - 32); }
    if (ch == (u8)59) { return (u8)58; }
    if (ch == (u8)39) { return (u8)34; }
    if (ch == (u8)91) { return (u8)123; }
    if (ch == (u8)93) { return (u8)125; }
    if (ch == (u8)57) { return (u8)40; }
    if (ch == (u8)48) { return (u8)41; }
    if (ch == (u8)45) { return (u8)95; }
    if (ch == (u8)61) { return (u8)43; }
    if (ch == (u8)44) { return (u8)60; }
    if (ch == (u8)46) { return (u8)62; }
    if (ch == (u8)47) { return (u8)63; }
    if (ch == (u8)49) { return (u8)33; }
    if (ch == (u8)53) { return (u8)37; }
    if (ch == (u8)55) { return (u8)38; }
    if (ch == (u8)56) { return (u8)42; }
    if (ch == (u8)92) { return (u8)124; }
    return ch;
}

void con_putc(u8 ch) {
    if (con_redir_slot >= 0) {
        let pos = ramfs_dlen[con_redir_slot];
        if (pos < RAMFS_SLOT_BYTES - 1) {
            let dst = ramfs_slot_ptr(con_redir_slot);
            dst[pos] = ch;
            ramfs_dlen[con_redir_slot] = pos + 1;
        }
        return;
    }
    if (con_on_pty()) {
        pty_kernel_putc(con_pty_id, ch);
        return;
    }
    if (ch == (u8)10) {
        serial_putc((u8)13);
    }
    serial_putc(ch);
    vga_putc(ch);
}

void con_puts(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_str_len()) {
        steps += 1;
        if ((u8)s[i] == (u8)0) {
            return;
        }
        con_putc((u8)s[i]);
        i += 1;
    }
    k_warn_limit("con_puts");
}

void con_put_buf(u8* buf, int len) {
    assert(len >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len) {
            return;
        }
        con_putc(buf[i]);
        i += 1;
    }
    k_warn_limit("con_put_buf");
}

u64 con_u64_div(u64 val) {
    let div = (u64)1;
    let steps = 0;
    while (steps < limit_u64_digits()) {
        steps += 1;
        if (val / div < (u64)10) {
            return div;
        }
        div *= (u64)10;
    }
    k_warn_limit("con_u64_div");
    return div;
}

void con_put_u64(u64 val) {
    if (val == (u64)0) {
        con_putc((u8)48);
        return;
    }
    let div = con_u64_div(val);
    let rest = val;
    let steps = 0;
    while (steps < limit_u64_digits()) {
        steps += 1;
        if (div == (u64)0) {
            return;
        }
        let digit = rest / div;
        con_putc((u8)(48 + (int)digit));
        rest -= digit * div;
        div = div / (u64)10;
    }
    k_warn_limit("con_put_u64");
}

void con_put_hex(u64 val) {
    con_puts("0x");
    let shift = 60;
    let steps = 0;
    while (steps < limit_hex_nibbles()) {
        steps += 1;
        if (shift < 0) {
            return;
        }
        let nib = (int)((val >> (u64)shift) & (u64)15);
        if (nib < 10) {
            con_putc((u8)(48 + nib));
        } else {
            con_putc((u8)(87 + nib));
        }
        shift -= 4;
    }
    k_warn_limit("con_put_hex");
}

u8 kbd_read_hw() {
    let st = (int)inb((u16)KBD_STAT);
    if ((st & 0x01) == 0 || (st & 0x20) != 0) {
        return (u8)0;
    }
    let sc = (int)inb((u16)KBD_DATA);
    if (sc == 0xE0) { kbd_e0 = 1; return (u8)0; }
    if (kbd_e0 != 0) {
        kbd_e0 = 0;
        if (sc == 0x48) { return (u8)KEY_UP; }
        if (sc == 0x50) { return (u8)KEY_DOWN; }
        if (sc == 0x4B) { return (u8)KEY_LEFT; }
        if (sc == 0x4D) { return (u8)KEY_RIGHT; }
        if (sc == 0x47) { return (u8)KEY_HOME; }
        if (sc == 0x4F) { return (u8)KEY_END; }
        if (sc == 0x49) { return (u8)KEY_PGUP; }
        if (sc == 0x51) { return (u8)KEY_PGDN; }
        if (sc == 0x53) { return (u8)KEY_DEL; }
        return (u8)0;
    }
    if (sc == 42 || sc == 54) { kbd_shift = 1; return (u8)0; }
    if (sc == 170 || sc == 182) { kbd_shift = 0; return (u8)0; }
    if (sc == 29) { kbd_ctrl = 1; return (u8)0; }
    if (sc == 157) { kbd_ctrl = 0; return (u8)0; }
    if ((sc & 0x80) != 0) { return (u8)0; }
    let ch = kbd_scancode_low(sc);
    if (ch == (u8)0) { return (u8)0; }
    if (kbd_ctrl != 0) {
        if (ch >= (u8)97 && ch <= (u8)122) { return (u8)((int)ch - 96); }
        return (u8)0;
    }
    if (kbd_shift != 0) { return kbd_apply_shift(ch); }
    return ch;
}

u8 con_decode_serial_esc() {
    if (!serial_has_byte()) { return (u8)27; }
    let b1 = serial_getc_now();
    if (b1 != (u8)91) { return (u8)27; }
    if (!serial_has_byte()) { return (u8)27; }
    let b2 = serial_getc_now();
    if (b2 == (u8)65) { return (u8)KEY_UP; }
    if (b2 == (u8)66) { return (u8)KEY_DOWN; }
    if (b2 == (u8)68) { return (u8)KEY_LEFT; }
    if (b2 == (u8)67) { return (u8)KEY_RIGHT; }
    return (u8)27;
}

u8 con_getc() {
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (serial_has_byte()) {
            let b = serial_getc_now();
            if (b == (u8)13) { return (u8)10; }
            if (b == (u8)27) { return con_decode_serial_esc(); }
            return b;
        }
        xhci_poll_kbd();
        let k = kbd_ring_pop();
        if (k != (u8)0) {
            return k;
        }
        if (con_on_pty() && kterm_pump() > 0) { kwm_redraw_kterm_now(); }
        hlt();
    }
    k_warn_limit("con_getc");
    return (u8)0;
}
