extern u64 k_rt_reserve(int bytes);
extern int k_rt_argc();
extern int k_rt_argv(int idx, u8* buf, int cap);
extern int k_rt_read_file(u8* path, int plen, u8* buf, int cap);
extern int k_rt_write_file(u8* path, int plen, u8* buf, int len);
extern int k_rt_write(int fd, u8* buf, int len);

int lim_iso_buf() { return 4194304; }
int lim_elf_buf() { return 1048576; }
int lim_path() { return 256; }
int lim_zeros() { return 65536; }
int lim_copy() { return 1048576; }
int lim_str() { return 256; }

static u8* elf_buf;
static u8* iso_buf;
static u8 in_path[256];
static u8 out_path[256];
static int iso_len;

void kb_u8(int v) {
    iso_buf[iso_len] = (u8)(v & 0xFF);
    iso_len = iso_len + 1;
}

void kb_u16(int v) {
    kb_u8(v & 0xFF);
    kb_u8((v >> 8) & 0xFF);
}

void kb_u32(int v) {
    kb_u16(v & 0xFFFF);
    kb_u16((v >> 16) & 0xFFFF);
}

void kb_both16(int v) {
    kb_u16(v);
    kb_u8((v >> 8) & 0xFF);
    kb_u8(v & 0xFF);
}

void kb_both32(int v) {
    kb_u32(v);
    kb_u8((v >> 24) & 0xFF);
    kb_u8((v >> 16) & 0xFF);
    kb_u8((v >> 8) & 0xFF);
    kb_u8(v & 0xFF);
}

void kb_zeros(int count) {
    let i = 0;
    let steps = 0;
    while (steps < lim_zeros()) {
        steps = steps + 1;
        if (i >= count) { return; }
        kb_u8(0);
        i = i + 1;
    }
    print("kboot: zero limit\n");
}

void kb_spaces(int count) {
    let i = 0;
    let steps = 0;
    while (steps < lim_str()) {
        steps = steps + 1;
        if (i >= count) { return; }
        kb_u8(32);
        i = i + 1;
    }
    print("kboot: space limit\n");
}

void kb_text(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < lim_str()) {
        steps = steps + 1;
        if ((int)s[i] == 0) { return; }
        kb_u8((int)s[i]);
        i = i + 1;
    }
    print("kboot: text limit\n");
}

void kb_pad_sector() {
    let rem = iso_len % 2048;
    if (rem != 0) {
        kb_zeros(2048 - rem);
    }
}

int elf32_u32(int off) {
    let b0 = (int)elf_buf[off];
    let b1 = (int)elf_buf[off + 1];
    let b2 = (int)elf_buf[off + 2];
    let b3 = (int)elf_buf[off + 3];
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
}

void kb_emit_pvd(int total_secs, int elf_sz) {
    kb_u8(1);
    kb_text("CD001");
    kb_u8(1);
    kb_u8(0);
    kb_text("KCORE");
    kb_spaces(27);
    kb_text("KCORE_OS");
    kb_spaces(24);
    kb_zeros(8);
    kb_both32(total_secs);
    kb_zeros(32);
    kb_both16(1);
    kb_both16(1);
    kb_both16(2048);
    kb_both32(10);
    kb_u32(0); kb_u32(0); kb_u32(0); kb_u32(0);
    // Root directory record (34 bytes) at PVD offset 156
    kb_u8(34); kb_u8(0);
    kb_both32(19);
    kb_both32(2048);
    kb_zeros(7);
    kb_u8(2); kb_u8(0); kb_u8(0);
    kb_both16(1);
    kb_u8(1); kb_u8(0);
    kb_pad_sector();
}

void kb_emit_eltorito_vd() {
    kb_u8(0);
    kb_text("CD001");
    kb_u8(1);
    kb_text("EL TORITO SPECIFICATION");
    kb_zeros(9);
    kb_zeros(32);
    kb_u32(20);
    kb_pad_sector();
}

