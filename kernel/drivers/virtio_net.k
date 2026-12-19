const VNET_VENDOR = 0x1AF4;
const VNET_DEVICE = 0x1000;
const VNET_HDR_LEN = 10;

align(4096) static u8 vq_rx[16384];
align(4096) static u8 vq_tx[16384];
align(4096) static u8 vnet_rx_bufs[32768];
align(4096) static u8 vnet_tx_bufs[32768];
static u8 vnet_mac[6];
static int vnet_io;
static int vnet_ready;
static int vnet_rx_qsz;
static int vnet_tx_qsz;
static int vnet_rx_used_off;
static int vnet_tx_used_off;
static int vnet_rx_last;
static int vnet_tx_last;
static int vnet_tx_slot;

void vq_put_u16(u8* q, int off, int v) {
    assert((u64)q != (u64)0 && off >= 0);
    q[off] = (u8)(v & 0xFF);
    q[off + 1] = (u8)((v >> 8) & 0xFF);
}

int vq_get_u16(u8* q, int off) {
    assert((u64)q != (u64)0 && off >= 0);
    return (int)q[off] | ((int)q[off + 1] << 8);
}

void vq_put_u32(u8* q, int off, int v) {
    assert((u64)q != (u64)0 && off >= 0);
    q[off] = (u8)(v & 0xFF);
    q[off + 1] = (u8)((v >> 8) & 0xFF);
    q[off + 2] = (u8)((v >> 16) & 0xFF);
    q[off + 3] = (u8)((v >> 24) & 0xFF);
}

int vq_get_u32(u8* q, int off) {
    assert((u64)q != (u64)0 && off >= 0);
    let v0 = (int)q[off] | ((int)q[off + 1] << 8);
    let v1 = ((int)q[off + 2] << 16) | ((int)q[off + 3] << 24);
    return v0 | v1;
}

void vq_set_desc(u8* q, int idx, u64 addr, int len, int flags) {
    assert((u64)q != (u64)0);
    assert(idx >= 0 && len >= 0);
    let off = idx * 16;
    vq_put_u32(q, off, (int)(addr & (u64)0xFFFFFFFF));
    vq_put_u32(q, off + 4, (int)((addr >> (u64)32) & (u64)0xFFFFFFFF));
    vq_put_u32(q, off + 8, len);
    vq_put_u16(q, off + 12, flags);
    vq_put_u16(q, off + 14, 0);
}

int vq_used_offset(int qsz) {
    let avail_end = qsz * 16 + 6 + qsz * 2;
    return (avail_end + 4095) & 0xFFFFF000;
}

void vnet_post_rx_all() {
    let avail_off = vnet_rx_qsz * 16;
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= 16) {
            mfence();
            vq_put_u16(vq_rx, avail_off + 2, 16);
            mfence();
            outw((u16)(vnet_io + 0x10), (u16)0);
            return;
        }
        let buf = (u64)((int)vnet_rx_bufs + i * 2048);
        vq_set_desc(vq_rx, i, buf, 2048, 2);
        vq_put_u16(vq_rx, avail_off + 4 + i * 2, i);
        i += 1;
    }
    k_warn_limit("vnet_post_rx");
}

bool vnet_hw_init() {
    vnet_ready = 0;
    vnet_io = pci_find_io_bar0(VNET_VENDOR, VNET_DEVICE);
    if (vnet_io < 0) { return false; }
    outb((u16)(vnet_io + 0x12), (u8)0);
    outb((u16)(vnet_io + 0x12), (u8)1);
    outb((u16)(vnet_io + 0x12), (u8)3);
    let feats = inl((u16)(vnet_io + 0x00));
    outl((u16)(vnet_io + 0x04), feats & (u32)0x20);

    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= 6) {
            outw((u16)(vnet_io + 0x0E), (u16)0);
            vnet_rx_qsz = (int)inw((u16)(vnet_io + 0x0C));
            vnet_rx_used_off = vq_used_offset(vnet_rx_qsz);
            outl((u16)(vnet_io + 0x08), (u32)((u64)vq_rx / (u64)4096));

            outw((u16)(vnet_io + 0x0E), (u16)1);
            vnet_tx_qsz = (int)inw((u16)(vnet_io + 0x0C));
            vnet_tx_used_off = vq_used_offset(vnet_tx_qsz);
            outl((u16)(vnet_io + 0x08), (u32)((u64)vq_tx / (u64)4096));

            vnet_rx_last = 0;
            vnet_tx_last = 0;
            outb((u16)(vnet_io + 0x12), (u8)7);
            vnet_post_rx_all();
            vnet_ready = 1;
            return true;
        }
        vnet_mac[i] = inb((u16)(vnet_io + 0x14 + i));
        i += 1;
    }
    k_warn_limit("vnet_init");
    return false;
}

