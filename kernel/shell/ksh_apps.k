void app_put_bar(int used, int total, int width, int fg) {
    let fill = 0;
    if (total > 0) { fill = (used * width) / total; }
    if (fill > width) { fill = width; }
    con_putc((u8)91);
    vga_set_color(fg, 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= width) {
            vga_set_color(15, 0);
            con_putc((u8)93);
            return;
        }
        if (i < fill) { con_putc((u8)35); }
        else { con_putc((u8)45); }
        i = i + 1;
    }
    k_warn_limit("app_put_bar");
}

void cmd_htop() {
    let used_mib = (pmm_used_frames * 4) / 1024;
    let files = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) {
            vga_set_color(11, 0);
            con_puts("=== kcore htop (system monitor) ===\n");
            vga_set_color(15, 0);
            con_puts("RAM  "); app_put_bar(used_mib, 1024, 20, 10);
            con_puts(" "); con_put_u64((u64)used_mib); con_puts(" / 1024 MiB\n");
            con_puts("DISK "); app_put_bar(files, RAMFS_MAX_FILES, 20, 13);
            con_puts(" "); con_put_u64((u64)files); con_puts(" / 256 files (kfs3)\n");
            con_puts("UP   "); con_put_u64(pit_ticks / (u64)100);
            con_puts("s  |  NET ");
            if (vnet_ready != 0) { net_print_ip(net_ip); }
            else { con_puts("offline"); }
            con_puts("\n\n");
            vga_set_color(14, 0);
            con_puts("PID  STATE   NAME\n");
            vga_set_color(15, 0);
            cmd_ps();
            return;
        }
        if (ramfs_used[i] != 0) { files = files + 1; }
        i = i + 1;
    }
    k_warn_limit("cmd_htop");
}

void app_tree_entry(int i) {
    con_puts(" |- ");
    if (ramfs_isdir[i] != 0) {
        vga_set_color(11, 0);
        con_put_buf(ramfs_name_ptr(i), ramfs_nlen[i]);
        con_puts("/\n");
        vga_set_color(15, 0);
        return;
    }
    if (buf_starts_with(ramfs_name_ptr(i), ramfs_nlen[i], "/bin/")) { vga_set_color(10, 0); }
    else { vga_set_color(15, 0); }
    con_put_buf(ramfs_name_ptr(i), ramfs_nlen[i]);
    vga_set_color(7, 0);
    con_puts("  ("); con_put_u64((u64)ramfs_dlen[i]); con_puts(" B)\n");
    vga_set_color(15, 0);
}

void cmd_tree() {
    vga_set_color(11, 0);
    con_puts("/\n");
    vga_set_color(15, 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) { return; }
        if (ramfs_used[i] != 0) { app_tree_entry(i); }
        i = i + 1;
    }
    k_warn_limit("cmd_tree");
}

void cmd_history() {
    let start = 0;
    if (ksh_hist_count > 16) { start = ksh_hist_count - 16; }
    let i = start;
    let steps = 0;
    while (steps < limit_procs()) {
        steps = steps + 1;
        if (i >= ksh_hist_count) { return; }
        let slot = i % 16;
        vga_set_color(11, 0);
        con_put_u64((u64)(i + 1));
        vga_set_color(15, 0);
        con_puts("  ");
        con_put_buf((u8*)((int)ksh_hist + slot * 128), ksh_hist_len[slot]);
        con_putc((u8)10);
        i = i + 1;
    }
    k_warn_limit("cmd_history");
}

void cmd_env() {
    con_puts("USER="); con_put_buf(sys_user, sys_ulen); con_putc((u8)10);
    con_puts("HOSTNAME="); con_put_buf(sys_host, sys_hlen); con_putc((u8)10);
    con_puts("PWD=");
    if (vfs_cwd_len == 0) { con_putc((u8)47); } else { con_put_buf(vfs_cwd, vfs_cwd_len); }
    con_puts("\nSHELL=/bin/ksh\nTERM=kterm-16color\nPATH=/bin\n");
    con_puts("WM=kwm\nREPO=10.0.0.73 (pkg.krumpy.xyz)\n");
}

