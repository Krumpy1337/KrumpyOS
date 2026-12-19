static u8 net_tx[1600];
static u8 net_rx[1600];
static u8 net_arp_tx[64];
static u8 net_ip[4];
static u8 net_mask[4];
static u8 net_gw[4];
static u8 net_dns[4];
static u8 net_gw_mac[6];
static int net_gw_known;
static int net_has_dhcp;
static u8 arp_cache_ip[32];
static u8 arp_cache_mac[48];
static int arp_cache_valid[8];
static int arp_cache_next;

void net_set_defaults() {
    net_ip[0] = (u8)10; net_ip[1] = (u8)0; net_ip[2] = (u8)2; net_ip[3] = (u8)15;
    net_mask[0] = (u8)255; net_mask[1] = (u8)255; net_mask[2] = (u8)255; net_mask[3] = (u8)0;
    net_gw[0] = (u8)10; net_gw[1] = (u8)0; net_gw[2] = (u8)2; net_gw[3] = (u8)2;
    net_dns[0] = (u8)10; net_dns[1] = (u8)0; net_dns[2] = (u8)2; net_dns[3] = (u8)3;
    net_gw_known = 0;
    net_has_dhcp = 0;
}

void net_put_be16(u8* b, int off, int v) {
    assert((u64)b != (u64)0 && off >= 0);
    b[off] = (u8)((v >> 8) & 0xFF);
    b[off + 1] = (u8)(v & 0xFF);
}

int net_get_be16(u8* b, int off) {
    assert((u64)b != (u64)0 && off >= 0);
    return ((int)b[off] << 8) | (int)b[off + 1];
}

void net_put_be32(u8* b, int off, int v) {
    assert((u64)b != (u64)0 && off >= 0);
    net_put_be16(b, off, (v >> 16) & 0xFFFF);
    net_put_be16(b, off + 2, v & 0xFFFF);
}

int net_checksum(u8* b, int off, int len) {
    assert((u64)b != (u64)0 && off >= 0 && len >= 0);
    let sum = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_net_bytes()) {
        steps += 1;
        if (i + 1 >= len) {
            if (i < len) { sum += ((int)b[off + i] << 8); }
            sum = (sum & 0xFFFF) + (sum >> 16);
            sum = (sum & 0xFFFF) + (sum >> 16);
            return (~sum) & 0xFFFF;
        }
        sum += net_get_be16(b, off + i);
        i += 2;
    }
    k_warn_limit("net_checksum");
    return 0;
}

void net_print_ip(u8* ip) {
    assert((u64)ip != (u64)0);
    con_put_u64((u64)ip[0]); con_putc((u8)46);
    con_put_u64((u64)ip[1]); con_putc((u8)46);
    con_put_u64((u64)ip[2]); con_putc((u8)46);
    con_put_u64((u64)ip[3]);
}

bool net_parse_ip(u8* s, int len, u8* out) {
    assert((u64)s != (u64)0 && (u64)out != (u64)0 && len >= 0);
    let oct = 0;
    let val = 0;
    let digits = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps += 1;
        if (i >= len) {
            if (oct != 3 || digits == 0 || val > 255) { return false; }
            out[3] = (u8)val;
            return true;
        }
        let b = (int)s[i];
        if (b == 46) {
            if (oct >= 3 || digits == 0 || val > 255) { return false; }
            out[oct] = (u8)val;
            oct += 1;
            val = 0;
            digits = 0;
        } else if (b >= 48 && b <= 57) {
            val = val * 10 + (b - 48);
            digits += 1;
        } else {
            return false;
        }
        i += 1;
    }
    k_warn_limit("net_parse_ip");
    return false;
}