bool vnet_wait_tx() {
    let t0 = pit_ticks;
    let w = 0;
    while (w < limit_poll_spins()) {
        w += 1;
        if (pit_ticks - t0 > (u64)100) { return false; }
        mfence();
        let cur = vq_get_u16(vq_tx, vnet_tx_used_off + 2);
        if (cur != vnet_tx_last) {
            vnet_tx_last = cur;
            return true;
        }
        hlt();
    }
    k_warn_limit("vnet_tx_wait");
    return false;
}

bool vnet_hw_send(u8* frame, int len) {
    assert((u64)frame != (u64)0);
    assert(vnet_tx_slot >= 0 && vnet_tx_slot < 16);
    if (vnet_ready == 0 || len <= 0 || len > 1514) { return false; }
    let slot = vnet_tx_slot;
    vnet_tx_slot = (vnet_tx_slot + 1) & 15;
    let tbuf = (u8*)((int)vnet_tx_bufs + slot * 2048);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= VNET_HDR_LEN) {
            buf_copy((u8*)((int)tbuf + VNET_HDR_LEN), frame, len);
            let avail_off = vnet_tx_qsz * 16;
            let aidx = vq_get_u16(vq_tx, avail_off + 2);
            vq_set_desc(vq_tx, slot, (u64)tbuf, VNET_HDR_LEN + len, 0);
            vq_put_u16(vq_tx, avail_off + 4 + (aidx % vnet_tx_qsz) * 2, slot);
            mfence();
            vq_put_u16(vq_tx, avail_off + 2, (aidx + 1) & 0xFFFF);
            mfence();
            outw((u16)(vnet_io + 0x10), (u16)1);
            return vnet_wait_tx();
        }
        tbuf[i] = (u8)0;
        i += 1;
    }
    k_warn_limit("vnet_send");
    return false;
}

int vnet_hw_recv(u8* out_frame) {
    assert((u64)out_frame != (u64)0);
    if (vnet_ready == 0) { return 0; }
    mfence();
    let uidx = vq_get_u16(vq_rx, vnet_rx_used_off + 2);
    if (uidx == vnet_rx_last) { return 0; }
    let slot = vnet_rx_last % vnet_rx_qsz;
    let uoff = vnet_rx_used_off + 4 + slot * 8;
    let did = vq_get_u32(vq_rx, uoff);
    let total = vq_get_u32(vq_rx, uoff + 4);
    vnet_rx_last = (vnet_rx_last + 1) & 0xFFFF;
    let flen = total - VNET_HDR_LEN;
    if (flen > 0 && flen <= 1514) {
        let src = (u8*)((int)vnet_rx_bufs + did * 2048 + VNET_HDR_LEN);
        buf_copy(out_frame, src, flen);
    } else {
        flen = 0;
    }
    let avail_off = vnet_rx_qsz * 16;
    let aidx = vq_get_u16(vq_rx, avail_off + 2);
    vq_put_u16(vq_rx, avail_off + 4 + (aidx % vnet_rx_qsz) * 2, did);
    mfence();
    vq_put_u16(vq_rx, avail_off + 2, (aidx + 1) & 0xFFFF);
    mfence();
    outw((u16)(vnet_io + 0x10), (u16)0);
    return flen;
}
