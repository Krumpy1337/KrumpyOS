$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$k = "$env:LOCALAPPDATA\Programs\K\bin\k.exe"
$qemu = 'C:\Program Files\qemu\qemu-system-x86_64.exe'

$srcs = Get-Content (Join-Path $PSScriptRoot 'kernel-srcs.txt')

Push-Location $root
try {
    New-Item -ItemType Directory -Force -Path target | Out-Null
    $disk = 'target\disk.img'
    if (-not (Test-Path $disk)) {
        [System.IO.File]::WriteAllBytes((Join-Path $root $disk), (New-Object byte[] 1048576))
        Write-Host "Created 1 MiB disk image: $disk"
    }

    & $k lint @srcs
    if ($LASTEXITCODE -ne 0) { throw 'k lint failed' }

    & $k build @srcs -o target\kcore.elf x86_64-krumpyos
    if ($LASTEXITCODE -ne 0) { throw 'k build failed' }
    Write-Host "Built target\kcore.elf ($((Get-Item target\kcore.elf).Length) bytes)"

    & $qemu -kernel target\kcore.elf -drive "file=$disk,format=raw,if=ide" -netdev user,id=n0 -device virtio-net-pci,netdev=n0 -serial stdio -no-reboot -device isa-debug-exit,iobase=0xf4,iosize=0x04
} finally {
    Pop-Location
}
