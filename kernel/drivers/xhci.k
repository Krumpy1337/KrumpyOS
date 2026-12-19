static u64 xhci_cap;
static u64 xhci_op;
static u64 xhci_rt;
static u64 xhci_db;
static int xhci_ready;
static int xhci_max_ports;
static int xhci_csz;

align(4096) static u64 xhci_dcbaa[64];
align(4096) static u64 xhci_sp_arr[32];
align(4096) static u8 xhci_sp_bufs[131072];
align(4096) static u32 xhci_cmd_ring[256];
align(4096) static u32 xhci_evt_ring[256];
align(4096) static u64 xhci_erst[8];
align(4096) static u32 xhci_ep0_ring[256];
align(4096) static u32 xhci_int_ring[256];
align(4096) static u32 xhci_ms_ring[256];
align(4096) static u8 xhci_in_ctx[2048];
align(4096) static u8 xhci_dev_ctxs[16384];
align(4096) static u8 xhci_desc_buf[256];
align(64) static u8 xhci_kbd_buf[16];
align(64) static u8 xhci_ms_buf[16];
static u8 xhci_prev_keys[6];

static int xhci_cmd_idx;
static int xhci_cmd_cyc;
static int xhci_evt_idx;
static int xhci_evt_cyc;
static int xhci_ep0_idx;
static int xhci_ep0_cyc;
static int xhci_int_idx;
static int xhci_int_cyc;
static int xhci_ms_idx;
static int xhci_ms_cyc;
static int xhci_kbd_slot;
static int xhci_kbd_dci;
static int xhci_ms_slot;
static int xhci_ms_dci;
static int xhci_ports_seen;
static int xhci_last_cls;
static int xhci_last_evt_slot;
static int xhci_last_evt_cc;

u32 xhci_rd32(u64 base, int off) {
    assert(base != (u64)0 && off >= 0);
    arch_tick_poll();
    let p = (volatile u32*)(base + (u64)off);
    return *p;
}

void xhci_wr32(u64 base, int off, u32 val) {
    assert(base != (u64)0 && off >= 0);
    let p = (volatile u32*)(base + (u64)off);
    *p = val;
}

void xhci_wr64(u64 base, int off, u64 val) {
    assert(base != (u64)0 && off >= 0);
    xhci_wr32(base, off, (u32)(val & (u64)0xFFFFFFFF));
    xhci_wr32(base, off + 4, (u32)(val >> (u64)32));
}

void xhci_zero_u8(u8* b, int len) {
    assert((u64)b != (u64)0);
    assert(len >= 0 && len <= limit_str_len());
    let i = 0;
    let steps = 0;
    while (steps < limit_str_len()) {
        steps += 1;
        if (i >= len) { return; }
        b[i] = (u8)0;
        i += 1;
    }
    k_warn_limit("xhci_z8");
}

void xhci_zero_u32(u32* b, int count) {
    assert((u64)b != (u64)0);
    assert(count >= 0 && count <= limit_vmm_entries());
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps += 1;
        if (i >= count) { return; }
        b[i] = (u32)0;
        i += 1;
    }
    k_warn_limit("xhci_z32");
}

void xhci_ring_push(u32* ring, int* idxp, int* cycp, u32 d0, u32 d1, u32 d2, u32 d3) {
    assert((u64)ring != (u64)0 && (u64)idxp != (u64)0 && (u64)cycp != (u64)0);
    let idx = *idxp;
    let cyc = *cycp;
    assert(idx >= 0 && idx < 63 && (cyc == 0 || cyc == 1));
    let off = idx * 4;
    ring[off] = d0;
    ring[off + 1] = d1;
    ring[off + 2] = d2;
    ring[off + 3] = (d3 & (u32)0xFFFFFFFE) | (u32)(cyc & 1);
    idx += 1;
    if (idx >= 63) {
        let loff = 63 * 4;
        let base = (u64)ring;
        ring[loff] = (u32)(base & (u64)0xFFFFFFFF);
        ring[loff + 1] = (u32)(base >> (u64)32);
        ring[loff + 2] = (u32)0;
        ring[loff + 3] = (u32)((6 << 10) | 2 | (cyc & 1));
        idx = 0;
        cyc = 1 - cyc;
    }
    *idxp = idx;
    *cycp = cyc;
    mfence();
}

