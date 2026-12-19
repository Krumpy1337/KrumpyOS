void app_put_bar(int used, int total, int width, int fg) {
    let fill = 0;
    if (total > 0) { fill = (used * width) / total; }
    if (fill > width) { fill = width; }
    con_putc((u8)91);
    vga_set_color(fg);
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= width) {
            vga_set_color(15);
            con_putc((u8)93);
            return;
        }
        if (i < fill) { con_putc((u8)35); }
        else { con_putc((u8)45); }
        i += 1;
    }
    k_warn_limit("app_put_bar");
}

void cmd_htop() {
    arch_tick_poll();
    let used_mib = (pmm_used_frames * 4) / 1024;
    let files = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) {
            vga_set_color(11);
            con_puts("=== kcore htop (system monitor) ===\n");
            vga_set_color(15);
            con_puts("RAM  "); app_put_bar(used_mib, 1024, 20, 10);
            con_puts(" "); con_put_u64((u64)used_mib); con_puts(" / 1024 MiB\n");
            con_puts("DISK "); app_put_bar(files, RAMFS_MAX_FILES, 20, 13);
            con_puts(" "); con_put_u64((u64)files); con_puts(" / 256 files (kfs3)\n");
            con_puts("UP   "); con_put_u64(pit_ticks / (u64)100);
            con_puts("s  |  NET ");
            if (vnet_ready != 0) { net_print_ip(net_ip); }
            else { con_puts("offline"); }
            con_puts("\n\n");
            vga_set_color(14);
            con_puts("PID  STATE   NAME\n");
            vga_set_color(15);
            cmd_ps();
            return;
        }
        if (ramfs_used[i] != 0) { files += 1; }
        i += 1;
    }
    k_warn_limit("cmd_htop");
}

void app_tree_entry(int i) {
    con_puts(" |- ");
    if (ramfs_isdir[i] != 0) {
        vga_set_color(11);
        con_put_buf(ramfs_name_ptr(i), ramfs_nlen[i]);
        con_puts("/\n");
        vga_set_color(15);
        return;
    }
    if (buf_starts_with(ramfs_name_ptr(i), ramfs_nlen[i], "/bin/")) { vga_set_color(10); }
    else { vga_set_color(15); }
    con_put_buf(ramfs_name_ptr(i), ramfs_nlen[i]);
    vga_set_color(7);
    con_puts("  ("); con_put_u64((u64)ramfs_dlen[i]); con_puts(" B)\n");
    vga_set_color(15);
}

void cmd_tree() {
    vga_set_color(11);
    con_puts("/\n");
    vga_set_color(15);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) { return; }
        if (ramfs_used[i] != 0) { app_tree_entry(i); }
        i += 1;
    }
    k_warn_limit("cmd_tree");
}

void cmd_history() {
    let start = 0;
    if (ksh_hist_count > 16) { start = ksh_hist_count - 16; }
    let i = start;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= ksh_hist_count) { return; }
        let slot = i % 16;
        vga_set_color(11);
        con_put_u64((u64)(i + 1));
        vga_set_color(15);
        con_puts("  ");
        con_put_buf((u8*)((int)ksh_hist + slot * 128), ksh_hist_len[slot]);
        con_putc((u8)10);
        i += 1;
    }
    k_warn_limit("cmd_history");
}

void sh_env_line(char* name, u8* val, int vlen) {
    assert(vlen >= 0 && vlen <= limit_line_bytes());
    assert((u8)name[0] != (u8)0);
    con_puts(name);
    con_putc((u8)61);
    con_put_buf(val, vlen);
    con_putc((u8)10);
}

void cmd_env() {
    ksh_home_refresh();
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    assert(path_is_canonical(ksh_home, ksh_home_len));
    sh_env_line("USER", sys_user, sys_ulen);
    sh_env_line("HOSTNAME", sys_host, sys_hlen);
    sh_env_line("PWD", vfs_cwd, vfs_cwd_len);
    sh_env_line("HOME", ksh_home, ksh_home_len);
    con_puts("SHELL=/bin/ksh\nTERM=kterm-16color\nPATH=/bin\n");
    sh_env_table(false);
}

