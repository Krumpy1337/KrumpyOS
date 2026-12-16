int cu_find_space(u8* buf, int len) {
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= len) { return -1; }
        if (buf[i] == (u8)32) { return i; }
        i = i + 1;
    }
    k_warn_limit("cu_find_space");
    return -1;
}

void cmd_touch(u8* path, int len) {
    if (len <= 0) { con_puts("usage: touch <file>\n"); return; }
    let rlen = vfs_resolve_path(path, len, vfs_tmp_path);
    let existing = ramfs_find(vfs_tmp_path, rlen);
    if (existing >= 0) { return; }
    let id = ramfs_alloc_slot(vfs_tmp_path, rlen);
    if (id < 0) { con_puts("touch: filesystem full\n"); return; }
    ramfs_dlen[id] = 0;
    kfs_sync_slot(id);
}

void cmd_cp(u8* args, int len) {
    let sp = cu_find_space(args, len);
    if (sp <= 0 || sp + 1 >= len) { con_puts("usage: cp <src> <dst>\n"); return; }
    let sid = vfs_find_rel(args, sp);
    if (sid < 0) { con_puts("cp: source not found\n"); return; }
    let dlen = vfs_resolve_path((u8*)((int)args + sp + 1), len - sp - 1, vfs_tmp_path);
    let did = ramfs_alloc_slot(vfs_tmp_path, dlen);
    if (did < 0) { con_puts("cp: filesystem full\n"); return; }
    buf_copy(ramfs_slot_ptr(did), ramfs_slot_ptr(sid), ramfs_dlen[sid]);
    ramfs_dlen[did] = ramfs_dlen[sid];
    kfs_sync_slot(did);
}

void cmd_mv(u8* args, int len) {
    let sp = cu_find_space(args, len);
    if (sp <= 0 || sp + 1 >= len) { con_puts("usage: mv <src> <dst>\n"); return; }
    let sid = vfs_find_rel(args, sp);
    if (sid < 0) { con_puts("mv: source not found\n"); return; }
    let dlen = vfs_resolve_path((u8*)((int)args + sp + 1), len - sp - 1, vfs_tmp_path);
    if (dlen > 47) { dlen = 47; }
    buf_copy(ramfs_name_ptr(sid), vfs_tmp_path, dlen);
    ramfs_nlen[sid] = dlen;
    kfs_sync_slot(sid);
}

void cmd_wc(u8* path, int len) {
    let id = vfs_find_rel(path, len);
    if (id < 0) { con_puts("wc: file not found\n"); return; }
    let data = ramfs_slot_ptr(id);
    let n = ramfs_dlen[id];
    let lines = 0;
    let words = 0;
    let in_w = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= n) {
            con_put_u64((u64)lines); con_puts(" ");
            con_put_u64((u64)words); con_puts(" ");
            con_put_u64((u64)n); con_puts(" ");
            con_put_buf(path, len); con_putc((u8)10);
            return;
        }
        let c = (int)data[i];
        if (c == 10) { lines = lines + 1; }
        if (c == 32 || c == 9 || c == 10 || c == 13) {
            in_w = 0;
        } else if (in_w == 0) {
            in_w = 1;
            words = words + 1;
        }
        i = i + 1;
    }
    k_warn_limit("cmd_wc");
}

void cmd_head(u8* path, int len) {
    let id = vfs_find_rel(path, len);
    if (id < 0) { con_puts("head: file not found\n"); return; }
    let data = ramfs_slot_ptr(id);
    let n = ramfs_dlen[id];
    let lines = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= n || lines >= 10) { return; }
        let c = data[i];
        con_putc(c);
        if (c == (u8)10) { lines = lines + 1; }
        i = i + 1;
    }
    k_warn_limit("cmd_head");
}

bool cu_line_has(u8* line, int llen, u8* pat, int plen) {
    if (plen <= 0 || plen > llen) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i + plen > llen) { return false; }
        if (buf_eq_buf((u8*)((int)line + i), plen, pat, plen)) { return true; }
        i = i + 1;
    }
    k_warn_limit("cu_line_has");
    return false;
}

void cmd_grep(u8* args, int len) {
    let sp = cu_find_space(args, len);
    if (sp <= 0 || sp + 1 >= len) { con_puts("usage: grep <pat> <file>\n"); return; }
    let id = vfs_find_rel((u8*)((int)args + sp + 1), len - sp - 1);
    if (id < 0) { con_puts("grep: file not found\n"); return; }
    let data = ramfs_slot_ptr(id);
    let n = ramfs_dlen[id];
    let ls = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= n) {
            if (i > ls && cu_line_has((u8*)((int)data + ls), i - ls, args, sp)) {
                con_put_buf_long((u8*)((int)data + ls), i - ls);
                con_putc((u8)10);
            }
            return;
        }
        if (data[i] == (u8)10) {
            if (cu_line_has((u8*)((int)data + ls), i - ls, args, sp)) {
                con_put_buf_long((u8*)((int)data + ls), i - ls);
                con_putc((u8)10);
            }
            ls = i + 1;
        }
        i = i + 1;
    }
    k_warn_limit("cmd_grep");
}

void cmd_df() {
    let used_slots = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) {
            let tot_kib = kfs3_total_cl * 4;
            let used_kib = kfs3_used_cl * 4;
            let free_kib = tot_kib - used_kib;
            if (free_kib < 0) { free_kib = 0; }
            con_puts("Filesystem  Files    Total        Used        Avail       Mount\n");
            con_puts("kfs3        ");
            con_put_u64((u64)used_slots); con_puts("/256   ");
            con_put_u64((u64)(tot_kib / 1024)); con_puts(" MiB     ");
            con_put_u64((u64)used_kib); con_puts(" KiB     ");
            con_put_u64((u64)(free_kib / 1024)); con_puts(" MiB     /\n");
            return;
        }
        if (ramfs_used[i] != 0) { used_slots = used_slots + 1; }
        i = i + 1;
    }
    k_warn_limit("cmd_df");
}

void cmd_free() {
    let tot = PMM_TOTAL_FRAMES * 4;
    let used = pmm_used_frames * 4;
    let fr = pmm_free_frames() * 4;
    con_puts("       total      used      free\n");
    con_puts("Mem:   ");
    con_put_u64((u64)tot); con_puts(" KiB  ");
    con_put_u64((u64)used); con_puts(" KiB  ");
    con_put_u64((u64)fr); con_puts(" KiB\n");
}

void cmd_su(u8* name, int len) {
    if (len <= 0) { return; }
    let clen = len;
    if (clen > 31) { clen = 31; }
    buf_copy(sys_user, name, clen);
    sys_ulen = clen;
}

void cmd_set_hostname(u8* name, int len) {
    if (len <= 0) { con_put_buf(sys_host, sys_hlen); con_putc((u8)10); return; }
    let clen = len;
    if (clen > 31) { clen = 31; }
    buf_copy(sys_host, name, clen);
    sys_hlen = clen;
}
