const VSCSI_VENDOR = 0x1AF4;
const VSCSI_DEVICE = 0x1004;

align(4096) static u8 vscsi_vq[16384];
align(4096) static u8 vscsi_req[128];
align(4096) static u8 vscsi_resp[128];
align(4096) static u8 vscsi_data[512];
static int vscsi_io;
static int vscsi_ready;
static int vscsi_qsz;
static int vscsi_used_off;
static int vscsi_last;
static int vscsi_target;

void vscsi_zero_req() {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= 64) { return; }
        vscsi_req[i] = (u8)0;
        i += 1;
    }
    k_warn_limit("vscsi_zero");
}

void vscsi_set_desc_next(int idx, u64 addr, int len, int flags, int nxt) {
    assert(idx >= 0 && idx < 16 && len >= 0);
    let off = idx * 16;
    vq_put_u32(vscsi_vq, off, (int)(addr & (u64)0xFFFFFFFF));
    vq_put_u32(vscsi_vq, off + 4, (int)((addr >> (u64)32) & (u64)0xFFFFFFFF));
    vq_put_u32(vscsi_vq, off + 8, len);
    vq_put_u16(vscsi_vq, off + 12, flags);
    vq_put_u16(vscsi_vq, off + 14, nxt);
}

bool vscsi_submit_wait() {
    vscsi_resp[10] = (u8)0xFF;
    vscsi_resp[11] = (u8)0xFF;
    let avail_off = vscsi_qsz * 16;
    let aidx = vq_get_u16(vscsi_vq, avail_off + 2);
    vq_put_u16(vscsi_vq, avail_off + 4 + (aidx % vscsi_qsz) * 2, 0);
    mfence();
    vq_put_u16(vscsi_vq, avail_off + 2, (aidx + 1) & 0xFFFF);
    mfence();
    outw((u16)(vscsi_io + 0x10), (u16)2);
    let t0 = pit_ticks;
    let w = 0;
    while (w < limit_poll_spins()) {
        w += 1;
        if (vq_get_u16(vscsi_vq, vscsi_used_off + 2) != vscsi_last) {
            vscsi_last = vq_get_u16(vscsi_vq, vscsi_used_off + 2);
            return vscsi_resp[10] == (u8)0 && vscsi_resp[11] == (u8)0;
        }
        if (pit_ticks - t0 > (u64)200) { return false; }
        pause();
    }
    k_warn_limit("vscsi_wait");
    return false;
}

void vscsi_build_cdb(int opcode, int lba) {
    assert(vscsi_target >= 0 && vscsi_target < 4 && lba >= 0);
    vscsi_zero_req();
    // LUN = target vscsi_target, lun 0: {1, target, 0, 0, 0, 0, 0, 0}
    vscsi_req[0] = (u8)1;
    vscsi_req[1] = (u8)vscsi_target;
    // CDB starts at offset 19 in virtio_scsi_cmd_req
    vscsi_req[19] = (u8)opcode;
    vscsi_req[21] = (u8)((lba >> 24) & 0xFF);
    vscsi_req[22] = (u8)((lba >> 16) & 0xFF);
    vscsi_req[23] = (u8)((lba >> 8) & 0xFF);
    vscsi_req[24] = (u8)(lba & 0xFF);
    vscsi_req[26] = (u8)0;
    vscsi_req[27] = (u8)1;
}

bool vscsi_read_sector(int lba, u8* buf) {
    assert(lba >= 0 && (u64)buf != (u64)0);
    if (vscsi_ready == 0) { return false; }
    vscsi_build_cdb(0x28, lba);
    vscsi_set_desc_next(0, (u64)vscsi_req, 51, 1, 1);
    vscsi_set_desc_next(1, (u64)vscsi_resp, 108, 3, 2);
    vscsi_set_desc_next(2, (u64)vscsi_data, 512, 2, 0);
    if (!vscsi_submit_wait()) { return false; }
    buf_copy(buf, vscsi_data, 512);
    return true;
}

bool vscsi_write_once(int lba, u8* buf) {
    assert(lba >= 0 && (u64)buf != (u64)0);
    vscsi_build_cdb(0x2A, lba);
    buf_copy(vscsi_data, buf, 512);
    vscsi_set_desc_next(0, (u64)vscsi_req, 51, 1, 1);
    vscsi_set_desc_next(1, (u64)vscsi_data, 512, 1, 2);
    vscsi_set_desc_next(2, (u64)vscsi_resp, 108, 2, 0);
    return vscsi_submit_wait();
}