void spk_beep(int freq, int ticks) {
    if (freq < 40) { freq = 440; }
    if (freq > 8000) { freq = 8000; }
    let div = 1193180 / freq;
    outb((u16)0x43, (u8)0xB6);
    outb((u16)0x42, (u8)(div & 0xFF));
    outb((u16)0x42, (u8)((div >> 8) & 0xFF));
    let tmp = (int)inb((u16)0x61);
    outb((u16)0x61, (u8)(tmp | 3));
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps = steps + 1;
        if (pit_ticks - t0 >= (u64)ticks) {
            outb((u16)0x61, (u8)(tmp & 0xFC));
            return;
        }
        hlt();
    }
    outb((u16)0x61, (u8)(tmp & 0xFC));
    k_warn_limit("spk_beep");
}

void cmd_beep(u8* args, int len) {
    let freq = 440;
    if (len > 0) {
        let nxt = 0;
        let v = app_parse_int(args, len, 0, &nxt);
        if (v >= 40) { freq = v; }
    }
    spk_beep(freq, 15);
}

int rtc_read_reg(int reg) {
    outb((u16)0x70, (u8)(reg & 0x7F));
    return (int)inb((u16)0x71);
}

int rtc_decode(int raw, int is_bin) {
    if (is_bin != 0) { return raw; }
    return (raw & 15) + ((raw >> 4) * 10);
}

int rtc_is_bin() {
    return (rtc_read_reg(0x0B) & 4) != 0;
}

int rtc_sec() { return rtc_decode(rtc_read_reg(0x00), rtc_is_bin()); }
int rtc_min() { return rtc_decode(rtc_read_reg(0x02), rtc_is_bin()); }
int rtc_hour() { return rtc_decode(rtc_read_reg(0x04) & 0x7F, rtc_is_bin()); }
int rtc_day() { return rtc_decode(rtc_read_reg(0x07), rtc_is_bin()); }
int rtc_month() { return rtc_decode(rtc_read_reg(0x08), rtc_is_bin()); }
int rtc_year() { return 2000 + rtc_decode(rtc_read_reg(0x09), rtc_is_bin()); }

void con_put_2d(int v) {
    if (v < 10) { con_putc((u8)48); }
    con_put_u64((u64)v);
}

void cmd_date() {
    con_put_u64((u64)rtc_year()); con_putc((u8)45);
    con_put_2d(rtc_month()); con_putc((u8)45);
    con_put_2d(rtc_day()); con_putc((u8)32);
    con_put_2d(rtc_hour()); con_putc((u8)58);
    con_put_2d(rtc_min()); con_putc((u8)58);
    con_put_2d(rtc_sec());
    con_puts(" UTC\n");
}

void cmd_cal() {
    vga_set_color(11, 0);
    con_puts("  "); cmd_date();
    vga_set_color(13, 0);
    con_puts("Su Mo Tu We Th Fr Sa\n");
    vga_set_color(15, 0);
    con_puts("       1  2  3  4  5\n");
    con_puts(" 6  7  8  9 10 11 12\n");
    con_puts("13 14 15 16 17 18 19\n");
    con_puts("20 21 22 23 24 25 26\n");
    con_puts("27 28 29 30 31\n");
    con_puts("uptime: "); con_put_u64(pit_ticks / (u64)100); con_puts("s\n");
}

int app_skip_spaces(u8* s, int len, int start) {
    let i = start;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= len || s[i] != (u8)32) { return i; }
        i = i + 1;
    }
    k_warn_limit("app_skip_sp");
    return i;
}

int app_parse_int(u8* s, int len, int start, int* out_next) {
    let i = app_skip_spaces(s, len, start);
    let neg = 0;
    let val = 0;
    if (i < len && s[i] == (u8)45) { neg = 1; i = i + 1; }
    let s2 = 0;
    while (s2 < limit_line_bytes()) {
        s2 = s2 + 1;
        if (i >= len || s[i] < (u8)48 || s[i] > (u8)57) {
            *out_next = i;
            if (neg != 0) { return 0 - val; }
            return val;
        }
        val = val * 10 + ((int)s[i] - 48);
        i = i + 1;
    }
    k_warn_limit("app_parse_int");
    return val;
}