void sh_env_table(bool declare) {
    assert(KSH_ENV_MAX > 0 && KSH_ENV_MAX <= limit_procs());
    assert(ksh_env_nlen[0] >= 0);
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= KSH_ENV_MAX) { return; }
        if (ksh_env_nlen[i] > 0) {
            if (declare) { con_puts("declare -x "); }
            con_put_buf(ksh_env_name_ptr(i), ksh_env_nlen[i]);
            con_putc((u8)61);
            if (declare) { con_putc((u8)34); }
            con_put_buf(ksh_env_val_ptr(i), ksh_env_vlen[i]);
            if (declare) { con_putc((u8)34); }
            con_putc((u8)10);
        }
        i += 1;
    }
    k_warn_limit("sh_env_table");
}

void sh_env_report(char* cmd, int r, u8* name, int nlen) {
    assert(r >= ENV_OK && r <= ENV_READONLY);
    assert(nlen >= 0 && nlen <= limit_line_bytes());
    if (r == ENV_OK) { return; }
    ksh_status = 1;
    con_puts("ksh: ");
    if (r == ENV_READONLY) { con_put_buf(name, nlen); con_puts(": readonly variable\n"); return; }
    con_puts(cmd);
    con_puts(": ");
    if (r == ENV_BAD_NAME) { con_putc((u8)96); con_put_buf(name, nlen); con_puts("': not a valid identifier\n"); return; }
    if (r == ENV_FULL) { con_puts("environment table full\n"); return; }
    con_put_buf(name, nlen);
    con_puts(": value too long\n");
}

void sh_export_one(u8* arg, int alen) {
    assert(alen > 0 && alen <= limit_line_bytes());
    assert(arg[0] != (u8)32);
    let eq = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (eq >= alen || arg[eq] == (u8)61) {
            if (eq >= alen && ksh_env_find(arg, alen) >= 0) { return; }
            let vstart = eq + 1;
            if (vstart > alen) { vstart = alen; }
            let r = ksh_env_set(arg, eq, (u8*)((int)arg + vstart), alen - vstart);
            sh_env_report("export", r, arg, eq);
            return;
        }
        eq += 1;
    }
    k_warn_limit("sh_export_one");
}

void cmd_export(u8* args, int len, bool unset) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(len == 0 || args[0] != (u8)32);
    if (len == 0 && !unset) { sh_env_table(true); return; }
    let alen = 0;
    let a = ksh_next_arg(args, len, 0, &alen);
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (a < 0) { return; }
        let arg = (u8*)((int)args + a);
        if (unset) { sh_env_report("unset", ksh_env_unset(arg, alen), arg, alen); }
        else { sh_export_one(arg, alen); }
        a = ksh_next_arg(args, len, a + alen, &alen);
    }
    k_warn_limit("cmd_export");
}

void cmd_echo(u8* args, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(len == 0 || args[0] != (u8)32);
    let newline = true;
    let s = 0;
    let n = len;
    if (buf_eq(args, len, "-n") || buf_starts_with(args, len, "-n ")) {
        newline = false;
        n = ksh_trim(args, len, 2, &s);
    }
    con_put_buf((u8*)((int)args + s), n);
    if (newline) { con_putc((u8)10); }
}

void cmd_basename(u8* args, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(len == 0 || args[0] != (u8)32);
    let plen = 0;
    let p = ksh_next_arg(args, len, 0, &plen);
    if (p < 0) { ksh_status = 1; con_puts("basename: missing operand\n"); return; }
    let slen = 0;
    let sfx = ksh_next_arg(args, len, p + plen, &slen);
    let e = ksh_strip_slashes(args, plen);
    let b = ksh_last_slash(args, e) + 1;
    if (e == 1 && args[0] == (u8)47) { b = 0; }
    let blen = e - b;
    if (sfx >= 0 && slen < blen && buf_eq_buf((u8*)((int)args + e - slen), slen, (u8*)((int)args + sfx), slen)) { blen -= slen; }
    con_put_buf((u8*)((int)args + b), blen);
    con_putc((u8)10);
}

void cmd_dirname(u8* args, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(len == 0 || args[0] != (u8)32);
    let plen = 0;
    let p = ksh_next_arg(args, len, 0, &plen);
    if (p < 0) { ksh_status = 1; con_puts("dirname: missing operand\n"); return; }
    let e = ksh_strip_slashes(args, plen);
    let d = ksh_last_slash(args, e);
    if (d < 0) { con_puts(".\n"); return; }
    let dl = ksh_strip_slashes(args, d);
    if (dl == 0) { dl = 1; }
    con_put_buf(args, dl);
    con_putc((u8)10);
}

