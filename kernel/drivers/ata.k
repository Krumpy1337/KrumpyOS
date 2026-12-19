const ATA_DATA = 0x1F0;
const ATA_SECCNT = 0x1F2;
const ATA_LBA0 = 0x1F3;
const ATA_LBA1 = 0x1F4;
const ATA_LBA2 = 0x1F5;
const ATA_DRIVE = 0x1F6;
const ATA_STATUS = 0x1F7;
const ATA_CMD = 0x1F7;

static int ata_present;
static u64 ata_sectors;

bool ata_wait_bsy() {
    let steps = 0;
    while (steps < limit_ata_spin()) {
        steps += 1;
        if (((int)inb((u16)ATA_STATUS) & 0x80) == 0) {
            return true;
        }
        pause();
    }
    k_warn_limit("ata_wait_bsy");
    return false;
}

bool ata_wait_drq() {
    let steps = 0;
    while (steps < limit_ata_spin()) {
        steps += 1;
        if (((int)inb((u16)ATA_STATUS) & 0x89) == 0x08) {
            return true;
        }
        if (((int)inb((u16)ATA_STATUS) & 0x01) != 0) {
            return false;
        }
        pause();
    }
    k_warn_limit("ata_wait_drq");
    return false;
}

void ata_drain_identify() {
    let lo = 0;
    let hi = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ata_words()) {
        steps += 1;
        if (i >= 256) {
            ata_sectors = (u64)lo | ((u64)hi << (u64)16);
            if (ata_sectors < (u64)2048) { ata_sectors = (u64)32768; }
            return;
        }
        let w = (int)inw((u16)ATA_DATA);
        if (i == 60) { lo = w & 0xFFFF; }
        if (i == 61) { hi = w & 0xFFFF; }
        i += 1;
    }
    k_warn_limit("ata_drain");
}

bool ata_probe() {
    ata_present = 0;
    outb((u16)ATA_DRIVE, (u8)0xA0);
    outb((u16)ATA_SECCNT, (u8)0);
    outb((u16)ATA_LBA0, (u8)0);
    outb((u16)ATA_LBA1, (u8)0);
    outb((u16)ATA_LBA2, (u8)0);
    outb((u16)ATA_CMD, (u8)0xEC);
    let st = (int)inb((u16)ATA_STATUS);
    if (st == 0 || st == 0xFF) {
        return false;
    }
    if (!ata_wait_drq()) {
        return false;
    }
    ata_drain_identify();
    ata_present = 1;
    return true;
}

bool ata_select_lba(int lba, u8 cmd) {
    assert(lba >= 0 && lba < 0x10000000);
    if (!ata_wait_bsy()) { return false; }
    outb((u16)ATA_DRIVE, (u8)(0xE0 | ((lba >> 24) & 0x0F)));
    outb((u16)ATA_SECCNT, (u8)1);
    outb((u16)ATA_LBA0, (u8)(lba & 0xFF));
    outb((u16)ATA_LBA1, (u8)((lba >> 8) & 0xFF));
    outb((u16)ATA_LBA2, (u8)((lba >> 16) & 0xFF));
    outb((u16)ATA_CMD, cmd);
    return true;
}

bool ata_read_sector(int lba, u8* buf) {
    assert(lba >= 0 && (u64)buf != (u64)0);
    if (ata_present == 0) { return false; }
    if (!ata_select_lba(lba, (u8)0x20)) { return false; }
    if (!ata_wait_drq()) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_ata_words()) {
        steps += 1;
        if (i >= 256) { return true; }
        let w = (int)inw((u16)ATA_DATA);
        buf[i * 2] = (u8)(w & 0xFF);
        buf[i * 2 + 1] = (u8)((w >> 8) & 0xFF);
        i += 1;
    }
    k_warn_limit("ata_read");
    return false;
}

bool ata_write_sector(int lba, u8* buf) {
    assert(lba >= 0 && (u64)buf != (u64)0);
    if (ata_present == 0) { return false; }
    if (!ata_select_lba(lba, (u8)0x30)) { return false; }
    if (!ata_wait_drq()) { return false; }
    let i = 0;
    let steps = 0;
    while (steps < limit_ata_words()) {
        steps += 1;
        if (i >= 256) {
            outb((u16)ATA_CMD, (u8)0xE7);
            let ok = ata_wait_bsy();
            return ok;
        }
        let lo = (int)buf[i * 2];
        let hi = (int)buf[i * 2 + 1];
        outw((u16)ATA_DATA, (u16)(lo | (hi << 8)));
        i += 1;
    }
    k_warn_limit("ata_write");
    return false;
}
