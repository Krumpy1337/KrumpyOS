static u8 dns_mac[6];

int dns_encode_qname(u8* dst, int off, u8* host, int hlen) {
    assert((u64)dst != (u64)0 && (u64)host != (u64)0);
    assert(off >= 0 && hlen >= 0);
    let pos = off;
    let lstart = pos;
    pos += 1;
    let llen = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= hlen) {
            dst[lstart] = (u8)llen;
            dst[pos] = (u8)0;
            return pos + 1;
        }
        if (host[i] == (u8)46) {
            dst[lstart] = (u8)llen;
            lstart = pos;
            pos += 1;
            llen = 0;
        } else {
            dst[pos] = host[i];
            pos += 1;
            llen += 1;
        }
        i += 1;
    }
    k_warn_limit("dns_qname");
    return pos;
}

bool dns_extract_a(int rx_len, int q_end, u8* out_ip) {
    assert((u64)out_ip != (u64)0);
    assert(rx_len >= 0 && rx_len <= 1600 && q_end >= 0);
    let p = q_end;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (p + 12 > rx_len) { return false; }
        if (((int)net_rx[p] & 0xC0) == 0xC0) {
            p += 2;
        } else {
            return false;
        }
        let rtype = net_get_be16(net_rx, p);
        let rdlen = net_get_be16(net_rx, p + 8);
        if (rtype == 1 && rdlen == 4 && p + 14 <= rx_len) {
            buf_copy(out_ip, (u8*)((int)net_rx + p + 10), 4);
            return true;
        }
        p = p + 10 + rdlen;
    }
    k_warn_limit("dns_extract");
    return false;
}

bool net_route_mac(u8* dst_ip, u8* out_mac) {
    assert((u64)dst_ip != (u64)0 && (u64)out_mac != (u64)0);
    if (net_same_subnet(dst_ip)) {
        return net_arp_resolve(dst_ip, out_mac);
    }
    if (net_gw_known == 0) {
        if (!net_arp_resolve(net_gw, net_gw_mac)) { return false; }
        net_gw_known = 1;
    }
    buf_copy(out_mac, net_gw_mac, 6);
    return true;
}

bool net_dns_once(u8* host, int hlen, u8* out_ip) {
    assert((u64)host != (u64)0 && (u64)out_ip != (u64)0 && hlen > 0);
    if (!net_route_mac(net_dns, dns_mac)) { return false; }
    net_drain_rx();
    let q_end = dns_encode_qname(net_tx, 54, host, hlen);
    net_put_be16(net_tx, q_end, 1);
    net_put_be16(net_tx, q_end + 2, 1);
    let dns_len = (q_end + 4) - 42;
    let udp_len = 8 + dns_len;
    let ip_len = 20 + udp_len;
    buf_copy(net_tx, dns_mac, 6);
    buf_copy((u8*)((int)net_tx + 6), vnet_mac, 6);
    net_put_be16(net_tx, 12, 0x0800);
    net_tx[14] = (u8)0x45; net_tx[15] = (u8)0;
    net_put_be16(net_tx, 16, ip_len);
    net_put_be16(net_tx, 18, 0x4B4E);
    net_put_be16(net_tx, 20, 0);
    net_tx[22] = (u8)64; net_tx[23] = (u8)17;
    net_put_be16(net_tx, 24, 0);
    buf_copy((u8*)((int)net_tx + 26), net_ip, 4);
    buf_copy((u8*)((int)net_tx + 30), net_dns, 4);
    net_put_be16(net_tx, 24, net_checksum(net_tx, 14, 20));
    net_put_be16(net_tx, 34, 53000);
    net_put_be16(net_tx, 36, 53);
    net_put_be16(net_tx, 38, udp_len);
    net_put_be16(net_tx, 40, 0);
    net_put_be16(net_tx, 42, 0x1337);
    net_put_be16(net_tx, 44, 0x0100);
    net_put_be16(net_tx, 46, 1);
    net_put_be16(net_tx, 48, 0);
    net_put_be16(net_tx, 50, 0);
    net_put_be16(net_tx, 52, 0);
    if (!vnet_send(net_tx, 14 + ip_len)) { return false; }

    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (pit_ticks - t0 > (u64)180) { return false; }
        let n = vnet_recv(net_rx);
        if (n >= q_end + 16 && net_get_be16(net_rx, 12) == 0x0800 && net_rx[23] == (u8)17 && net_get_be16(net_rx, 36) == 53000) {
            return dns_extract_a(n, q_end + 4, out_ip);
        }
        if (n >= 42) { net_reply_arp_if_req(n); }
        hlt();
    }
    k_warn_limit("dns_wait");
    return false;
}

bool net_dns_resolve(u8* host, int hlen, u8* out_ip) {
    if (vnet_ready == 0 || hlen <= 0) { return false; }
    if (net_dns_once(host, hlen, out_ip)) { return true; }
    return net_dns_once(host, hlen, out_ip);
}