void kb_emit_root_dir(int elf_sz) {
    // "." entry (34 bytes)
    kb_u8(34); kb_u8(0); kb_both32(19); kb_both32(2048);
    kb_zeros(7); kb_u8(2); kb_u8(0); kb_u8(0); kb_both16(1); kb_u8(1); kb_u8(0);
    // ".." entry (34 bytes)
    kb_u8(34); kb_u8(0); kb_both32(19); kb_both32(2048);
    kb_zeros(7); kb_u8(2); kb_u8(0); kb_u8(0); kb_both16(1); kb_u8(1); kb_u8(1);
    // "KCORE.ELF;1" entry (44 bytes)
    kb_u8(44); kb_u8(0); kb_both32(22); kb_both32(elf_sz);
    kb_zeros(7); kb_u8(0); kb_u8(0); kb_u8(0); kb_both16(1); kb_u8(11);
    kb_text("KCORE.ELF;1");
    kb_pad_sector();
}

void kb_emit_boot_catalog() {
    // Validation Entry (32 bytes): header=1, arch=0, checksum=0x55AA sum=0
    kb_u8(1); kb_u8(0); kb_u16(0);
    kb_zeros(24);
    // Checksum: 0x0001 + 0xAA55 + csum = 0 (mod 65536) -> csum = 0x55AA
    kb_u16(0x55AA);
    kb_u8(0x55); kb_u8(0xAA);
    // Initial/Default Entry (32 bytes): bootable=0x88, no-emu=0, seg=0x07C0, count=4 (2KiB), lba=21
    kb_u8(0x88); kb_u8(0); kb_u16(0x07C0);
    kb_u8(0); kb_u8(0); kb_u16(4);
    kb_u32(21);
    kb_zeros(20);
    kb_pad_sector();
}

void kb_emit_stage1_code(int num_cd_secs) {
    let base = iso_len;
    // 16-bit Real Mode at 0x7C00: set flat segment registers & stack (keep IF=1 for BIOS INT 13h!)
    kb_u8(0x31); kb_u8(0xC0);
    kb_u8(0x8E); kb_u8(0xD8);
    kb_u8(0x8E); kb_u8(0xC0);
    kb_u8(0x8E); kb_u8(0xD0);
    kb_u8(0xBC); kb_u16(0x7C00);
    kb_u8(0xFB);
    // Enable A20 via port 0x92
    kb_u8(0xE4); kb_u8(0x92);
    kb_u8(0x0C); kb_u8(0x02);
    kb_u8(0xE6); kb_u8(0x92);
    // Read kernel in 16-sector (32 KiB) chunks using INT 13h AH=0x42 (safe under 64 KiB boundary)
    let chunks = (num_cd_secs + 15) / 16;
    kb_u8(0xB9); kb_u16(chunks);
    let loop_off = iso_len;
    kb_u8(0x51);
    kb_u8(0xBE); kb_u16(0x7D00);
    kb_u8(0xB4); kb_u8(0x42);
    kb_u8(0xCD); kb_u8(0x13);
    // Advance DAP segment (+0x0800 = 32 KiB) and LBA (+16)
    kb_u8(0x81); kb_u8(0x06); kb_u16(0x7D06); kb_u16(0x0800);
    kb_u8(0x83); kb_u8(0x06); kb_u16(0x7D08); kb_u8(16);
    kb_u8(0x59);
    kb_u8(0xE2); kb_u8((loop_off - (iso_len + 1)) & 0xFF);
    // Disable interrupts, load 32-bit flat GDT at 0x7D20, set CR0.PE, far jmp 0x08:0x7C60
    kb_u8(0xFA);
    kb_u8(0x0F); kb_u8(0x01); kb_u8(0x16); kb_u16(0x7D20);
    kb_u8(0x0F); kb_u8(0x20); kb_u8(0xC0);
    kb_u8(0x0C); kb_u8(0x01);
    kb_u8(0x0F); kb_u8(0x22); kb_u8(0xC0);
    kb_u8(0x66); kb_u8(0xEA); kb_u32(0x7C60); kb_u16(0x0008);
    kb_zeros(0x60 - (iso_len - base));
}

