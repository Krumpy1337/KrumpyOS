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

static int fd_slot[16];
static int fd_pos[16];
static int fd_writable[16];
static u64 proc_mmap_next;
static u64 proc_brk_cur;

int proc_alloc_slot(u8* name, int nlen, u64 entry) {
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps = steps + 1;
        if (i >= 16) { return -1; }
        if (proc_state[i] == PROC_UNUSED) {
            proc_pid[i] = proc_next_pid;
            proc_next_pid = proc_next_pid + 1;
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
        i = i + 1;
    }
    k_warn_limit("proc_alloc_slot");
    return -1;
}

void proc_reset_fds() {
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps = steps + 1;
        if (i >= 16) { return; }
        fd_slot[i] = -1;
        fd_pos[i] = 0;
        fd_writable[i] = 0;
        i = i + 1;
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
        steps = steps + 1;
        if (i >= 16) {
            let s0 = proc_alloc_slot((u8*)"kcore", 5, (u64)0);
            if (s0 >= 0) { proc_state[s0] = PROC_READY; }
            let s1 = proc_alloc_slot((u8*)"ksh", 3, (u64)ksh_run);
            if (s1 >= 0) { proc_state[s1] = PROC_RUNNING; }
            return;
        }
        proc_state[i] = PROC_UNUSED;
        i = i + 1;
    }
    k_warn_limit("proc_init");
}

u64 sys_mmap_impl(u64 length) {
    let pages = (int)((length + (u64)4095) / (u64)4096);
    if (pages < 1) { pages = 1; }
    if (pages > 64) { pages = 64; }
    let base = proc_mmap_next;
    let i = 0;
    let steps = 0;
    while (steps < limit_elf_pages()) {
        steps = steps + 1;
        if (i >= pages) {
            proc_mmap_next = base + (u64)(pages * 4096);
            return base;
        }
        let frame = pmm_alloc_frame();
        if (frame == (u64)0) { return (u64)0 - (u64)1; }
        vmm_zero_page((u64*)frame);
        let ok = vmm_map_4k(base + (u64)(i * 4096), frame, (u64)(PTE_WRITE | PTE_USER));
        if (!ok) { return (u64)0 - (u64)1; }
        i = i + 1;
    }
    k_warn_limit("sys_mmap");
    return (u64)0 - (u64)1;
}

u64 sys_openat_impl(u8* path, int flags) {
    let plen = cstr_len((char*)path);
    let slot = ramfs_find(path, plen);
    let wr = 0;
    if ((flags & 1) != 0 || (flags & 64) != 0) {
        wr = 1;
        if (slot < 0) { slot = ramfs_alloc_slot(path, plen); }
        if (slot >= 0) { ramfs_dlen[slot] = 0; }
    }
    if (slot < 0) { return (u64)0 - (u64)1; }
    let f = 3;
    let steps = 0;
    while (steps < limit_procs()) {
        steps = steps + 1;
        if (f >= 16) { return (u64)0 - (u64)1; }
        if (fd_slot[f] < 0) {
            fd_slot[f] = slot;
            fd_pos[f] = 0;
            fd_writable[f] = wr;
            return (u64)f;
        }
        f = f + 1;
    }
    k_warn_limit("sys_openat");
    return (u64)0 - (u64)1;
}

u64 sys_read_fd(int fd, u8* buf, int count) {
    if (fd < 3 || fd >= 16 || fd_slot[fd] < 0) { return (u64)0 - (u64)1; }
    let slot = fd_slot[fd];
    let rem = ramfs_dlen[slot] - fd_pos[fd];
    if (rem <= 0) { return (u64)0; }
    let n = count;
    if (n > rem) { n = rem; }
    buf_copy(buf, (u8*)((int)ramfs_slot_ptr(slot) + fd_pos[fd]), n);
    fd_pos[fd] = fd_pos[fd] + n;
    return (u64)n;
}

u64 sys_write_fd(int fd, u8* buf, int count) {
    if (fd == 1 || fd == 2) {
        con_put_buf_long(buf, count);
        return (u64)count;
    }
    if (fd < 3 || fd >= 16 || fd_slot[fd] < 0) { return (u64)0 - (u64)1; }
    let slot = fd_slot[fd];
    let n = count;
    if (fd_pos[fd] + n > RAMFS_SLOT_BYTES) { n = RAMFS_SLOT_BYTES - fd_pos[fd]; }
    if (n <= 0) { return (u64)0; }
    buf_copy((u8*)((int)ramfs_slot_ptr(slot) + fd_pos[fd]), buf, n);
    fd_pos[fd] = fd_pos[fd] + n;
    if (fd_pos[fd] > ramfs_dlen[slot]) { ramfs_dlen[slot] = fd_pos[fd]; }
    return (u64)n;
}

