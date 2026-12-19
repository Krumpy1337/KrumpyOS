static u8 dhcp_yiaddr[4];
static u8 dhcp_srv_ip[4];
static int dhcp_rx_type;

void dhcp_zero_tx() {
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps += 1;
        if (i >= 342) { return; }
        net_tx[i] = (u8)0;
        i += 1;
    }
    k_warn_limit("dhcp_zero");
}

int dhcp_udp_checksum(int udp_len) {
    assert(udp_len >= 8 && 34 + udp_len <= 1600);
    let sum = 0;
    sum = sum + net_get_be16(net_tx, 26) + net_get_be16(net_tx, 28);
    sum = sum + net_get_be16(net_tx, 30) + net_get_be16(net_tx, 32);
    sum = sum + 17 + udp_len;
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps += 1;
        if (i + 1 >= udp_len) {
            if (i < udp_len) { sum += ((int)net_tx[34 + i] << 8); }
            sum = (sum & 0xFFFF) + (sum >> 16);
            sum = (sum & 0xFFFF) + (sum >> 16);
            let res = (~sum) & 0xFFFF;
            if (res == 0) { return 0xFFFF; }
            return res;
        }
        sum += net_get_be16(net_tx, 34 + i);
        i += 2;
    }
    k_warn_limit("dhcp_csum");
    return 0;
}

void dhcp_build_base(int msg_type) {
    assert(msg_type == 1 || msg_type == 3);
    dhcp_zero_tx();
    // Broadcast Ethernet + IPv4 (0.0.0.0 -> 255.255.255.255) + UDP (68 -> 67)
    net_tx[0] = (u8)0xFF; net_tx[1] = (u8)0xFF; net_tx[2] = (u8)0xFF;
    net_tx[3] = (u8)0xFF; net_tx[4] = (u8)0xFF; net_tx[5] = (u8)0xFF;
    buf_copy((u8*)((int)net_tx + 6), vnet_mac, 6);
    net_put_be16(net_tx, 12, 0x0800);
    net_tx[14] = (u8)0x45;
    net_put_be16(net_tx, 16, 328);
    net_put_be16(net_tx, 18, 0x4B44);
    net_tx[22] = (u8)64; net_tx[23] = (u8)17;
    net_tx[30] = (u8)0xFF; net_tx[31] = (u8)0xFF; net_tx[32] = (u8)0xFF; net_tx[33] = (u8)0xFF;
    net_put_be16(net_tx, 24, net_checksum(net_tx, 14, 20));
    net_put_be16(net_tx, 34, 68);
    net_put_be16(net_tx, 36, 67);
    net_put_be16(net_tx, 38, 308);
    // BOOTP/DHCP header at offset 42
    net_tx[42] = (u8)1; net_tx[43] = (u8)1; net_tx[44] = (u8)6;
    net_put_be32(net_tx, 46, 0x4B434F52);
    net_put_be16(net_tx, 52, 0x8000);
    buf_copy((u8*)((int)net_tx + 70), vnet_mac, 6);
    // Magic cookie at 42 + 236 = 278
    net_tx[278] = (u8)99; net_tx[279] = (u8)130; net_tx[280] = (u8)83; net_tx[281] = (u8)99;
    // Option 53: DHCP Message Type
    net_tx[282] = (u8)53; net_tx[283] = (u8)1; net_tx[284] = (u8)msg_type;
    if (msg_type == 1) {
        net_tx[285] = (u8)61; net_tx[286] = (u8)7; net_tx[287] = (u8)1;
        buf_copy((u8*)((int)net_tx + 288), vnet_mac, 6);
        net_tx[294] = (u8)55; net_tx[295] = (u8)3; net_tx[296] = (u8)1; net_tx[297] = (u8)3; net_tx[298] = (u8)6;
        net_tx[299] = (u8)255;
    } else {
        net_tx[285] = (u8)61; net_tx[286] = (u8)7; net_tx[287] = (u8)1;
        buf_copy((u8*)((int)net_tx + 288), vnet_mac, 6);
        net_tx[294] = (u8)50; net_tx[295] = (u8)4;
        buf_copy((u8*)((int)net_tx + 296), dhcp_yiaddr, 4);
        net_tx[300] = (u8)54; net_tx[301] = (u8)4;
        buf_copy((u8*)((int)net_tx + 302), dhcp_srv_ip, 4);
        net_tx[306] = (u8)255;
    }
    net_put_be16(net_tx, 40, dhcp_udp_checksum(308));
}

