enum ProcState {
    PROC_UNUSED = 0,
    PROC_READY = 1,
    PROC_RUNNING = 2,
    PROC_ZOMBIE = 3,
}

enum SysNum {
    SYS_WRITE = 1,
    SYS_EXIT = 2,
    SYS_GETPID = 3,
    SYS_TICKS = 4,
    SYS_ALLOC_PAGE = 5,
    SYS_FREE_PAGE = 6,
    SYS_READ_FILE = 7,
    SYS_WRITE_FILE = 8,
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

void proc_init() {
    proc_next_pid = 0;
    proc_cur = 1;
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

u64 syscall_dispatch(int num, u64 a1, u64 a2, u64 a3) {
    if (num == SYS_WRITE) {
        con_put_buf_long((u8*)a1, (int)a2);
        return a2;
    }
    if (num == SYS_EXIT) {
        proc_exit[proc_cur] = (int)a1;
        proc_state[proc_cur] = PROC_ZOMBIE;
        return (u64)0;
    }
    if (num == SYS_GETPID) { return (u64)proc_pid[proc_cur]; }
    if (num == SYS_TICKS) { return pit_ticks; }
    if (num == SYS_ALLOC_PAGE) { return pmm_alloc_frame(); }
    if (num == SYS_FREE_PAGE) { pmm_free_frame(a1); return (u64)0; }
    if (num == SYS_READ_FILE) {
        let id = ramfs_find((u8*)a1, (int)a2);
        if (id < 0) { return (u64)0 - (u64)1; }
        buf_copy((u8*)a3, (u8*)((int)ramfs_data + id * 2048), ramfs_dlen[id]);
        return (u64)ramfs_dlen[id];
    }
    if (num == SYS_WRITE_FILE) {
        let id = ramfs_alloc_slot((u8*)a1, (int)a2);
        if (id < 0) { return (u64)0 - (u64)1; }
        let clen = cstr_len((char*)a3);
        buf_copy((u8*)((int)ramfs_data + id * 2048), (u8*)a3, clen);
        ramfs_dlen[id] = clen;
        kfs_sync_slot(id);
        return (u64)clen;
    }
    return (u64)0 - (u64)1;
}

int proc_run_entry(u8* name, int nlen, u64 entry) {
    let slot = proc_alloc_slot(name, nlen, entry);
    if (slot < 0) { return -1; }
    let prev = proc_cur;
    let t0 = pit_ticks;
    proc_cur = slot;
    proc_state[slot] = PROC_RUNNING;
    let rc = (int)call_fn(entry);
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