int xhci_poll_event(int want_type) {
    assert(xhci_evt_idx >= 0 && xhci_evt_idx < 64);
    assert(xhci_evt_cyc == 0 || xhci_evt_cyc == 1);
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_net_poll()) {
        steps += 1;
        if (pit_ticks - t0 > (u64)80) { return -1; }
        let off = xhci_evt_idx * 4;
        mfence();
        let d3 = xhci_evt_ring[off + 3];
        if (((int)d3 & 1) == xhci_evt_cyc) {
            let etype = (int)((d3 >> (u32)10) & (u32)63);
            xhci_last_evt_slot = (int)((d3 >> (u32)24) & (u32)255);
            xhci_last_evt_cc = (int)((xhci_evt_ring[off + 2] >> (u32)24) & (u32)255);
            xhci_evt_idx += 1;
            if (xhci_evt_idx >= 64) { xhci_evt_idx = 0; xhci_evt_cyc = 1 - xhci_evt_cyc; }
            let erdp = (u64)((int)xhci_evt_ring + xhci_evt_idx * 16) | (u64)8;
            xhci_wr64(xhci_rt, 0x38, erdp);
            if (etype == want_type) { return xhci_last_evt_cc; }
        }
        arch_tick_poll();
        pause();
    }
    k_warn_limit("xhci_evt");
    return -1;
}

bool xhci_send_cmd(u32 d0, u32 d1, u32 d2, u32 d3) {
    xhci_ring_push(xhci_cmd_ring, &xhci_cmd_idx, &xhci_cmd_cyc, d0, d1, d2, d3);
    xhci_wr32(xhci_db, 0, (u32)0);
    let cc = xhci_poll_event(33);
    return cc == 1;
}

bool xhci_ctrl_xfer(int slot, u32 setup_lo, u32 setup_hi, u64 data_buf, int data_len, int dir_in) {
    let trt = 0;
    if (data_len > 0) { if (dir_in != 0) { trt = 3; } else { trt = 2; } }
    xhci_ring_push(xhci_ep0_ring, &xhci_ep0_idx, &xhci_ep0_cyc, setup_lo, setup_hi, (u32)8, (u32)((2 << 10) | 64 | (trt << 16)));
    if (data_len > 0) {
        let dir_bit = 0;
        if (dir_in != 0) { dir_bit = 0x10000; }
        xhci_ring_push(xhci_ep0_ring, &xhci_ep0_idx, &xhci_ep0_cyc, (u32)(data_buf & (u64)0xFFFFFFFF), (u32)(data_buf >> (u64)32), (u32)data_len, (u32)((3 << 10) | dir_bit));
    }
    let st_dir = 0;
    if (data_len == 0 || dir_in == 0) { st_dir = 0x10000; }
    xhci_ring_push(xhci_ep0_ring, &xhci_ep0_idx, &xhci_ep0_cyc, (u32)0, (u32)0, (u32)0, (u32)((4 << 10) | 32 | st_dir));
    xhci_wr32(xhci_db, slot * 4, (u32)1);
    let cc = xhci_poll_event(32);
    return cc == 1 || cc == 13;
}

void xhci_queue_kbd_trb() {
    if (xhci_kbd_slot <= 0 || xhci_kbd_dci <= 0) { return; }
    let buf = (u64)xhci_kbd_buf;
    xhci_ring_push(xhci_int_ring, &xhci_int_idx, &xhci_int_cyc, (u32)(buf & (u64)0xFFFFFFFF), (u32)(buf >> (u64)32), (u32)8, (u32)((1 << 10) | 32));
    xhci_wr32(xhci_db, xhci_kbd_slot * 4, (u32)xhci_kbd_dci);
}