void dhcp_parse_opts(int rx_len) {
    assert(rx_len >= 0 && rx_len <= 1600);
    dhcp_rx_type = 0;
    let p = 282;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (p >= rx_len) { return; }
        let opt = (int)net_rx[p];
        if (opt == 255) { return; }
        if (opt == 0) {
            p += 1;
        } else {
            let olen = (int)net_rx[p + 1];
            if (opt == 53 && olen == 1) { dhcp_rx_type = (int)net_rx[p + 2]; }
            if (opt == 1 && olen == 4) { buf_copy(net_mask, (u8*)((int)net_rx + p + 2), 4); }
            if (opt == 3 && olen >= 4) { buf_copy(net_gw, (u8*)((int)net_rx + p + 2), 4); }
            if (opt == 6 && olen >= 4) { buf_copy(net_dns, (u8*)((int)net_rx + p + 2), 4); }
            if (opt == 54 && olen == 4) { buf_copy(dhcp_srv_ip, (u8*)((int)net_rx + p + 2), 4); }
            p = p + 2 + olen;
        }
    }
    k_warn_limit("dhcp_opts");
}

int dhcp_wait_reply(int want_type) {
    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (pit_ticks - t0 > (u64)400) { return 0; }
        let n = vnet_recv(net_rx);
        if (n >= 285 && net_get_be16(net_rx, 12) == 0x0800 && net_rx[23] == (u8)17 && net_get_be16(net_rx, 36) == 68 && net_rx[42] == (u8)2 && net_get_be32(net_rx, 46) == 0x4B434F52) {
            buf_copy(dhcp_yiaddr, (u8*)((int)net_rx + 58), 4);
            buf_copy(dhcp_srv_ip, (u8*)((int)net_rx + 62), 4);
            dhcp_parse_opts(n);
            if (dhcp_rx_type == want_type || dhcp_rx_type == 0) { return 1; }
        }
        hlt();
    }
    k_warn_limit("dhcp_wait");
    return 0;
}

bool net_dhcp_acquire() {
    if (vnet_ready == 0) { return false; }
    net_drain_rx();
    dhcp_build_base(1);
    if (!vnet_send(net_tx, 342)) { con_puts("dhcp: discover tx failed\n"); return false; }
    if (dhcp_wait_reply(2) == 0) {
        if (!vnet_send(net_tx, 342)) { con_puts("dhcp: discover tx failed\n"); return false; }
        if (dhcp_wait_reply(2) == 0) { con_puts("dhcp: no offer received\n"); return false; }
    }
    dhcp_build_base(3);
    if (!vnet_send(net_tx, 342)) { con_puts("dhcp: request tx failed\n"); return false; }
    if (dhcp_wait_reply(5) == 0) { con_puts("dhcp: no ack received\n"); return false; }
    buf_copy(net_ip, dhcp_yiaddr, 4);
    net_gw_known = 0;
    net_has_dhcp = 1;
    return true;
}

void cmd_dhcp() {
    if (vnet_ready == 0) {
        con_puts("dhcp: no network interface\n");
        return;
    }
    con_puts("dhcp: requesting lease...\n");
    if (net_dhcp_acquire()) {
        let nid = ramfs_find((u8*)"/etc/net.conf", 13);
        if (nid >= 0) {
            ramfs_used[nid] = 0;
            kfs_sync_slot(nid);
        }
        con_puts("dhcp: bound ");
        net_print_ip(net_ip);
        con_puts(" gw ");
        net_print_ip(net_gw);
        con_putc((u8)10);
        return;
    }
    con_puts("dhcp: no lease received\n");
}
