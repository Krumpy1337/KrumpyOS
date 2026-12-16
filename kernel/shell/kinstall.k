static u8 sys_host[32];
static int sys_hlen;
static u8 sys_user[32];
static int sys_ulen;
static u8 ki_in[128];
static u8 ki_saved_net[64];
static int ki_saved_nlen;
static u8 mbr_sec[512];
static int mbr_pos;

void mbr_u8(int v) { mbr_sec[mbr_pos] = (u8)(v & 0xFF); mbr_pos = mbr_pos + 1; }
void mbr_u16(int v) { mbr_u8(v); mbr_u8(v >> 8); }
void mbr_u32(int v) { mbr_u16(v); mbr_u16(v >> 16); }

int ki_elf_u32(int off) {
    let e = (u8*)0x10000;
    let b0 = (int)e[off] | ((int)e[off + 1] << 8);
    let b1 = ((int)e[off + 2] << 16) | ((int)e[off + 3] << 24);
    return b0 | b1;
}

void ki_zero_mbr() {
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps = steps + 1;
        if (i >= 512) { return; }
        mbr_sec[i] = (u8)0;
        i = i + 1;
    }
    k_warn_limit("ki_zero_mbr");
}

void ki_build_mbr(int hd_secs) {
    ki_zero_mbr();
    mbr_pos = 0;
    // 16-bit Real Mode at 0x7C00: flat segs, enable A20, INT 13h read in 64-sector (32 KiB) chunks
    mbr_u8(0x31); mbr_u8(0xC0);
    mbr_u8(0x8E); mbr_u8(0xD8);
    mbr_u8(0x8E); mbr_u8(0xC0);
    mbr_u8(0x8E); mbr_u8(0xD0);
    mbr_u8(0xBC); mbr_u16(0x7C00);
    mbr_u8(0xFB);
    mbr_u8(0xE4); mbr_u8(0x92); mbr_u8(0x0C); mbr_u8(0x02); mbr_u8(0xE6); mbr_u8(0x92);
    let chunks = (hd_secs + 63) / 64;
    mbr_u8(0xB9); mbr_u16(chunks);
    let loop_off = mbr_pos;
    mbr_u8(0x51);
    mbr_u8(0xBE); mbr_u16(0x7D00);
    mbr_u8(0xB4); mbr_u8(0x42);
    mbr_u8(0xCD); mbr_u8(0x13);
    mbr_u8(0x81); mbr_u8(0x06); mbr_u16(0x7D06); mbr_u16(0x0800);
    mbr_u8(0x83); mbr_u8(0x06); mbr_u16(0x7D08); mbr_u8(64);
    mbr_u8(0x59);
    mbr_u8(0xE2); mbr_u8((loop_off - (mbr_pos + 1)) & 0xFF);
    mbr_u8(0xFA);
    mbr_u8(0x0F); mbr_u8(0x01); mbr_u8(0x16); mbr_u16(0x7D20);
    mbr_u8(0x0F); mbr_u8(0x20); mbr_u8(0xC0);
    mbr_u8(0x0C); mbr_u8(0x01);
    mbr_u8(0x0F); mbr_u8(0x22); mbr_u8(0xC0);
    mbr_u8(0x66); mbr_u8(0xEA); mbr_u32(0x7C60); mbr_u16(0x0008);
    // 32-bit PM at 0x7C60: copy PT_LOAD[0..1], zero PT_LOAD[2], jmp entry
    mbr_pos = 0x60;
    mbr_u8(0x66); mbr_u8(0xB8); mbr_u16(0x0010);
    mbr_u8(0x8E); mbr_u8(0xD8); mbr_u8(0x8E); mbr_u8(0xC0); mbr_u8(0x8E); mbr_u8(0xD0);
    mbr_u8(0xBC); mbr_u32(0x90000); mbr_u8(0xFC);
    mbr_u8(0xBE); mbr_u32(0x10000 + ki_elf_u32(56));
    mbr_u8(0xBF); mbr_u32(ki_elf_u32(60));
    mbr_u8(0xB9); mbr_u32(ki_elf_u32(68)); mbr_u8(0xF3); mbr_u8(0xA4);
    mbr_u8(0xBE); mbr_u32(0x10000 + ki_elf_u32(88));
    mbr_u8(0xBF); mbr_u32(ki_elf_u32(92));
    mbr_u8(0xB9); mbr_u32(ki_elf_u32(100)); mbr_u8(0xF3); mbr_u8(0xA4);
    mbr_u8(0x31); mbr_u8(0xC0);
    mbr_u8(0xBF); mbr_u32(ki_elf_u32(124));
    mbr_u8(0xB9); mbr_u32(ki_elf_u32(136)); mbr_u8(0xF3); mbr_u8(0xAA);
    mbr_u8(0xB8); mbr_u32(ki_elf_u32(24)); mbr_u8(0xFF); mbr_u8(0xE0);
    // DAP at 0x7D00 (64 x 512-byte HD sectors = 32 KiB per read, starting at LBA 1)
    mbr_pos = 0x100;
    mbr_u8(16); mbr_u8(0); mbr_u16(64); mbr_u16(0x0000); mbr_u16(0x1000);
    mbr_u32(1); mbr_u32(0);
    // GDTR + 32-bit flat GDT at 0x7D20
    mbr_pos = 0x120;
    mbr_u16(23); mbr_u32(0x7D28); mbr_u16(0);
    mbr_u32(0); mbr_u32(0);
    mbr_u32(0x0000FFFF); mbr_u32(0x00CF9A00);
    mbr_u32(0x0000FFFF); mbr_u32(0x00CF9200);
    // MBR boot signature at 510..511
    mbr_sec[510] = (u8)0x55;
    mbr_sec[511] = (u8)0xAA;
}