void net_reply_arp_if_req(int rx_len) {
    if (rx_len < 42 || net_get_be16(net_rx, 12) != 0x0806 || net_get_be16(net_rx, 20) != 1) { return; }
    if (!buf_eq_buf((u8*)((int)net_rx + 38), 4, net_ip, 4)) { return; }
    buf_copy(net_arp_tx, (u8*)((int)net_rx + 22), 6);
    buf_copy((u8*)((int)net_arp_tx + 6), vnet_mac, 6);
    net_put_be16(net_arp_tx, 12, 0x0806);
    net_put_be16(net_arp_tx, 14, 1);
    net_put_be16(net_arp_tx, 16, 0x0800);
    net_arp_tx[18] = (u8)6; net_arp_tx[19] = (u8)4;
    net_put_be16(net_arp_tx, 20, 2);
    buf_copy((u8*)((int)net_arp_tx + 22), vnet_mac, 6);
    buf_copy((u8*)((int)net_arp_tx + 28), net_ip, 4);
    buf_copy((u8*)((int)net_arp_tx + 32), (u8*)((int)net_rx + 22), 6);
    buf_copy((u8*)((int)net_arp_tx + 38), (u8*)((int)net_rx + 28), 4);
    let ok = vnet_send(net_arp_tx, 42);
    assert(!ok || ok);
}

bool net_drain_one() {
    let n = vnet_recv(net_rx);
    if (n <= 0) { return false; }
    net_reply_arp_if_req(n);
    return true;
}

void net_drain_rx() {
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (!net_drain_one()) { return; }
    }
    k_warn_limit("net_drain_rx");
}

bool net_arp_once(u8* target_ip, u8* out_mac) {
    net_drain_rx();
    net_tx[0] = (u8)0xFF; net_tx[1] = (u8)0xFF; net_tx[2] = (u8)0xFF;
    net_tx[3] = (u8)0xFF; net_tx[4] = (u8)0xFF; net_tx[5] = (u8)0xFF;
    buf_copy((u8*)((int)net_tx + 6), vnet_mac, 6);
    net_put_be16(net_tx, 12, 0x0806);
    net_put_be16(net_tx, 14, 1);
    net_put_be16(net_tx, 16, 0x0800);
    net_tx[18] = (u8)6; net_tx[19] = (u8)4;
    net_put_be16(net_tx, 20, 1);
    buf_copy((u8*)((int)net_tx + 22), vnet_mac, 6);
    buf_copy((u8*)((int)net_tx + 28), net_ip, 4);
    net_tx[32] = (u8)0; net_tx[33] = (u8)0; net_tx[34] = (u8)0;
    net_tx[35] = (u8)0; net_tx[36] = (u8)0; net_tx[37] = (u8)0;
    buf_copy((u8*)((int)net_tx + 38), target_ip, 4);
    if (!vnet_send(net_tx, 42)) { return false; }

    let t0 = pit_ticks;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (pit_ticks - t0 > (u64)120) { return false; }
        let n = vnet_recv(net_rx);
        if (n >= 42 && net_get_be16(net_rx, 12) == 0x0806 && net_get_be16(net_rx, 20) == 2 && buf_eq_buf((u8*)((int)net_rx + 28), 4, target_ip, 4)) {
            buf_copy(out_mac, (u8*)((int)net_rx + 22), 6);
            return true;
        }
        if (n >= 42) { net_reply_arp_if_req(n); }
        hlt();
    }
    k_warn_limit("net_arp");
    return false;
}

bool net_arp_cache_get(u8* ip, u8* out_mac) {
    assert((u64)ip != (u64)0 && (u64)out_mac != (u64)0);
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= 8) { return false; }
        if (arp_cache_valid[i] != 0 && buf_eq_buf((u8*)((int)arp_cache_ip + i * 4), 4, ip, 4)) {
            buf_copy(out_mac, (u8*)((int)arp_cache_mac + i * 6), 6);
            return true;
        }
        i += 1;
    }
    k_warn_limit("arp_cget");
    return false;
}

