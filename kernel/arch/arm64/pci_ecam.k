const PCIE_ECAM_HIGH = 0x4010000000;

static u64 pcie_ecam_base;
static int pci_next_bar;

u64 pci_ecam_addr(int bus, int dev, int fn, int off) {
    if (pcie_ecam_base == (u64)0) {
        pcie_ecam_base = (u64)PCIE_ECAM_HIGH;
        pci_next_bar = 0x10000000;
    }
    return pcie_ecam_base + ((u64)bus << (u64)20) + ((u64)dev << (u64)15) + ((u64)fn << (u64)12) + (u64)(off & 0xFFC);
}

void pci_write32(int bus, int dev, int fn, int off, u32 val) {
    assert(bus >= 0 && bus < 256 && dev >= 0 && dev < 32);
    assert(fn >= 0 && fn < 8 && off >= 0 && off < 256);
    mmio_write32(pci_ecam_addr(bus, dev, fn, off), val);
}

u32 pci_read32(int bus, int dev, int fn, int off) {
    assert(bus >= 0 && bus < 256 && dev >= 0 && dev < 32);
    assert(fn >= 0 && fn < 8 && off >= 0 && off < 256);
    let raw = mmio_read32(pci_ecam_addr(bus, dev, fn, off));
    if (off == 16 && (raw & (u32)0xFFFFFFF0) == (u32)0 && (raw & (u32)1) == (u32)0) {
        let ven = mmio_read32(pci_ecam_addr(bus, dev, fn, 0)) & (u32)0xFFFF;
        let cls = (mmio_read32(pci_ecam_addr(bus, dev, fn, 8)) >> (u32)24) & (u32)0xFF;
        if (ven != (u32)0xFFFF && ven != (u32)0 && cls != (u32)6) {
            let bar = (u32)pci_next_bar;
            pci_next_bar += 0x100000;
            mmio_write32(pci_ecam_addr(bus, dev, fn, 16), bar);
            return mmio_read32(pci_ecam_addr(bus, dev, fn, 16));
        }
    }
    return raw;
}
