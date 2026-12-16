const PCI_CFG_ADDR = 0xCF8;
const PCI_CFG_DATA = 0xCFC;

u32 pci_read32(int bus, int dev, int fn, int off) {
    let addr = 0x80000000 | (bus << 16) | (dev << 11) | (fn << 8) | (off & 0xFC);
    outl((u16)PCI_CFG_ADDR, (u32)addr);
    return inl((u16)PCI_CFG_DATA);
}

void pci_write32(int bus, int dev, int fn, int off, u32 val) {
    let addr = 0x80000000 | (bus << 16) | (dev << 11) | (fn << 8) | (off & 0xFC);
    outl((u16)PCI_CFG_ADDR, (u32)addr);
    outl((u16)PCI_CFG_DATA, val);
}

int pci_scan_bus_io(int bus, int want_vendor, int want_device) {
    let dev = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps = steps + 1;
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
        dev = dev + 1;
    }
    k_warn_limit("pci_scan_io");
    return -1;
}

int pci_find_io_bar0(int want_vendor, int want_device) {
    let bus = 0;
    let steps = 0;
    while (steps < limit_pci_buses()) {
        steps = steps + 1;
        if (bus >= 8) { return -1; }
        let res = pci_scan_bus_io(bus, want_vendor, want_device);
        if (res >= 0) { return res; }
        bus = bus + 1;
    }
    k_warn_limit("pci_find_io");
    return -1;
}

int pci_scan_bus_mmio(int bus, int want_vendor, int want_device) {
    let dev = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps = steps + 1;
        if (dev >= 32) { return 0; }
        let id = (int)pci_read32(bus, dev, 0, 0);
        let ven = id & 0xFFFF;
        let did = (id >> 16) & 0xFFFF;
        if (ven == want_vendor && did == want_device) {
            let cmd = pci_read32(bus, dev, 0, 4);
            pci_write32(bus, dev, 0, 4, cmd | (u32)0x02);
            let bar0 = (int)pci_read32(bus, dev, 0, 16);
            return bar0 & 0xFFFFFFF0;
        }
        dev = dev + 1;
    }
    k_warn_limit("pci_scan_mmio");
    return 0;
}

int pci_find_mmio_bar0(int want_vendor, int want_device) {
    let bus = 0;
    let steps = 0;
    while (steps < limit_pci_buses()) {
        steps = steps + 1;
        if (bus >= 8) { return 0; }
        let res = pci_scan_bus_mmio(bus, want_vendor, want_device);
        if (res != 0) { return res; }
        bus = bus + 1;
    }
    k_warn_limit("pci_find_mmio");
    return 0;
}

void pci_print_hex16(int v) {
    let sh = 12;
    let steps = 0;
    while (steps < limit_kfs_secs()) {
        steps = steps + 1;
        if (sh < 0) { return; }
        let nib = (v >> sh) & 15;
        if (nib < 10) { con_putc((u8)(48 + nib)); }
        else { con_putc((u8)(87 + nib)); }
        sh = sh - 4;
    }
    k_warn_limit("pci_hex16");
}

void pci_list_bus(int bus) {
    let dev = 0;
    let steps = 0;
    while (steps < limit_pci_devs()) {
        steps = steps + 1;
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
            con_putc((u8)10);
        }
        dev = dev + 1;
    }
    k_warn_limit("pci_list_bus");
}

void cmd_lspci() {
    let bus = 0;
    let steps = 0;
    while (steps < limit_pci_buses()) {
        steps = steps + 1;
        if (bus >= 8) { return; }
        pci_list_bus(bus);
        bus = bus + 1;
    }
    k_warn_limit("cmd_lspci");
}