void net_arp_cache_put(u8* ip, u8* mac) {
    assert((u64)ip != (u64)0 && (u64)mac != (u64)0);
    assert(arp_cache_next >= 0 && arp_cache_next < 8);
    let idx = arp_cache_next & 7;
    arp_cache_next = (arp_cache_next + 1) & 7;
    buf_copy((u8*)((int)arp_cache_ip + idx * 4), ip, 4);
    buf_copy((u8*)((int)arp_cache_mac + idx * 6), mac, 6);
    arp_cache_valid[idx] = 1;
}

bool net_arp_resolve(u8* target_ip, u8* out_mac) {
    if (net_arp_cache_get(target_ip, out_mac)) { return true; }
    if (net_arp_once(target_ip, out_mac)) {
        net_arp_cache_put(target_ip, out_mac);
        return true;
    }
    if (net_arp_once(target_ip, out_mac)) {
        net_arp_cache_put(target_ip, out_mac);
        return true;
    }
    return false;
}

bool net_same_subnet(u8* dst) {
    assert((u64)dst != (u64)0);
    let i = 0;
    let steps = 0;
    while (steps < limit_kfs_secs()) {
        steps += 1;
        if (i >= 4) { return true; }
        if (((int)dst[i] & (int)net_mask[i]) != ((int)net_ip[i] & (int)net_mask[i])) {
            return false;
        }
        i += 1;
    }
    k_warn_limit("net_subnet");
    return false;
}

bool net_ping_once(u8* dst_ip, u8* dst_mac, int seq) {
    buf_copy(net_tx, dst_mac, 6);
    buf_copy((u8*)((int)net_tx + 6), vnet_mac, 6);
    net_put_be16(net_tx, 12, 0x0800);
    net_tx[14] = (u8)0x45; net_tx[15] = (u8)0;
    net_put_be16(net_tx, 16, 36);
    net_put_be16(net_tx, 18, 0x1234 + seq);
    net_put_be16(net_tx, 20, 0);
    net_tx[22] = (u8)64; net_tx[23] = (u8)1;
    net_put_be16(net_tx, 24, 0);
    buf_copy((u8*)((int)net_tx + 26), net_ip, 4);
    buf_copy((u8*)((int)net_tx + 30), dst_ip, 4);
    net_put_be16(net_tx, 24, net_checksum(net_tx, 14, 20));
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
    while (steps < limit_poll_spins()) {
        steps += 1;
        if (pit_ticks - t0 > (u64)150) { return false; }
        let n = vnet_recv(net_rx);
        if (n >= 42 && net_get_be16(net_rx, 12) == 0x0800 && net_rx[23] == (u8)1 && net_rx[34] == (u8)0) {
            let dt = pit_ticks - t0;
            con_puts("reply from ");
            net_print_ip((u8*)((int)net_rx + 26));
            con_puts(": icmp_seq=");
            con_put_u64((u64)seq);
            con_puts(" ttl=");
            con_put_u64((u64)net_rx[22]);
            con_puts(" ticks=");
            con_put_u64(dt);
            con_putc((u8)10);
            return true;
        }
        if (n >= 42) { net_reply_arp_if_req(n); }
        hlt();
    }
    k_warn_limit("net_ping");
    return false;
}

void net_load_conf() {
    let id = ramfs_find((u8*)"/etc/net.conf", 13);
    if (id < 0 || ramfs_dlen[id] <= 0) { return; }
    let data = ramfs_slot_ptr(id);
    let len = sys_trim_nl(data, ramfs_dlen[id]);
    let sp = cu_find_space(data, len);
    if (sp <= 0 || sp + 1 >= len) { return; }
    if (!net_parse_ip(data, sp, net_ip)) { return; }
    if (!net_parse_ip((u8*)((int)data + sp + 1), len - sp - 1, net_gw)) { return; }
    net_mask[0] = (u8)255; net_mask[1] = (u8)255; net_mask[2] = (u8)255; net_mask[3] = (u8)0;
    net_dns[0] = (u8)1; net_dns[1] = (u8)1; net_dns[2] = (u8)1; net_dns[3] = (u8)1;
    net_gw_known = 0;
}

