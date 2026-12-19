static bool stub_pty;
static int stub_kwm_calls;

bool con_on_pty() { return stub_pty; }
void cmd_kwm(u8* args, int len) { stub_kwm_calls = stub_kwm_calls + 1; }
void arch_gdt_syscall_init() { }
void arch_irq_init() { }
void cli() { }
void sti() { }
void cmd_chmod(u8* a, int l) { }
void cmd_curl(u8* a, int l) { }
void cmd_dhcp() { }
void cmd_elftest() { }
void cmd_exec_file(u8* a, int l) { }
void cmd_id() { }
void cmd_ifconfig() { }
void cmd_ifconfig_set(u8* a, int l) { }
void cmd_kc(u8* a, int l) { }
void cmd_kfetch() { }
void cmd_kinstall() { }
void cmd_kpkg(u8* a, int l) { }
void cmd_ksvc(u8* a, int l) { }
void cmd_kvi(u8* a, int l) { }
void cmd_lspci() { }
void cmd_ping_ip(u8* a, int l) { }
void cmd_res(u8* a, int l) { }
void cmd_scale(u8* a, int l) { }
void con_put_hex(u64 v) { }
u32 cpuid_eax(u32 leaf) { return (u32)0; }
int elf_load_and_run(u8* n, int nl, u8* d, int dl) { return 0; }
bool elf_validate(u8* d, int dl) { return false; }
void fb_init_uefi_gop() { }
void k_cmd_lex(u8* d, int l) { }
void k_cmd_run(u8* d, int l) { con_puts("k ran\n"); }
int kboot_wait_banner() { return 0; }
bool kdm_run() { return false; }
void kfetch_print_file_line(char* p, char* d) { }
void kfs_init() { }
bool kperm_can_exec(int slot) { return true; }
void kpkg_list() { }
void kwm_run(int w, int h) { }
void mouse_init() { }
bool net_dhcp_acquire() { return false; }
void net_load_conf() { }
void net_set_defaults() { }
u64 pmm_alloc_frame() { return (u64)4096; }
void pmm_free_frame(u64 f) { }
void pmm_init() { }
void proc_init() { }
u64 rdtsc() { return (u64)0; }
u64 read_cr0() { return (u64)0; }
u64 read_cr3() { return (u64)0; }
u64 read_rsp() { return (u64)0; }
void serial_init() { }
void serial_putc(u8 c) { }
bool sys_is_installed() { return false; }
void sys_load_identity() { }
void sys_load_passwd() { }
void vga_clear() { }
void vmm_init() { }
bool vmm_map_4k(u64 va, u64 pa, u64 flags) { return true; }
bool vnet_init() { return false; }
void xhci_init() { }
const PTE_WRITE = 2;