void kb_emit_stage1_pm32(int base, int num_cd_secs, int entry_va) {
    // 32-bit Protected Mode at 0x7C60: load flat data segs & stack
    kb_u8(0x66); kb_u8(0xB8); kb_u16(0x0010);
    kb_u8(0x8E); kb_u8(0xD8);
    kb_u8(0x8E); kb_u8(0xC0);
    kb_u8(0x8E); kb_u8(0xD0);
    kb_u8(0xBC); kb_u32(0x90000);
    kb_u8(0xFC);
    // Copy PT_LOAD[0] (.text) from 0x10000 + foff0 -> vaddr0
    kb_u8(0xBE); kb_u32(0x10000 + elf32_u32(52 + 4));
    kb_u8(0xBF); kb_u32(elf32_u32(52 + 8));
    kb_u8(0xB9); kb_u32(elf32_u32(52 + 16));
    kb_u8(0xF3); kb_u8(0xA4);
    // Copy PT_LOAD[1] (.rodata) from 0x10000 + foff1 -> vaddr1
    kb_u8(0xBE); kb_u32(0x10000 + elf32_u32(84 + 4));
    kb_u8(0xBF); kb_u32(elf32_u32(84 + 8));
    kb_u8(0xB9); kb_u32(elf32_u32(84 + 16));
    kb_u8(0xF3); kb_u8(0xA4);
    // Zero PT_LOAD[2] (.bss) at vaddr2, msz2 bytes
    kb_u8(0x31); kb_u8(0xC0);
    kb_u8(0xBF); kb_u32(elf32_u32(116 + 8));
    kb_u8(0xB9); kb_u32(elf32_u32(116 + 20));
    kb_u8(0xF3); kb_u8(0xAA);
    // Jump to kcore 32-bit -> 64-bit Long Mode entry!
    kb_u8(0xB8); kb_u32(entry_va);
    kb_u8(0xFF); kb_u8(0xE0);
    // Pad to 0x100 (0x7D00): 16-byte INT 13h DAP (16 CD sectors = 32 KiB per read)
    kb_zeros(0x100 - (iso_len - base));
    kb_u8(16); kb_u8(0);
    kb_u16(16);
    kb_u16(0x0000); kb_u16(0x1000);
    kb_u32(22); kb_u32(0);
    // Pad to 0x120 (0x7D20): GDTR + 32-bit flat GDT
    kb_zeros(0x120 - (iso_len - base));
    kb_u16(23); kb_u32(0x7D28); kb_u16(0);
    kb_u32(0); kb_u32(0);
    kb_u32(0x0000FFFF); kb_u32(0x00CF9A00);
    kb_u32(0x0000FFFF); kb_u32(0x00CF9200);
    kb_pad_sector();
}

void kb_copy_elf(int elf_sz) {
    let i = 0;
    let steps = 0;
    while (steps < lim_copy()) {
        steps = steps + 1;
        if (i >= elf_sz) {
            kb_pad_sector();
            return;
        }
        kb_u8((int)elf_buf[i]);
        i = i + 1;
    }
    print("kboot: copy limit\n");
}

