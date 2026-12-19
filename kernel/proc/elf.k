static u8 elf_demo_buf[512];
static u64 elf_seg_lo[16];
static u64 elf_seg_hi[16];
static int elf_seg_count;

const ELF_USER_LO = 0x40000000;
const ELF_USER_HI = 0x60000000;

u16 elf_rd_u16(u8* b, int off) {
    return (u16)((int)b[off] | ((int)b[off + 1] << 8));
}

u32 elf_rd_u32(u8* b, int off) {
    let v0 = (int)b[off] | ((int)b[off + 1] << 8);
    let v1 = ((int)b[off + 2] << 16) | ((int)b[off + 3] << 24);
    return (u32)(v0 | v1);
}

u64 elf_rd_u64(u8* b, int off) {
    let lo = (u64)elf_rd_u32(b, off);
    let hi = (u64)elf_rd_u32(b, off + 4);
    return lo | (hi << (u64)32);
}

bool elf_validate(u8* img, int len) {
    if (len < 64) { return false; }
    if (img[0] != (u8)0x7F || img[1] != (u8)69 || img[2] != (u8)76 || img[3] != (u8)70) {
        return false;
    }
    if (img[4] != (u8)2) { return false; }
    if ((int)elf_rd_u16(img, 18) != 62) { return false; }
    return true;
}

void elf_seg_record(u64 lo, u64 hi) {
    assert(lo <= hi);
    assert(elf_seg_count >= 0 && elf_seg_count <= 16);
    if (elf_seg_count >= 16) { return; }
    elf_seg_lo[elf_seg_count] = lo;
    elf_seg_hi[elf_seg_count] = hi;
    elf_seg_count += 1;
}

bool elf_seg_covers(u64 a, u64 b) {
    assert(a <= b);
    assert(elf_seg_count >= 0 && elf_seg_count <= 16);
    let i = 0;
    let steps = 0;
    while (steps < limit_elf_phdrs()) {
        steps += 1;
        if (i >= elf_seg_count) { return false; }
        if (a >= elf_seg_lo[i] && b <= elf_seg_hi[i]) { return true; }
        i += 1;
    }
    k_warn_limit("elf_seg_covers");
    return false;
}

bool elf_seg_ok(u64 vaddr, u64 msz, u64 foff, u64 fsz, int len) {
    assert(len >= 64);
    assert(ELF_USER_HI <= USER_MMAP_LO);
    if (vaddr < (u64)ELF_USER_LO || vaddr >= (u64)ELF_USER_HI) { return false; }
    if (msz > (u64)ELF_USER_HI - vaddr || fsz > msz) { return false; }
    return foff <= (u64)len && fsz <= (u64)len - foff;
}

bool elf_map_segment(u8* img, u64 foff, u64 vaddr, u64 fsz, u64 msz) {
    let start_va = vaddr & ((u64)0 - (u64)4096);
    let end_va = (vaddr + msz + (u64)4095) & ((u64)0 - (u64)4096);
    let cur = start_va;
    let steps = 0;
    while (steps < limit_elf_pages()) {
        steps += 1;
        if (cur >= end_va) {
            buf_copy((u8*)vaddr, (u8*)((int)img + (int)foff), (int)fsz);
            elf_seg_record(start_va, end_va);
            return true;
        }
        let frame = pmm_alloc_frame();
        if (frame == (u64)0) { return false; }
        vmm_zero_page((u64*)frame);
        if (!vmm_map_4k(cur, frame, (u64)(PTE_WRITE | PTE_USER))) { return false; }
        cur += (u64)4096;
    }
    k_warn_limit("elf_map_segment");
    return false;
}

