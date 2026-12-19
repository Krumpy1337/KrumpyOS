static u16 efi_msg[64];
static u16 efi_fname[16];
static u8 guid_li[16];
static u8 guid_fs[16];
static u8 guid_gop[16];
static u8 mmap_buf[65536];
static u8 elf_staging[2097152];
static u64 bi_stage[8];

void set_guid(u8* g, int d1, int d2, int d3, int b0, int b1, int b2, int b3, int b4, int b5, int b6, int b7) {
    assert((u64)g != (u64)0);
    assert(d1 != 0 || d2 != 0 || d3 != 0);
    g[0] = (u8)(d1 & 0xFF); g[1] = (u8)((d1 >> 8) & 0xFF);
    g[2] = (u8)((d1 >> 16) & 0xFF); g[3] = (u8)((d1 >> 24) & 0xFF);
    g[4] = (u8)(d2 & 0xFF); g[5] = (u8)((d2 >> 8) & 0xFF);
    g[6] = (u8)(d3 & 0xFF); g[7] = (u8)((d3 >> 8) & 0xFF);
    g[8] = (u8)b0; g[9] = (u8)b1; g[10] = (u8)b2; g[11] = (u8)b3;
    g[12] = (u8)b4; g[13] = (u8)b5; g[14] = (u8)b6; g[15] = (u8)b7;
}

void efi_puts(u64* con_out, char* s) {
    assert((u64)con_out != (u64)0);
    assert((u64)s != (u64)0);
    for (i in 0..62) {
        let ch = (int)(u8)s[i];
        efi_msg[i] = (u16)ch;
        if (ch == 0) {
            let r = call_fn(con_out[1], (u64)con_out, (u64)efi_msg);
            assert(r >= (u64)0);
            return;
        }
    }
}

void efi_copy(u8* dst, u8* src, int len) {
    assert((u64)dst != (u64)0 && (u64)src != (u64)0);
    assert(len >= 0 && len <= 2097152);
    for (i in 0..2097152) {
        if (i >= len) { return; }
        dst[i] = src[i];
    }
}

void efi_zero(u8* dst, int len) {
    assert((u64)dst != (u64)0);
    assert(len >= 0 && len <= 33554432);
    let q = (u64*)dst;
    let nq = (len + 7) / 8;
    for (i in 0..4194304) {
        if (i >= nq) { return; }
        q[i] = (u64)0;
    }
}

u64 elf_u64(u8* b, int off) {
    let v = (u64)0;
    for (i in 0..8) {
        v = v | ((u64)b[off + i] << (u64)(i * 8));
    }
    return v;
}

int elf_u32(u8* b, int off) {
    let v0 = (int)b[off] | ((int)b[off + 1] << 8);
    let v1 = ((int)b[off + 2] << 16) | ((int)b[off + 3] << 24);
    return v0 | v1;
}

int elf_u16(u8* b, int off) {
    return (int)b[off] | ((int)b[off + 1] << 8);
}

void efi_pick_gop_mode(u64 gop_ptr, u64* gop, u64* mode) {
    assert(gop_ptr != (u64)0 && (u64)gop != (u64)0);
    assert((u64)mode != (u64)0);
    let max_m = (int)(mode[0] & (u64)0xFFFFFFFF);
    if (max_m > 64) { max_m = 64; }
    let best = -1;
    let best_area = 0;
    for (m in 0..64) {
        if (m >= max_m) { break; }
        let isz = (u64)0;
        let iptr = (u64)0;
        if (call_fn(gop[0], gop_ptr, (u64)m, (u64)&isz, (u64)&iptr) == (u64)0 && iptr != (u64)0) {
            let inf = (u32*)iptr;
            let mw = (int)inf[1];
            let mh = (int)inf[2];
            let fmt = (int)inf[3];
            if ((fmt == 0 || fmt == 1) && mw >= 800 && mw <= 1440 && mh >= 600 && mh <= 900 && mw * mh > best_area) {
                best_area = mw * mh;
                best = m;
            }
        }
    }
    if (best >= 0) {
        let r = call_fn(gop[1], gop_ptr, (u64)best);
        assert(r >= (u64)0);
    }
}

