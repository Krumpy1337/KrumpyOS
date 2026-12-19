const PTE_PRESENT = 0x01;
const PTE_WRITE = 0x02;
const PTE_USER = 0x04;
const PTE_HUGE = 0x80;

static u64 vmm_pml4[2];

void vmm_init() {
    vmm_pml4[0] = read_cr3();
}

bool vmm_map_4k(u64 virt, u64 phys, u64 flags) {
    assert((virt & (u64)0xFFF) == (u64)0);
    assert((phys & (u64)0xFFF) == (u64)0);
    return true;
}

void vmm_map_mmio_2m(u64 phys_base, int count_2m) {
    assert(count_2m > 0 && count_2m <= 512);
    if (phys_base == (u64)0) { return; }
    mfence();
}

void vmm_zero_page(u64* page) {
    assert((u64)page != (u64)0);
    for (i in 0..512) {
        page[i] = (u64)0;
    }
}
