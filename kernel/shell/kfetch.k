int kfetch_count_files() {
    let count = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) {
            return count;
        }
        if (ramfs_used[i] != 0) {
            count = count + 1;
        }
        i = i + 1;
    }
    k_warn_limit("kfetch_count_files");
    return count;
}

void kfetch_logo_part(char* art, char* label) {
    vga_set_color(0x0B);
    con_puts(art);
    vga_set_color(0x0E);
    con_puts(label);
    vga_set_color(0x0F);
}

void kfetch_swatch() {
    con_puts("              ");
    let c = 1;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (c > 7) {
            vga_set_color(0x0F);
            con_putc((u8)10);
            return;
        }
        vga_set_color(c | (c << 4));
        con_puts("  ");
        c = c + 1;
    }
    k_warn_limit("kfetch_swatch");
}

void cmd_kfetch() {
    con_putc((u8)10);
    vga_set_color(0x0B);
    con_puts("  ##   ##   ");
    vga_set_color(0x0E);
    con_put_buf(sys_user, sys_ulen);
    con_putc((u8)64);
    con_put_buf(sys_host, sys_hlen);
    con_putc((u8)10);
    vga_set_color(0x0F);
    kfetch_logo_part("  ##  ##    ", "----------\n");
    kfetch_logo_part("  ## ##     ", "OS: ");
    con_puts("kcore 0.1.0 x86_64\n");
    kfetch_logo_part("  ####      ", "Shell: ");
    con_puts("ksh\n");
    kfetch_logo_part("  ## ##     ", "Editor: ");
    con_puts("ked\n");
    kfetch_logo_part("  ##  ##    ", "CPU: ");
    con_puts("x86_64 (cpuid leaf ");
    con_put_u64((u64)cpuid_eax((u32)0));
    con_puts(")\n");
    kfetch_logo_part("  ##   ##   ", "CR3: ");
    con_put_hex(read_cr3());
    con_putc((u8)10);
    kfetch_logo_part("            ", "Memory: ");
    con_put_u64((u64)(pmm_used_frames * 4));
    con_puts(" / 32768 KiB\n");
    kfetch_logo_part("            ", "Ticks: ");
    con_put_u64(pit_ticks);
    con_puts(" (100Hz)\n");
    kfetch_logo_part("            ", "FS: ");
    if (blk_mode == 2) {
        con_puts("kfs (virtio-scsi) - ");
    } else if (blk_mode == 1) {
        con_puts("kfs (ATA PIO) - ");
    } else {
        con_puts("ramfs - ");
    }
    con_put_u64((u64)kfetch_count_files());
    con_puts(" / 16 files\n");
    kfetch_swatch();
    con_putc((u8)10);
}
