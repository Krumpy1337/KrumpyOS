# kOS (kcore kernel)

`kOS` is an x86-64 operating system running on the `kcore` kernel, written in [K](https://github.com/Krumpy1337/k) with zero C, Rust, GRUB, or external linker dependencies. Every kernel module passes `k lint` under NASA's Power-of-10 rules (see [docs/power-of-10-audit.md](docs/power-of-10-audit.md)).

## Highlights

- **Boot & Hardware:** Pure-K BIOS bootable ISO (`kboot`) and pure-K UEFI `BOOTX64.EFI` + 36 MiB GPT/FAT32 USB image (`kboot_efi`), tested on real hardware (2014 MacBook Pro Retina), Proxmox KVM, and QEMU/WHPX.
- **Drivers:** UEFI GOP & VBE framebuffer with 2x HiDPI Retina scaling and double-buffered cursor, xHCI USB 3.0 HID keyboard & trackpad (with tap-to-click and mouse speed controls), PS/2 keyboard & mouse, AHCI SATA, VirtIO-SCSI, ATA PIO, Intel e1000/e1000e, Realtek RTL8139, VirtIO-Net, CMOS RTC, and PC speaker.
- **Storage (`kfs3`):** 32 GiB+ 4 KiB-cluster filesystem with lazy FAT zeroing, hierarchical VFS (`path.k` + `vfs.k`), Unix mode bits (`chmod`, `su`, `sudo`), and streaming file descriptors.
- **Networking:** Ethernet, ARP, IPv4, ICMP (`ping`), UDP, DHCP, DNS, and TCP/HTTP (`curl`, `kpkg`, `kweb`).
- **Desktop (`kwm`):** NeXTSTEP / Window Maker-inspired compositor with `kdm` login manager, live ISO installer, 3-column Miller File Browser, Calculator, Settings panel, WMClock/WMMon dockapps, `kweb` HTML browser (FrogFind default search, history, forms, clickable links, scrollbars), and `kterm` PTY-backed terminal emulator.
- **Shell & Dev Tools:** `ksh` with GNU-style commands (`ls -a/-l`, `cd`, `pwd`, `mkdir`, `rmdir`, `rm -r`, `cp`, `mv`, `cat`, `head`, `tail`, `wc`, `grep`, `find`, `stat`, `basename`, `dirname`, `seq`, `env`, `export`, `unset`, `uname`, `df`, `free`, `ps`, `htop`, `date`, `cal`, `kfetch`), `ked` Vim-style modal editor (`i/I/a/A/o/O`, `h/j/k/l`, `w/b`, `0/$`, `gg/G`, `dd/yy/p/u`, `D/C/x`, `ZZ/ZQ`, `:w/:q/:wq`), built-in `kc` C-to-K transpiler, and `kpkg` (`https://pkg.krumpy.xyz`).
- **Userspace:** Ring-3 ELF64 loader (`SYS_OPEN`, `SYS_READ`, `SYS_WRITE`, `SYS_LSEEK`, `SYS_BRK`, PTY syscalls, and framebuffer/event syscalls).

## Build

Requires the [K compiler](https://github.com/Krumpy1337/k) (`k.exe` on PATH):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-image.ps1
```

Outputs:
- `dist\kcore.elf`: standalone x86-64 kernel ELF
- `dist\kcore-0.1.1-x86_64.iso`: BIOS bootable ISO
- `dist\kcore-uefi-0.1.1-x86_64.img`: UEFI GPT/FAT32 USB image

## Run in QEMU

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run-kcore.ps1
```

## Ecosystem

- **Compiler & C transpiler (`k`, `kc`):** [Krumpy1337/k](https://github.com/Krumpy1337/k)
- **Filesystem (`kfs3`):** [Krumpy1337/kfs](https://github.com/Krumpy1337/kfs)
- **Package Manager (`kpkg`):** [Krumpy1337/kpkg](https://github.com/Krumpy1337/kpkg)
- **Apps & Shell (`kapps`):** [Krumpy1337/kapps](https://github.com/Krumpy1337/kapps)
- **Browser Engine (`kweb`):** [Krumpy1337/kweb](https://github.com/Krumpy1337/kweb)
- **Ring-3 Packages (`kbin`):** [Krumpy1337/kbin](https://github.com/Krumpy1337/kbin)
