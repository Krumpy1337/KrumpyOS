const PTE_PRESENT = 0x01;
const PTE_WRITE = 0x02;
const PTE_USER = 0x04;
const PTE_HUGE = 0x80;

align(4096) static u64 vmm_pml4[512];
align(4096) static u64 vmm_pdpt[512];
align(4096) static u64 vmm_pd[512];
align(4096) static u64 vmm_mmio_pd[512];

void vmm_zero_page(u64* page) {
    assert((u64)page != (u64)0);
    assert(((u64)page & (u64)0xFFF) == (u64)0);
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps += 1;
        if (i >= 512) {
            return;
        }
        page[i] = (u64)0;
        i += 1;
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
    vmm_pml4[0] = (u64)vmm_pdpt | (u64)(PTE_PRESENT | PTE_WRITE | PTE_USER);
    vmm_pdpt[0] = (u64)vmm_pd | (u64)(PTE_PRESENT | PTE_WRITE | PTE_USER);
    // Identity-map first 1 GiB with 512 x 2 MiB huge pages (0x00000000..0x3FFFFFFF)
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps += 1;
        if (i >= 512) {
            write_cr3((u64)vmm_pml4);
            return;
        }
        let phys = (u64)(i * 2097152);
        vmm_pd[i] = phys | (u64)(PTE_PRESENT | PTE_WRITE | PTE_HUGE);
        i += 1;
    }
    k_warn_limit("vmm_init");
}

void vmm_fill_split_pt(u64* tbl, u64 base) {
    assert((u64)tbl != (u64)0 && ((u64)tbl & (u64)0xFFF) == (u64)0);
    assert((base & (u64)0x1FFFFF) == (u64)0);
    let i = 0;
    let steps = 0;
    while (steps < limit_vmm_entries()) {
        steps += 1;
        if (i >= 512) { return; }
        tbl[i] = (base + (u64)(i * 4096)) | (u64)(PTE_PRESENT | PTE_WRITE);
        i += 1;
    }
    k_warn_limit("vmm_split_pt");
}

u64* vmm_ensure_table(u64* parent, int idx, u64 extra) {
    assert((u64)parent != (u64)0);
    assert(idx >= 0 && idx < 512);
    let entry = parent[idx];
    if ((entry & (u64)PTE_PRESENT) != (u64)0 && (entry & (u64)PTE_HUGE) == (u64)0) {
        if (extra != (u64)0) { parent[idx] = entry | extra; }
        return (u64*)(entry & (u64)0x000FFFFFFFFFF000);
    }
    let frame = pmm_alloc_frame();
    if (frame == (u64)0) {
        return (u64*)0;
    }
    let tbl = (u64*)frame;
    if ((entry & (u64)PTE_HUGE) != (u64)0) {
        vmm_fill_split_pt(tbl, entry & (u64)0x000FFFFFFFE00000);
    } else {
        vmm_zero_page(tbl);
    }
    parent[idx] = frame | (u64)(PTE_PRESENT | PTE_WRITE) | extra;
    return tbl;
}

bool vmm_map_4k(u64 virt, u64 phys, u64 flags) {
    assert((virt & (u64)0xFFF) == (u64)0);
    assert((phys & (u64)0xFFF) == (u64)0);
    let extra = flags & (u64)PTE_USER;
    let pml4_i = (int)((virt >> (u64)39) & (u64)511);
    let pdpt_i = (int)((virt >> (u64)30) & (u64)511);
    let pd_i = (int)((virt >> (u64)21) & (u64)511);
    let pt_i = (int)((virt >> (u64)12) & (u64)511);
    let pdpt = vmm_ensure_table(vmm_pml4, pml4_i, extra);
    if ((u64)pdpt == (u64)0) { return false; }
    let pd = vmm_ensure_table(pdpt, pdpt_i, extra);
    if ((u64)pd == (u64)0) { return false; }
    let pt = vmm_ensure_table(pd, pd_i, extra);
    if ((u64)pt == (u64)0) { return false; }
    pt[pt_i] = phys | flags | (u64)PTE_PRESENT;
    invlpg((u8*)virt);
    return true;
}

void vmm_map_mmio_2m(u64 phys_base, int count_2m) {
    assert(count_2m > 0 && count_2m <= 512);
    let base = phys_base & ((u64)0 - (u64)2097152);
    let pml4_i = (int)((base >> (u64)39) & (u64)511);
    let pdpt_i = (int)((base >> (u64)30) & (u64)511);
    let pd_start = (int)((base >> (u64)21) & (u64)511);
    let pdpt = vmm_ensure_table(vmm_pml4, pml4_i, (u64)0);
    if ((u64)pdpt == (u64)0) { return; }
    let pd = vmm_ensure_table(pdpt, pdpt_i, (u64)0);
    if ((u64)pd == (u64)0) { return; }
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= count_2m || pd_start + i >= 512) {
            write_cr3((u64)vmm_pml4);
            return;
        }
        let addr = base + (u64)(i * 2097152);
        pd[pd_start + i] = addr | (u64)(PTE_PRESENT | PTE_WRITE | PTE_HUGE);
        i += 1;
    }
    k_warn_limit("vmm_map_mmio");
}
