extern u64 k_rt_reserve(int bytes);
extern int k_rt_argc();
extern int k_rt_argv(int idx, u8* buf, int cap);
extern int k_rt_read_file(u8* path, int plen, u8* dst, int cap);
extern int k_rt_write_file(u8* path, int plen, u8* src, int len);

const IMG_SECS = 73728;
const IMG_BYTES = 37748736;
const ESP_LBA = 2048;
const ESP_SECS = 71646;
const FAT_SECS = 552;

static u8* img;
static u8* efi_bin;
static u8* elf_bin;
static u8 p_efi[256];
static u8 p_elf[256];
static u8 p_out[256];

void put16(int off, int v) {
    img[off] = (u8)(v & 0xFF);
    img[off + 1] = (u8)((v >> 8) & 0xFF);
}

void put32(int off, int v) {
    put16(off, v);
    put16(off + 2, (v >> 16) & 0xFFFF);
}

void put64(int off, u64 v) {
    put32(off, (int)(v & (u64)0xFFFFFFFF));
    put32(off + 4, (int)((v >> (u64)32) & (u64)0xFFFFFFFF));
}

void put_str(int off, char* s, int len) {
    let i = 0;
    let steps = 0;
    while (steps < 64) {
        steps = steps + 1;
        if (i >= len) { return; }
        img[off + i] = (u8)s[i];
        i = i + 1;
    }
}

void copy_in(int off, u8* src, int len) {
    let i = 0;
    let steps = 0;
    while (steps < 2097152) {
        steps = steps + 1;
        if (i >= len) { return; }
        img[off + i] = src[i];
        i = i + 1;
    }
}

u32 crc32_buf(int off, int len) {
    let crc = (u32)0xFFFFFFFF;
    let i = 0;
    let steps = 0;
    while (steps < 20000) {
        steps = steps + 1;
        if (i >= len) { return crc ^ (u32)0xFFFFFFFF; }
        crc = crc ^ (u32)img[off + i];
        for (let b = 0; b < 8; b += 1) {
            if ((crc & (u32)1) != (u32)0) {
                crc = (crc >> (u32)1) ^ (u32)0xEDB88320;
            } else {
                crc = crc >> (u32)1;
            }
        }
        i = i + 1;
    }
    return crc ^ (u32)0xFFFFFFFF;
}

void put_guid(int off, int d1, int d2, int d3, int b0, int b1, int b2, int b3, int b4, int b5, int b6, int b7) {
    put32(off, d1); put16(off + 4, d2); put16(off + 6, d3);
    img[off + 8] = (u8)b0; img[off + 9] = (u8)b1; img[off + 10] = (u8)b2; img[off + 11] = (u8)b3;
    img[off + 12] = (u8)b4; img[off + 13] = (u8)b5; img[off + 14] = (u8)b6; img[off + 15] = (u8)b7;
}

