const MSR_EFER = 0xC0000080;
const MSR_STAR = 0xC0000081;
const MSR_LSTAR = 0xC0000082;
const MSR_FMASK = 0xC0000084;

packed struct GdtPtr {
    u16 limit;
    u64 base;
}

align(16) static u64 gdt_entries[7];
align(16) static u8 tss_area[104];
align(16) static u8 r3_sysc_stack[16384];
align(16) static u8 r3_enter_code[64];
align(16) static u8 r3_leave_code[64];
align(16) static u8 r3_sysc_code[96];
align(16) static u8 gdt_reload_code[16];
static u64 r3_k_rsp;
static u64 r3_u_rsp;
static u64 r3_s_rsp;
static int gdt_ready;

void gdt_set_tss(u64 base, u64 lim) {
    let low = (lim & (u64)0xFFFF);
    low |= ((base & (u64)0xFFFFFF) << (u64)16);
    low |= ((u64)0x89 << (u64)40);
    low |= (((lim >> (u64)16) & (u64)0x0F) << (u64)48);
    low |= (((base >> (u64)24) & (u64)0xFF) << (u64)56);
    gdt_entries[5] = low;
    gdt_entries[6] = (base >> (u64)32) & (u64)0xFFFFFFFF;
}

int tr_u8(u8* buf, int pos, int v) {
    assert((u64)buf != (u64)0);
    assert(pos >= 0);
    buf[pos] = (u8)(v & 0xFF);
    return pos + 1;
}

int tr_u64(u8* buf, int pos, u64 v) {
    assert((u64)buf != (u64)0);
    assert(pos >= 0);
    let p = pos;
    p = tr_u8(buf, p, (int)(v & (u64)0xFF));
    p = tr_u8(buf, p, (int)((v >> (u64)8) & (u64)0xFF));
    p = tr_u8(buf, p, (int)((v >> (u64)16) & (u64)0xFF));
    p = tr_u8(buf, p, (int)((v >> (u64)24) & (u64)0xFF));
    p = tr_u8(buf, p, (int)((v >> (u64)32) & (u64)0xFF));
    p = tr_u8(buf, p, (int)((v >> (u64)40) & (u64)0xFF));
    p = tr_u8(buf, p, (int)((v >> (u64)48) & (u64)0xFF));
    return tr_u8(buf, p, (int)((v >> (u64)56) & (u64)0xFF));
}

