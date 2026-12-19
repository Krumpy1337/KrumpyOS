const PTY_MAX = 4;
const PTY_KERNEL_ID = 0;
const PTY_IN_CAP = 1024;
const PTY_OUT_CAP = 8192;
const PTY_DIR_IN = 0;
const PTY_DIR_OUT = 1;
const PTY_RINGS = 8;
const PTY_ENOENT = 2;
const PTY_EAGAIN = 11;
const PTY_EBUSY = 16;

static u8 pty_in_data[4096];
static u8 pty_out_data[32768];
static int pty_rd[8];
static int pty_len[8];
static int pty_dropped[8];
static int pty_dropping[8];
static int pty_allocated[4];
static int pty_master_refs[4];
static int pty_slave_refs[4];

bool pty_kernel_owned(int id) {
    assert(id >= 0);
    assert(id < PTY_MAX);
    return id == PTY_KERNEL_ID;
}

int pty_ring(int id, int dir) {
    assert(id >= 0 && id < PTY_MAX);
    assert(dir == PTY_DIR_IN || dir == PTY_DIR_OUT);
    return id * 2 + dir;
}

int pty_cap(int ri) {
    assert(ri >= 0);
    assert(ri < PTY_RINGS);
    if ((ri & 1) == PTY_DIR_IN) { return PTY_IN_CAP; }
    return PTY_OUT_CAP;
}

u8* pty_data(int ri) {
    let cap = pty_cap(ri);
    assert(pty_rd[ri] >= 0 && pty_rd[ri] < cap);
    assert(pty_len[ri] >= 0 && pty_len[ri] <= cap);
    if ((ri & 1) == PTY_DIR_IN) { return (u8*)((int)pty_in_data + (ri / 2) * PTY_IN_CAP); }
    return (u8*)((int)pty_out_data + (ri / 2) * PTY_OUT_CAP);
}

bool pty_put(int ri, u8 ch) {
    let cap = pty_cap(ri);
    let d = pty_data(ri);
    assert(pty_len[ri] >= 0 && pty_len[ri] <= cap);
    assert(pty_rd[ri] >= 0 && pty_rd[ri] < cap);
    if (pty_len[ri] >= cap) { return false; }
    d[(pty_rd[ri] + pty_len[ri]) % cap] = ch;
    pty_len[ri] += 1;
    return true;
}

void pty_rollback_line(int ri) {
    let cap = pty_cap(ri);
    let d = pty_data(ri);
    assert(pty_len[ri] == cap);
    assert(pty_dropping[ri] == 0);
    let n = pty_len[ri];
    let steps = 0;
    while (steps < limit_pty_bytes()) {
        steps += 1;
        if (n <= 0) { pty_len[ri] = 0; return; }
        if (d[(pty_rd[ri] + n - 1) % cap] == (u8)10) { pty_len[ri] = n; return; }
        n -= 1;
    }
    k_warn_limit("pty_rollback_line");
}

void pty_accept_user_byte(int ri, u8 ch) {
    assert(ri >= 0 && ri < PTY_RINGS);
    assert(pty_dropped[ri] >= 0);
    if (pty_dropping[ri] != 0) {
        if (ch == (u8)10) { pty_dropping[ri] = 0; }
        return;
    }
    if (pty_put(ri, ch)) { return; }
    pty_rollback_line(ri);
    pty_dropped[ri] += 1;
    if (ch != (u8)10) { pty_dropping[ri] = 1; }
}

int pty_user_write(int ri, u8* buf, int n) {
    assert(ri >= 0 && ri < PTY_RINGS);
    assert(n >= 0);
    let count = n;
    if (count > PTY_OUT_CAP) { count = PTY_OUT_CAP; }
    let i = 0;
    let steps = 0;
    while (steps < limit_pty_bytes()) {
        steps += 1;
        if (i >= count) { return count; }
        pty_accept_user_byte(ri, buf[i]);
        i += 1;
    }
    k_warn_limit("pty_user_write");
    return i;
}

int pty_ring_read(int ri, u8* buf, int n, int peer_refs) {
    let cap = pty_cap(ri);
    let d = pty_data(ri);
    assert(n >= 0);
    assert(peer_refs >= 0);
    if (pty_len[ri] == 0) {
        pty_dropping[ri] = 0;
        if (peer_refs > 0) { return 0 - PTY_EAGAIN; }
        return 0;
    }
    let i = 0;
    let steps = 0;
    while (steps < limit_pty_bytes()) {
        steps += 1;
        if (i >= n || pty_len[ri] == 0) {
            if (pty_len[ri] == 0) { pty_dropping[ri] = 0; }
            return i;
        }
        buf[i] = d[pty_rd[ri]];
        pty_rd[ri] = (pty_rd[ri] + 1) % cap;
        pty_len[ri] -= 1;
        i += 1;
    }
    k_warn_limit("pty_ring_read");
    return i;
}