void kb_emit_hybrid_mbr(int cd_secs, int total_secs, int entry_va) {
    let base = iso_len;
    let chunks = (cd_secs + 15) / 16;
    // 16-bit Real Mode MBR at 0x7C00: read kcore.elf in 64x512B (32 KiB) chunks from LBA 88
    kb_u8(0x31); kb_u8(0xC0);
    kb_u8(0x8E); kb_u8(0xD8); kb_u8(0x8E); kb_u8(0xC0); kb_u8(0x8E); kb_u8(0xD0);
    kb_u8(0xBC); kb_u16(0x7C00); kb_u8(0xFB);
    kb_u8(0xE4); kb_u8(0x92); kb_u8(0x0C); kb_u8(0x02); kb_u8(0xE6); kb_u8(0x92);
    kb_u8(0xB9); kb_u16(chunks);
    let loop_off = iso_len;
    kb_u8(0x51);
    kb_u8(0xBE); kb_u16(0x7D00);
    kb_u8(0xB4); kb_u8(0x42);
    kb_u8(0xCD); kb_u8(0x13);
    kb_u8(0x81); kb_u8(0x06); kb_u16(0x7D06); kb_u16(0x0800);
    kb_u8(0x83); kb_u8(0x06); kb_u16(0x7D08); kb_u8(64);
    kb_u8(0x59);
    kb_u8(0xE2); kb_u8((loop_off - (iso_len + 1)) & 0xFF);
    kb_u8(0xFA);
    kb_u8(0x0F); kb_u8(0x01); kb_u8(0x16); kb_u16(0x7D20);
    kb_u8(0x0F); kb_u8(0x20); kb_u8(0xC0); kb_u8(0x0C); kb_u8(0x01); kb_u8(0x0F); kb_u8(0x22); kb_u8(0xC0);
    kb_u8(0x66); kb_u8(0xEA); kb_u32(0x7C60); kb_u16(0x0008);
    kb_zeros(0x60 - (iso_len - base));
    // 32-bit PM at 0x7C60
    kb_u8(0x66); kb_u8(0xB8); kb_u16(0x0010);
    kb_u8(0x8E); kb_u8(0xD8); kb_u8(0x8E); kb_u8(0xC0); kb_u8(0x8E); kb_u8(0xD0);
    kb_u8(0xBC); kb_u32(0x90000); kb_u8(0xFC);
    kb_u8(0xBE); kb_u32(0x10000 + elf32_u32(56));
    kb_u8(0xBF); kb_u32(elf32_u32(60));
    kb_u8(0xB9); kb_u32(elf32_u32(68)); kb_u8(0xF3); kb_u8(0xA4);
    kb_u8(0xBE); kb_u32(0x10000 + elf32_u32(88));
    kb_u8(0xBF); kb_u32(elf32_u32(92));
    kb_u8(0xB9); kb_u32(elf32_u32(100)); kb_u8(0xF3); kb_u8(0xA4);
    kb_u8(0x31); kb_u8(0xC0);
    kb_u8(0xBF); kb_u32(elf32_u32(124));
    kb_u8(0xB9); kb_u32(elf32_u32(136)); kb_u8(0xF3); kb_u8(0xAA);
    kb_u8(0xB8); kb_u32(entry_va); kb_u8(0xFF); kb_u8(0xE0);
    // DAP at 0x100 (64x512B sectors starting at LBA 88 = CD sector 22)
    kb_zeros(0x100 - (iso_len - base));
    kb_u8(16); kb_u8(0); kb_u16(64); kb_u16(0x0000); kb_u16(0x1000);
    kb_u32(88); kb_u32(0);
    // GDT at 0x120
    kb_zeros(0x120 - (iso_len - base));
    kb_u16(23); kb_u32(0x7D28); kb_u16(0);
    kb_u32(0); kb_u32(0);
    kb_u32(0x0000FFFF); kb_u32(0x00CF9A00);
    kb_u32(0x0000FFFF); kb_u32(0x00CF9200);
    // MBR Partition Table at 0x1BE (446): Partition 1 bootable ISO9660 hybrid
    kb_zeros(446 - (iso_len - base));
    kb_u8(0x80); kb_u8(0x00); kb_u8(0x01); kb_u8(0x00);
    kb_u8(0x17); kb_u8(0xFE); kb_u8(0xFF); kb_u8(0xFF);
    kb_u32(0); kb_u32(total_secs * 4);
    kb_zeros(510 - (iso_len - base));
    kb_u8(0x55); kb_u8(0xAA);
}

int main() {
    if (k_rt_argc() < 3) {
        print("usage: kboot <kcore.elf> <out.iso>\n");
        return 1;
    }
    let arena = k_rt_reserve(lim_iso_buf() + lim_elf_buf());
    assert(arena != (u64)0);
    elf_buf = (u8*)arena;
    iso_buf = (u8*)(arena + (u64)lim_elf_buf());
    let ilen = k_rt_argv(1, in_path, lim_path());
    let olen = k_rt_argv(2, out_path, lim_path());
    let elf_sz = k_rt_read_file(in_path, ilen, elf_buf, lim_elf_buf());
    if (elf_sz < 148) {
        print("kboot: failed to read kernel ELF\n");
        return 1;
    }
    let cd_secs = (elf_sz + 2047) / 2048;
    let total_secs = 22 + cd_secs + 16;
    let entry_va = elf32_u32(24);
    iso_len = 0;
    kb_emit_hybrid_mbr(cd_secs, total_secs, entry_va);
    kb_zeros(32768 - 512);
    kb_emit_pvd(total_secs, elf_sz);
    kb_emit_eltorito_vd();
    kb_u8(255); kb_text("CD001"); kb_u8(1); kb_pad_sector();
    kb_emit_root_dir(elf_sz);
    kb_emit_boot_catalog();
    let s1_base = iso_len;
    kb_emit_stage1_code(cd_secs);
    kb_emit_stage1_pm32(s1_base, cd_secs, entry_va);
    kb_copy_elf(elf_sz);
    kb_zeros(32768);
    let wr = k_rt_write_file(out_path, olen, iso_buf, iso_len);
    if (wr < 0) {
        print("kboot: failed to write ISO\n");
        return 1;
    }
    print("kboot: built bootable ISO\n");
    return 0;
}