int elf_load_and_run(u8* name, int nlen, u8* img, int len) {
    if (!elf_validate(img, len)) {
        con_puts("exec: invalid ELF64 binary\n");
        return -1;
    }
    let entry = elf_rd_u64(img, 24);
    let phoff = (int)elf_rd_u64(img, 32);
    let phentsz = (int)elf_rd_u16(img, 54);
    let phnum = (int)elf_rd_u16(img, 56);
    elf_seg_count = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_elf_phdrs()) {
        steps += 1;
        if (i >= phnum) {
            return proc_run_ring3(name, nlen, entry);
        }
        let off = phoff + i * phentsz;
        if (phoff < 64 || phoff > len || phentsz < 56 || off > len - 56) {
            con_puts("exec: ELF program header out of bounds\n");
            return -1;
        }
        if ((int)elf_rd_u32(img, off) == 1) {
            let foff = elf_rd_u64(img, off + 8);
            let vaddr = elf_rd_u64(img, off + 16);
            let fsz = elf_rd_u64(img, off + 32);
            let msz = elf_rd_u64(img, off + 40);
            if (!elf_seg_ok(vaddr, msz, foff, fsz, len)) {
                con_puts("exec: ELF segment outside user window 0x40000000-0x60000000\n");
                return -1;
            }
            if (!elf_map_segment(img, foff, vaddr, fsz, msz)) { return -1; }
        }
        i += 1;
    }
    k_warn_limit("elf_load");
    return -1;
}

void elf_wr_u32(u8* b, int off, int v) {
    b[off] = (u8)(v & 0xFF);
    b[off + 1] = (u8)((v >> 8) & 0xFF);
    b[off + 2] = (u8)((v >> 16) & 0xFF);
    b[off + 3] = (u8)((v >> 24) & 0xFF);
}

void cmd_exec_file(u8* path, int len) {
    let id = ramfs_find(path, len);
    if (id < 0) {
        con_puts("exec: file not found: ");
        con_put_buf(path, len);
        con_putc((u8)10);
        return;
    }
    let rc = elf_load_and_run(path, len, ramfs_slot_ptr(id), ramfs_dlen[id]);
    con_puts("exec exit=");
    con_put_u64((u64)rc);
    con_putc((u8)10);
}

void cmd_elftest() {
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps += 1;
        if (i >= 512) {
            // Minimal valid Ring-3 ELF64 at vaddr 0x50000000:
            // BF 39 05 00 00  mov edi, 1337
            // B8 E7 00 00 00  mov eax, 231 (SYS_EXIT_GROUP)
            // 0F 05           syscall
            elf_demo_buf[0] = (u8)0x7F; elf_demo_buf[1] = (u8)69;
            elf_demo_buf[2] = (u8)76; elf_demo_buf[3] = (u8)70;
            elf_demo_buf[4] = (u8)2; elf_demo_buf[5] = (u8)1; elf_demo_buf[6] = (u8)1;
            elf_demo_buf[16] = (u8)2; elf_demo_buf[18] = (u8)62; elf_demo_buf[20] = (u8)1;
            elf_wr_u32(elf_demo_buf, 24, 0x50000000);
            elf_wr_u32(elf_demo_buf, 32, 64);
            elf_demo_buf[52] = (u8)64; elf_demo_buf[54] = (u8)56; elf_demo_buf[56] = (u8)1;
            elf_wr_u32(elf_demo_buf, 64, 1); elf_wr_u32(elf_demo_buf, 68, 5);
            elf_wr_u32(elf_demo_buf, 72, 128); elf_wr_u32(elf_demo_buf, 80, 0x50000000);
            elf_wr_u32(elf_demo_buf, 96, 12); elf_wr_u32(elf_demo_buf, 104, 12);
            elf_demo_buf[128] = (u8)0xBF; elf_demo_buf[129] = (u8)0x39;
            elf_demo_buf[130] = (u8)0x05; elf_demo_buf[131] = (u8)0x00;
            elf_demo_buf[132] = (u8)0x00; elf_demo_buf[133] = (u8)0xB8;
            elf_demo_buf[134] = (u8)0xE7; elf_demo_buf[135] = (u8)0x00;
            elf_demo_buf[136] = (u8)0x00; elf_demo_buf[137] = (u8)0x00;
            elf_demo_buf[138] = (u8)0x0F; elf_demo_buf[139] = (u8)0x05;
            let rc = elf_load_and_run((u8*)"elftest", 7, elf_demo_buf, 256);
            con_puts("ring3 elf64 exec ok: exit=");
            con_put_u64((u64)rc);
            con_putc((u8)10);
            return;
        }
        elf_demo_buf[i] = (u8)0;
        i += 1;
    }
    k_warn_limit("cmd_elftest");
}
