const PTE_PRESENT = 0x01;
const PTE_WRITE = 0x02;
const PTE_HUGE = 0x80;

align(4096) static u64 vmm_pml4[512];
align(4096) static u64 vmm_pdpt[512];
align(4096) static u64 vmm_pd[512];
align(4096) static u64 vmm_mmio_pd[512];

void vmm_zero_page(u64* page) {
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps = steps + 1;
        if (i >= 512) {
            return;
        }
        page[i] = (u64)0;
        i = i + 1;
    }
    k_warn_limit("vmm_zero_page");
}

void vmm_init() {
    assert(((u64)vmm_pml4 & (u64)0xFFF) == (u64)0);
    assert(((u64)vmm_pdpt & (u64)0xFFF) == (u64)0);
    assert(((u64)vmm_pd & (u64)0xFFF) == (u64)0);
    vmm_zero_page(vmm_pml4);
    vmm_zero_page(vmm_pdpt);
    vmm_zero_page(vmm_pd);
    vmm_pml4[0] = (u64)vmm_pdpt | (u64)(PTE_PRESENT | PTE_WRITE);
    vmm_pdpt[0] = (u64)vmm_pd | (u64)(PTE_PRESENT | PTE_WRITE);
    // Identity-map first 64 MiB with 32 x 2 MiB huge pages (0x00000000..0x03FFFFFF)
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps = steps + 1;
        if (i >= 32) {
            write_cr3((u64)vmm_pml4);
            return;
        }
        let phys = (u64)(i * 2097152);
        vmm_pd[i] = phys | (u64)(PTE_PRESENT | PTE_WRITE | PTE_HUGE);
        i = i + 1;
    }
    k_warn_limit("vmm_init");
}

u64* vmm_ensure_table(u64* parent, int idx) {
    let entry = parent[idx];
    if ((entry & (u64)PTE_PRESENT) != (u64)0) {
        return (u64*)(entry & (u64)0x000FFFFFFFFFF000);
    }
    let frame = pmm_alloc_frame();
    if (frame == (u64)0) {
        return (u64*)0;
    }
    let tbl = (u64*)frame;
    vmm_zero_page(tbl);
    parent[idx] = frame | (u64)(PTE_PRESENT | PTE_WRITE);
    return tbl;
}

bool vmm_map_4k(u64 virt, u64 phys, u64 flags) {
    assert((virt & (u64)0xFFF) == (u64)0);
    assert((phys & (u64)0xFFF) == (u64)0);
    let pml4_i = (int)((virt >> (u64)39) & (u64)511);
    let pdpt_i = (int)((virt >> (u64)30) & (u64)511);
    let pd_i = (int)((virt >> (u64)21) & (u64)511);
    let pt_i = (int)((virt >> (u64)12) & (u64)511);
    let pdpt = vmm_ensure_table(vmm_pml4, pml4_i);
    if ((u64)pdpt == (u64)0) { return false; }
    let pd = vmm_ensure_table(pdpt, pdpt_i);
    if ((u64)pd == (u64)0) { return false; }
    let pt = vmm_ensure_table(pd, pd_i);
    if ((u64)pt == (u64)0) { return false; }
    pt[pt_i] = phys | flags | (u64)PTE_PRESENT;
    invlpg((u8*)virt);
    return true;
}

void vmm_map_mmio_2m(u64 phys_base, int count_2m) {
    let base = phys_base & ((u64)0 - (u64)2097152);
    let pdpt_i = (int)((base >> (u64)30) & (u64)511);
    let pd_start = (int)((base >> (u64)21) & (u64)511);
    vmm_zero_page(vmm_mmio_pd);
    vmm_pdpt[pdpt_i] = (u64)vmm_mmio_pd | (u64)(PTE_PRESENT | PTE_WRITE);
    let i = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (i >= count_2m) {
            write_cr3((u64)vmm_pml4);
            return;
        }
        let addr = base + (u64)(i * 2097152);
        vmm_mmio_pd[pd_start + i] = addr | (u64)(PTE_PRESENT | PTE_WRITE | PTE_HUGE);
        i = i + 1;
    }
    k_warn_limit("vmm_map_mmio");
}
