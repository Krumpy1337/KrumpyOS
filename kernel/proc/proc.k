enum ProcState {
    PROC_UNUSED = 0,
    PROC_READY = 1,
    PROC_RUNNING = 2,
    PROC_ZOMBIE = 3,
}

static int proc_pid[16];
static int proc_state[16];
static u64 proc_entry[16];
static u64 proc_ticks[16];
static int proc_exit[16];
static u8 proc_names[512];
static int proc_nlen[16];
static int proc_cur;
static int proc_next_pid;

enum FdKind {
    FD_NONE = 0,
    FD_FILE = 1,
    FD_PTM = 2,
    FD_PTS = 3,
}

const PROC_FDS = 16;
const SYS_ENOENT = 2;
const SYS_EBADF = 9;
const SYS_EFAULT = 14;
const SYS_EEXIST = 17;
const SYS_ENOTDIR = 20;
const SYS_EISDIR = 21;
const SYS_EINVAL = 22;
const SYS_EMFILE = 24;
const SYS_ENOSPC = 28;
const SYS_ESPIPE = 29;
const SYS_EROFS = 30;
const SYS_ENAMETOOLONG = 36;
const SYS_ENOSYS = 38;
const SYS_ENOTEMPTY = 39;
const USER_STACK_LO = 0x70000000;
const USER_STACK_HI = 0x70004000;
const USER_MMAP_LO = 0x60000000;
const USER_BRK_LO = 0x68000000;

static int fd_kind[16];
static int fd_slot[16];
static int fd_pos[16];
static int fd_writable[16];
static u64 proc_mmap_next;
static u64 proc_brk_cur;
static u8 proc_path[64];

int proc_alloc_slot(u8* name, int nlen, u64 entry) {
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= 16) { return -1; }
        if (proc_state[i] == PROC_UNUSED) {
            proc_pid[i] = proc_next_pid;
            proc_next_pid += 1;
            proc_state[i] = PROC_READY;
            proc_entry[i] = entry;
            proc_ticks[i] = (u64)0;
            proc_exit[i] = 0;
            let clen = nlen;
            if (clen > 31) { clen = 31; }
            proc_nlen[i] = clen;
            buf_copy((u8*)((int)proc_names + i * 32), name, clen);
            return i;
        }
        i += 1;
    }
    k_warn_limit("proc_alloc_slot");
    return -1;
}

void proc_reset_fds() {
    assert(proc_cur >= 0 && proc_cur < 16);
    assert(proc_mmap_next >= (u64)USER_MMAP_LO);
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= PROC_FDS) { return; }
        fd_kind[i] = FD_NONE;
        fd_slot[i] = -1;
        fd_pos[i] = 0;
        fd_writable[i] = 0;
        i += 1;
    }
    k_warn_limit("proc_reset_fds");
}

void proc_init() {
    proc_next_pid = 0;
    proc_cur = 1;
    proc_mmap_next = (u64)0x60000000;
    proc_brk_cur = (u64)0x68000000;
    proc_reset_fds();
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= 16) {
            let s0 = proc_alloc_slot((u8*)"kcore", 5, (u64)0);
            if (s0 >= 0) { proc_state[s0] = PROC_READY; }
            let s1 = proc_alloc_slot((u8*)"ksh", 3, (u64)ksh_run);
            if (s1 >= 0) { proc_state[s1] = PROC_RUNNING; }
            return;
        }
        proc_state[i] = PROC_UNUSED;
        i += 1;
    }
    k_warn_limit("proc_init");
}

u64 sys_mmap_impl(u64 length) {
    let pages = (int)((length + (u64)4095) / (u64)4096);
    if (pages < 1) { pages = 1; }
    if (pages > 64) { pages = 64; }
    let base = proc_mmap_next;
    if (base + (u64)(pages * 4096) > (u64)USER_BRK_LO) { return (u64)0 - (u64)1; }
    let i = 0;
    let steps = 0;
    while (steps < limit_elf_pages()) {
        steps += 1;
        if (i >= pages) {
            proc_mmap_next = base + (u64)(pages * 4096);
            return base;
        }
        let frame = pmm_alloc_frame();
        if (frame == (u64)0) { return (u64)0 - (u64)1; }
        vmm_zero_page((u64*)frame);
        let ok = vmm_map_4k(base + (u64)(i * 4096), frame, (u64)(PTE_WRITE | PTE_USER));
        if (!ok) { return (u64)0 - (u64)1; }
        i += 1;
    }
    k_warn_limit("sys_mmap");
    return (u64)0 - (u64)1;
}

u64 sys_err(int e) {
    assert(e > 0);
    assert(e < 4096);
    return (u64)0 - (u64)e;
}

