static u8 kpkg_host[64];
static int kpkg_hlen;
static int kpkg_port;
static u8 kpkg_path[64];

void kpkg_parse_port(u8* spec, int start, int len) {
    let p = 0;
    let j = start;
    let s2 = 0;
    while (s2 < limit_swatch()) {
        s2 += 1;
        if (j >= len) {
            if (p > 0) { kpkg_port = p; }
            return;
        }
        let ch = (int)spec[j];
        if (ch >= 48 && ch <= 57) { p = p * 10 + (ch - 48); }
        j += 1;
    }
    k_warn_limit("kpkg_port");
}

void kpkg_parse_repo(u8* spec, int len) {
    kpkg_port = 80;
    let colon = -1;
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len) {
            let hlen = len;
            if (colon >= 0) { hlen = colon; }
            if (hlen > 63) { hlen = 63; }
            buf_copy(kpkg_host, spec, hlen);
            kpkg_hlen = hlen;
            if (colon >= 0) { kpkg_parse_port(spec, colon + 1, len); }
            return;
        }
        if (spec[i] == (u8)58) { colon = i; }
        i += 1;
    }
    k_warn_limit("kpkg_parse_repo");
}

void kpkg_load_conf() {
    if (kpkg_hlen > 0) { return; }
    let id = ramfs_find((u8*)"/etc/kpkg.conf", 14);
    if (id < 0 || ramfs_dlen[id] <= 0) { return; }
    let clen = sys_trim_nl(ramfs_slot_ptr(id), ramfs_dlen[id]);
    if (clen > 0) { kpkg_parse_repo(ramfs_slot_ptr(id), clen); }
}

void kpkg_save_file(u8* path, int plen, u8* data, int dlen) {
    assert(plen > 0 && plen <= 64);
    assert(dlen >= 0);
    let id = -1;
    let r = vfs_open_create(path, plen, &id);
    if (r != VFS_OK) { vfs_report("kpkg", path, plen, r); return; }
    let n = dlen;
    if (n > RAMFS_SLOT_BYTES) { n = RAMFS_SLOT_BYTES; }
    buf_copy(ramfs_slot_ptr(id), data, n);
    ramfs_dlen[id] = n;
    kfs_sync_slot(id);
    con_puts("kpkg: installed ");
    con_put_buf(path, plen);
    con_puts(" (");
    con_put_u64((u64)n);
    con_puts(" B)\n");
}

void kpkg_update() {
    kpkg_load_conf();
    if (kpkg_hlen == 0) {
        con_puts("kpkg: no repo set (run: kpkg repo <ip[:port]>)\n");
        return;
    }
    let n = http_get_port(kpkg_host, kpkg_hlen, kpkg_port, (u8*)"/index.txt", 10);
    if (n <= 0 || !http_status_ok(http_buf, n)) {
        con_puts("kpkg: failed to fetch /index.txt\n");
        return;
    }
    let boff = http_body_offset(http_buf, n);
    if (boff < 0) { con_puts("kpkg: bad HTTP response\n"); return; }
    kpkg_save_file((u8*)"/etc/kpkg.idx", 13, (u8*)((int)http_buf + boff), n - boff);
}

bool kpkg_install_remote(u8* pkg, int plen) {
    kpkg_load_conf();
    if (kpkg_hlen == 0) { return false; }
    buf_copy(kpkg_path, (u8*)"/pkgs/", 6);
    let clen = plen;
    if (clen > 50) { clen = 50; }
    buf_copy((u8*)((int)kpkg_path + 6), pkg, clen);
    let n = http_get_port(kpkg_host, kpkg_hlen, kpkg_port, kpkg_path, 6 + clen);
    if (n <= 0 || !http_status_ok(http_buf, n)) { return false; }
    let boff = http_body_offset(http_buf, n);
    if (boff < 0) { return false; }
    let body = (u8*)((int)http_buf + boff);
    let blen = n - boff;
    if ((blen >= 4 && body[0] == (u8)0x7F && body[1] == (u8)69 && body[2] == (u8)76 && body[3] == (u8)70) || buf_eq(pkg, plen, "kwm") || buf_eq(pkg, plen, "kterm")) {
        buf_copy(kpkg_path, (u8*)"/bin/", 5);
        buf_copy((u8*)((int)kpkg_path + 5), pkg, clen);
        kpkg_save_file(kpkg_path, 5 + clen, body, blen);
        return true;
    }
    buf_copy(kpkg_path, pkg, clen);
    kpkg_save_file(kpkg_path, clen, body, blen);
    return true;
}

