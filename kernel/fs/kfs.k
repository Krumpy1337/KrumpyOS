const KFS2_MAGIC = 0x3253464B;
const KFS_SUPER_LBA = 1024;
const KFS_DIR_SECS = 8;
const KFS_DATA_LBA = 1040;

static u8 kfs_sec[512];
static int kfs_mounted;

void kfs_zero_sec() {
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps = steps + 1;
        if (i >= 512) { return; }
        kfs_sec[i] = (u8)0;
        i = i + 1;
    }
    k_warn_limit("kfs_zero_sec");
}

void kfs_put_u32(int off, int v) {
    kfs_sec[off] = (u8)(v & 0xFF);
    kfs_sec[off + 1] = (u8)((v >> 8) & 0xFF);
    kfs_sec[off + 2] = (u8)((v >> 16) & 0xFF);
    kfs_sec[off + 3] = (u8)((v >> 24) & 0xFF);
}

int kfs_get_u32(int off) {
    let b0 = (int)kfs_sec[off];
    let b1 = (int)kfs_sec[off + 1];
    let b2 = (int)kfs_sec[off + 2];
    let b3 = (int)kfs_sec[off + 3];
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
}

void kfs_write_dir_sec(int sec_idx, int base_slot) {
    kfs_zero_sec();
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= 8) {
            let ok = blk_write_sector(KFS_SUPER_LBA + 1 + sec_idx, kfs_sec);
            assert(ok);
            return;
        }
        let s = base_slot + i;
        let off = i * 64;
        kfs_put_u32(off, ramfs_used[s]);
        kfs_put_u32(off + 4, ramfs_nlen[s]);
        kfs_put_u32(off + 8, ramfs_dlen[s]);
        kfs_put_u32(off + 12, (ramfs_isdir[s] & 1) | (ramfs_mode[s] << 8));
        buf_copy((u8*)((int)kfs_sec + off + 16), ramfs_name_ptr(s), 48);
        i = i + 1;
    }
    k_warn_limit("kfs_write_dir");
}

void kfs_read_dir_sec(int sec_idx, int base_slot) {
    let ok = blk_read_sector(KFS_SUPER_LBA + 1 + sec_idx, kfs_sec);
    if (!ok) { return; }
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= 8) { return; }
        let s = base_slot + i;
        let off = i * 64;
        ramfs_used[s] = kfs_get_u32(off);
        ramfs_nlen[s] = kfs_get_u32(off + 4);
        ramfs_dlen[s] = kfs_get_u32(off + 8);
        let flags = kfs_get_u32(off + 12);
        ramfs_isdir[s] = flags & 1;
        let m = (flags >> 8) & 511;
        if (m == 0) {
            if (ramfs_isdir[s] != 0) { m = 493; } else { m = 420; }
        }
        ramfs_mode[s] = m;
        buf_copy(ramfs_name_ptr(s), (u8*)((int)kfs_sec + off + 16), 48);
        i = i + 1;
    }
    k_warn_limit("kfs_read_dir");
}

void kfs_sync_slot(int id) {
    if (kfs_mounted == 0) { return; }
    assert(id >= 0 && id < RAMFS_MAX_FILES);
    let sec_idx = id / 8;
    kfs_write_dir_sec(sec_idx, sec_idx * 8);
    if (ramfs_used[id] == 0 || ramfs_isdir[id] != 0 || ramfs_dlen[id] <= 0) { return; }
    let nsec = (ramfs_dlen[id] + 511) / 512;
    if (nsec > 64) { nsec = 64; }
    let base_lba = KFS_DATA_LBA + id * 64;
    let src = ramfs_slot_ptr(id);
    let s = 0;
    let steps = 0;
    while (steps < limit_kfs_secs()) {
        steps = steps + 1;
        if (s >= nsec) { return; }
        let ok = blk_write_sector(base_lba + s, (u8*)((int)src + s * 512));
        assert(ok);
        s = s + 1;
    }
    k_warn_limit("kfs_sync_slot");
}

void kfs_load_slot(int id) {
    if (ramfs_used[id] == 0 || ramfs_isdir[id] != 0 || ramfs_dlen[id] <= 0) { return; }
    let nsec = (ramfs_dlen[id] + 511) / 512;
    if (nsec > 64) { nsec = 64; }
    let base_lba = KFS_DATA_LBA + id * 64;
    let dst = ramfs_slot_ptr(id);
    let s = 0;
    let steps = 0;
    while (steps < limit_kfs_secs()) {
        steps = steps + 1;
        if (s >= nsec) { return; }
        let ok = blk_read_sector(base_lba + s, (u8*)((int)dst + s * 512));
        assert(ok);
        s = s + 1;
    }
    k_warn_limit("kfs_load_slot");
}

void kfs_sync_all() {
    if (kfs_mounted == 0) { return; }
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= RAMFS_MAX_FILES) { return; }
        if (ramfs_used[i] != 0) { kfs_sync_slot(i); }
        i = i + 1;
    }
    k_warn_limit("kfs_sync_all");
}

void kfs_load_dirs() {
    let d = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (d >= KFS_DIR_SECS) { return; }
        kfs_read_dir_sec(d, d * 8);
        d = d + 1;
    }
    k_warn_limit("kfs_load_dirs");
}

void kfs_load_all() {
    kfs_load_dirs();
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= RAMFS_MAX_FILES) { return; }
        kfs_load_slot(i);
        i = i + 1;
    }
    k_warn_limit("kfs_load_all");
}

void kfs_init() {
    kfs_mounted = 0;
    if (!blk_init()) {
        vfs_init();
        return;
    }
    kfs_mounted = 1;
    if (blk_read_sector(KFS_SUPER_LBA, kfs_sec) && kfs_get_u32(0) == KFS2_MAGIC) {
        kfs_load_all();
        return;
    }
    kfs_zero_sec();
    kfs_put_u32(0, KFS2_MAGIC);
    kfs_put_u32(4, 2);
    kfs_put_u32(8, RAMFS_MAX_FILES);
    kfs_put_u32(12, RAMFS_SLOT_BYTES);
    let ok = blk_write_sector(KFS_SUPER_LBA, kfs_sec);
    assert(ok);
    vfs_init();
    kfs_sync_all();
}
