static int nic_type;
static u64 e1k_mmio;
align(4096) static u8 e1k_rx_desc[128];
align(4096) static u8 e1k_tx_desc[128];
align(4096) static u8 e1k_rx_bufs[16384];
align(4096) static u8 e1k_tx_bufs[16384];
static int e1k_rx_cur;
static int e1k_tx_cur;

static int rtl_io;
align(4096) static u8 rtl_rx_buf[16384];
align(4096) static u8 rtl_tx_buf[2048];
static int rtl_rx_off;
static int rtl_tx_cur;

u32 e1k_rd(int reg) {
    assert(e1k_mmio != (u64)0 && reg >= 0);
    let p = (volatile u32*)(e1k_mmio + (u64)reg);
    return *p;
}

void e1k_wr(int reg, u32 val) {
    assert(e1k_mmio != (u64)0 && reg >= 0);
    let p = (volatile u32*)(e1k_mmio + (u64)reg);
    *p = val;
}

void e1k_setup_rings() {
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= 8) {
            e1k_wr(0x2800, (u32)((u64)e1k_rx_desc & (u64)0xFFFFFFFF));
            e1k_wr(0x2804, (u32)0);
            e1k_wr(0x2808, (u32)128);
            e1k_wr(0x2810, (u32)0);
            e1k_wr(0x2818, (u32)7);
            e1k_wr(0x3800, (u32)((u64)e1k_tx_desc & (u64)0xFFFFFFFF));
            e1k_wr(0x3804, (u32)0);
            e1k_wr(0x3808, (u32)128);
            e1k_wr(0x3810, (u32)0);
            e1k_wr(0x3818, (u32)0);
            e1k_rx_cur = 0;
            e1k_tx_cur = 0;
            return;
        }
        let off = i * 16;
        let rb = (u64)((int)e1k_rx_bufs + i * 2048);
        vq_put_u32(e1k_rx_desc, off, (int)(rb & (u64)0xFFFFFFFF));
        vq_put_u32(e1k_rx_desc, off + 4, 0);
        vq_put_u32(e1k_rx_desc, off + 8, 0);
        vq_put_u32(e1k_rx_desc, off + 12, 0);
        let tb = (u64)((int)e1k_tx_bufs + i * 2048);
        vq_put_u32(e1k_tx_desc, off, (int)(tb & (u64)0xFFFFFFFF));
        vq_put_u32(e1k_tx_desc, off + 4, 0);
        vq_put_u32(e1k_tx_desc, off + 8, 0);
        vq_put_u32(e1k_tx_desc, off + 12, 1);
        i += 1;
    }
    k_warn_limit("e1k_rings");
}

bool e1k_init() {
    let bar = pci_find_nic_mmio(0x8086);
    if (bar == 0) { return false; }
    e1k_mmio = (u64)bar & (u64)0xFFFFFFFF;
    vmm_map_mmio_2m(e1k_mmio, 1);
    let ctrl = e1k_rd(0x0000);
    e1k_wr(0x0000, ctrl | (u32)0x00000040);
    let ral = e1k_rd(0x5400);
    let rah = e1k_rd(0x5404);
    vnet_mac[0] = (u8)(ral & (u32)0xFF);
    vnet_mac[1] = (u8)((ral >> (u32)8) & (u32)0xFF);
    vnet_mac[2] = (u8)((ral >> (u32)16) & (u32)0xFF);
    vnet_mac[3] = (u8)((ral >> (u32)24) & (u32)0xFF);
    vnet_mac[4] = (u8)(rah & (u32)0xFF);
    vnet_mac[5] = (u8)((rah >> (u32)8) & (u32)0xFF);
    e1k_setup_rings();
    e1k_wr(0x0100, (u32)0x0400801E);
    e1k_wr(0x0400, (u32)0x010400FA);
    vnet_io = bar;
    vnet_ready = 1;
    nic_type = 2;
    return true;
}

bool e1k_send(u8* frame, int len) {
    assert((u64)frame != (u64)0);
    assert(e1k_tx_cur >= 0 && e1k_tx_cur < 8);
    if (len <= 0 || len > 1514) { return false; }
    let idx = e1k_tx_cur;
    let off = idx * 16;
    let dst = (u8*)((int)e1k_tx_bufs + idx * 2048);
    buf_copy(dst, frame, len);
    vq_put_u16(e1k_tx_desc, off + 8, len);
    e1k_tx_desc[off + 10] = (u8)0;
    e1k_tx_desc[off + 11] = (u8)0x0B;
    e1k_tx_desc[off + 12] = (u8)0;
    e1k_tx_cur = (idx + 1) & 7;
    mfence();
    e1k_wr(0x3818, (u32)e1k_tx_cur);
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (pit_ticks - t0 > (u64)100) { return false; }
        mfence();
        if (((int)e1k_tx_desc[off + 12] & 1) != 0) { return true; }
        arch_tick_poll();
        hlt();
    }
    k_warn_limit("e1k_send");
    return false;
}