void xhci_queue_ms_trb() {
    if (xhci_ms_slot <= 0 || xhci_ms_dci <= 0) { return; }
    let buf = (u64)xhci_ms_buf;
    xhci_ring_push(xhci_ms_ring, &xhci_ms_idx, &xhci_ms_cyc, (u32)(buf & (u64)0xFFFFFFFF), (u32)(buf >> (u64)32), (u32)8, (u32)((1 << 10) | 32));
    xhci_wr32(xhci_db, xhci_ms_slot * 4, (u32)xhci_ms_dci);
}

int xhci_find_hid_ep(int total_len, int want_proto, int* out_ifnum) {
    assert((u64)out_ifnum != (u64)0 && total_len >= 0 && total_len <= 256);
    let p = 0;
    let in_if = 0;
    let cur_if = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (p + 2 >= total_len) { return 0; }
        let dlen = (int)xhci_desc_buf[p];
        let dtype = (int)xhci_desc_buf[p + 1];
        if (dlen < 2) { return 0; }
        if (dtype == 4 && dlen >= 9) {
            cur_if = (int)xhci_desc_buf[p + 2];
            if (xhci_desc_buf[p + 5] == (u8)3 && (int)xhci_desc_buf[p + 7] == want_proto) { in_if = 1; }
            else { in_if = 0; }
        }
        if (dtype == 5 && dlen >= 7 && in_if != 0) {
            let ep = (int)xhci_desc_buf[p + 2];
            if ((ep & 0x80) != 0) { *out_ifnum = cur_if; return ep & 15; }
        }
        p += dlen;
    }
    k_warn_limit("xhci_fep");
    return 0;
}

void xhci_cfg_int_ep(int slot, int speed, int ep_num, u32* ring, int is_mouse) {
    assert(slot > 0 && slot < 32 && ep_num > 0 && ep_num < 16);
    assert((u64)ring != (u64)0 && (xhci_csz == 32 || xhci_csz == 64));
    let cs = xhci_csz;
    let ic = (u32*)xhci_in_ctx;
    let sc = (u32*)((int)xhci_in_ctx + cs);
    let dci = ep_num * 2 + 1;
    ic[1] = (u32)(1 | (1 << dci));
    sc[0] = (u32)((dci << 27) | (speed << 20));
    let epn = (u32*)((int)xhci_in_ctx + cs * (dci + 1));
    epn[0] = (u32)(6 << 16);
    epn[1] = (u32)((3 << 1) | (7 << 3) | (8 << 16));
    let ra = (u64)ring | (u64)1;
    epn[2] = (u32)(ra & (u64)0xFFFFFFFF);
    epn[3] = (u32)(ra >> (u64)32);
    epn[4] = (u32)((8 << 16) | 8);
    let ictx = (u64)xhci_in_ctx;
    if (!xhci_send_cmd((u32)(ictx & (u64)0xFFFFFFFF), (u32)(ictx >> (u64)32), (u32)0, (u32)((12 << 10) | (slot << 24)))) { return; }
    if (is_mouse != 0) {
        xhci_ms_slot = slot;
        xhci_ms_dci = dci;
        xhci_queue_ms_trb();
    } else {
        xhci_kbd_slot = slot;
        xhci_kbd_dci = dci;
        xhci_queue_kbd_trb();
    }
}