void cmd_ifconfig_set(u8* args, int len) {
    let sp = cu_find_space(args, len);
    if (sp <= 0 || sp + 1 >= len) {
        con_puts("usage: ifconfig <ip> <gw>  (e.g. ifconfig 10.0.0.88 10.0.0.1)\n");
        return;
    }
    if (!net_parse_ip(args, sp, net_ip)) { con_puts("ifconfig: bad ip\n"); return; }
    if (!net_parse_ip((u8*)((int)args + sp + 1), len - sp - 1, net_gw)) { con_puts("ifconfig: bad gw\n"); return; }
    net_mask[0] = (u8)255; net_mask[1] = (u8)255; net_mask[2] = (u8)255; net_mask[3] = (u8)0;
    net_dns[0] = (u8)1; net_dns[1] = (u8)1; net_dns[2] = (u8)1; net_dns[3] = (u8)1;
    net_gw_known = 0;
    net_has_dhcp = 0;
    kpkg_save_file((u8*)"/etc/net.conf", 13, args, len);
    cmd_ifconfig();
}

void cmd_ifconfig() {
    if (vnet_ready == 0) {
        con_puts("net: no supported NIC detected (virtio-net / intel-e1000 / rtl8139)\n");
        return;
    }
    if (nic_type == 1) { con_puts("eth0: virtio-net io="); }
    else if (nic_type == 2) { con_puts("eth0: intel-e1000 mmio="); }
    else { con_puts("eth0: rtl8139 io="); }
    con_put_hex((u64)vnet_io);
    if (net_has_dhcp != 0) { con_puts(" (dhcp)"); } else { con_puts(" (static)"); }
    con_puts("\n  mac  : ");
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= 6) {
            con_puts("\n  ip   : "); net_print_ip(net_ip);
            con_puts("\n  mask : "); net_print_ip(net_mask);
            con_puts("\n  gw   : "); net_print_ip(net_gw);
            con_puts("\n  dns  : "); net_print_ip(net_dns);
            con_putc((u8)10);
            return;
        }
        if (i > 0) { con_putc((u8)58); }
        let b = (int)vnet_mac[i];
        let hi = (b >> 4) & 15;
        let lo = b & 15;
        if (hi < 10) { con_putc((u8)(48 + hi)); } else { con_putc((u8)(87 + hi)); }
        if (lo < 10) { con_putc((u8)(48 + lo)); } else { con_putc((u8)(87 + lo)); }
        i += 1;
    }
    k_warn_limit("cmd_ifconfig");
}

static u8 ping_target[4];
static u8 ping_mac[6];

void cmd_ping_ip(u8* arg, int alen) {
    if (vnet_ready == 0) {
        con_puts("ping: no network interface\n");
        return;
    }
    if (alen > 0) {
        if (!net_parse_ip(arg, alen, ping_target)) {
            if (!net_dns_resolve(arg, alen, ping_target)) {
                con_puts("ping: DNS lookup failed\n");
                return;
            }
        }
    } else {
        buf_copy(ping_target, net_gw, 4);
    }
    con_puts("PING ");
    net_print_ip(ping_target);
    con_putc((u8)10);
    if (net_same_subnet(ping_target)) {
        if (!net_arp_resolve(ping_target, ping_mac)) {
            con_puts("ping: ARP failed\n");
            return;
        }
    } else {
        if (net_gw_known == 0) {
            if (!net_arp_resolve(net_gw, net_gw_mac)) {
                con_puts("ping: gateway ARP failed\n");
                return;
            }
            net_gw_known = 1;
        }
        buf_copy(ping_mac, net_gw_mac, 6);
    }
    let seq = 1;
    let steps = 0;
    while (steps < limit_kfs_secs()) {
        steps += 1;
        if (seq > 3) { return; }
        if (!net_ping_once(ping_target, ping_mac, seq)) { con_puts("ping: timeout\n"); }
        seq += 1;
    }
    k_warn_limit("cmd_ping");
}