void cmd_calc(u8* args, int len) {
    let pos = 0;
    let a = app_parse_int(args, len, 0, &pos);
    pos = app_skip_spaces(args, len, pos);
    if (pos >= len) {
        con_puts("usage: calc <a> <+|-|*|/|%> <b>\n");
        return;
    }
    let op = (int)args[pos];
    let p2 = pos + 1;
    let b = app_parse_int(args, len, p2, &p2);
    let res = 0;
    let ok = 1;
    if (op == 43) { res = a + b; }
    if (op == 45) { res = a - b; }
    if (op == 42) { res = a * b; }
    if (op == 47 && b != 0) { res = a / b; }
    if (op == 37 && b != 0) { res = a % b; }
    if (op != 43 && op != 45 && op != 42 && !(op == 47 && b != 0) && !(op == 37 && b != 0)) { ok = 0; }
    if (ok == 0) { con_puts("calc: bad operator or divide by zero\n"); return; }
    vga_set_color(10, 0);
    if (res < 0) { con_putc((u8)45); con_put_u64((u64)(0 - res)); }
    else { con_put_u64((u64)res); }
    vga_set_color(15, 0);
    con_putc((u8)10);
}

void app_put_hex8(int v) {
    let hi = (v >> 4) & 15;
    let lo = v & 15;
    if (hi < 10) { con_putc((u8)(48 + hi)); } else { con_putc((u8)(87 + hi)); }
    if (lo < 10) { con_putc((u8)(48 + lo)); } else { con_putc((u8)(87 + lo)); }
}

void app_hexdump_ascii(u8* data, int dlen, int off) {
    con_puts(" |");
    let k = 0;
    let s2 = 0;
    while (s2 < limit_procs()) {
        s2 = s2 + 1;
        if (k >= 16 || off + k >= dlen) { con_puts("|\n"); return; }
        let ch = data[off + k];
        if (ch >= (u8)32 && ch <= (u8)126) { con_putc(ch); } else { con_putc((u8)46); }
        k = k + 1;
    }
    k_warn_limit("hexdump_asc");
}

void app_hexdump_row(u8* data, int dlen, int off) {
    vga_set_color(11, 0);
    app_put_hex8((off >> 8) & 255);
    app_put_hex8(off & 255);
    vga_set_color(15, 0);
    con_puts(": ");
    let j = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps = steps + 1;
        if (j >= 16) {
            app_hexdump_ascii(data, dlen, off);
            return;
        }
        if (off + j < dlen) { app_put_hex8((int)data[off + j]); } else { con_puts("  "); }
        con_putc((u8)32);
        j = j + 1;
    }
    k_warn_limit("hexdump_row");
}

void cmd_hexdump(u8* arg, int alen) {
    let rlen = vfs_resolve_path(arg, alen, vfs_tmp_path);
    let id = ramfs_find(vfs_tmp_path, rlen);
    if (id < 0) { con_puts("hexdump: file not found\n"); return; }
    let data = ramfs_slot_ptr(id);
    let dlen = ramfs_dlen[id];
    let lim = dlen;
    if (lim > 256) { lim = 256; }
    let off = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps = steps + 1;
        if (off >= lim) { return; }
        app_hexdump_row(data, lim, off);
        off = off + 16;
    }
    k_warn_limit("cmd_hexdump");
}

void cmd_which(u8* arg, int alen) {
    if (alen <= 0) { con_puts("usage: which <cmd>\n"); return; }
    if (alen < 50) {
        buf_copy(ksh_bin_path, (u8*)"/bin/", 5);
        buf_copy((u8*)((int)ksh_bin_path + 5), arg, alen);
        if (ramfs_find(ksh_bin_path, 5 + alen) >= 0) {
            con_put_buf(ksh_bin_path, 5 + alen);
            con_putc((u8)10);
            return;
        }
    }
    con_put_buf(arg, alen);
    con_puts(": ksh built-in\n");
}