void build_gpt() {
    // LBA 0: Protective MBR (0xEE)
    img[446] = (u8)0x00; img[447] = (u8)0x00; img[448] = (u8)0x02; img[449] = (u8)0x00;
    img[450] = (u8)0xEE; img[451] = (u8)0xFF; img[452] = (u8)0xFF; img[453] = (u8)0xFF;
    put32(454, 1); put32(458, IMG_SECS - 1);
    img[510] = (u8)0x55; img[511] = (u8)0xAA;

    // LBA 2..33: Partition Entry 0 (EFI System Partition)
    let p0 = 2 * 512;
    put_guid(p0, 0xC12A7328, 0xF81F, 0x11D2, 0xBA, 0x4B, 0x00, 0xA0, 0xC9, 0x3E, 0xC9, 0x3B);
    put_guid(p0 + 16, 0x4B434F52, 0x4531, 0x4000, 0x80, 0x01, 0x00, 0x11, 0x22, 0x33, 0x44, 0x55);
    put64(p0 + 32, (u64)ESP_LBA);
    put64(p0 + 40, (u64)(ESP_LBA + ESP_SECS - 1));
    put64(p0 + 48, (u64)0);
    // UTF-16LE "KCORE-EFI"
    put16(p0 + 56, 75); put16(p0 + 58, 67); put16(p0 + 60, 79); put16(p0 + 62, 82);
    put16(p0 + 64, 69); put16(p0 + 66, 45); put16(p0 + 68, 69); put16(p0 + 70, 70); put16(p0 + 72, 73);
    let bkp_pe_lba = IMG_SECS - 33;
    copy_in(bkp_pe_lba * 512, (u8*)((int)img + p0), 16384);
    let pe_crc = (int)crc32_buf(p0, 16384);

    // Primary GPT Header (LBA 1)
    let h1 = 512;
    put_str(h1, "EFI PART", 8);
    put32(h1 + 8, 0x00010000); put32(h1 + 12, 92);
    put64(h1 + 24, (u64)1); put64(h1 + 32, (u64)(IMG_SECS - 1));
    put64(h1 + 40, (u64)34); put64(h1 + 48, (u64)(IMG_SECS - 34));
    put_guid(h1 + 56, 0x4B434F52, 0x4530, 0x4000, 0x80, 0x00, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF);
    put64(h1 + 72, (u64)2); put32(h1 + 80, 128); put32(h1 + 84, 128); put32(h1 + 88, pe_crc);
    put32(h1 + 16, (int)crc32_buf(h1, 92));

    // Backup GPT Header (LBA IMG_SECS - 1)
    let h2 = (IMG_SECS - 1) * 512;
    copy_in(h2, (u8*)((int)img + h1), 92);
    put32(h2 + 16, 0);
    put64(h2 + 24, (u64)(IMG_SECS - 1)); put64(h2 + 32, (u64)1); put64(h2 + 72, (u64)bkp_pe_lba);
    put32(h2 + 16, (int)crc32_buf(h2, 92));
}

void fat32_set(int fat1_off, int clus, int val) {
    put32(fat1_off + clus * 4, val);
    put32(fat1_off + FAT_SECS * 512 + clus * 4, val);
}

void fat32_chain(int fat1_off, int start, int count) {
    for (let i = 0; i < count; i += 1) {
        if (i + 1 < count) { fat32_set(fat1_off, start + i, start + i + 1); }
        else { fat32_set(fat1_off, start + i, 0x0FFFFFFF); }
    }
}

void dir_entry(int off, char* name11, int attr, int clus, int size) {
    put_str(off, name11, 11);
    img[off + 11] = (u8)attr;
    put16(off + 20, (clus >> 16) & 0xFFFF);
    put16(off + 26, clus & 0xFFFF);
    put32(off + 28, size);
}

