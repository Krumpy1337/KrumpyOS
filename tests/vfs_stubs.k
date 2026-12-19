static int sys_uid;
static u8 sys_user[32];
static int sys_ulen;
static int blk_mode;
static u64 blk_total_sectors;
static int stub_cpuinfo_calls;

void k_warn_limit(char* what) {
    print("fuel exhausted: ");
    print(what);
    print("\n");
    assert(false);
}

void con_putc(u8 ch) { }
void con_puts(char* s) { }
void con_put_buf(u8* buf, int len) { }
void con_put_u64(u64 val) { }
void vga_set_color(int attr) { }
void cmd_cpuinfo() { stub_cpuinfo_calls = stub_cpuinfo_calls + 1; }

bool blk_init() { return false; }
bool blk_read_sector(int lba, u8* buf) { return false; }
bool blk_write_sector(int lba, u8* buf) { return false; }

int cstr_len(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_str_len()) {
        steps = steps + 1;
        if ((u8)s[i] == (u8)0) { return i; }
        i = i + 1;
    }
    k_warn_limit("cstr_len");
    return i;
}

bool buf_eq_buf(u8* a, int alen, u8* b, int blen) {
    if (alen != blen) { return false; }
    return path_cmp(a, alen, b, blen) == 0;
}

void buf_copy(u8* dst, u8* src, int len) {
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_bytes()) {
        steps = steps + 1;
        if (i >= len) { return; }
        dst[i] = src[i];
        i = i + 1;
    }
    k_warn_limit("buf_copy");
}

void con_put_buf_long(u8* buf, int len) { }

bool buf_eq(u8* buf, int len, char* text) {
    return buf_eq_buf(buf, len, (u8*)text, cstr_len(text));
}

bool buf_starts_with(u8* buf, int len, char* prefix) {
    let plen = cstr_len(prefix);
    if (plen > len) { return false; }
    return path_cmp(buf, plen, (u8*)prefix, plen) == 0;
}