void xhci_setup_hid_port(int port, int speed) {
    if (!xhci_send_cmd((u32)0, (u32)0, (u32)0, (u32)(9 << 10))) { return; }
    let slot = xhci_last_evt_slot;
    if (slot <= 0 || slot >= 32) { return; }
    xhci_zero_u8(xhci_in_ctx, 2048);
    let dctx = (u8*)((int)xhci_dev_ctxs + (slot & 7) * 2048);
    xhci_zero_u8(dctx, 2048);
    xhci_zero_u32(xhci_ep0_ring, 256);
    xhci_ep0_idx = 0; xhci_ep0_cyc = 1;
    xhci_dcbaa[slot] = (u64)dctx;
    let cs = xhci_csz;
    let ic = (u32*)xhci_in_ctx;
    ic[1] = (u32)3;
    let sc = (u32*)((int)xhci_in_ctx + cs);
    sc[0] = (u32)((1 << 27) | (speed << 20));
    sc[1] = (u32)(port << 16);
    let mps = 8;
    if (speed == 3) { mps = 64; }
    if (speed >= 4) { mps = 512; }
    let ep0 = (u32*)((int)xhci_in_ctx + cs * 2);
    ep0[1] = (u32)((3 << 1) | (4 << 3) | (mps << 16));
    let ep0a = (u64)xhci_ep0_ring | (u64)1;
    ep0[2] = (u32)(ep0a & (u64)0xFFFFFFFF);
    ep0[3] = (u32)(ep0a >> (u64)32);
    ep0[4] = (u32)8;
    let ictx = (u64)xhci_in_ctx;
    if (!xhci_send_cmd((u32)(ictx & (u64)0xFFFFFFFF), (u32)(ictx >> (u64)32), (u32)0, (u32)((11 << 10) | (slot << 24)))) { return; }
    xhci_zero_u8(xhci_desc_buf, 256);
    if (!xhci_ctrl_xfer(slot, (u32)0x02000680, (u32)0x00C00000, (u64)xhci_desc_buf, 192, 1)) { return; }
    if (xhci_desc_buf[1] == (u8)2 && xhci_desc_buf[14] != (u8)0) { xhci_last_cls = (int)xhci_desc_buf[14]; }
    let k_if = 0;
    let m_if = 0;
    let k_ep = xhci_find_hid_ep(192, 1, &k_if);
    let m_ep = xhci_find_hid_ep(192, 2, &m_if);
    if (k_ep <= 0 && m_ep <= 0) { return; }
    let _sc1 = xhci_ctrl_xfer(slot, (u32)0x00010900, (u32)0x00000000, (u64)0, 0, 0);
    if (k_ep > 0 && xhci_kbd_slot == 0) {
        let _sp0 = xhci_ctrl_xfer(slot, (u32)0x00000B21, (u32)k_if, (u64)0, 0, 0);
        xhci_zero_u32(xhci_int_ring, 256);
        xhci_int_idx = 0; xhci_int_cyc = 1;
        xhci_cfg_int_ep(slot, speed, k_ep, xhci_int_ring, 0);
    }
    if (m_ep > 0 && xhci_ms_slot == 0) {
        let _sp1 = xhci_ctrl_xfer(slot, (u32)0x00000B21, (u32)m_if, (u64)0, 0, 0);
        xhci_zero_u32(xhci_ms_ring, 256);
        xhci_ms_idx = 0; xhci_ms_cyc = 1;
        xhci_cfg_int_ep(slot, speed, m_ep, xhci_ms_ring, 1);
    }
}

bool xhci_reset_port(int port) {
    assert(port >= 1 && port <= 24);
    let reg = 0x400 + (port - 1) * 16;
    let sc = xhci_rd32(xhci_op, reg);
    if ((sc & (u32)1) == (u32)0) { return false; }
    if ((sc & (u32)2) != (u32)0) { return true; }
    xhci_wr32(xhci_op, reg, (sc & (u32)0x0E00C3E0) | (u32)0x10);
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_net_poll()) {
        steps += 1;
        if (pit_ticks - t0 > (u64)40) { return false; }
        let cur = xhci_rd32(xhci_op, reg);
        if ((cur & (u32)2) != (u32)0) { return true; }
        pause();
    }
    k_warn_limit("xhci_prst");
    return false;
}