void build_fat32(int elf_sz, int efi_sz) {
    let base = ESP_LBA * 512;
    // FAT32 BPB (Sector 0 of ESP)
    img[base] = (u8)0xEB; img[base + 1] = (u8)0x58; img[base + 2] = (u8)0x90;
    put_str(base + 3, "MSDOS5.0", 8);
    put16(base + 11, 512); img[base + 13] = (u8)1;
    put16(base + 14, 32); img[base + 16] = (u8)2;
    put16(base + 17, 0); put16(base + 19, 0);
    img[base + 21] = (u8)0xF8; put16(base + 22, 0);
    put16(base + 24, 32); put16(base + 26, 64);
    put32(base + 28, ESP_LBA); put32(base + 32, ESP_SECS);
    put32(base + 36, FAT_SECS); put16(base + 40, 0); put16(base + 42, 0);
    put32(base + 44, 2); put16(base + 48, 1); put16(base + 50, 6);
    img[base + 64] = (u8)0x80; img[base + 66] = (u8)0x29;
    put32(base + 67, 0x4B434F52);
    put_str(base + 71, "KCORE-EFI  ", 11);
    put_str(base + 82, "FAT32   ", 8);
    img[base + 510] = (u8)0x55; img[base + 511] = (u8)0xAA;

    // FSInfo sector (Sector 1 of ESP)
    let fsi = base + 512;
    put32(fsi, 0x41615252);
    put32(fsi + 484, 0x61417272);
    put32(fsi + 488, 0xFFFFFFFF);
    put32(fsi + 492, 0xFFFFFFFF);
    img[fsi + 510] = (u8)0x55; img[fsi + 511] = (u8)0xAA;

    // Backup boot sector (Sector 6 of ESP)
    copy_in(base + 6 * 512, (u8*)((int)img + base), 512);

    let fat1 = base + 32 * 512;
    let data = base + (32 + 2 * FAT_SECS) * 512;
    fat32_set(fat1, 0, 0x0FFFFFF8);
    fat32_set(fat1, 1, 0x0FFFFFFF);
    fat32_set(fat1, 2, 0x0FFFFFFF);
    fat32_set(fat1, 3, 0x0FFFFFFF);
    fat32_set(fat1, 4, 0x0FFFFFFF);

    let elf_clus = (elf_sz + 511) / 512;
    let efi_clus = (efi_sz + 511) / 512;
    let efi_start = 5 + elf_clus;
    fat32_chain(fat1, 5, elf_clus);
    fat32_chain(fat1, efi_start, efi_clus);

    // Cluster 2 (Root dir \): volume label + EFI/ + KCORE.ELF
    dir_entry(data, "KCORE-EFI  ", 0x08, 0, 0);
    dir_entry(data + 32, "EFI        ", 0x10, 3, 0);
    dir_entry(data + 64, "KCORE   ELF", 0x20, 5, elf_sz);

    // Cluster 3 (\EFI): ., .., BOOT/
    let c3 = data + 512;
    dir_entry(c3, ".          ", 0x10, 3, 0);
    dir_entry(c3 + 32, "..         ", 0x10, 0, 0);
    dir_entry(c3 + 64, "BOOT       ", 0x10, 4, 0);

    // Cluster 4 (\EFI\BOOT): ., .., BOOTX64.EFI or BOOTAA64.EFI
    let c4 = data + 1024;
    dir_entry(c4, ".          ", 0x10, 4, 0);
    dir_entry(c4 + 32, "..         ", 0x10, 3, 0);
    if ((int)efi_bin[68] == 0x64 && (int)efi_bin[69] == 0xAA) {
        dir_entry(c4 + 64, "BOOTAA64EFI", 0x20, efi_start, efi_sz);
    } else {
        dir_entry(c4 + 64, "BOOTX64 EFI", 0x20, efi_start, efi_sz);
    }

    // File data
    copy_in(data + 3 * 512, elf_bin, elf_sz);
    copy_in(data + (efi_start - 2) * 512, efi_bin, efi_sz);
}

int main() {
    if (k_rt_argc() < 4) {
        print("usage: kboot_gpt <BOOTX64.EFI> <kcore.elf> <out.img>\n");
        return 1;
    }
    let arena = k_rt_reserve(IMG_BYTES + 4194304);
    assert(arena != (u64)0);
    img = (u8*)arena;
    efi_bin = (u8*)(arena + (u64)IMG_BYTES);
    elf_bin = (u8*)(arena + (u64)(IMG_BYTES + 2097152));
    let l1 = k_rt_argv(1, p_efi, 255);
    let l2 = k_rt_argv(2, p_elf, 255);
    let l3 = k_rt_argv(3, p_out, 255);
    let efi_sz = k_rt_read_file(p_efi, l1, efi_bin, 2097152);
    let elf_sz = k_rt_read_file(p_elf, l2, elf_bin, 2097152);
    if (efi_sz < 512 || elf_sz < 512) {
        print("kboot_gpt: failed to read input files\n");
        return 1;
    }
    build_gpt();
    build_fat32(elf_sz, efi_sz);
    if (k_rt_write_file(p_out, l3, img, IMG_BYTES) < 0) {
        print("kboot_gpt: failed to write image\n");
        return 1;
    }
    print("kboot_gpt: built 36 MiB GPT+FAT32 UEFI USB image\n");
    return 0;
}