u64 sys_ret(int r) {
    assert(r > -4096);
    assert(r < 1048576);
    if (r < 0) { return sys_err(0 - r); }
    return (u64)r;
}

bool user_span_in(u64 lo, u64 hi, u64 a, u64 b) {
    assert(lo <= hi);
    assert(a <= b);
    return a >= lo && b <= hi;
}

bool user_range_ok(u64 ptr, int len) {
    assert(proc_mmap_next >= (u64)USER_MMAP_LO && proc_mmap_next <= (u64)USER_BRK_LO);
    assert(proc_brk_cur >= (u64)USER_BRK_LO && proc_brk_cur <= (u64)USER_STACK_LO);
    if (len < 0) { return false; }
    let end = ptr + (u64)len;
    if (end < ptr) { return false; }
    if (user_span_in((u64)USER_STACK_LO, (u64)USER_STACK_HI, ptr, end)) { return true; }
    if (user_span_in((u64)USER_MMAP_LO, proc_mmap_next, ptr, end)) { return true; }
    if (user_span_in((u64)USER_BRK_LO, proc_brk_cur, ptr, end)) { return true; }
    return elf_seg_covers(ptr, end);
}

int user_str_len(u64 ptr, int cap) {
    assert(cap > 0);
    assert(cap <= limit_str_len());
    let i = 0;
    let steps = 0;
    while (steps < limit_str_len()) {
        steps += 1;
        if (i >= cap) { return 0 - SYS_ENAMETOOLONG; }
        if (!user_range_ok(ptr + (u64)i, 1)) { return 0 - SYS_EFAULT; }
        let p = (u8*)ptr;
        if (p[i] == (u8)0) { return i; }
        i += 1;
    }
    k_warn_limit("user_str_len");
    return 0 - SYS_EFAULT;
}

int sys_vfs_errno(int r) {
    assert(r != VFS_OK);
    assert(r >= VFS_OK && r <= NOT_FOUND);
    if (r == IS_DIR) { return SYS_EISDIR; }
    if (r == NOT_DIR) { return SYS_ENOTDIR; }
    if (r == EXISTS) { return SYS_EEXIST; }
    if (r == FULL) { return SYS_ENOSPC; }
    if (r == BAD_PATH) { return SYS_EINVAL; }
    if (r == READ_ONLY) { return SYS_EROFS; }
    if (r == NOT_EMPTY) { return SYS_ENOTEMPTY; }
    return SYS_ENOENT;
}

bool proc_fd_open(int fd) {
    if (fd < 3 || fd >= PROC_FDS) { return false; }
    assert(fd_kind[fd] >= FD_NONE && fd_kind[fd] <= FD_PTS);
    assert(fd_kind[fd] == FD_NONE || (fd_slot[fd] >= 0 && fd_pos[fd] >= 0));
    return fd_kind[fd] != FD_NONE;
}

int proc_fd_install(int kind, int obj, int wr) {
    assert(kind == FD_FILE || kind == FD_PTM || kind == FD_PTS);
    assert(obj >= 0);
    let f = 3;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (f >= PROC_FDS) { return 0 - SYS_EMFILE; }
        if (fd_kind[f] == FD_NONE) {
            fd_kind[f] = kind;
            fd_slot[f] = obj;
            fd_pos[f] = 0;
            fd_writable[f] = wr;
            return f;
        }
        f += 1;
    }
    k_warn_limit("proc_fd_install");
    return 0 - SYS_EMFILE;
}

int proc_open_ptmx() {
    let id = pty_alloc();
    if (id < 0) { return 0 - SYS_ENOSPC; }
    assert(id != PTY_KERNEL_ID);
    assert(id < PTY_MAX);
    let fd = proc_fd_install(FD_PTM, id, 1);
    if (fd < 0) { pty_release_master(id); }
    return fd;
}

int proc_open_pts(u8* name, int nlen) {
    assert(nlen > 9 && nlen <= PATH_MAX_LEN);
    assert(name[0] == (u8)47);
    let id = vfs_pts_number(name, nlen);
    if (id < 0 || id >= PTY_MAX) { return 0 - SYS_ENOENT; }
    let r = pty_open_slave(id);
    if (r < 0) { return r; }
    let fd = proc_fd_install(FD_PTS, id, 1);
    if (fd < 0) { pty_release_slave(id); }
    return fd;
}

