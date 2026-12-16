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
static int gdt_ready;

void gdt_set_tss(u64 base, u64 lim) {
    let low = (lim & (u64)0xFFFF);
    low = low | ((base & (u64)0xFFFFFF) << (u64)16);
    low = low | ((u64)0x89 << (u64)40);
    low = low | (((lim >> (u64)16) & (u64)0x0F) << (u64)48);
    low = low | (((base >> (u64)24) & (u64)0xFF) << (u64)56);
    gdt_entries[5] = low;
    gdt_entries[6] = (base >> (u64)32) & (u64)0xFFFFFFFF;
}

void syscall_stub_entry() {
    let unused = syscall_dispatch(3, (u64)0, (u64)0, (u64)0);
}

void arch_gdt_syscall_init() {
    assert(sizeof(struct GdtPtr) == 10);
    // 0: null, 1: kcode64 (0x08), 2: kdata64 (0x10), 3: udata64 (0x18), 4: ucode64 (0x20)
    gdt_entries[0] = (u64)0;
    gdt_entries[1] = (u64)0x00AF9A000000FFFF;
    gdt_entries[2] = (u64)0x00AF92000000FFFF;
    gdt_entries[3] = (u64)0x00AFF2000000FFFF;
    gdt_entries[4] = (u64)0x00AFFA000000FFFF;
    let rsp0 = read_rsp();
    let tss_u64 = (u64*)((int)tss_area + 4);
    tss_u64[0] = rsp0;
    gdt_set_tss((u64)tss_area, (u64)103);
    struct GdtPtr gdtr;
    gdtr.limit = (u16)(7 * 8 - 1);
    gdtr.base = (u64)gdt_entries;
    lgdt(&gdtr);
    ltr((u16)0x28);

    // Enable SYSCALL/SYSRET (EFER.SCE = bit 0) and configure STAR/LSTAR/FMASK
    let efer = rdmsr((u32)MSR_EFER);
    wrmsr((u32)MSR_EFER, efer | (u64)1);
    // STAR: bits 47:32 = kernel CS (0x08), bits 63:48 = user CS base (0x10)
    wrmsr((u32)MSR_STAR, ((u64)0x0010 << (u64)48) | ((u64)0x0008 << (u64)32));
    wrmsr((u32)MSR_LSTAR, (u64)syscall_stub_entry);
    wrmsr((u32)MSR_FMASK, (u64)0x200);
    gdt_ready = 1;
}