void xhci_scan_ports() {
    xhci_ports_seen = 0;
    let p = 1;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (p > xhci_max_ports || (xhci_kbd_slot > 0 && xhci_ms_slot > 0)) { return; }
        if (xhci_reset_port(p)) {
            xhci_ports_seen += 1;
            let sc = xhci_rd32(xhci_op, 0x400 + (p - 1) * 16);
            let spd = (int)((sc >> (u32)10) & (u32)15);
            xhci_setup_hid_port(p, spd);
        }
        p += 1;
    }
    k_warn_limit("xhci_ports");
}

void xhci_wait_bios_clear(int off) {
    let t0 = pit_ticks;
    let s2 = 0;
    while (s2 < limit_net_poll()) {
        s2 += 1;
        if ((xhci_rd32(xhci_cap, off) & (u32)0x00010000) == (u32)0 || pit_ticks - t0 > (u64)50) { return; }
        pause();
    }
    k_warn_limit("xhci_bios_w");
}

void xhci_bios_handoff(u32 hcc1) {
    let xecp = (int)((hcc1 >> (u32)16) & (u32)0xFFFF) * 4;
    if (xecp == 0) { return; }
    let off = xecp;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (off <= 0) { return; }
        let v = xhci_rd32(xhci_cap, off);
        if ((v & (u32)0xFF) == (u32)1) {
            xhci_wr32(xhci_cap, off, v | (u32)0x01000000);
            xhci_wait_bios_clear(off);
            return;
        }
        let nxt = (int)((v >> (u32)8) & (u32)0xFF) * 4;
        if (nxt == 0) { return; }
        off += nxt;
    }
    k_warn_limit("xhci_leg");
}

void xhci_wait_halted() {
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_net_poll()) {
        steps += 1;
        if ((xhci_rd32(xhci_op, 4) & (u32)1) != (u32)0 || pit_ticks - t0 > (u64)30) { return; }
        pause();
    }
    k_warn_limit("xhci_hlt");
}

bool xhci_wait_ctrl_ready() {
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_net_poll()) {
        steps += 1;
        if (pit_ticks - t0 > (u64)80) { return false; }
        if ((xhci_rd32(xhci_op, 0) & (u32)2) == (u32)0 && (xhci_rd32(xhci_op, 4) & (u32)0x800) == (u32)0) { return true; }
        pause();
    }
    k_warn_limit("xhci_rdy");
    return false;
}

void xhci_sleep_ticks(int ticks) {
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (pit_ticks - t0 >= (u64)ticks) { return; }
        arch_tick_poll();
        hlt();
    }
    k_warn_limit("xhci_slp");
}

void xhci_init_scratchpad() {
    let i = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (i >= 32) {
            xhci_dcbaa[0] = (u64)xhci_sp_arr;
            return;
        }
        xhci_sp_arr[i] = (u64)((int)xhci_sp_bufs + i * 4096);
        i += 1;
    }
    k_warn_limit("xhci_sp");
}