int proc_open_file(int olen, int flags) {
    assert(olen > 0 && olen <= PATH_MAX_LEN);
    assert(proc_path[0] == (u8)47);
    if ((flags & 1) != 0 || (flags & 64) != 0) {
        let slot = -1;
        let r = vfs_open_create(proc_path, olen, &slot);
        if (r != VFS_OK) { return 0 - sys_vfs_errno(r); }
        return proc_fd_install(FD_FILE, slot, 1);
    }
    let found = ramfs_find(proc_path, olen);
    if (found < 0) { return 0 - SYS_ENOENT; }
    if (ramfs_isdir[found] != 0) { return 0 - SYS_EISDIR; }
    return proc_fd_install(FD_FILE, found, 0);
}

u64 sys_openat_impl(u64 upath, int flags) {
    assert(proc_cur >= 0 && proc_cur < 16);
    assert(PATH_MAX_LEN < 64);
    let plen = user_str_len(upath, PATH_IN_MAX);
    if (plen < 0) { return sys_err(0 - plen); }
    let olen = 0;
    let pr = vfs_normalize_into((u8*)upath, plen, proc_path, &olen);
    if (pr == PATH_EMPTY) { return sys_err(SYS_ENOENT); }
    if (pr != PATH_OK) { return sys_err(SYS_ENAMETOOLONG); }
    let kind = vfs_virtual_kind(proc_path, olen);
    if (kind == VNODE_PTMX) { return sys_ret(proc_open_ptmx()); }
    if (kind == VNODE_PTS_N) { return sys_ret(proc_open_pts(proc_path, olen)); }
    if (kind != VNODE_NONE) {
        if ((flags & 1) != 0 || (flags & 64) != 0) { return sys_err(SYS_EROFS); }
        return sys_err(SYS_ENOENT);
    }
    return sys_ret(proc_open_file(olen, flags));
}

int sys_read_file(int fd, u8* buf, int count) {
    assert(fd_kind[fd] == FD_FILE);
    assert(count >= 0 && fd_pos[fd] >= 0 && fd_pos[fd] <= RAMFS_SLOT_BYTES);
    let slot = fd_slot[fd];
    let rem = ramfs_dlen[slot] - fd_pos[fd];
    if (rem <= 0) { return 0; }
    let n = count;
    if (n > rem) { n = rem; }
    buf_copy(buf, (u8*)((int)ramfs_slot_ptr(slot) + fd_pos[fd]), n);
    fd_pos[fd] += n;
    return n;
}

u64 sys_read_fd(int fd, u64 ubuf, int count) {
    assert(proc_cur >= 0 && proc_cur < 16);
    assert(fd_kind[0] == FD_NONE && fd_kind[1] == FD_NONE && fd_kind[2] == FD_NONE);
    if (count < 0) { return sys_err(SYS_EINVAL); }
    if (!proc_fd_open(fd)) { return sys_err(SYS_EBADF); }
    if (!user_range_ok(ubuf, count)) { return sys_err(SYS_EFAULT); }
    let buf = (u8*)ubuf;
    if (fd_kind[fd] == FD_PTM) { return sys_ret(pty_master_read(fd_slot[fd], buf, count)); }
    if (fd_kind[fd] == FD_PTS) { return sys_ret(pty_slave_read(fd_slot[fd], buf, count)); }
    return sys_ret(sys_read_file(fd, buf, count));
}

int sys_write_file(int fd, u8* buf, int count) {
    assert(fd_kind[fd] == FD_FILE);
    assert(count >= 0 && fd_pos[fd] >= 0 && fd_pos[fd] <= RAMFS_SLOT_BYTES);
    if (fd_writable[fd] == 0) { return 0 - SYS_EBADF; }
    let slot = fd_slot[fd];
    let n = count;
    if (n > RAMFS_SLOT_BYTES - fd_pos[fd]) { n = RAMFS_SLOT_BYTES - fd_pos[fd]; }
    if (n <= 0) { return 0; }
    buf_copy((u8*)((int)ramfs_slot_ptr(slot) + fd_pos[fd]), buf, n);
    fd_pos[fd] += n;
    if (fd_pos[fd] > ramfs_dlen[slot]) { ramfs_dlen[slot] = fd_pos[fd]; }
    return n;
}

u64 sys_write_fd(int fd, u64 ubuf, int count) {
    assert(proc_cur >= 0 && proc_cur < 16);
    assert(fd_kind[0] == FD_NONE && fd_kind[1] == FD_NONE && fd_kind[2] == FD_NONE);
    if (count < 0) { return sys_err(SYS_EINVAL); }
    if (!user_range_ok(ubuf, count)) { return sys_err(SYS_EFAULT); }
    let buf = (u8*)ubuf;
    if (fd == 1 || fd == 2) {
        con_put_buf_long(buf, count);
        return (u64)count;
    }
    if (!proc_fd_open(fd)) { return sys_err(SYS_EBADF); }
    if (fd_kind[fd] == FD_PTM) { return sys_ret(pty_master_write(fd_slot[fd], buf, count)); }
    if (fd_kind[fd] == FD_PTS) { return sys_ret(pty_slave_write(fd_slot[fd], buf, count)); }
    return sys_ret(sys_write_file(fd, buf, count));
}

