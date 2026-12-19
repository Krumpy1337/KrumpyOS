int kfetch_count_files() {
    let count = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= limit_ramfs_files()) { return count; }
        if (ramfs_used[i] != 0) { count += 1; }
        i += 1;
    }
    k_warn_limit("kfetch_count_files");
    return count;
}

void kfetch_logo_part(int col, char* art, int lcol, char* label) {
    vga_set_color(col);
    con_puts(art);
    vga_set_color(lcol);
    con_puts(label);
    vga_set_color(0x0F);
}

void kfetch_print_file_line(char* path, char* fallback) {
    let id = ramfs_find((u8*)path, cstr_len(path));
    if (id < 0 || ramfs_dlen[id] <= 0) {
        con_puts(fallback);
        con_putc((u8)10);
        return;
    }
    let p = ramfs_slot_ptr(id);
    let n = ramfs_dlen[id];
    if (n > 0 && p[n - 1] == (u8)10) { n -= 1; }
    if (n > 0 && p[n - 1] == (u8)13) { n -= 1; }
    con_put_buf(p, n);
    con_putc((u8)10);
}

void kfetch_swatch() {
    con_puts("            ");
    vga_set_color(0xBB); con_puts("   ");
    vga_set_color(0xDD); con_puts("   ");
    vga_set_color(0xFF); con_puts("   ");
    vga_set_color(0xDD); con_puts("   ");
    vga_set_color(0xBB); con_puts("   ");
    vga_set_color(0x0F);
    con_putc((u8)10);
}

void kfetch_print_fs() {
    kfetch_logo_part(0x0B, "            ", 0x0B, "FS: ");
    if (blk_mode == 2) { con_puts("kfs3 (virtio-scsi, "); con_put_u64((u64)(kfs3_total_cl / 256)); con_puts(" MiB) - "); }
    else if (blk_mode == 3) { con_puts("kfs3 (AHCI SATA, "); con_put_u64((u64)(kfs3_total_cl / 256)); con_puts(" MiB) - "); }
    else if (blk_mode == 1) { con_puts("kfs3 (ATA PIO, "); con_put_u64((u64)(kfs3_total_cl / 256)); con_puts(" MiB) - "); }
    else { con_puts("ramfs - "); }
    con_put_u64((u64)kfetch_count_files());
    con_puts(" / ");
    con_put_u64((u64)RAMFS_MAX_FILES);
    con_puts(" files\n");
}

void cmd_kfetch() {
    con_putc((u8)10);
    vga_set_color(0x0B); con_puts("  ##   ##   ");
    vga_set_color(0x0D); con_put_buf(sys_user, sys_ulen);
    vga_set_color(0x0F); con_putc((u8)64);
    vga_set_color(0x0B); con_put_buf(sys_host, sys_hlen);
    con_putc((u8)10);
    vga_set_color(0x0F);
    kfetch_logo_part(0x0D, "  ##  ##    ", 0x0F, "----------\n");
    kfetch_logo_part(0x0D, "  ## ##     ", 0x0B, "OS: ");
    kfetch_print_file_line("/etc/version", "kOS");
    kfetch_logo_part(0x0F, "  ####      ", 0x0D, "Clock: ");
    cmd_date();
    let sig = (int)cpuid_eax((u32)1);
    let fam = ((sig >> 8) & 15) + ((sig >> 20) & 255);
    let mod = ((sig >> 4) & 15) | (((sig >> 16) & 15) << 4);
    kfetch_logo_part(0x0D, "  ## ##     ", 0x0F, "CPU: ");
    con_puts("x86_64 fam="); con_put_u64((u64)fam);
    con_puts(" mod="); con_put_u64((u64)mod);
    con_puts(" step="); con_put_u64((u64)(sig & 15));
    con_putc((u8)10);
    kfetch_logo_part(0x0D, "  ##  ##    ", 0x0D, "CR3: ");
    con_put_hex(read_cr3());
    con_putc((u8)10);
    let tot_kib = pmm_hw_frames * 4;
    if (tot_kib <= 0) { tot_kib = PMM_TOTAL_FRAMES * 4; }
    kfetch_logo_part(0x0B, "  ##   ##   ", 0x0B, "Memory: ");
    con_put_u64((u64)(pmm_used_frames * 4));
    con_puts(" / ");
    con_put_u64((u64)tot_kib);
    con_puts(" KiB (");
    con_put_u64((u64)(tot_kib / 1024));
    con_puts(" MiB)\n");
    kfetch_logo_part(0x0B, "            ", 0x0F, "Uptime: ");
    con_put_u64(pit_ticks / (u64)100);
    con_puts("s\n");
    kfetch_print_fs();
    kfetch_swatch();
    con_putc((u8)10);
}