void xhci_init() {
    xhci_ready = 0;
    xhci_kbd_slot = 0;
    xhci_kbd_dci = 0;
    xhci_ms_slot = 0;
    xhci_ms_dci = 0;
    let bar = pci_find_xhci_mmio();
    if (bar == (u64)0) { return; }
    vmm_map_mmio_2m(bar, 2);
    xhci_cap = bar;
    let caplen = (int)(xhci_rd32(xhci_cap, 0) & (u32)0xFF);
    let hcs1 = xhci_rd32(xhci_cap, 4);
    let hcc1 = xhci_rd32(xhci_cap, 0x10);
    xhci_bios_handoff(hcc1);
    xhci_max_ports = (int)((hcs1 >> (u32)24) & (u32)0xFF);
    if (xhci_max_ports > 24) { xhci_max_ports = 24; }
    xhci_csz = 32;
    if ((hcc1 & (u32)4) != (u32)0) { xhci_csz = 64; }
    xhci_op = xhci_cap + (u64)caplen;
    xhci_db = xhci_cap + (u64)(xhci_rd32(xhci_cap, 0x14) & (u32)0xFFFFFFFC);
    xhci_rt = xhci_cap + (u64)(xhci_rd32(xhci_cap, 0x18) & (u32)0xFFFFFFE0);
    xhci_wr32(xhci_op, 0, xhci_rd32(xhci_op, 0) & (u32)0xFFFFFFFE);
    xhci_wait_halted();
    xhci_wr32(xhci_op, 0, (u32)2);
    if (!xhci_wait_ctrl_ready()) { return; }
    xhci_zero_u32(xhci_cmd_ring, 256);
    xhci_zero_u32(xhci_evt_ring, 256);
    xhci_cmd_idx = 0; xhci_cmd_cyc = 1;
    xhci_evt_idx = 0; xhci_evt_cyc = 1;
    xhci_init_scratchpad();
    xhci_wr32(xhci_op, 0x38, (u32)16);
    xhci_wr64(xhci_op, 0x30, (u64)xhci_dcbaa);
    xhci_wr64(xhci_op, 0x18, (u64)xhci_cmd_ring | (u64)1);
    xhci_erst[0] = (u64)xhci_evt_ring;
    xhci_erst[1] = (u64)64;
    xhci_wr32(xhci_rt, 0x28, (u32)1);
    xhci_wr64(xhci_rt, 0x38, (u64)xhci_evt_ring);
    xhci_wr64(xhci_rt, 0x30, (u64)xhci_erst);
    xhci_wr32(xhci_op, 0, (u32)1);
    xhci_ready = 1;
    xhci_sleep_ticks(25);
    xhci_scan_ports();
}

u8 xhci_hid_to_ascii(int code, int mod) {
    let shift = (mod & 0x22) != 0;
    let ctrl = (mod & 0x11) != 0;
    let ch = (u8)0;
    if (code >= 4 && code <= 29) { ch = (u8)(97 + (code - 4)); }
    if (code >= 30 && code <= 38) { ch = (u8)(49 + (code - 30)); }
    if (code == 39) { ch = (u8)48; }
    if (code == 40) { return (u8)10; }
    if (code == 41) { return (u8)27; }
    if (code == 42) { return (u8)8; }
    if (code == 43) { return (u8)9; }
    if (code == 44) { return (u8)32; }
    if (code == 45) { ch = (u8)45; }
    if (code == 46) { ch = (u8)61; }
    if (code == 47) { ch = (u8)91; }
    if (code == 48) { ch = (u8)93; }
    if (code == 49) { ch = (u8)92; }
    if (code == 51) { ch = (u8)59; }
    if (code == 52) { ch = (u8)39; }
    if (code == 54) { ch = (u8)44; }
    if (code == 55) { ch = (u8)46; }
    if (code == 56) { ch = (u8)47; }
    if (code == 74) { return (u8)KEY_HOME; }
    if (code == 75) { return (u8)KEY_PGUP; }
    if (code == 76) { return (u8)KEY_DEL; }
    if (code == 77) { return (u8)KEY_END; }
    if (code == 78) { return (u8)KEY_PGDN; }
    if (code == 79) { return (u8)KEY_RIGHT; }
    if (code == 80) { return (u8)KEY_LEFT; }
    if (code == 81) { return (u8)KEY_DOWN; }
    if (code == 82) { return (u8)KEY_UP; }
    if (ch == (u8)0) { return (u8)0; }
    if (ctrl && ch >= (u8)97 && ch <= (u8)122) { return (u8)((int)ch - 96); }
    if (shift) { return kbd_apply_shift(ch); }
    return ch;
}

bool xhci_was_pressed(u8 code) {
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= 6) { return false; }
        if (xhci_prev_keys[i] == code) { return true; }
        i += 1;
    }
    k_warn_limit("xhci_prev");
    return false;
}

void xhci_push_key(u8 ch) {
    assert(kbd_head >= 0 && kbd_head < 64);
    if (ch == (u8)0) { return; }
    let nxt = (kbd_head + 1) & 63;
    if (nxt != kbd_tail) { kbd_ring[kbd_head] = ch; kbd_head = nxt; }
}