bool vscsi_write_sector(int lba, u8* buf) {
    assert(lba >= 0 && (u64)buf != (u64)0);
    if (vscsi_ready == 0) { return false; }
    if (vscsi_write_once(lba, buf)) { return true; }
    return vscsi_write_once(lba, buf);
}

bool vscsi_probe_targets() {
    let t = 0;
    let steps = 0;
    while (steps < limit_kfs_secs()) {
        steps += 1;
        if (t >= 4) { return false; }
        vscsi_target = t;
        if (vscsi_read_sector(0, vscsi_data)) { return true; }
        if (vscsi_read_sector(0, vscsi_data)) { return true; }
        t += 1;
    }
    k_warn_limit("vscsi_probe");
    return false;
}

bool vscsi_init() {
    vscsi_ready = 0;
    vscsi_target = 0;
    vscsi_io = pci_find_io_bar0(VSCSI_VENDOR, VSCSI_DEVICE);
    if (vscsi_io < 0) { return false; }
    outb((u16)(vscsi_io + 0x12), (u8)0);
    outb((u16)(vscsi_io + 0x12), (u8)1);
    outb((u16)(vscsi_io + 0x12), (u8)3);
    outl((u16)(vscsi_io + 0x04), (u32)0);
    outw((u16)(vscsi_io + 0x0E), (u16)2);
    vscsi_qsz = (int)inw((u16)(vscsi_io + 0x0C));
    if (vscsi_qsz == 0) { return false; }
    vscsi_used_off = vq_used_offset(vscsi_qsz);
    outl((u16)(vscsi_io + 0x08), (u32)((u64)vscsi_vq / (u64)4096));
    vscsi_last = 0;
    outb((u16)(vscsi_io + 0x12), (u8)7);
    vscsi_ready = 1;
    if (!vscsi_probe_targets()) {
        vscsi_ready = 0;
        return false;
    }
    return true;
}

static int blk_mode;
static u64 blk_total_sectors;

void vscsi_read_capacity() {
    blk_total_sectors = (u64)32768;
    if (vscsi_ready == 0) { return; }
    vscsi_zero_req();
    vscsi_req[0] = (u8)1;
    vscsi_req[1] = (u8)vscsi_target;
    vscsi_req[19] = (u8)0x25;
    vscsi_set_desc_next(0, (u64)vscsi_req, 51, 1, 1);
    vscsi_set_desc_next(1, (u64)vscsi_resp, 108, 3, 2);
    vscsi_set_desc_next(2, (u64)vscsi_data, 8, 2, 0);
    if (!vscsi_submit_wait()) { return; }
    let b0 = (u64)vscsi_data[0];
    let b1 = (u64)vscsi_data[1];
    let b2 = (u64)vscsi_data[2];
    let b3 = (u64)vscsi_data[3];
    let last_lba = (b0 << (u64)24) | (b1 << (u64)16) | (b2 << (u64)8) | b3;
    if (last_lba >= (u64)2048) { blk_total_sectors = last_lba + (u64)1; }
}

bool blk_init() {
    blk_mode = 0;
    blk_total_sectors = (u64)0;
    if (vscsi_init()) {
        blk_mode = 2;
        vscsi_read_capacity();
        return true;
    }
    if (ahci_init()) {
        blk_mode = 3;
        blk_total_sectors = ahci_sectors;
        return true;
    }
    if (ata_probe()) {
        blk_mode = 1;
        blk_total_sectors = ata_sectors;
        return true;
    }
    return false;
}

bool blk_read_sector(int lba, u8* buf) {
    assert(blk_mode >= 0 && blk_mode <= 3);
    assert(lba >= 0 && (u64)buf != (u64)0);
    if (blk_mode == 2) { return vscsi_read_sector(lba, buf); }
    if (blk_mode == 3) { return ahci_read_sector(lba, buf); }
    if (blk_mode == 1) { return ata_read_sector(lba, buf); }
    return false;
}

bool blk_write_sector(int lba, u8* buf) {
    assert(blk_mode >= 0 && blk_mode <= 3);
    assert(lba >= 0 && (u64)buf != (u64)0);
    if (blk_mode == 2) { return vscsi_write_sector(lba, buf); }
    if (blk_mode == 3) { return ahci_write_sector(lba, buf); }
    if (blk_mode == 1) { return ata_write_sector(lba, buf); }
    return false;
}