void efi_setup_gop(u64* bs, u64* con_out) {
    assert((u64)bs != (u64)0 && (u64)con_out != (u64)0);
    assert((u64)guid_gop != (u64)0);
    set_guid(guid_gop, 0x9042A9DE, 0x23DC, 0x4A38, 0x96, 0xFB, 0x7A, 0xDE, 0xD0, 0x80, 0x51, 0x6A);
    let gop_ptr = (u64)0;
    let st = call_fn(bs[40], (u64)guid_gop, (u64)0, (u64)&gop_ptr);
    if (st != (u64)0 || gop_ptr == (u64)0) {
        efi_puts(con_out, "kboot-efi: GOP not found\r\n");
        return;
    }
    let gop = (u64*)gop_ptr;
    let mode = (u64*)gop[3];
    efi_pick_gop_mode(gop_ptr, gop, mode);
    let info = (u32*)mode[1];
    bi_stage[0] = (u64)0x4B424931;
    bi_stage[1] = mode[3];
    bi_stage[2] = (u64)info[1];
    bi_stage[3] = (u64)info[2];
    bi_stage[4] = (u64)info[8];
    bi_stage[5] = mode[4];
    bi_stage[6] = (u64)info[3];
    efi_puts(con_out, "kboot-efi: UEFI GOP framebuffer ready\r\n");
}

bool efi_load_kernel(u64 img_handle, u64* bs, u64* con_out) {
    assert(img_handle != (u64)0 && (u64)bs != (u64)0);
    assert((u64)con_out != (u64)0);
    set_guid(guid_li, 0x5B1B31A1, 0x9562, 0x11D2, 0x8E, 0x3F, 0x00, 0xA0, 0xC9, 0x69, 0x72, 0x3B);
    set_guid(guid_fs, 0x964E5B22, 0x6459, 0x11D2, 0x8E, 0x39, 0x00, 0xA0, 0xC9, 0x69, 0x72, 0x3B);
    let li_ptr = (u64)0;
    if (call_fn(bs[19], img_handle, (u64)guid_li, (u64)&li_ptr) != (u64)0) { return false; }
    let li = (u64*)li_ptr;
    let fs_ptr = (u64)0;
    if (call_fn(bs[19], li[3], (u64)guid_fs, (u64)&fs_ptr) != (u64)0) { return false; }
    let fs = (u64*)fs_ptr;
    let root_ptr = (u64)0;
    if (call_fn(fs[1], fs_ptr, (u64)&root_ptr) != (u64)0) { return false; }
    let root = (u64*)root_ptr;
    efi_fname[0] = (u16)107; efi_fname[1] = (u16)99; efi_fname[2] = (u16)111;
    efi_fname[3] = (u16)114; efi_fname[4] = (u16)101; efi_fname[5] = (u16)46;
    efi_fname[6] = (u16)101; efi_fname[7] = (u16)108; efi_fname[8] = (u16)102;
    efi_fname[9] = (u16)0;
    let file_ptr = (u64)0;
    if (call_fn(root[1], root_ptr, (u64)&file_ptr, (u64)efi_fname, (u64)1, (u64)0) != (u64)0) {
        efi_puts(con_out, "kboot-efi: cannot open \\kcore.elf\r\n");
        return false;
    }
    let file = (u64*)file_ptr;
    let sz = (u64)2097152;
    if (call_fn(file[4], file_ptr, (u64)&sz, (u64)elf_staging) != (u64)0) { return false; }
    let cl = call_fn(file[2], file_ptr);
    assert(cl >= (u64)0);
    if (elf_staging[0] != (u8)0x7F || elf_staging[1] != (u8)69 || elf_staging[2] != (u8)76 || elf_staging[3] != (u8)70) {
        efi_puts(con_out, "kboot-efi: invalid ELF\r\n");
        return false;
    }
    efi_puts(con_out, "kboot-efi: read kcore.elf\r\n");
    return true;
}