void kpkg_list() {
    let idx = ramfs_find((u8*)"/etc/kpkg.idx", 13);
    if (idx >= 0 && ramfs_dlen[idx] > 0) {
        con_puts("remote repo index:\n");
        con_put_buf_long(ramfs_slot_ptr(idx), ramfs_dlen[idx]);
        con_putc((u8)10);
    }
    con_puts("built-in packages:\n");
    con_puts("  kwm      Window Maker desktop environment (/bin/kwm)\n");
    con_puts("  kterm    Kitty-style terminal for kwm (/bin/kterm)\n");
    con_puts("  fib      fibonacci calculator (fib.k)\n");
    con_puts("  bench    loop benchmark (bench.k)\n");
    con_puts("  sysinfo  cpu & tsc report (sysinfo.k)\n");
}

void kpkg_install_builtin(u8* pkg, int plen) {
    if (buf_eq(pkg, plen, "kwm")) {
        let s = "kwm 0.1.0 Window Maker desktop environment\n";
        kpkg_save_file((u8*)"/bin/kwm", 8, (u8*)s, cstr_len(s));
        con_puts("tip: run 'kwm' (or 'kwm 1080p'), or 'ksvc enable kwm' to auto-start on boot\n");
        return;
    }
    if (buf_eq(pkg, plen, "kterm")) {
        let s = "kterm 0.1.0 Kitty-style terminal\n";
        kpkg_save_file((u8*)"/bin/kterm", 10, (u8*)s, cstr_len(s));
        return;
    }
    if (buf_eq(pkg, plen, "fib")) {
        let s = "int main() {\n    let a = 0; let b = 1;\n    for (let i = 0; i < 10; i += 1) { let t = a + b; a = b; b = t; }\n    print(\"fib(10) = \"); print_int(a); print(\"\\n\"); return a;\n}\n";
        kpkg_save_file((u8*)"fib.k", 5, (u8*)s, cstr_len(s));
        return;
    }
    if (buf_eq(pkg, plen, "bench")) {
        let s = "int main() {\n    let t0 = rdtsc(); let s = 0; let i = 0;\n    while (i < 1000) { s = s + i; i = i + 1; }\n    print(\"sum=\"); print_int(s); print(\" cycles=\"); print_int(rdtsc() - t0); print(\"\\n\"); return 0;\n}\n";
        kpkg_save_file((u8*)"bench.k", 7, (u8*)s, cstr_len(s));
        return;
    }
    if (buf_eq(pkg, plen, "sysinfo")) {
        let s = "int main() {\n    print(\"cpuid=\"); print_int(cpuid_eax(0)); print(\" tsc=\"); print_int(rdtsc()); print(\"\\n\"); return 0;\n}\n";
        kpkg_save_file((u8*)"sysinfo.k", 9, (u8*)s, cstr_len(s));
        return;
    }
    con_puts("kpkg: package not found: ");
    con_put_buf(pkg, plen);
    con_putc((u8)10);
}

void kpkg_copy_large(u8* dst, u8* src, int len) {
    let i = 0;
    let steps = 0;
    while (steps < limit_fb_pixels()) {
        steps += 1;
        if (i >= len) { return; }
        dst[i] = src[i];
        i += 1;
    }
    k_warn_limit("kpkg_copy_lg");
}