u64 sys_lseek_fd(int fd, int off, int whence) {
    if (fd < 3 || fd >= 16 || fd_slot[fd] < 0) { return (u64)0 - (u64)1; }
    let slot = fd_slot[fd];
    let np = off;
    if (whence == 1) { np = fd_pos[fd] + off; }
    if (whence == 2) { np = ramfs_dlen[slot] + off; }
    if (np < 0) { np = 0; }
    fd_pos[fd] = np;
    return (u64)np;
}

u64 sys_brk_impl(u64 req) {
    if (req == (u64)0 || req <= proc_brk_cur) { return proc_brk_cur; }
    let cur_pg = (proc_brk_cur + (u64)4095) & ((u64)0 - (u64)4096);
    let end_pg = (req + (u64)4095) & ((u64)0 - (u64)4096);
    let steps = 0;
    while (steps < limit_elf_pages()) {
        steps = steps + 1;
        if (cur_pg >= end_pg) { proc_brk_cur = req; return proc_brk_cur; }
        let frame = pmm_alloc_frame();
        if (frame == (u64)0) { return proc_brk_cur; }
        vmm_zero_page((u64*)frame);
        if (!vmm_map_4k(cur_pg, frame, (u64)(PTE_WRITE | PTE_USER))) { return proc_brk_cur; }
        cur_pg = cur_pg + (u64)4096;
    }
    k_warn_limit("sys_brk");
    return proc_brk_cur;
}

u64 sys_gui_dispatch(int n, u64 a1, u64 a2, u64 a3) {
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
    let n = (int)num;
    if (n == 0) { return sys_read_fd((int)a1, (u8*)a2, (int)a3); }
    if (n == 1) { return sys_write_fd((int)a1, (u8*)a2, (int)a3); }
    if (n == 2) { return sys_openat_impl((u8*)a1, (int)a2); }
    if (n == 3) {
        let fd = (int)a1;
        if (fd >= 3 && fd < 16 && fd_slot[fd] >= 0) {
            if (fd_writable[fd] != 0) { kfs_sync_slot(fd_slot[fd]); }
            fd_slot[fd] = -1;
        }
        return (u64)0;
    }
    if (n == 8) { return sys_lseek_fd((int)a1, (int)a2, (int)a3); }
    if (n == 9) { return sys_mmap_impl(a2); }
    if (n == 12) { return sys_brk_impl(a1); }
    if (n == 24) { pause(); return (u64)0; }
    if (n == 39) { return (u64)proc_pid[proc_cur]; }
    if (n == 100) { return pit_ticks; }
    if (n >= 200 && n <= 203) { return sys_gui_dispatch(n, a1, a2, a3); }
    if (n == 257) { return sys_openat_impl((u8*)a2, (int)a3); }
    if (n == 60 || n == 231) {
        proc_exit[proc_cur] = (int)a1;
        proc_state[proc_cur] = PROC_ZOMBIE;
        return call_fn((u64)r3_leave_code, a1);
    }
    return (u64)0 - (u64)1;
}

bool proc_map_ustack() {
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= 4) { return true; }
        let frame = pmm_alloc_frame();
        if (frame == (u64)0) { return false; }
        vmm_zero_page((u64*)frame);
        let ok = vmm_map_4k((u64)(0x70000000 + i * 4096), frame, (u64)(PTE_WRITE | PTE_USER));
        if (!ok) { return false; }
        i = i + 1;
    }
    k_warn_limit("proc_map_ustack");
    return false;
}

int proc_run_ring3(u8* name, int nlen, u64 entry) {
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

    proc_mmap_next = (u64)0x60000000;
    proc_reset_fds();
    let prev = proc_cur;
    let t0 = pit_ticks;
    proc_cur = slot;
    proc_state[slot] = PROC_RUNNING;
    let rc = (int)call_fn((u64)r3_enter_code, entry, (u64)0x70003FE0);
    proc_ticks[slot] = pit_ticks - t0;
    proc_exit[slot] = rc;
    proc_state[slot] = PROC_ZOMBIE;
    proc_cur = prev;
    return rc;
}

void cmd_ps() {
    con_puts("PID  STATE    TICKS  EXIT  NAME\n");
    let i = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps = steps + 1;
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
        i = i + 1;
    }
    k_warn_limit("cmd_ps");
}