u64 efi_sum_ram_pages(u8* buf, u64 map_sz, u64 desc_sz) {
    assert((u64)buf != (u64)0);
    assert(map_sz >= (u64)0);
    if (desc_sz < (u64)32 || map_sz < desc_sz) { return (u64)0; }
    let pages = (u64)0;
    let off = (u64)0;
    for (_ in 0..2048) {
        if (off + desc_sz > map_sz) { return pages; }
        let d = (u64*)((u64)buf + off);
        let ty = (int)(d[0] & (u64)0xFFFFFFFF);
        if (ty == 1 || ty == 2 || ty == 3 || ty == 4 || ty == 7) {
            pages += d[3];
        }
        off += desc_sz;
    }
    return pages;
}

void efi_load_elf64_segments(u8* dst) {
    assert((u64)dst != (u64)0);
    let phoff = (int)elf_u64(dst, 32);
    let phentsz = elf_u16(dst, 54);
    let phnum = elf_u16(dst, 56);
    assert(phentsz >= 56 && phnum > 0);
    if (phnum > 16) { phnum = 16; }
    for (i in 0..16) {
        if (i >= phnum) { break; }
        let off = phoff + i * phentsz;
        if (elf_u32(dst, off) == 1) {
            let foff = (int)elf_u64(dst, off + 8);
            let vaddr = elf_u64(dst, off + 16);
            let fsz = (int)elf_u64(dst, off + 32);
            let msz = (int)elf_u64(dst, off + 40);
            if (fsz > 0) { efi_copy((u8*)vaddr, (u8*)((u64)dst + (u64)foff), fsz); }
            if (msz > fsz) { efi_zero((u8*)(vaddr + (u64)fsz), msz - fsz); }
        }
    }
    ic_iallu();
}

int main(u64 image_handle, u64 st_ptr) {
    assert(image_handle != (u64)0 && st_ptr != (u64)0);
    let st = (u64*)st_ptr;
    let con_out = (u64*)st[8];
    let bs = (u64*)st[12];
    efi_puts(con_out, "kboot-efi 0.2.0 (aarch64 UEFI)\r\n");
    efi_setup_gop(bs, con_out);
    if (!efi_load_kernel(image_handle, bs, con_out)) {
        return 1;
    }
    let phys_rsv = (u64)0x50000000;
    let r_alloc = call_fn(bs[5], (u64)2, (u64)1, (u64)4096, (u64)&phys_rsv);
    if (r_alloc != (u64)0) { efi_puts(con_out, "kboot-efi: AllocatePages failed\r\n"); }
    let bb_rsv = (u64)0x52000000;
    let r_bb = call_fn(bs[5], (u64)2, (u64)2, (u64)4096, (u64)&bb_rsv);
    assert(r_bb >= (u64)0);
    let map_sz = (u64)65536;
    let map_key = (u64)0;
    let desc_sz = (u64)0;
    let desc_ver = (u64)0;
    let r1 = call_fn(bs[7], (u64)&map_sz, (u64)mmap_buf, (u64)&map_key, (u64)&desc_sz, (u64)&desc_ver);
    let r2 = call_fn(bs[29], image_handle, map_key);
    if (r2 != (u64)0) {
        map_sz = (u64)65536;
        r1 = call_fn(bs[7], (u64)&map_sz, (u64)mmap_buf, (u64)&map_key, (u64)&desc_sz, (u64)&desc_ver);
        r2 = call_fn(bs[29], image_handle, map_key);
    }
    assert(r1 >= (u64)0 && r2 >= (u64)0);
    bi_stage[7] = efi_sum_ram_pages(mmap_buf, map_sz, desc_sz);
    let bi = (u64*)0x50000000;
    for (k in 0..8) {
        bi[k] = bi_stage[k];
    }
    efi_load_elf64_segments(elf_staging);
    let rc = call_fn(elf_u64(elf_staging, 24));
    return (int)rc;
}