void kpkg_upgrade_kernel() {
    if (blk_mode == 0) {
        con_puts("kpkg upgrade: no disk detected\n");
        return;
    }
    kpkg_load_conf();
    if (kpkg_hlen == 0) {
        con_puts("kpkg upgrade: no repo set (run: kpkg repo <ip>)\n");
        return;
    }
    con_puts("kpkg: downloading /pkgs/kcore.elf...\n");
    let stage = (u8*)0x00010000;
    let n = http_get_into(kpkg_host, kpkg_hlen, kpkg_port, (u8*)"/pkgs/kcore.elf", 15, stage, 393216);
    if (n <= 64 || !http_status_ok(stage, n)) {
        con_puts("kpkg upgrade: failed to download /pkgs/kcore.elf\n");
        return;
    }
    let boff = http_body_offset(stage, n);
    if (boff < 0) { con_puts("kpkg upgrade: bad HTTP response\n"); return; }
    let blen = n - boff;
    if (blen < 65536) {
        con_puts("kpkg upgrade: truncated kernel download (");
        con_put_u64((u64)blen);
        con_puts(" B), aborting flash\n");
        return;
    }
    kpkg_copy_large(stage, (u8*)((int)stage + boff), blen);
    if (stage[0] != (u8)0x7F || stage[1] != (u8)69 || stage[2] != (u8)76 || stage[3] != (u8)70) {
        con_puts("kpkg upgrade: downloaded file is not a valid ELF kernel\n");
        return;
    }
    con_puts("kpkg: flashing kboot MBR + kcore.elf (");
    con_put_u64((u64)blen);
    con_puts(" B)...\n");
    if (!ki_write_boot_kernel()) {
        con_puts("kpkg upgrade: disk write failed\n");
        return;
    }
    con_puts("kpkg: kernel upgraded! run 'reboot' to boot new kcore.\n");
}

void kpkg_install_one_pkg(u8* p, int pl) {
    if (pl <= 0) { return; }
    if (buf_eq(p, pl, "kcore")) { kpkg_upgrade_kernel(); return; }
    if (kpkg_install_remote(p, pl)) { return; }
    kpkg_install_builtin(p, pl);
}

void kpkg_install_list(u8* args, int len) {
    let start = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len) {
            kpkg_install_one_pkg((u8*)((int)args + start), i - start);
            return;
        }
        if (args[i] == (u8)32) {
            kpkg_install_one_pkg((u8*)((int)args + start), i - start);
            start = i + 1;
        }
        i += 1;
    }
    k_warn_limit("kpkg_inst_list");
}

void cmd_kpkg(u8* args, int len) {
    if (buf_eq(args, len, "list") || len == 0) { kpkg_list(); return; }
    if (buf_eq(args, len, "update")) { kpkg_update(); return; }
    if (buf_eq(args, len, "upgrade")) { kpkg_upgrade_kernel(); return; }
    if (buf_starts_with(args, len, "repo ")) {
        let spec = (u8*)((int)args + 5);
        let slen = len - 5;
        if (buf_starts_with(spec, slen, "http://")) { spec = (u8*)((int)spec + 7); slen -= 7; }
        if (buf_starts_with(spec, slen, "https://")) { spec = (u8*)((int)spec + 8); slen -= 8; }
        kpkg_parse_repo(spec, slen);
        kpkg_save_file((u8*)"/etc/kpkg.conf", 14, spec, slen);
        return;
    }
    if (buf_starts_with(args, len, "install ")) {
        kpkg_install_list((u8*)((int)args + 8), len - 8);
        return;
    }
    if (buf_starts_with(args, len, "remove ")) {
        vfs_rm((u8*)((int)args + 7), len - 7);
        return;
    }
    con_puts("usage: kpkg repo <host> | update | upgrade | list | install <pkg> | remove <file>\n");
}
