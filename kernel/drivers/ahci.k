static u64 ahci_abar;
static u64 ahci_port_base;
static int ahci_ready;
static u64 ahci_sectors;

align(1024) static u8 ahci_clb[1024];
align(256) static u8 ahci_fb[256];
align(256) static u8 ahci_ctbl[256];
align(512) static u8 ahci_buf[512];

u32 ahci_rd(u64 base, int off) {
    assert(base != (u64)0 && off >= 0);
    let p = (volatile u32*)(base + (u64)off);
    return *p;
}

void ahci_wr(u64 base, int off, u32 val) {
    assert(base != (u64)0 && off >= 0);
    let p = (volatile u32*)(base + (u64)off);
    *p = val;
}

void ahci_zero(u8* b, int n) {
    assert((u64)b != (u64)0);
    assert(n >= 0 && n <= limit_net_bytes());
    let i = 0;
    let steps = 0;
    while (steps < limit_net_bytes()) {
        steps += 1;
        if (i >= n) { return; }
        b[i] = (u8)0;
        i += 1;
    }
    k_warn_limit("ahci_zero");
}

void ahci_put32(u8* b, int off, int v) {
    assert((u64)b != (u64)0 && off >= 0);
    b[off] = (u8)(v & 0xFF);
    b[off + 1] = (u8)((v >> 8) & 0xFF);
    b[off + 2] = (u8)((v >> 16) & 0xFF);
    b[off + 3] = (u8)((v >> 24) & 0xFF);
}

void ahci_stop_port(u64 pb) {
    let cmd = ahci_rd(pb, 0x18);
    ahci_wr(pb, 0x18, cmd & (u32)0xFFFFFFEE);
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_net_poll()) {
        steps += 1;
        if ((ahci_rd(pb, 0x18) & (u32)0xC000) == (u32)0 || pit_ticks - t0 > (u64)50) { return; }
        arch_tick_poll();
        pause();
    }
    k_warn_limit("ahci_stop");
}

bool ahci_issue_cmd(int ata_cmd, int lba, int is_write) {
    let pb = ahci_port_base;
    ahci_wr(pb, 0x10, (u32)0xFFFFFFFF);
    ahci_zero(ahci_ctbl, 256);
    let fl = 5;
    if (is_write != 0) { fl |= 64; }
    ahci_put32(ahci_clb, 0, fl | (1 << 16));
    ahci_put32(ahci_clb, 4, 0);
    ahci_put32(ahci_clb, 8, (int)(u64)ahci_ctbl);
    ahci_put32(ahci_clb, 12, 0);

    // PRDT entry 0 at offset 0x80
    ahci_put32(ahci_ctbl, 0x80, (int)(u64)ahci_buf);
    ahci_put32(ahci_ctbl, 0x84, 0);
    ahci_put32(ahci_ctbl, 0x88, 0);
    ahci_put32(ahci_ctbl, 0x8C, 511);

    // H2D Register FIS
    ahci_ctbl[0] = (u8)0x27;
    ahci_ctbl[1] = (u8)0x80;
    ahci_ctbl[2] = (u8)ata_cmd;
    if (ata_cmd != 0xEC) {
        ahci_ctbl[4] = (u8)(lba & 0xFF);
        ahci_ctbl[5] = (u8)((lba >> 8) & 0xFF);
        ahci_ctbl[6] = (u8)((lba >> 16) & 0xFF);
        ahci_ctbl[7] = (u8)0x40;
        ahci_ctbl[8] = (u8)((lba >> 24) & 0xFF);
        ahci_ctbl[12] = (u8)1;
    }

    mfence();
    ahci_wr(pb, 0x38, (u32)1);
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_net_poll()) {
        steps += 1;
        if ((ahci_rd(pb, 0x38) & (u32)1) == (u32)0) {
            return (ahci_rd(pb, 0x20) & (u32)1) == (u32)0;
        }
        if (pit_ticks - t0 > (u64)100) { return false; }
        arch_tick_poll();
        pause();
    }
    k_warn_limit("ahci_cmd");
    return false;
}

bool ahci_probe_port(int p) {
    assert(p >= 0 && p < 32);
    let pb = ahci_abar + (u64)(0x100 + p * 0x80);
    let ssts = (int)ahci_rd(pb, 0x28);
    if ((ssts & 0x0F) != 3 || ((ssts >> 8) & 0x0F) != 1) { return false; }
    let sig = ahci_rd(pb, 0x24);
    if (sig != (u32)0x00000101) { return false; }
    ahci_stop_port(pb);
    ahci_zero(ahci_clb, 1024);
    ahci_zero(ahci_fb, 256);
    ahci_wr(pb, 0x00, (u32)(u64)ahci_clb);
    ahci_wr(pb, 0x04, (u32)0);
    ahci_wr(pb, 0x08, (u32)(u64)ahci_fb);
    ahci_wr(pb, 0x0C, (u32)0);
    ahci_wr(pb, 0x10, (u32)0xFFFFFFFF);
    ahci_wr(pb, 0x30, (u32)0xFFFFFFFF);
    let cmd = ahci_rd(pb, 0x18);
    ahci_wr(pb, 0x18, cmd | (u32)0x11);
    ahci_port_base = pb;
    if (!ahci_issue_cmd(0xEC, 0, 0)) { return false; }
    let w = (u16*)ahci_buf;
    let s48 = (u64)w[100] | ((u64)w[101] << (u64)16) | ((u64)w[102] << (u64)32);
    let s28 = (u64)w[60] | ((u64)w[61] << (u64)16);
    if (s48 >= (u64)2048) { ahci_sectors = s48; }
    else if (s28 >= (u64)2048) { ahci_sectors = s28; }
    else { ahci_sectors = (u64)32768; }
    ahci_ready = 1;
    return true;
}

bool ahci_init() {
    ahci_ready = 0;
    ahci_sectors = (u64)0;
    ahci_abar = pci_find_ahci_mmio();
    if (ahci_abar == (u64)0) { return false; }
    vmm_map_mmio_2m(ahci_abar, 1);
    ahci_wr(ahci_abar, 0x04, ahci_rd(ahci_abar, 0x04) | (u32)0x80000000);
    let pi = (int)ahci_rd(ahci_abar, 0x0C);
    let p = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (p >= 32) { return false; }
        if (((pi >> p) & 1) != 0 && ahci_probe_port(p)) { return true; }
        p += 1;
    }
    k_warn_limit("ahci_init");
    return false;
}

bool ahci_read_sector(int lba, u8* buf) {
    assert(lba >= 0 && (u64)buf != (u64)0);
    if (ahci_ready == 0) { return false; }
    if (!ahci_issue_cmd(0x25, lba, 0)) { return false; }
    buf_copy(buf, ahci_buf, 512);
    return true;
}

bool ahci_write_sector(int lba, u8* buf) {
    assert(lba >= 0 && (u64)buf != (u64)0);
    if (ahci_ready == 0) { return false; }
    buf_copy(ahci_buf, buf, 512);
    return ahci_issue_cmd(0x35, lba, 1);
}