bool ksh_exec_text(u8* name, int nlen, u8* args, int alen) {
    assert(nlen > 0 && nlen <= limit_line_bytes());
    assert(alen >= 0 && alen <= limit_line_bytes());
    if (buf_eq(name, nlen, "echo")) { cmd_echo(args, alen); return true; }
    if (buf_eq(name, nlen, "true")) { ksh_status = 0; return true; }
    if (buf_eq(name, nlen, "false")) { ksh_status = 1; return true; }
    if (buf_eq(name, nlen, "env")) { cmd_env(); return true; }
    if (buf_eq(name, nlen, "export")) { cmd_export(args, alen, false); return true; }
    if (buf_eq(name, nlen, "unset")) { cmd_export(args, alen, true); return true; }
    if (buf_eq(name, nlen, "basename")) { cmd_basename(args, alen); return true; }
    if (buf_eq(name, nlen, "dirname")) { cmd_dirname(args, alen); return true; }
    return false;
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
        steps += 1;
        if (pit_ticks - t0 >= (u64)ticks) {
            outb((u16)0x61, (u8)(tmp & 0xFC));
            return;
        }
        arch_tick_poll();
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
    vga_set_color(11);
    con_puts("  "); cmd_date();
    vga_set_color(13);
    con_puts("Su Mo Tu We Th Fr Sa\n");
    vga_set_color(15);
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
        steps += 1;
        if (i >= len || s[i] != (u8)32) { return i; }
        i += 1;
    }
    k_warn_limit("app_skip_sp");
    return i;
}

int app_parse_int(u8* s, int len, int start, int* out_next) {
    let i = app_skip_spaces(s, len, start);
    let neg = 0;
    let val = 0;
    if (i < len && s[i] == (u8)45) { neg = 1; i += 1; }
    let s2 = 0;
    while (s2 < limit_line_bytes()) {
        s2 += 1;
        if (i >= len || s[i] < (u8)48 || s[i] > (u8)57) {
            *out_next = i;
            if (neg != 0) { return 0 - val; }
            return val;
        }
        val = val * 10 + ((int)s[i] - 48);
        i += 1;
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
    vga_set_color(10);
    if (res < 0) { con_putc((u8)45); con_put_u64((u64)(0 - res)); }
    else { con_put_u64((u64)res); }
    vga_set_color(15);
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
        s2 += 1;
        if (k >= 16 || off + k >= dlen) { con_puts("|\n"); return; }
        let ch = data[off + k];
        if (ch >= (u8)32 && ch <= (u8)126) { con_putc(ch); } else { con_putc((u8)46); }
        k += 1;
    }
    k_warn_limit("hexdump_asc");
}

void app_hexdump_row(u8* data, int dlen, int off) {
    vga_set_color(11);
    app_put_hex8((off >> 8) & 255);
    app_put_hex8(off & 255);
    vga_set_color(15);
    con_puts(": ");
    let j = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (j >= 16) {
            app_hexdump_ascii(data, dlen, off);
            return;
        }
        if (off + j < dlen) { app_put_hex8((int)data[off + j]); } else { con_puts("  "); }
        con_putc((u8)32);
        j += 1;
    }
    k_warn_limit("hexdump_row");
}

