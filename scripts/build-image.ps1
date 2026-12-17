$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$k = "$env:LOCALAPPDATA\Programs\K\bin\k.exe"

$srcs = @(
    'kernel/limits.k',
    'kernel/console/serial.k',
    'kernel/console/font8x8.k',
    'kernel/drivers/fb.k',
    'kernel/drivers/mouse.k',
    'kernel/console/vga.k',
    'kernel/console/kbd.k',
    'kernel/arch/idt.k',
    'kernel/mm/pmm.k',
    'kernel/mm/vmm.k',
    'kernel/arch/gdt.k',
    'kernel/drivers/ata.k',
    'kernel/drivers/pci.k',
    'kernel/drivers/xhci.k',
    'kernel/drivers/virtio_net.k',
    'kernel/drivers/nic.k',
    'kernel/drivers/ahci.k',
    'kernel/drivers/virtio_scsi.k',
    'kernel/console/vfs.k',
    'kernel/fs/kfs.k',
    'kernel/net/net.k',
    'kernel/net/dhcp.k',
    'kernel/net/dns.k',
    'kernel/net/tcp_http.k',
    'kernel/proc/proc.k',
    'kernel/proc/elf.k',
    'kernel/k/k_tok.k',
    'kernel/k/k_eval.k',
    'kernel/k/kc.k',
    'kernel/editor/ked.k',
    'kernel/shell/ksh_util.k',
    'kernel/shell/ksh_cmds.k',
    'kernel/shell/ksh_coreutils.k',
    'kernel/shell/ksh_apps.k',
    'kernel/shell/kperm.k',
    'kernel/shell/kfetch.k',
    'kernel/shell/kinstall.k',
    'kernel/shell/kpkg.k',
    'kernel/gui/kterm.k',
    'kernel/gui/kweb.k',
    'kernel/gui/kapps.k',
    'kernel/gui/kdm.k',
    'kernel/gui/kwm.k',
    'kernel/shell/kboot_menu.k',
    'kernel/shell/ksh.k'
)

Push-Location $root
try {
    New-Item -ItemType Directory -Force -Path dist | Out-Null
    Write-Host "=== 1. Lint ($($srcs.Count) modules) ==="
    & $k lint @srcs
    if ($LASTEXITCODE -ne 0) { throw 'k lint failed' }

    Write-Host '=== 2. Build standalone kcore.elf ==='
    & $k build @srcs -o dist\kcore.elf x86_64-krumpyos
    if ($LASTEXITCODE -ne 0) { throw 'k build failed' }

    Write-Host '=== 3. Build pure-K kboot and package bootable ISO (zero GRUB) ==='
    New-Item -ItemType Directory -Force -Path target | Out-Null
    & $k build tools\kboot.k -o target\kboot.exe x86_64-windows
    if ($LASTEXITCODE -ne 0) { throw 'kboot build failed' }
    & target\kboot.exe dist\kcore.elf dist\kcore-0.1.1-x86_64.iso
    if ($LASTEXITCODE -ne 0) { throw 'ISO generation failed' }

    Write-Host '=== 4. Build pure-K UEFI BOOTX64.EFI + GPT/FAT32 USB image ==='
    & $k build tools\kboot_efi.k -o dist\BOOTX64.EFI x86_64-uefi
    if ($LASTEXITCODE -ne 0) { throw 'BOOTX64.EFI build failed' }
    & $k build tools\kboot_gpt.k -o target\kboot_gpt.exe x86_64-windows
    if ($LASTEXITCODE -ne 0) { throw 'kboot_gpt build failed' }
    & target\kboot_gpt.exe dist\BOOTX64.EFI dist\kcore.elf dist\kcore-uefi-0.1.1-x86_64.img
    if ($LASTEXITCODE -ne 0) { throw 'UEFI image generation failed' }

    $disk = Join-Path $root 'dist\kcore-disk.img'
    if (-not (Test-Path $disk)) {
        [System.IO.File]::WriteAllBytes($disk, (New-Object byte[] 4194304))
    }

    @"
@echo off
"C:\Program Files\qemu\qemu-system-x86_64.exe" -cdrom "%~dp0kcore-0.1.1-x86_64.iso" -boot d -drive "file=%~dp0kcore-disk.img,format=raw,if=ide" -netdev user,id=n0 -device virtio-net-pci,netdev=n0 -serial stdio -no-reboot -device isa-debug-exit,iobase=0xf4,iosize=0x04
"@ | Set-Content -Encoding Ascii (Join-Path $root 'dist\boot-iso.cmd')

    Write-Host "Built dist\kcore-0.1.1-x86_64.iso ($((Get-Item dist\kcore-0.1.1-x86_64.iso).Length) bytes) + dist\kcore-uefi-0.1.1-x86_64.img + dist\boot-iso.cmd"
} finally {
    Pop-Location
}
