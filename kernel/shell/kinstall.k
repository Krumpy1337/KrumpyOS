static u8 sys_host[32];
static int sys_hlen;
static u8 sys_user[32];
static int sys_ulen;
static u8 ki_in[128];

void sys_set_default_id() {
    buf_copy(sys_host, (u8*)"kcore", 5);
    sys_hlen = 5;
    buf_copy(sys_user, (u8*)"root", 4);
    sys_ulen = 4;
}

int sys_trim_nl(u8* src, int len) {
    if (len > 0 && src[len - 1] == (u8)10) { return len - 1; }
    return len;
}

void sys_load_identity() {
    sys_set_default_id();
    let hid = ramfs_find((u8*)"/etc/hostname", 13);
    if (hid >= 0 && ramfs_dlen[hid] > 0) {
        let l = sys_trim_nl((u8*)((int)ramfs_data + hid * 2048), ramfs_dlen[hid]);
        if (l > 31) { l = 31; }
        if (l > 0) {
            buf_copy(sys_host, (u8*)((int)ramfs_data + hid * 2048), l);
            sys_hlen = l;
        }
    }
    let uid = ramfs_find((u8*)"/etc/user", 9);
    if (uid >= 0 && ramfs_dlen[uid] > 0) {
        let l = sys_trim_nl((u8*)((int)ramfs_data + uid * 2048), ramfs_dlen[uid]);
        if (l > 31) { l = 31; }
        if (l > 0) {
            buf_copy(sys_user, (u8*)((int)ramfs_data + uid * 2048), l);
            sys_ulen = l;
        }
    }
}

void ki_write_config(char* path, u8* val, int vlen) {
    let id = ramfs_alloc_slot((u8*)path, cstr_len(path));
    if (id < 0) { return; }
    let dst = (u8*)((int)ramfs_data + id * 2048);
    buf_copy(dst, val, vlen);
    dst[vlen] = (u8)10;
    ramfs_dlen[id] = vlen + 1;
}

void cmd_kinstall() {
    if (ata_present == 0) {
        con_puts("kinstall: no ATA disk detected\n");
        return;
    }
    con_puts("kcore installer (target: ATA0 kfs)\n");
    con_puts("hostname [kcore]: ");
    let hlen = ksh_read_line(ki_in);
    if (hlen > 0) {
        if (hlen > 31) { hlen = 31; }
        buf_copy(sys_host, ki_in, hlen);
        sys_hlen = hlen;
    } else {
        buf_copy(sys_host, (u8*)"kcore", 5);
        sys_hlen = 5;
    }
    con_puts("username [root]: ");
    let ulen = ksh_read_line(ki_in);
    if (ulen > 0) {
        if (ulen > 31) { ulen = 31; }
        buf_copy(sys_user, ki_in, ulen);
        sys_ulen = ulen;
    } else {
        buf_copy(sys_user, (u8*)"root", 4);
        sys_ulen = 4;
    }
    con_puts("formatting ATA0 with kfs...\n");
    kfs_zero_sec();
    kfs_put_u32(0, KFS_MAGIC);
    kfs_put_u32(4, 1);
    kfs_put_u32(8, 16);
    let ok = ata_write_sector(0, kfs_sec);
    assert(ok);
    kfs_mounted = 1;
    vfs_init();
    ki_write_config("/etc/hostname", sys_host, sys_hlen);
    ki_write_config("/etc/user", sys_user, sys_ulen);
    ramfs_seed_file("/etc/fstab", "/dev/ata0  /  kfs  rw  0 1\n");
    kfs_sync_all();
    con_puts("kinstall: installed base system to /dev/ata0\n");
}