void arch_build_r3_tramps() {
    // r3_enter(rip=rdi, rsp=rsi): save callee-saved regs, save k_rsp, iretq to Ring 3
    let p = 0;
    p = tr_u8(r3_enter_code, p, 0x55);                                                      // push rbp
    p = tr_u8(r3_enter_code, p, 0x53);                                                      // push rbx
    p = tr_u8(r3_enter_code, p, 0x41); p = tr_u8(r3_enter_code, p, 0x54);                   // push r12
    p = tr_u8(r3_enter_code, p, 0x41); p = tr_u8(r3_enter_code, p, 0x55);                   // push r13
    p = tr_u8(r3_enter_code, p, 0x41); p = tr_u8(r3_enter_code, p, 0x56);                   // push r14
    p = tr_u8(r3_enter_code, p, 0x41); p = tr_u8(r3_enter_code, p, 0x57);                   // push r15
    p = tr_u8(r3_enter_code, p, 0x48); p = tr_u8(r3_enter_code, p, 0xB8);                   // mov rax, &r3_k_rsp
    p = tr_u64(r3_enter_code, p, (u64)&r3_k_rsp);
    p = tr_u8(r3_enter_code, p, 0x48); p = tr_u8(r3_enter_code, p, 0x89); p = tr_u8(r3_enter_code, p, 0x20); // mov [rax], rsp
    p = tr_u8(r3_enter_code, p, 0x6A); p = tr_u8(r3_enter_code, p, 0x1B);                   // push 0x1B (user SS)
    p = tr_u8(r3_enter_code, p, 0x56);                                                      // push rsi  (user RSP)
    p = tr_u8(r3_enter_code, p, 0x68); p = tr_u8(r3_enter_code, p, 0x02); p = tr_u8(r3_enter_code, p, 0x02); // push 0x202 (RFLAGS IF=1)
    p = tr_u8(r3_enter_code, p, 0x00); p = tr_u8(r3_enter_code, p, 0x00);
    p = tr_u8(r3_enter_code, p, 0x6A); p = tr_u8(r3_enter_code, p, 0x23);                   // push 0x23 (user CS)
    p = tr_u8(r3_enter_code, p, 0x57);                                                      // push rdi  (user RIP)
    p = tr_u8(r3_enter_code, p, 0x48); p = tr_u8(r3_enter_code, p, 0xCF);                   // iretq
    assert(p <= 64);

    // r3_leave(exit_code=rdi): restore kernel RSP + callee-saved regs and return exit_code
    let q = 0;
    q = tr_u8(r3_leave_code, q, 0x48); q = tr_u8(r3_leave_code, q, 0x89); q = tr_u8(r3_leave_code, q, 0xF8); // mov rax, rdi
    q = tr_u8(r3_leave_code, q, 0x48); q = tr_u8(r3_leave_code, q, 0xBA);                   // mov rdx, &r3_k_rsp
    q = tr_u64(r3_leave_code, q, (u64)&r3_k_rsp);
    q = tr_u8(r3_leave_code, q, 0x48); q = tr_u8(r3_leave_code, q, 0x8B); q = tr_u8(r3_leave_code, q, 0x22); // mov rsp, [rdx]
    q = tr_u8(r3_leave_code, q, 0x41); q = tr_u8(r3_leave_code, q, 0x5F);                   // pop r15
    q = tr_u8(r3_leave_code, q, 0x41); q = tr_u8(r3_leave_code, q, 0x5E);                   // pop r14
    q = tr_u8(r3_leave_code, q, 0x41); q = tr_u8(r3_leave_code, q, 0x5D);                   // pop r13
    q = tr_u8(r3_leave_code, q, 0x41); q = tr_u8(r3_leave_code, q, 0x5C);                   // pop r12
    q = tr_u8(r3_leave_code, q, 0x5B);                                                      // pop rbx
    q = tr_u8(r3_leave_code, q, 0x5D);                                                      // pop rbp
    q = tr_u8(r3_leave_code, q, 0xC3);                                                      // ret
    assert(q <= 64);
}

