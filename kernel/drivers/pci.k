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

int pci_scan_bus_io(int bus, int want_vendor, int want_device) {
    assert(bus >= 0 && bus < 256);
    let dev = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (dev >= 32) { return -1; }
        let id = (int)pci_read32(bus, dev, 0, 0);
        let ven = id & 0xFFFF;
        let did = (id >> 16) & 0xFFFF;
        if (ven == want_vendor && did == want_device) {
            let cmd = pci_read32(bus, dev, 0, 4);
            pci_write32(bus, dev, 0, 4, cmd | (u32)0x05);
            let bar0 = (int)pci_read32(bus, dev, 0, 16);
            return bar0 & 0xFFFC;
        }
        dev += 1;
    }
    k_warn_limit("pci_scan_io");
    return -1;
}

int pci_find_io_bar0(int want_vendor, int want_device) {
    let bus = 0;
    let steps = 0;
    while (steps < limit_pci_buses()) {
        steps += 1;
        if (bus >= 8) { return -1; }
        let res = pci_scan_bus_io(bus, want_vendor, want_device);
        if (res >= 0) { return res; }
        bus += 1;
    }
    k_warn_limit("pci_find_io");
    return -1;
}

int pci_scan_bus_mmio(int bus, int want_vendor, int want_device) {
    assert(bus >= 0 && bus < 256);
    let dev = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (dev >= 32) { return 0; }
        let id = (int)pci_read32(bus, dev, 0, 0);
        let ven = id & 0xFFFF;
        let did = (id >> 16) & 0xFFFF;
        if (ven == want_vendor && did == want_device) {
            let cmd = pci_read32(bus, dev, 0, 4);
            pci_write32(bus, dev, 0, 4, cmd | (u32)0x06);
            let bar0 = (int)pci_read32(bus, dev, 0, 16);
            return bar0 & 0xFFFFFFF0;
        }
        dev += 1;
    }
    k_warn_limit("pci_scan_mmio");
    return 0;
}

int pci_find_mmio_bar0(int want_vendor, int want_device) {
    let bus = 0;
    let steps = 0;
    while (steps < limit_pci_buses()) {
        steps += 1;
        if (bus >= 8) { return 0; }
        let res = pci_scan_bus_mmio(bus, want_vendor, want_device);
        if (res != 0) { return res; }
        bus += 1;
    }
    k_warn_limit("pci_find_mmio");
    return 0;
}

int pci_scan_bus_nic_mmio(int bus, int want_vendor) {
    assert(bus >= 0 && bus < 256);
    let dev = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (dev >= 32) { return 0; }
        let id = (int)pci_read32(bus, dev, 0, 0);
        let ven = id & 0xFFFF;
        let cls = (int)pci_read32(bus, dev, 0, 8);
        let base_cls = (cls >> 24) & 0xFF;
        let sub_cls = (cls >> 16) & 0xFF;
        if (ven == want_vendor && base_cls == 2 && sub_cls == 0) {
            let cmd = pci_read32(bus, dev, 0, 4);
            pci_write32(bus, dev, 0, 4, cmd | (u32)0x06);
            let bar0 = (int)pci_read32(bus, dev, 0, 16);
            if ((bar0 & 1) == 0 && (bar0 & 0xFFFFFFF0) != 0) {
                return bar0 & 0xFFFFFFF0;
            }
        }
        dev += 1;
    }
    k_warn_limit("pci_scan_nic");
    return 0;
}

int pci_find_nic_mmio(int want_vendor) {
    let bus = 0;
    let steps = 0;
    while (steps < limit_pci_buses()) {
        steps += 1;
        if (bus >= 8) { return 0; }
        let res = pci_scan_bus_nic_mmio(bus, want_vendor);
        if (res != 0) { return res; }
        bus += 1;
    }
    k_warn_limit("pci_find_nic");
    return 0;
}

u64 pci_scan_bus_xhci(int bus) {
    assert(bus >= 0 && bus < 256);
    let dev = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (dev >= 32) { return (u64)0; }
        let id = (int)pci_read32(bus, dev, 0, 0);
        let cls = (int)pci_read32(bus, dev, 0, 8);
        if ((id & 0xFFFF) != 0xFFFF && (id & 0xFFFF) != 0 && ((cls >> 24) & 0xFF) == 12 && ((cls >> 16) & 0xFF) == 3 && ((cls >> 8) & 0xFF) == 48) {
            let cmd = pci_read32(bus, dev, 0, 4);
            pci_write32(bus, dev, 0, 4, cmd | (u32)0x06);
            if ((id & 0xFFFF) == 0x8086) {
                let u3m = pci_read32(bus, dev, 0, 0xDC);
                pci_write32(bus, dev, 0, 0xD8, u3m);
                let u2m = pci_read32(bus, dev, 0, 0xD4);
                pci_write32(bus, dev, 0, 0xD0, u2m);
            }
            let b0 = (u64)(pci_read32(bus, dev, 0, 16) & (u32)0xFFFFFFF0);
            let b1 = (u64)pci_read32(bus, dev, 0, 20);
            if ((pci_read32(bus, dev, 0, 16) & (u32)6) == (u32)4) { return b0 | (b1 << (u64)32); }
            return b0;
        }
        dev += 1;
    }
    k_warn_limit("pci_scan_xhci");
    return (u64)0;
}