bool ki_write_boot_kernel() {
    let e = (u8*)0x10000;
    if (e[0] != (u8)0x7F || e[1] != (u8)69 || e[2] != (u8)76 || e[3] != (u8)70) {
        con_puts("kinstall: kernel image not present at 0x10000 (boot from ISO to install)\n");
        return false;
    }
    let elf_end = ki_elf_u32(88) + ki_elf_u32(100);
    let hd_secs = (elf_end + 511) / 512;
    ki_build_mbr(hd_secs);
    if (!blk_write_sector(0, mbr_sec)) { return false; }
    let s = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps = steps + 1;
        if (s >= hd_secs) { return true; }
        if (!blk_write_sector(1 + s, (u8*)(0x10000 + s * 512))) { return false; }
        s = s + 1;
    }
    k_warn_limit("ki_write_kernel");
    return false;
}

void sys_set_default_id() {
    buf_copy(sys_host, (u8*)"kcore", 5);
    sys_hlen = 5;
    buf_copy(sys_user, (u8*)"root", 4);
    sys_ulen = 4;
}

int sys_trim_nl(u8* src, int len) {
    if (len > 0 && src[len - 1] == (u8)10) { return len - 1; }
    return len;
}

void sys_load_identity() {
    sys_set_default_id();
    let hid = ramfs_find((u8*)"/etc/hostname", 13);
    if (hid >= 0 && ramfs_dlen[hid] > 0) {
        let l = sys_trim_nl(ramfs_slot_ptr(hid), ramfs_dlen[hid]);
        if (l > 31) { l = 31; }
        if (l > 0) { buf_copy(sys_host, ramfs_slot_ptr(hid), l); sys_hlen = l; }
    }
    let uid = ramfs_find((u8*)"/etc/user", 9);
    if (uid >= 0 && ramfs_dlen[uid] > 0) {
        let l = sys_trim_nl(ramfs_slot_ptr(uid), ramfs_dlen[uid]);
        if (l > 31) { l = 31; }
        if (l > 0) { buf_copy(sys_user, ramfs_slot_ptr(uid), l); sys_ulen = l; }
    }
}

void ki_write_config(char* path, u8* val, int vlen) {
    let id = ramfs_alloc_slot((u8*)path, cstr_len(path));
    if (id < 0) { return; }
    let dst = ramfs_slot_ptr(id);
    buf_copy(dst, val, vlen);
    dst[vlen] = (u8)10;
    ramfs_dlen[id] = vlen + 1;
}

void cmd_kinstall() {
    if (con_kterm_capture != 0) {
        con_puts("kinstall: press Esc to exit kwm, then run kinstall in text mode\n");
        return;
    }
    if (blk_mode == 0) {
        con_puts("kinstall: no disk detected (attach VirtIO-SCSI or IDE disk)\n");
        return;
    }
    con_puts("kcore installer\nhostname [kcore]: ");
    let hlen = ksh_read_line(ki_in);
    if (hlen > 0) {
        if (hlen > 31) { hlen = 31; }
        buf_copy(sys_host, ki_in, hlen);
        sys_hlen = hlen;
    } else { buf_copy(sys_host, (u8*)"kcore", 5); sys_hlen = 5; }
    con_puts("username [root]: ");
    let ulen = ksh_read_line(ki_in);
    if (ulen > 0) {
        if (ulen > 31) { ulen = 31; }
        buf_copy(sys_user, ki_in, ulen);
        sys_ulen = ulen;
    } else { buf_copy(sys_user, (u8*)"root", 4); sys_ulen = 4; }
    con_puts("writing kboot MBR + kcore kernel...\n");
    if (!ki_write_boot_kernel()) { con_puts("kinstall: boot write failed\n"); return; }
    con_puts("formatting kfs2 at LBA 512...\n");
    kfs_zero_sec();
    kfs_put_u32(0, KFS2_MAGIC); kfs_put_u32(4, 2); kfs_put_u32(8, RAMFS_MAX_FILES); kfs_put_u32(12, RAMFS_SLOT_BYTES);
    let ok = blk_write_sector(KFS_SUPER_LBA, kfs_sec);
    assert(ok);
    ki_saved_nlen = 0;
    let nid = ramfs_find((u8*)"/etc/net.conf", 13);
    if (nid >= 0 && ramfs_dlen[nid] > 0) {
        ki_saved_nlen = ramfs_dlen[nid];
        if (ki_saved_nlen > 63) { ki_saved_nlen = 63; }
        buf_copy(ki_saved_net, ramfs_slot_ptr(nid), ki_saved_nlen);
    }
    kfs_mounted = 1;
    vfs_init();
    ki_write_config("/etc/hostname", sys_host, sys_hlen);
    ki_write_config("/etc/user", sys_user, sys_ulen);
    if (ki_saved_nlen > 0) { ki_write_config("/etc/net.conf", ki_saved_net, ki_saved_nlen); }
    ramfs_seed_file("/etc/fstab", "/dev/disk0  /  kfs  rw  0 1\n");
    kfs_sync_all();
    con_puts("kinstall: complete! eject ISO and reboot to boot from disk.\n");
}