void arch_build_sysc_tramp() {
    // LSTAR entry: swap user RSP -> kernel syscall stack, call syscall_dispatch(rax, rdi, rsi, rdx), sysretq
    let s = 0;
    s = tr_u8(r3_sysc_code, s, 0x49); s = tr_u8(r3_sysc_code, s, 0xBA);                     // mov r10, &r3_u_rsp
    s = tr_u64(r3_sysc_code, s, (u64)&r3_u_rsp);
    s = tr_u8(r3_sysc_code, s, 0x49); s = tr_u8(r3_sysc_code, s, 0x89); s = tr_u8(r3_sysc_code, s, 0x22); // mov [r10], rsp
    s = tr_u8(r3_sysc_code, s, 0x49); s = tr_u8(r3_sysc_code, s, 0xBA);                     // mov r10, &r3_s_rsp
    s = tr_u64(r3_sysc_code, s, (u64)&r3_s_rsp);
    s = tr_u8(r3_sysc_code, s, 0x49); s = tr_u8(r3_sysc_code, s, 0x8B); s = tr_u8(r3_sysc_code, s, 0x22); // mov rsp, [r10]
    s = tr_u8(r3_sysc_code, s, 0x51);                                                       // push rcx (user RIP)
    s = tr_u8(r3_sysc_code, s, 0x41); s = tr_u8(r3_sysc_code, s, 0x53);                     // push r11 (user RFLAGS)
    s = tr_u8(r3_sysc_code, s, 0x57); s = tr_u8(r3_sysc_code, s, 0x56); s = tr_u8(r3_sysc_code, s, 0x52); // push rdi, rsi, rdx
    s = tr_u8(r3_sysc_code, s, 0x41); s = tr_u8(r3_sysc_code, s, 0x50);                     // push r8
    s = tr_u8(r3_sysc_code, s, 0x41); s = tr_u8(r3_sysc_code, s, 0x51);                     // push r9
    s = tr_u8(r3_sysc_code, s, 0x55);                                                       // push rbp
    s = tr_u8(r3_sysc_code, s, 0x48); s = tr_u8(r3_sysc_code, s, 0x89); s = tr_u8(r3_sysc_code, s, 0xD1); // mov rcx, rdx (a3)
    s = tr_u8(r3_sysc_code, s, 0x48); s = tr_u8(r3_sysc_code, s, 0x89); s = tr_u8(r3_sysc_code, s, 0xF2); // mov rdx, rsi (a2)
    s = tr_u8(r3_sysc_code, s, 0x48); s = tr_u8(r3_sysc_code, s, 0x89); s = tr_u8(r3_sysc_code, s, 0xFE); // mov rsi, rdi (a1)
    s = tr_u8(r3_sysc_code, s, 0x48); s = tr_u8(r3_sysc_code, s, 0x89); s = tr_u8(r3_sysc_code, s, 0xC7); // mov rdi, rax (num)
    s = tr_u8(r3_sysc_code, s, 0x48); s = tr_u8(r3_sysc_code, s, 0xB8);                     // mov rax, syscall_dispatch
    s = tr_u64(r3_sysc_code, s, (u64)syscall_dispatch);
    s = tr_u8(r3_sysc_code, s, 0xFF); s = tr_u8(r3_sysc_code, s, 0xD0);                     // call rax
    s = tr_u8(r3_sysc_code, s, 0x5D);                                                       // pop rbp
    s = tr_u8(r3_sysc_code, s, 0x41); s = tr_u8(r3_sysc_code, s, 0x59);                     // pop r9
    s = tr_u8(r3_sysc_code, s, 0x41); s = tr_u8(r3_sysc_code, s, 0x58);                     // pop r8
    s = tr_u8(r3_sysc_code, s, 0x5A); s = tr_u8(r3_sysc_code, s, 0x5E); s = tr_u8(r3_sysc_code, s, 0x5F); // pop rdx, rsi, rdi
    s = tr_u8(r3_sysc_code, s, 0x41); s = tr_u8(r3_sysc_code, s, 0x5B);                     // pop r11
    s = tr_u8(r3_sysc_code, s, 0x59);                                                       // pop rcx
    s = tr_u8(r3_sysc_code, s, 0x49); s = tr_u8(r3_sysc_code, s, 0xBA);                     // mov r10, &r3_u_rsp
    s = tr_u64(r3_sysc_code, s, (u64)&r3_u_rsp);
    s = tr_u8(r3_sysc_code, s, 0x49); s = tr_u8(r3_sysc_code, s, 0x8B); s = tr_u8(r3_sysc_code, s, 0x22); // mov rsp, [r10]
    s = tr_u8(r3_sysc_code, s, 0x48); s = tr_u8(r3_sysc_code, s, 0x0F); s = tr_u8(r3_sysc_code, s, 0x07); // sysretq
    assert(s <= 96);
}

