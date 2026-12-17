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

void kfetch_logo_part(int col, char* art, int lcol, char* label) {
    vga_set_color(col);
    con_puts(art);
    vga_set_color(lcol);
    con_puts(label);
    vga_set_color(0x0F);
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

void cmd_kfetch() {
    con_putc((u8)10);
    vga_set_color(0x0B);
    con_puts("  ##   ##   ");
    vga_set_color(0x0D);
    con_put_buf(sys_user, sys_ulen);
    vga_set_color(0x0F);
    con_putc((u8)64);
    vga_set_color(0x0B);
    con_put_buf(sys_host, sys_hlen);
    con_putc((u8)10);
    vga_set_color(0x0F);
    kfetch_logo_part(0x0D, "  ##  ##    ", 0x0F, "----------\n");
    kfetch_logo_part(0x0D, "  ## ##     ", 0x0B, "OS: ");
    con_puts("kOS 0.2.0 (kcore x86_64)\n");
    kfetch_logo_part(0x0F, "  ####      ", 0x0D, "Shell: ");
    con_puts("ksh\n");
    kfetch_logo_part(0x0D, "  ## ##     ", 0x0F, "Editor: ");
    con_puts("ked\n");
    kfetch_logo_part(0x0D, "  ##  ##    ", 0x0D, "CPU: ");
    con_puts("x86_64 (cpuid leaf ");
    con_put_u64((u64)cpuid_eax((u32)0));
    con_puts(")\n");
    kfetch_logo_part(0x0B, "  ##   ##   ", 0x0B, "CR3: ");
    con_put_hex(read_cr3());
    con_putc((u8)10);
    kfetch_logo_part(0x0B, "            ", 0x0D, "Memory: ");
    con_put_u64((u64)(pmm_used_frames * 4));
    con_puts(" / 1048576 KiB (1 GiB)\n");
    kfetch_logo_part(0x0B, "            ", 0x0F, "Ticks: ");
    con_put_u64(pit_ticks);
    con_puts(" (100Hz)\n");
    kfetch_logo_part(0x0B, "            ", 0x0B, "FS: ");
    if (blk_mode == 2) {
        con_puts("kfs3 (virtio-scsi, ");
        con_put_u64((u64)(kfs3_total_cl / 256));
        con_puts(" MiB) - ");
    } else if (blk_mode == 3) {
        con_puts("kfs3 (AHCI SATA, ");
        con_put_u64((u64)(kfs3_total_cl / 256));
        con_puts(" MiB) - ");
    } else if (blk_mode == 1) {
        con_puts("kfs3 (ATA PIO, ");
        con_put_u64((u64)(kfs3_total_cl / 256));
        con_puts(" MiB) - ");
    } else {
        con_puts("ramfs - ");
    }
    con_put_u64((u64)kfetch_count_files());
    con_puts(" / 256 files\n");
    kfetch_swatch();
    con_putc((u8)10);
}
