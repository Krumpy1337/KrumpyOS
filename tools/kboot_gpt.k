extern u64 k_rt_reserve(int bytes);
extern int k_rt_argc();
extern int k_rt_argv(int idx, u8* buf, int cap);
extern int k_rt_read_file(u8* path, int plen, u8* dst, int cap);
extern int k_rt_write_file(u8* path, int plen, u8* src, int len);

const IMG_SECS = 8192;
const IMG_BYTES = 4194304;
const ESP_LBA = 2048;
const ESP_SECS = 6111;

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
    while (steps < 524288) {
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
    copy_in(8159 * 512, (u8*)((int)img + p0), 16384);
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

    // Backup GPT Header (LBA 8191)
    let h2 = (IMG_SECS - 1) * 512;
    copy_in(h2, (u8*)((int)img + h1), 92);
    put32(h2 + 16, 0);
    put64(h2 + 24, (u64)(IMG_SECS - 1)); put64(h2 + 32, (u64)1); put64(h2 + 72, (u64)8159);
    put32(h2 + 16, (int)crc32_buf(h2, 92));
}

void fat_set(int fat1_off, int clus, int val) {
    put16(fat1_off + clus * 2, val);
    put16(fat1_off + 24 * 512 + clus * 2, val);
}

void fat_chain(int fat1_off, int start, int count) {
    for (let i = 0; i < count; i += 1) {
        if (i + 1 < count) { fat_set(fat1_off, start + i, start + i + 1); }
        else { fat_set(fat1_off, start + i, 0xFFFF); }
    }
}

void dir_entry(int off, char* name11, int attr, int clus, int size) {
    put_str(off, name11, 11);
    img[off + 11] = (u8)attr;
    put16(off + 26, clus);
    put32(off + 28, size);
}

void build_fat16(int elf_sz, int efi_sz) {
    let base = ESP_LBA * 512;
    img[base] = (u8)0xEB; img[base + 1] = (u8)0x3C; img[base + 2] = (u8)0x90;
    put_str(base + 3, "KCORE   ", 8);
    put16(base + 11, 512); img[base + 13] = (u8)1;
    put16(base + 14, 1); img[base + 16] = (u8)2;
    put16(base + 17, 512); put16(base + 19, ESP_SECS);
    img[base + 21] = (u8)0xF8; put16(base + 22, 24);
    put16(base + 24, 32); put16(base + 26, 64);
    put32(base + 28, ESP_LBA);
    img[base + 36] = (u8)0x80; img[base + 38] = (u8)0x29;
    put32(base + 39, 0x4B434F52);
    put_str(base + 43, "KCORE-EFI  ", 11);
    put_str(base + 54, "FAT16   ", 8);
    img[base + 510] = (u8)0x55; img[base + 511] = (u8)0xAA;

    let fat1 = base + 512;
    let root = base + 49 * 512;
    let data = base + 81 * 512;
    fat_set(fat1, 0, 0xFFF8); fat_set(fat1, 1, 0xFFFF);
    fat_set(fat1, 2, 0xFFFF); fat_set(fat1, 3, 0xFFFF);

    let elf_clus = (elf_sz + 511) / 512;
    let efi_clus = (efi_sz + 511) / 512;
    let efi_start = 4 + elf_clus;
    fat_chain(fat1, 4, elf_clus);
    fat_chain(fat1, efi_start, efi_clus);

    // Root dir: volume label + EFI/ + KCORE.ELF
    dir_entry(root, "KCORE-EFI  ", 0x08, 0, 0);
    dir_entry(root + 32, "EFI        ", 0x10, 2, 0);
    dir_entry(root + 64, "KCORE   ELF", 0x20, 4, elf_sz);

    // Cluster 2 (\EFI): ., .., BOOT/
    let c2 = data;
    dir_entry(c2, ".          ", 0x10, 2, 0);
    dir_entry(c2 + 32, "..         ", 0x10, 0, 0);
    dir_entry(c2 + 64, "BOOT       ", 0x10, 3, 0);

    // Cluster 3 (\EFI\BOOT): ., .., BOOTX64.EFI
    let c3 = data + 512;
    dir_entry(c3, ".          ", 0x10, 3, 0);
    dir_entry(c3 + 32, "..         ", 0x10, 2, 0);
    dir_entry(c3 + 64, "BOOTX64 EFI", 0x20, efi_start, efi_sz);

    // File data
    copy_in(data + 2 * 512, elf_bin, elf_sz);
    copy_in(data + (efi_start - 2) * 512, efi_bin, efi_sz);
}

int main() {
    if (k_rt_argc() < 4) {
        print("usage: kboot_gpt <BOOTX64.EFI> <kcore.elf> <out.img>\n");
        return 1;
    }
    let arena = k_rt_reserve(IMG_BYTES + 1048576);
    assert(arena != (u64)0);
    img = (u8*)arena;
    efi_bin = (u8*)(arena + (u64)IMG_BYTES);
    elf_bin = (u8*)(arena + (u64)(IMG_BYTES + 524288));
    let l1 = k_rt_argv(1, p_efi, 255);
    let l2 = k_rt_argv(2, p_elf, 255);
    let l3 = k_rt_argv(3, p_out, 255);
    let efi_sz = k_rt_read_file(p_efi, l1, efi_bin, 524288);
    let elf_sz = k_rt_read_file(p_elf, l2, elf_bin, 524288);
    if (efi_sz < 512 || elf_sz < 512) {
        print("kboot_gpt: failed to read input files\n");
        return 1;
    }
    build_gpt();
    build_fat16(elf_sz, efi_sz);
    if (k_rt_write_file(p_out, l3, img, IMG_BYTES) < 0) {
        print("kboot_gpt: failed to write image\n");
        return 1;
    }
    print("kboot_gpt: built 4 MiB GPT+FAT16 UEFI USB image\n");
    return 0;
}
