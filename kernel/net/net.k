static u8 net_tx[1600];
static u8 net_rx[1600];
static u8 net_gw_mac[6];
static int net_gw_known;

void net_put_be16(u8* b, int off, int v) {
    b[off] = (u8)((v >> 8) & 0xFF);
    b[off + 1] = (u8)(v & 0xFF);
}

int net_get_be16(u8* b, int off) {
    return ((int)b[off] << 8) | (int)b[off + 1];
}

int net_checksum(u8* b, int off, int len) {
    let sum = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_net_bytes()) {
        steps = steps + 1;
        if (i + 1 >= len) {
            if (i < len) { sum = sum + ((int)b[off + i] << 8); }
            sum = (sum & 0xFFFF) + (sum >> 16);
            sum = (sum & 0xFFFF) + (sum >> 16);
            return (~sum) & 0xFFFF;
        }
        sum = sum + net_get_be16(b, off + i);
        i = i + 2;
    }
    k_warn_limit("net_checksum");
    return 0;
}

void net_set_ip(u8* b, int off, int a, int c, int d, int e) {
    b[off] = (u8)a; b[off + 1] = (u8)c; b[off + 2] = (u8)d; b[off + 3] = (u8)e;
}

bool net_arp_resolve_gw() {
    if (net_gw_known != 0) { return true; }
    // Broadcast Ethernet header + ARP request for 10.0.2.2 from 10.0.2.15
    net_tx[0] = (u8)0xFF; net_tx[1] = (u8)0xFF; net_tx[2] = (u8)0xFF;
    net_tx[3] = (u8)0xFF; net_tx[4] = (u8)0xFF; net_tx[5] = (u8)0xFF;
    buf_copy((u8*)((int)net_tx + 6), vnet_mac, 6);
    net_put_be16(net_tx, 12, 0x0806);
    net_put_be16(net_tx, 14, 1);
    net_put_be16(net_tx, 16, 0x0800);
    net_tx[18] = (u8)6; net_tx[19] = (u8)4;
    net_put_be16(net_tx, 20, 1);
    buf_copy((u8*)((int)net_tx + 22), vnet_mac, 6);
    net_set_ip(net_tx, 28, 10, 0, 2, 15);
    net_tx[32] = (u8)0; net_tx[33] = (u8)0; net_tx[34] = (u8)0;
    net_tx[35] = (u8)0; net_tx[36] = (u8)0; net_tx[37] = (u8)0;
    net_set_ip(net_tx, 38, 10, 0, 2, 2);
    if (!vnet_send(net_tx, 42)) { return false; }

    let steps = 0;
    while (steps < limit_net_poll()) {
        steps = steps + 1;
        if (vnet_recv(net_rx) >= 42 && net_get_be16(net_rx, 12) == 0x0806 && net_get_be16(net_rx, 20) == 2) {
            buf_copy(net_gw_mac, (u8*)((int)net_rx + 22), 6);
            net_gw_known = 1;
            return true;
        }
        pause();
    }
    k_warn_limit("net_arp");
    return false;
}

bool net_ping_once(int seq) {
    buf_copy(net_tx, net_gw_mac, 6);
    buf_copy((u8*)((int)net_tx + 6), vnet_mac, 6);
    net_put_be16(net_tx, 12, 0x0800);
    // IPv4 header (20 bytes at offset 14) + ICMP (16 bytes at offset 34) = 36 bytes
    net_tx[14] = (u8)0x45; net_tx[15] = (u8)0;
    net_put_be16(net_tx, 16, 36);
    net_put_be16(net_tx, 18, 0x1234 + seq);
    net_put_be16(net_tx, 20, 0);
    net_tx[22] = (u8)64; net_tx[23] = (u8)1;
    net_put_be16(net_tx, 24, 0);
    net_set_ip(net_tx, 26, 10, 0, 2, 15);
    net_set_ip(net_tx, 30, 10, 0, 2, 2);
    net_put_be16(net_tx, 24, net_checksum(net_tx, 14, 20));
    // ICMP Echo Request (type 8, code 0)
    net_tx[34] = (u8)8; net_tx[35] = (u8)0;
    net_put_be16(net_tx, 36, 0);
    net_put_be16(net_tx, 38, 0x4B43);
    net_put_be16(net_tx, 40, seq);
    net_put_be16(net_tx, 42, 0x6B63); net_put_be16(net_tx, 44, 0x6F72);
    net_put_be16(net_tx, 46, 0x6521); net_put_be16(net_tx, 48, 0x0000);
    net_put_be16(net_tx, 36, net_checksum(net_tx, 34, 16));
    let t0 = pit_ticks;
    if (!vnet_send(net_tx, 50)) { return false; }

    let steps = 0;
    while (steps < limit_net_poll()) {
        steps = steps + 1;
        if (vnet_recv(net_rx) >= 42 && net_get_be16(net_rx, 12) == 0x0800 && net_rx[23] == (u8)1 && net_rx[34] == (u8)0) {
            let dt = pit_ticks - t0;
            con_puts("reply from 10.0.2.2: icmp_seq=");
            con_put_u64((u64)seq);
            con_puts(" ttl=");
            con_put_u64((u64)net_rx[22]);
            con_puts(" ticks=");
            con_put_u64(dt);
            con_putc((u8)10);
            return true;
        }
        pause();
    }
    k_warn_limit("net_ping");
    return false;
}

void cmd_ifconfig() {
    if (vnet_ready == 0) {
        con_puts("net: no virtio-net NIC detected\n");
        return;
    }
    con_puts("eth0: virtio-net io=");
    con_put_hex((u64)vnet_io);
    con_puts("\n  mac : ");
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= 6) {
            con_puts("\n  ip  : 10.0.2.15/24\n  gw  : 10.0.2.2\n");
            return;
        }
        if (i > 0) { con_putc((u8)58); }
        let b = (int)vnet_mac[i];
        let hi = (b >> 4) & 15;
        let lo = b & 15;
        if (hi < 10) { con_putc((u8)(48 + hi)); } else { con_putc((u8)(87 + hi)); }
        if (lo < 10) { con_putc((u8)(48 + lo)); } else { con_putc((u8)(87 + lo)); }
        i = i + 1;
    }
    k_warn_limit("cmd_ifconfig");
}

void cmd_ping() {
    if (vnet_ready == 0) {
        con_puts("ping: no network interface\n");
        return;
    }
    con_puts("PING 10.0.2.2 (QEMU gateway)\n");
    if (!net_arp_resolve_gw()) {
        con_puts("ping: ARP resolution failed\n");
        return;
    }
    let seq = 1;
    let steps = 0;
    while (steps < limit_kfs_secs()) {
        steps = steps + 1;
        if (seq > 3) { return; }
        if (!net_ping_once(seq)) {
            con_puts("ping: timeout\n");
        }
        seq = seq + 1;
    }
    k_warn_limit("cmd_ping");
}