int e1k_recv(u8* out_frame) {
    assert((u64)out_frame != (u64)0);
    assert(e1k_rx_cur >= 0 && e1k_rx_cur < 8);
    let idx = e1k_rx_cur;
    let off = idx * 16;
    mfence();
    if (((int)e1k_rx_desc[off + 12] & 1) == 0) { return 0; }
    let flen = vq_get_u16(e1k_rx_desc, off + 8);
    if (flen > 0 && flen <= 1514) {
        let src = (u8*)((int)e1k_rx_bufs + idx * 2048);
        buf_copy(out_frame, src, flen);
    } else {
        flen = 0;
    }
    e1k_rx_desc[off + 12] = (u8)0;
    let old = idx;
    e1k_rx_cur = (idx + 1) & 7;
    e1k_wr(0x2818, (u32)old);
    return flen;
}

bool rtl_wait_reset() {
    let steps = 0;
    while (steps < limit_serial_spin()) {
        steps += 1;
        if (((int)inb((u16)(rtl_io + 0x37)) & 0x10) == 0) { return true; }
        pause();
    }
    k_warn_limit("rtl_reset");
    return false;
}

bool rtl_init() {
    rtl_io = pci_find_io_bar0(0x10EC, 0x8139);
    if (rtl_io < 0) { return false; }
    outb((u16)(rtl_io + 0x52), (u8)0);
    outb((u16)(rtl_io + 0x37), (u8)0x10);
    if (!rtl_wait_reset()) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= 6) {
            outl((u16)(rtl_io + 0x30), (u32)((u64)rtl_rx_buf & (u64)0xFFFFFFFF));
            outw((u16)(rtl_io + 0x3C), (u16)0);
            outl((u16)(rtl_io + 0x44), (u32)0x0000008F);
            outb((u16)(rtl_io + 0x37), (u8)0x0C);
            rtl_rx_off = 0;
            rtl_tx_cur = 0;
            vnet_io = rtl_io;
            vnet_ready = 1;
            nic_type = 3;
            return true;
        }
        vnet_mac[i] = inb((u16)(rtl_io + i));
        i += 1;
    }
    k_warn_limit("rtl_init");
    return false;
}

int rtl_pad_tx(int len) {
    assert(len >= 0 && len <= 1514);
    if (len >= 60) { return len; }
    let j = len;
    let s2 = 0;
    while (s2 < limit_kfs_secs()) {
        s2 += 1;
        if (j >= 60) { return 60; }
        rtl_tx_buf[j] = (u8)0;
        j += 1;
    }
    k_warn_limit("rtl_pad");
    return 60;
}

bool rtl_send(u8* frame, int len) {
    assert((u64)frame != (u64)0);
    assert(rtl_tx_cur >= 0 && rtl_tx_cur < 4);
    if (len <= 0 || len > 1514) { return false; }
    buf_copy(rtl_tx_buf, frame, len);
    let plen = rtl_pad_tx(len);
    let idx = rtl_tx_cur;
    rtl_tx_cur = (idx + 1) & 3;
    outl((u16)(rtl_io + 0x20 + idx * 4), (u32)((u64)rtl_tx_buf & (u64)0xFFFFFFFF));
    outl((u16)(rtl_io + 0x10 + idx * 4), (u32)plen);
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (pit_ticks - t0 > (u64)100) { return false; }
        if ((inl((u16)(rtl_io + 0x10 + idx * 4)) & (u32)0x8000) != (u32)0) { return true; }
        hlt();
    }
    k_warn_limit("rtl_send");
    return false;
}

int rtl_recv(u8* out_frame) {
    assert((u64)out_frame != (u64)0);
    if (((int)inb((u16)(rtl_io + 0x37)) & 1) != 0) { return 0; }
    let off = rtl_rx_off;
    let status = vq_get_u16(rtl_rx_buf, off);
    let plen = vq_get_u16(rtl_rx_buf, off + 2);
    let flen = plen - 4;
    if ((status & 1) != 0 && flen > 0 && flen <= 1514) {
        buf_copy(out_frame, (u8*)((int)rtl_rx_buf + off + 4), flen);
    } else {
        flen = 0;
    }
    rtl_rx_off = (off + plen + 4 + 3) & 0xFFFC;
    if (rtl_rx_off >= 8192) { rtl_rx_off -= 8192; }
    outw((u16)(rtl_io + 0x38), (u16)((rtl_rx_off - 16) & 0xFFFF));
    return flen;
}

bool nic_init() {
    nic_type = 0;
    vnet_ready = 0;
    if (vnet_hw_init()) { nic_type = 1; return true; }
    if (e1k_init()) { return true; }
    if (rtl_init()) { return true; }
    return false;
}

bool vnet_send(u8* frame, int len) {
    assert(nic_type >= 0 && nic_type <= 3);
    if (nic_type == 1) { return vnet_hw_send(frame, len); }
    if (nic_type == 2) { return e1k_send(frame, len); }
    if (nic_type == 3) { return rtl_send(frame, len); }
    return false;
}

int vnet_recv(u8* out_frame) {
    assert(nic_type >= 0 && nic_type <= 3);
    arch_tick_poll();
    if (nic_type == 1) { return vnet_hw_recv(out_frame); }
    if (nic_type == 2) { return e1k_recv(out_frame); }
    if (nic_type == 3) { return rtl_recv(out_frame); }
    return 0;
}

bool vnet_init() {
    return nic_init();
}
