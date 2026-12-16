$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$k = "$env:LOCALAPPDATA\Programs\K\bin\k.exe"

$srcs = @(
    'kernel/limits.k',
    'kernel/console/serial.k',
    'kernel/console/vga.k',
    'kernel/console/kbd.k',
    'kernel/arch/idt.k',
    'kernel/mm/pmm.k',
    'kernel/mm/vmm.k',
    'kernel/arch/gdt.k',
    'kernel/drivers/ata.k',
    'kernel/drivers/pci.k',
    'kernel/drivers/virtio_net.k',
    'kernel/console/vfs.k',
    'kernel/fs/kfs.k',
    'kernel/net/net.k',
    'kernel/proc/proc.k',
    'kernel/proc/elf.k',
    'kernel/k/k_tok.k',
    'kernel/k/k_eval.k',
    'kernel/editor/ked.k',
    'kernel/shell/ksh_util.k',
    'kernel/shell/ksh_cmds.k',
    'kernel/shell/kfetch.k',
    'kernel/shell/kinstall.k',
    'kernel/shell/kpkg.k',
    'kernel/shell/ksh.k'
)

Push-Location $root
try {
    New-Item -ItemType Directory -Force -Path dist | Out-Null
    Write-Host '=== 1. NASA Power-of-10 Lint (22 modules) ==='
    & $k lint @srcs
    if ($LASTEXITCODE -ne 0) { throw 'k lint failed' }

    Write-Host '=== 2. Build standalone kcore.elf ==='
    & $k build @srcs -o dist\kcore.elf x86_64-krumpyos
    if ($LASTEXITCODE -ne 0) { throw 'k build failed' }

    $disk = Join-Path $root 'dist\kcore-disk.img'
    if (-not (Test-Path $disk)) {
        [System.IO.File]::WriteAllBytes($disk, (New-Object byte[] 4194304))
    }

    @"
@echo off
"C:\Program Files\qemu\qemu-system-x86_64.exe" -kernel "%~dp0kcore.elf" -drive "file=%~dp0kcore-disk.img,format=raw,if=ide" -netdev user,id=n0 -device virtio-net-pci,netdev=n0 -serial stdio -no-reboot -device isa-debug-exit,iobase=0xf4,iosize=0x04
"@ | Set-Content -Encoding Ascii (Join-Path $root 'dist\boot-kcore.cmd')

    Write-Host "Built dist\kcore.elf ($((Get-Item dist\kcore.elf).Length) bytes) + dist\kcore-disk.img (4 MiB) + dist\boot-kcore.cmd"
} finally {
    Pop-Location
}