void xhci_tap_track(int btns, int dx, int dy) {
    if (mouse_tap_en == 0) { return; }
    if (btns != 0) { mouse_tap_active = 0; mouse_tap_pulse = 0; return; }
    let adx = dx;
    if (adx < 0) { adx = 0 - adx; }
    let ady = dy;
    if (ady < 0) { ady = 0 - ady; }
    let dist = adx + ady;
    if (mouse_tap_active == 0) {
        if (dist <= 4) {
            mouse_tap_active = 1;
            mouse_tap_t0 = pit_ticks;
            mouse_tap_dist = dist;
        }
        return;
    }
    mouse_tap_dist += dist;
    if (mouse_tap_dist > 6 || pit_ticks - mouse_tap_t0 > (u64)20) {
        mouse_tap_active = 0;
    }
}

void xhci_handle_mouse_evt() {
    let btns = (int)xhci_ms_buf[0] & 7;
    let dx = (int)xhci_ms_buf[1];
    if (dx >= 128) { dx -= 256; }
    let dy = (int)xhci_ms_buf[2];
    if (dy >= 128) { dy -= 256; }
    let dz = (int)xhci_ms_buf[3];
    if (dz >= 128) { dz -= 256; }
    if (dz != 0) { mouse_wheel += dz; }
    xhci_tap_track(btns, dx, dy);
    let spd = mouse_speed;
    if (spd < 1) { spd = 2; }
    let mx = fb_w;
    let my = fb_h;
    if (mx < 640) { mx = 1280; }
    if (my < 480) { my = 720; }
    mouse_x += dx * spd;
    mouse_y += dy * spd;
    if (mouse_x < 0) { mouse_x = 0; }
    if (mouse_y < 0) { mouse_y = 0; }
    if (mouse_x >= mx - 9) { mouse_x = mx - 9; }
    if (mouse_y >= my - 15) { mouse_y = my - 15; }
    mouse_btns = btns;
    mouse_dirty = 1;
    xhci_queue_ms_trb();
}

void xhci_poll_kbd() {
    arch_tick_poll();
    if (xhci_ready == 0 || (xhci_kbd_slot <= 0 && xhci_ms_slot <= 0)) { return; }
    assert(xhci_evt_idx >= 0 && xhci_evt_idx < 64);
    assert(xhci_evt_cyc == 0 || xhci_evt_cyc == 1);
    let off = xhci_evt_idx * 4;
    mfence();
    let d3 = xhci_evt_ring[off + 3];
    if (((int)d3 & 1) != xhci_evt_cyc) { return; }
    let etype = (int)((d3 >> (u32)10) & (u32)63);
    let eslot = (int)((d3 >> (u32)24) & (u32)255);
    let edci = (int)((d3 >> (u32)16) & (u32)31);
    xhci_evt_idx += 1;
    if (xhci_evt_idx >= 64) { xhci_evt_idx = 0; xhci_evt_cyc = 1 - xhci_evt_cyc; }
    let erdp = (u64)((int)xhci_evt_ring + xhci_evt_idx * 16) | (u64)8;
    xhci_wr64(xhci_rt, 0x38, erdp);
    if (etype != 32) { return; }
    if (eslot == xhci_ms_slot && edci == xhci_ms_dci) {
        xhci_handle_mouse_evt();
        return;
    }
    if (eslot != xhci_kbd_slot || edci != xhci_kbd_dci) { return; }
    let mod = (int)xhci_kbd_buf[0];
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= 6) {
            buf_copy(xhci_prev_keys, (u8*)((int)xhci_kbd_buf + 2), 6);
            xhci_queue_kbd_trb();
            return;
        }
        let kc = xhci_kbd_buf[2 + i];
        if (kc != (u8)0 && !xhci_was_pressed(kc)) {
            xhci_push_key(xhci_hid_to_ascii((int)kc, mod));
        }
        i += 1;
    }
    k_warn_limit("xhci_pkbd");
}
