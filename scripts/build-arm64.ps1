$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$k = "$env:LOCALAPPDATA\Programs\K\bin\k.exe"

$srcs = Get-Content (Join-Path $PSScriptRoot 'kernel-arm64-srcs.txt')

Push-Location $root
try {
    New-Item -ItemType Directory -Force -Path dist | Out-Null
    New-Item -ItemType Directory -Force -Path target | Out-Null

    Write-Host "=== 1. Lint ARM64 kernel + bootloader ($($srcs.Count) modules) ==="
    & $k lint @srcs tools\kboot_efi_aa64.k
    if ($LASTEXITCODE -ne 0) { throw 'k lint failed' }

    Write-Host '=== 2. Build standalone kcore-arm64.elf (aarch64-krumpyos) ==='
    & $k build @srcs -o dist\kcore-arm64.elf aarch64-krumpyos
    if ($LASTEXITCODE -ne 0) { throw 'kcore-arm64.elf build failed' }

    Write-Host '=== 3. Build pure-K UEFI BOOTAA64.EFI + GPT/FAT32 VM image ==='
    & $k build tools\kboot_efi_aa64.k -o dist\BOOTAA64.EFI aarch64-uefi
    if ($LASTEXITCODE -ne 0) { throw 'BOOTAA64.EFI build failed' }
    & $k build tools\kboot_gpt.k -o target\kboot_gpt.exe x86_64-windows
    if ($LASTEXITCODE -ne 0) { throw 'kboot_gpt build failed' }
    & target\kboot_gpt.exe dist\BOOTAA64.EFI dist\kcore-arm64.elf dist\kcore-uefi-0.2.0-aarch64.img
    if ($LASTEXITCODE -ne 0) { throw 'ARM64 UEFI image generation failed' }

    $disk = Join-Path $root 'dist\kcore-disk.img'
    if (-not (Test-Path $disk)) {
        [System.IO.File]::WriteAllBytes($disk, (New-Object byte[] 4194304))
    }

    $sh = @"
#!/bin/sh
set -e
DIR="`$(cd "`$(dirname "`$0")" && pwd)"
BIOS=""
for p in /opt/homebrew/share/qemu/edk2-aarch64-code.fd /usr/local/share/qemu/edk2-aarch64-code.fd /usr/share/qemu-efi-aarch64/QEMU_EFI.fd /usr/share/AAVMF/AAVMF_CODE.fd; do
    if [ -f "`$p" ]; then
        BIOS="`$p"
        break
    fi
done
if [ -z "`$BIOS" ]; then
    echo "edk2-aarch64-code.fd not found (install qemu via brew install qemu)" >&2
    exit 1
fi
ACCEL="-accel hvf -cpu host"
if [ "`$(uname -s)" != "Darwin" ]; then
    ACCEL="-cpu cortex-a72"
fi
exec qemu-system-aarch64 -M virt `$ACCEL -m 1G -bios "`$BIOS" -device ramfb -device qemu-xhci -device usb-kbd -device usb-tablet -drive if=none,id=esp,format=raw,file="`$DIR/kcore-uefi-0.2.0-aarch64.img" -device virtio-blk-pci,drive=esp -device ich9-ahci,id=ahci -drive if=none,id=disk0,format=raw,file="`$DIR/kcore-disk.img" -device ide-hd,drive=disk0,bus=ahci.0 -netdev user,id=n0 -device e1000,netdev=n0 -serial stdio
"@
    $sh = $sh -replace "`r`n", "`n"
    [System.IO.File]::WriteAllText((Join-Path $root 'dist\boot-macos-arm64.sh'), $sh, (New-Object System.Text.UTF8Encoding $false))

    @"
@echo off
"C:\Program Files\qemu\qemu-system-aarch64.exe" -M virt -cpu cortex-a72 -m 1G -bios "C:\Program Files\qemu\share\edk2-aarch64-code.fd" -device ramfb -device qemu-xhci -device usb-kbd -device usb-tablet -drive "if=none,id=esp,format=raw,file=%~dp0kcore-uefi-0.2.0-aarch64.img" -device virtio-blk-pci,drive=esp -device ich9-ahci,id=ahci -drive "if=none,id=disk0,format=raw,file=%~dp0kcore-disk.img" -device ide-hd,drive=disk0,bus=ahci.0 -netdev user,id=n0 -device e1000,netdev=n0 -serial stdio
"@ | Set-Content -Encoding Ascii (Join-Path $root 'dist\boot-arm64-win.cmd')

    Write-Host "Built dist\kcore-arm64.elf + dist\BOOTAA64.EFI + dist\kcore-uefi-0.2.0-aarch64.img + dist\boot-macos-arm64.sh"
} finally {
    Pop-Location
}
