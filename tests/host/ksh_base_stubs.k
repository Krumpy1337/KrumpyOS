const KEY_UP = 0x80;
const KEY_DOWN = 0x81;
const PMM_TOTAL_FRAMES = 262144;

static int con_redir_slot;
static int kfs3_total_cl;
static int kfs3_used_cl;
static u8 ksh_bin_path[64];
static u8 net_ip[4];
static u64 pit_ticks;
static int pmm_used_frames;
static u8 sys_host[32];
static int sys_hlen;
static int sys_uid;
static u8 sys_user[32];
static int sys_ulen;
static int vnet_ready;

static u8 out_buf[16384];
static int out_len;

void k_warn_limit(char* what) { print("limit hit: "); print(what); print("\n"); assert(false); }
void con_putc(u8 ch) {
    if (con_redir_slot >= 0) {
        let pos = ramfs_dlen[con_redir_slot];
        ramfs_slot_ptr(con_redir_slot)[pos] = ch;
        ramfs_dlen[con_redir_slot] = pos + 1;
        return;
    }
    if (out_len < 16383) { out_buf[out_len] = ch; out_len = out_len + 1; }
}
void kfs_sync_slot(int id) { }
void hlt() { }
u8 inb(u16 port) { return (u8)0; }
void outb(u16 port, u8 v) { }
int pmm_free_frames() { return 0; }
void con_put_buf(u8* b, int len) {
    let i = 0;
    while (i < len) { con_putc(b[i]); i = i + 1; }
}
void con_puts(char* s) { con_put_buf((u8*)s, cstr_len(s)); }
void con_put_u64(u64 v) {
    if (v >= (u64)10) { con_put_u64(v / (u64)10); }
    con_putc((u8)(48 + (int)(v % (u64)10)));
}
u8 con_getc() { return (u8)10; }
void vga_set_color(int attr) { }
void vga_set_color(int fg, int bg) { }
void cmd_ps() { }
void net_print_ip(u8* ip) { }