void arch_gdt_syscall_init() {
    assert(sizeof(struct GdtPtr) == 10);
    gdt_entries[0] = (u64)0;
    gdt_entries[1] = (u64)0x00AF9A000000FFFF;
    gdt_entries[2] = (u64)0x00AF92000000FFFF;
    gdt_entries[3] = (u64)0x00AFF2000000FFFF;
    gdt_entries[4] = (u64)0x00AFFA000000FFFF;
    r3_s_rsp = (u64)r3_sysc_stack + (u64)16384;
    let tss_u64 = (u64*)((int)tss_area + 4);
    tss_u64[0] = (u64)r3_sysc_stack + (u64)8192;
    gdt_set_tss((u64)tss_area, (u64)103);
    struct GdtPtr gdtr;
    gdtr.limit = (u16)(7 * 8 - 1);
    gdtr.base = (u64)gdt_entries;
    let p = 0;
    p = tr_u8(gdt_reload_code, p, 0x66); p = tr_u8(gdt_reload_code, p, 0xB8);
    p = tr_u8(gdt_reload_code, p, 0x10); p = tr_u8(gdt_reload_code, p, 0x00);
    p = tr_u8(gdt_reload_code, p, 0x8E); p = tr_u8(gdt_reload_code, p, 0xD8);
    p = tr_u8(gdt_reload_code, p, 0x8E); p = tr_u8(gdt_reload_code, p, 0xC0);
    p = tr_u8(gdt_reload_code, p, 0x8E); p = tr_u8(gdt_reload_code, p, 0xD0);
    p = tr_u8(gdt_reload_code, p, 0x58);
    p = tr_u8(gdt_reload_code, p, 0x6A); p = tr_u8(gdt_reload_code, p, 0x08);
    p = tr_u8(gdt_reload_code, p, 0x50);
    p = tr_u8(gdt_reload_code, p, 0x48); p = tr_u8(gdt_reload_code, p, 0xCB);
    assert(p <= 16);
    lgdt(&gdtr);
    (void)call_fn((u64)gdt_reload_code);
    ltr((u16)0x28);

    arch_build_r3_tramps();
    arch_build_sysc_tramp();

    let efer = rdmsr((u32)MSR_EFER);
    wrmsr((u32)MSR_EFER, efer | (u64)1);
    wrmsr((u32)MSR_STAR, ((u64)0x0010 << (u64)48) | ((u64)0x0008 << (u64)32));
    wrmsr((u32)MSR_LSTAR, (u64)r3_sysc_code);
    wrmsr((u32)MSR_FMASK, (u64)0x200);
    gdt_ready = 1;
}

u64 arch_bootinfo_addr() { return (u64)0x00009000; }
u64 arch_backbuf_addr() { return (u64)0x01000000; }
u64 arch_ram_base() { return (u64)0; }
char* arch_name() { return "x86_64"; }
char* arch_version_line() { return "kOS 0.2.0 (kcore x86_64)\n"; }

void arch_tick_poll() {
}

void arch_poweroff() {
    outb((u16)0xF4, (u8)0x10);
    cli();
    hlt();
}

void arch_reboot() {
    outb((u16)0x64, (u8)0xFE);
    hlt();
}

void arch_print_cpu() {
    let sig = (int)cpuid_eax((u32)1);
    let fam = ((sig >> 8) & 15) + ((sig >> 20) & 255);
    let mod = ((sig >> 4) & 15) | (((sig >> 16) & 15) << 4);
    con_puts("x86_64 fam="); con_put_u64((u64)fam);
    con_puts(" mod="); con_put_u64((u64)mod);
    con_puts(" step="); con_put_u64((u64)(sig & 15));
    con_putc((u8)10);
}

const PCI_CFG_ADDR = 0xCF8;
const PCI_CFG_DATA = 0xCFC;

u32 pci_read32(int bus, int dev, int fn, int off) {
    assert(bus >= 0 && bus < 256 && dev >= 0 && dev < 32);
    assert(fn >= 0 && fn < 8 && off >= 0 && off < 256);
    let addr = 0x80000000 | (bus << 16) | (dev << 11) | (fn << 8) | (off & 0xFC);
    outl((u16)PCI_CFG_ADDR, (u32)addr);
    return inl((u16)PCI_CFG_DATA);
}

void pci_write32(int bus, int dev, int fn, int off, u32 val) {
    assert(bus >= 0 && bus < 256 && dev >= 0 && dev < 32);
    assert(fn >= 0 && fn < 8 && off >= 0 && off < 256);
    let addr = 0x80000000 | (bus << 16) | (dev << 11) | (fn << 8) | (off & 0xFC);
    outl((u16)PCI_CFG_ADDR, (u32)addr);
    outl((u16)PCI_CFG_DATA, val);
}
