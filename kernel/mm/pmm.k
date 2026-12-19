const PMM_FRAME_SIZE = 4096;
const PMM_TOTAL_FRAMES = 262144;
const PMM_RESERVED_FRAMES = 4608;

// 4096 * 64 = 262144 frames = 1024 MiB (1 GiB) managed physical memory
static u64 pmm_bitmap[4096];
static int pmm_used_frames;
static int pmm_hw_frames;

void pmm_mark_used(int frame) {
    assert(frame >= 0 && frame < PMM_TOTAL_FRAMES);
    assert(pmm_used_frames >= 0 && pmm_used_frames <= PMM_TOTAL_FRAMES);
    let w = frame / 64;
    let b = frame % 64;
    let mask = (u64)1 << (u64)b;
    if ((pmm_bitmap[w] & mask) == (u64)0) {
        pmm_bitmap[w] |= mask;
        pmm_used_frames += 1;
    }
}

void pmm_mark_free(int frame) {
    assert(frame >= PMM_RESERVED_FRAMES && frame < PMM_TOTAL_FRAMES);
    assert(pmm_used_frames >= 0 && pmm_used_frames <= PMM_TOTAL_FRAMES);
    let w = frame / 64;
    let b = frame % 64;
    let mask = (u64)1 << (u64)b;
    if ((pmm_bitmap[w] & mask) != (u64)0) {
        pmm_bitmap[w] &= (~mask);
        pmm_used_frames -= 1;
    }
}

void pmm_init() {
    pmm_used_frames = 0;
    pmm_hw_frames = PMM_TOTAL_FRAMES;
    let bi = (u64*)arch_bootinfo_addr();
    if (bi[0] == (u64)0x4B424931 && bi[7] >= (u64)8192) {
        pmm_hw_frames = (int)bi[7];
    }
    let i = 0;
    let steps = 0;
    while (steps < limit_pmm_words()) {
        steps += 1;
        if (i >= 4096) {
            return;
        }
        if (i < 128) {
            // reserve low 32 MiB for kernel, kfs3 buffers, and framebuffer
            pmm_bitmap[i] = (u64)0 - (u64)1;
            pmm_used_frames += 64;
        } else {
            pmm_bitmap[i] = (u64)0;
        }
        i += 1;
    }
    k_warn_limit("pmm_init");
}

int pmm_find_free_bit(u64 word) {
    let b = 0;
    let steps = 0;
    while (steps < limit_pmm_bits()) {
        steps += 1;
        if (b >= 64) {
            return -1;
        }
        if ((word & ((u64)1 << (u64)b)) == (u64)0) {
            return b;
        }
        b += 1;
    }
    k_warn_limit("pmm_find_free_bit");
    return -1;
}

u64 pmm_alloc_frame() {
    let w = 72;
    let steps = 0;
    while (steps < limit_pmm_words()) {
        steps += 1;
        if (w >= 4096) {
            return (u64)0;
        }
        if (pmm_bitmap[w] != ((u64)0 - (u64)1)) {
            let b = pmm_find_free_bit(pmm_bitmap[w]);
            if (b >= 0) {
                let frame = w * 64 + b;
                pmm_mark_used(frame);
                return arch_ram_base() + (u64)(frame * PMM_FRAME_SIZE);
            }
        }
        w += 1;
    }
    k_warn_limit("pmm_alloc_frame");
    return (u64)0;
}

void pmm_free_frame(u64 phys_addr) {
    assert((phys_addr & (u64)0xFFF) == (u64)0);
    if (phys_addr < arch_ram_base()) { return; }
    let frame = (int)((phys_addr - arch_ram_base()) / (u64)PMM_FRAME_SIZE);
    if (frame < PMM_RESERVED_FRAMES || frame >= PMM_TOTAL_FRAMES) {
        return;
    }
    pmm_mark_free(frame);
}

int pmm_free_frames() {
    assert(pmm_used_frames >= 0 && pmm_used_frames <= PMM_TOTAL_FRAMES);
    return PMM_TOTAL_FRAMES - pmm_used_frames;
}
