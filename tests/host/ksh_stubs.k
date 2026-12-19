const KEY_UP = 0x80;
const KEY_DOWN = 0x81;
const RAMFS_SLOT_BYTES = 32768;
static int ramfs_nlen[256];
static int ramfs_used[256];
static u8 ramfs_names[12288];

void k_warn_limit(char* what) { print("limit hit\n"); assert(false); }
void con_putc(u8 ch) { }
void con_puts(char* s) { }
void con_put_buf(u8* b, int len) { }
u8 con_getc() { return (u8)10; }
void cmd_clear() { }
void ksh_print_prompt() { }
u8* ramfs_name_ptr(int id) { return (u8*)((int)ramfs_names + id * 48); }