void cmd_hexdump(u8* arg, int alen) {
    assert(alen >= 0 && alen <= limit_line_bytes());
    assert(path_is_canonical(vfs_cwd, vfs_cwd_len));
    let id = sh_open_file("hexdump", "", arg, alen);
    if (id < 0) { return; }
    let data = ramfs_slot_ptr(id);
    let dlen = ramfs_dlen[id];
    let lim = dlen;
    if (lim > 256) { lim = 256; }
    let off = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (off >= lim) { return; }
        app_hexdump_row(data, lim, off);
        off += 16;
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

void cmd_head_tail(u8* args, int len, bool tail) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(con_redir_slot == -1 || ramfs_used[con_redir_slot] != 0);
    let cmd = "head";
    if (tail) { cmd = "tail"; }
    let count = 10;
    let rest = 0;
    if (ksh_parse_count(args, len, &count, &rest) != 0) { ksh_status = 1; con_puts(cmd); con_puts(": invalid number of lines\n"); return; }
    let flen = 0;
    let f = ksh_next_arg(args, len, rest, &flen);
    if (f < 0) { ksh_status = 1; con_puts(cmd); con_puts(": missing operand\n"); return; }
    let slot = sh_open_file(cmd, "cannot open", (u8*)((int)args + f), flen);
    if (slot < 0) { return; }
    let data = ramfs_slot_ptr(slot);
    let n = ramfs_dlen[slot];
    if (tail) {
        let s = ksh_tail_start(data, n, count);
        con_put_buf_long((u8*)((int)data + s), n - s);
        return;
    }
    con_put_buf_long(data, ksh_head_end(data, n, count));
}

bool cu_line_has(u8* line, int llen, u8* pat, int plen) {
    if (plen <= 0 || plen > llen) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i + plen > llen) { return false; }
        if (buf_eq_buf((u8*)((int)line + i), plen, pat, plen)) { return true; }
        i += 1;
    }
    k_warn_limit("cu_line_has");
    return false;
}

void cmd_grep(u8* args, int len) {
    assert(len >= 0 && len <= limit_line_bytes());
    assert(con_redir_slot == -1 || ramfs_used[con_redir_slot] != 0);
    let sp = cu_find_space(args, len);
    if (sp <= 0 || sp + 1 >= len) { con_puts("usage: grep <pat> <file>\n"); return; }
    let id = sh_open_file("grep", "", (u8*)((int)args + sp + 1), len - sp - 1);
    if (id < 0) { return; }
    let data = ramfs_slot_ptr(id);
    let n = ramfs_dlen[id];
    let ls = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps += 1;
        if (i >= n) {
            if (i > ls && cu_line_has((u8*)((int)data + ls), i - ls, args, sp)) {
                con_put_buf_long((u8*)((int)data + ls), i - ls);
                con_putc((u8)10);
            }
            return;
        }
        if (data[i] == (u8)10) {
            if (cu_line_has((u8*)((int)data + ls), i - ls, args, sp)) {
                con_put_buf_long((u8*)((int)data + ls), i - ls);
                con_putc((u8)10);
            }
            ls = i + 1;
        }
        i += 1;
    }
    k_warn_limit("cmd_grep");
}

void cmd_df() {
    let used_slots = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) {
            let tot_kib = kfs3_total_cl * 4;
            let used_kib = kfs3_used_cl * 4;
            let free_kib = tot_kib - used_kib;
            if (free_kib < 0) { free_kib = 0; }
            con_puts("Filesystem  Files    Total        Used        Avail       Mount\n");
            con_puts("kfs3        ");
            con_put_u64((u64)used_slots); con_puts("/256   ");
            con_put_u64((u64)(tot_kib / 1024)); con_puts(" MiB     ");
            con_put_u64((u64)used_kib); con_puts(" KiB     ");
            con_put_u64((u64)(free_kib / 1024)); con_puts(" MiB     /\n");
            return;
        }
        if (ramfs_used[i] != 0) { used_slots += 1; }
        i += 1;
    }
    k_warn_limit("cmd_df");
}

void cmd_free() {
    let tot = PMM_TOTAL_FRAMES * 4;
    let used = pmm_used_frames * 4;
    let fr = pmm_free_frames() * 4;
    con_puts("       total      used      free\n");
    con_puts("Mem:   ");
    con_put_u64((u64)tot); con_puts(" KiB  ");
    con_put_u64((u64)used); con_puts(" KiB  ");
    con_put_u64((u64)fr); con_puts(" KiB\n");
}

void cmd_su(u8* name, int len) {
    if (len <= 0) { return; }
    let clen = len;
    if (clen > 31) { clen = 31; }
    buf_copy(sys_user, name, clen);
    sys_ulen = clen;
}

void cmd_set_hostname(u8* name, int len) {
    if (len <= 0) { con_put_buf(sys_host, sys_hlen); con_putc((u8)10); return; }
    let clen = len;
    if (clen > 31) { clen = 31; }
    buf_copy(sys_host, name, clen);
    sys_hlen = clen;
}