void pty_reset(int id) {
    let ri = pty_ring(id, PTY_DIR_IN);
    assert(pty_master_refs[id] >= 0);
    assert(pty_slave_refs[id] >= 0);
    pty_rd[ri] = 0; pty_len[ri] = 0; pty_dropped[ri] = 0; pty_dropping[ri] = 0;
    let ro = ri + 1;
    pty_rd[ro] = 0; pty_len[ro] = 0; pty_dropped[ro] = 0; pty_dropping[ro] = 0;
}

void pty_claim_kernel(int id) {
    assert(pty_kernel_owned(id));
    assert(pty_master_refs[id] >= 0 && pty_slave_refs[id] >= 0);
    pty_allocated[id] = 1;
    pty_master_refs[id] = 1;
    pty_slave_refs[id] = 1;
    pty_reset(id);
}

int pty_alloc() {
    let id = 1;
    let steps = 0;
    while (steps < limit_pty_ids()) {
        steps += 1;
        if (id >= PTY_MAX) { return -1; }
        if (pty_allocated[id] == 0) {
            assert(!pty_kernel_owned(id));
            assert(pty_master_refs[id] == 0 && pty_slave_refs[id] == 0);
            pty_allocated[id] = 1;
            pty_master_refs[id] = 1;
            pty_slave_refs[id] = 0;
            pty_reset(id);
            return id;
        }
        id += 1;
    }
    k_warn_limit("pty_alloc");
    return -1;
}

int pty_open_slave(int id) {
    if (id < 0 || id >= PTY_MAX) { return 0 - PTY_ENOENT; }
    if (pty_kernel_owned(id)) { return 0 - PTY_EBUSY; }
    if (pty_allocated[id] == 0) { return 0 - PTY_ENOENT; }
    assert(pty_master_refs[id] >= 0);
    assert(pty_slave_refs[id] >= 0);
    pty_slave_refs[id] += 1;
    return 0;
}

void pty_free_if_unused(int id) {
    assert(pty_master_refs[id] >= 0);
    assert(pty_slave_refs[id] >= 0);
    if (pty_master_refs[id] != 0 || pty_slave_refs[id] != 0) { return; }
    if (pty_kernel_owned(id)) { return; }
    pty_allocated[id] = 0;
    pty_reset(id);
}

void pty_release_master(int id) {
    assert(id >= 0 && id < PTY_MAX);
    assert(pty_master_refs[id] > 0);
    pty_master_refs[id] -= 1;
    pty_free_if_unused(id);
}

void pty_release_slave(int id) {
    assert(id >= 0 && id < PTY_MAX);
    assert(pty_slave_refs[id] > 0);
    pty_slave_refs[id] -= 1;
    pty_free_if_unused(id);
}

int pty_master_read(int id, u8* buf, int n) {
    assert(id >= 0 && id < PTY_MAX);
    assert(pty_slave_refs[id] >= 0);
    return pty_ring_read(pty_ring(id, PTY_DIR_OUT), buf, n, pty_slave_refs[id]);
}

int pty_slave_read(int id, u8* buf, int n) {
    assert(id >= 0 && id < PTY_MAX);
    assert(pty_master_refs[id] >= 0);
    return pty_ring_read(pty_ring(id, PTY_DIR_IN), buf, n, pty_master_refs[id]);
}

int pty_master_write(int id, u8* buf, int n) {
    assert(id >= 0 && id < PTY_MAX);
    assert(pty_allocated[id] == 1);
    return pty_user_write(pty_ring(id, PTY_DIR_IN), buf, n);
}

int pty_slave_write(int id, u8* buf, int n) {
    assert(id >= 0 && id < PTY_MAX);
    assert(pty_allocated[id] == 1);
    return pty_user_write(pty_ring(id, PTY_DIR_OUT), buf, n);
}

int pty_dropped_count(int id, int dir) {
    let ri = pty_ring(id, dir);
    assert(pty_dropped[ri] >= 0);
    assert(pty_dropping[ri] == 0 || pty_dropping[ri] == 1);
    return pty_dropped[ri];
}

void pty_kernel_putc(int id, u8 ch) {
    let ri = pty_ring(id, PTY_DIR_OUT);
    assert(pty_len[ri] >= 0 && pty_len[ri] <= PTY_OUT_CAP);
    assert(pty_kernel_owned(id) || pty_allocated[id] == 1);
    if (pty_put(ri, ch)) { return; }
    if (!pty_kernel_owned(id)) { pty_accept_user_byte(ri, ch); return; }
    let _n = kterm_pump();
    if (!pty_put(ri, ch)) { k_warn_limit("pty_kernel_putc"); }
}