u64 sys_close_fd(int fd) {
    if (!proc_fd_open(fd)) { return sys_err(SYS_EBADF); }
    let kind = fd_kind[fd];
    assert(fd_slot[fd] >= 0);
    assert(kind == FD_FILE || fd_slot[fd] < PTY_MAX);
    if (kind == FD_PTM) { pty_release_master(fd_slot[fd]); }
    if (kind == FD_PTS) { pty_release_slave(fd_slot[fd]); }
    if (kind == FD_FILE && fd_writable[fd] != 0) { kfs_sync_slot(fd_slot[fd]); }
    fd_kind[fd] = FD_NONE;
    fd_slot[fd] = -1;
    fd_pos[fd] = 0;
    fd_writable[fd] = 0;
    return (u64)0;
}

void proc_close_all_fds() {
    assert(proc_cur >= 0 && proc_cur < 16);
    assert(fd_kind[0] == FD_NONE && fd_kind[1] == FD_NONE && fd_kind[2] == FD_NONE);
    let fd = 3;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (fd >= PROC_FDS) { return; }
        if (proc_fd_open(fd)) { let _c = sys_close_fd(fd); }
        fd += 1;
    }
    k_warn_limit("proc_close_all_fds");
}

u64 sys_lseek_fd(int fd, int off, int whence) {
    if (!proc_fd_open(fd)) { return sys_err(SYS_EBADF); }
    assert(fd_pos[fd] >= 0);
    assert(fd_slot[fd] >= 0);
    if (fd_kind[fd] != FD_FILE) { return sys_err(SYS_ESPIPE); }
    if (whence < 0 || whence > 2) { return sys_err(SYS_EINVAL); }
    let slot = fd_slot[fd];
    let np = off;
    if (whence == 1) { np = fd_pos[fd] + off; }
    if (whence == 2) { np = ramfs_dlen[slot] + off; }
    if (np < 0 || np > RAMFS_SLOT_BYTES) { return sys_err(SYS_EINVAL); }
    fd_pos[fd] = np;
    return (u64)np;
}

u64 sys_brk_impl(u64 req) {
    if (req == (u64)0 || req <= proc_brk_cur) { return proc_brk_cur; }
    if (req > (u64)USER_STACK_LO) { return proc_brk_cur; }
    let cur_pg = (proc_brk_cur + (u64)4095) & ((u64)0 - (u64)4096);
    let end_pg = (req + (u64)4095) & ((u64)0 - (u64)4096);
    let steps = 0;
    while (steps < limit_elf_pages()) {
        steps += 1;
        if (cur_pg >= end_pg) { proc_brk_cur = req; return proc_brk_cur; }
        let frame = pmm_alloc_frame();
        if (frame == (u64)0) { return proc_brk_cur; }
        vmm_zero_page((u64*)frame);
        if (!vmm_map_4k(cur_pg, frame, (u64)(PTE_WRITE | PTE_USER))) { return proc_brk_cur; }
        cur_pg += (u64)4096;
    }
    k_warn_limit("sys_brk");
    return proc_brk_cur;
}

u64 sys_gui_dispatch(int n, u64 a1, u64 a2, u64 a3) {
    assert(n >= 200 && n <= 203);
    assert(proc_cur >= 0 && proc_cur < 16);
    if (n == 200) {
        if (fb_active == 0) { return (u64)0; }
        return ((u64)fb_w << (u64)16) | (u64)fb_h;
    }
    if (n == 201) {
        if (fb_active == 0) { return (u64)0; }
        let x = (int)((a1 >> (u64)16) & (u64)0xFFFF);
        let y = (int)(a1 & (u64)0xFFFF);
        let w = (int)((a2 >> (u64)16) & (u64)0xFFFF);
        let h = (int)(a2 & (u64)0xFFFF);
        fb_back_rect(x, y, w, h, (u32)a3);
        fb_present_rect(x, y, w, h);
        return (u64)0;
    }
    if (n == 202) {
        if (fb_active == 0) { return (u64)0; }
        let x = (int)((a1 >> (u64)16) & (u64)0xFFFF);
        let y = (int)(a1 & (u64)0xFFFF);
        if (user_str_len(a2, 256) < 0) { return sys_err(SYS_EFAULT); }
        fb_back_text(x, y, (char*)a2, (u32)a3, 1);
        fb_present_rect(x, y, fb_w - x, 12);
        return (u64)0;
    }
    if (n == 203) {
        xhci_poll_kbd();
        vmmouse_poll();
        let ch = (u64)kbd_ring_pop();
        return ch | ((u64)(mouse_btns & 7) << (u64)8) | ((u64)(mouse_x & 0xFFFF) << (u64)16) | ((u64)(mouse_y & 0xFFFF) << (u64)32);
    }
    return (u64)0 - (u64)1;
}