u64 pci_find_xhci_mmio() {
    let bus = 0;
    let steps = 0;
    while (steps < limit_pci_buses()) {
        steps += 1;
        if (bus >= 8) { return (u64)0; }
        let res = pci_scan_bus_xhci(bus);
        if (res != (u64)0) { return res; }
        bus += 1;
    }
    k_warn_limit("pci_find_xhci");
    return (u64)0;
}

void pci_print_hex16(int v) {
    let sh = 12;
    let steps = 0;
    while (steps < limit_kfs_secs()) {
        steps += 1;
        if (sh < 0) { return; }
        let nib = (v >> sh) & 15;
        if (nib < 10) { con_putc((u8)(48 + nib)); }
        else { con_putc((u8)(87 + nib)); }
        sh -= 4;
    }
    k_warn_limit("pci_hex16");
}

void pci_list_bus(int bus) {
    assert(bus >= 0 && bus < 256);
    let dev = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (dev >= 32) { return; }
        let id = (int)pci_read32(bus, dev, 0, 0);
        let ven = id & 0xFFFF;
        let did = (id >> 16) & 0xFFFF;
        if (ven != 0xFFFF && ven != 0) {
            if (bus < 10) { con_putc((u8)48); }
            con_put_u64((u64)bus);
            con_putc((u8)58);
            if (dev < 10) { con_putc((u8)48); }
            con_put_u64((u64)dev);
            con_puts(".0  ");
            pci_print_hex16(ven);
            con_putc((u8)58);
            pci_print_hex16(did);
            if (ven == 0x1AF4 && did == 0x1000) { con_puts("  virtio-net"); }
            if (ven == 0x1AF4 && did == 0x1004) { con_puts("  virtio-scsi"); }
            if (ven == 0x8086 && ((int)(pci_read32(bus, dev, 0, 8) >> (u32)24) & 0xFF) == 2) { con_puts("  intel-e1000"); }
            if (ven == 0x10EC && did == 0x8139) { con_puts("  rtl8139"); }
            con_putc((u8)10);
        }
        dev += 1;
    }
    k_warn_limit("pci_list_bus");
}

u64 pci_scan_ahci_dev(int bus, int dev) {
    assert(bus >= 0 && bus < 256 && dev >= 0 && dev < 32);
    let fn = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps += 1;
        if (fn >= 8) { return (u64)0; }
        let id = (int)pci_read32(bus, dev, fn, 0);
        let ven = id & 0xFFFF;
        let cls = (int)pci_read32(bus, dev, fn, 8);
        if (ven != 0xFFFF && ven != 0 && ((cls >> 24) & 0xFF) == 1 && ((cls >> 16) & 0xFF) == 6 && ((cls >> 8) & 0xFF) == 1) {
            let cmd = pci_read32(bus, dev, fn, 4);
            pci_write32(bus, dev, fn, 4, cmd | (u32)0x06);
            let bar5 = (u64)(pci_read32(bus, dev, fn, 0x24) & (u32)0xFFFFFFF0);
            if (bar5 != (u64)0) { return bar5; }
        }
        fn += 1;
    }
    k_warn_limit("pci_ahci_fn");
    return (u64)0;
}

u64 pci_scan_ahci_bus(int bus) {
    assert(bus >= 0 && bus < 256);
    let dev = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps += 1;
        if (dev >= 32) { return (u64)0; }
        let r = pci_scan_ahci_dev(bus, dev);
        if (r != (u64)0) { return r; }
        dev += 1;
    }
    k_warn_limit("pci_ahci_bus");
    return (u64)0;
}

u64 pci_find_ahci_mmio() {
    let bus = 0;
    let steps = 0;
    while (steps < limit_pci_buses()) {
        steps += 1;
        if (bus >= 8) { return (u64)0; }
        let r = pci_scan_ahci_bus(bus);
        if (r != (u64)0) { return r; }
        bus += 1;
    }
    k_warn_limit("pci_find_ahci");
    return (u64)0;
}

void cmd_lspci() {
    let bus = 0;
    let steps = 0;
    while (steps < limit_pci_buses()) {
        steps += 1;
        if (bus >= 8) { return; }
        pci_list_bus(bus);
        bus += 1;
    }
    k_warn_limit("cmd_lspci");
}