u64 syscall_dispatch(u64 num, u64 a1, u64 a2, u64 a3) {
    assert(proc_cur >= 0 && proc_cur < 16);
    assert(proc_state[proc_cur] == PROC_RUNNING);
    let n = (int)num;
    if (n == 0) { return sys_read_fd((int)a1, a2, (int)a3); }
    if (n == 1) { return sys_write_fd((int)a1, a2, (int)a3); }
    if (n == 2) { return sys_openat_impl(a1, (int)a2); }
    if (n == 3) { return sys_close_fd((int)a1); }
    if (n == 8) { return sys_lseek_fd((int)a1, (int)a2, (int)a3); }
    if (n == 9) { return sys_mmap_impl(a2); }
    if (n == 12) { return sys_brk_impl(a1); }
    if (n == 24) { pause(); return (u64)0; }
    if (n == 39) { return (u64)proc_pid[proc_cur]; }
    if (n == 100) { return pit_ticks; }
    if (n >= 200 && n <= 203) { return sys_gui_dispatch(n, a1, a2, a3); }
    if (n == 257) { return sys_openat_impl(a2, (int)a3); }
    if (n == 60 || n == 231) {
        proc_exit[proc_cur] = (int)a1;
        proc_state[proc_cur] = PROC_ZOMBIE;
        return call_fn((u64)r3_leave_code, a1);
    }
    return sys_err(SYS_ENOSYS);
}

bool proc_map_ustack() {
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (i >= 4) { return true; }
        let frame = pmm_alloc_frame();
        if (frame == (u64)0) { return false; }
        vmm_zero_page((u64*)frame);
        let ok = vmm_map_4k((u64)(0x70000000 + i * 4096), frame, (u64)(PTE_WRITE | PTE_USER));
        if (!ok) { return false; }
        i += 1;
    }
    k_warn_limit("proc_map_ustack");
    return false;
}

int proc_run_ring3(u8* name, int nlen, u64 entry) {
    assert(nlen >= 0);
    assert(proc_cur >= 0 && proc_cur < 16);
    let slot = proc_alloc_slot(name, nlen, entry);
    if (slot < 0) { return -1; }
    if (!proc_map_ustack()) { return -1; }
    let arg0 = (u8*)0x70003F00;
    let clen = nlen;
    if (clen > 60) { clen = 60; }
    buf_copy(arg0, name, clen);
    arg0[clen] = (u8)0;
    let usp = (u64*)0x70003FE0;
    usp[0] = (u64)1;
    usp[1] = (u64)0x70003F00;
    usp[2] = (u64)0;

    proc_mmap_next = (u64)USER_MMAP_LO;
    proc_close_all_fds();
    let prev = proc_cur;
    let t0 = pit_ticks;
    proc_cur = slot;
    proc_state[slot] = PROC_RUNNING;
    let rc = (int)call_fn((u64)r3_enter_code, entry, (u64)0x70003FE0);
    proc_ticks[slot] = pit_ticks - t0;
    proc_exit[slot] = rc;
    proc_state[slot] = PROC_ZOMBIE;
    proc_cur = prev;
    proc_close_all_fds();
    return rc;
}

void cmd_ps() {
    con_puts("PID  STATE    TICKS  EXIT  NAME\n");
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps += 1;
        if (i >= 16) { return; }
        if (proc_state[i] != PROC_UNUSED) {
            con_put_u64((u64)proc_pid[i]);
            con_puts("    ");
            if (proc_state[i] == PROC_READY) { con_puts("READY    "); }
            if (proc_state[i] == PROC_RUNNING) { con_puts("RUN      "); }
            if (proc_state[i] == PROC_ZOMBIE) { con_puts("EXIT     "); }
            con_put_u64(proc_ticks[i]);
            con_puts("      ");
            con_put_u64((u64)proc_exit[i]);
            con_puts("     ");
            con_put_buf((u8*)((int)proc_names + i * 32), proc_nlen[i]);
            con_putc((u8)10);
        }
        i += 1;
    }
    k_warn_limit("cmd_ps");
}
