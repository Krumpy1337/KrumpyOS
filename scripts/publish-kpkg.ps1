$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$envFile = 'C:\Users\cjcot\Documents\k\.env'
$pw = (Select-String -Path $envFile -Pattern '^password=' | Select-Object -Last 1).Line.Split('=',2)[1].Trim()
$ask = Join-Path $env:TEMP 'ask_kpkg_pub.cmd'
[IO.File]::WriteAllText($ask, "@echo off`r`necho $pw`r`n")
$env:SSH_ASKPASS = $ask
$env:SSH_ASKPASS_REQUIRE = 'force'
$env:DISPLAY = '1'

try {
    Copy-Item (Join-Path $root 'dist\kcore.elf') (Join-Path $root 'tools\kpkg-server\pkgs\kcore.elf') -Force
    scp -o StrictHostKeyChecking=accept-new (Join-Path $root 'tools\kpkg-server\pkgs\*') kpkg@10.0.0.73:/mnt/gdrive/kpkg/pkgs/
    scp -o StrictHostKeyChecking=accept-new (Join-Path $root 'tools\kpkg-server\meta.json') kpkg@10.0.0.73:/mnt/gdrive/kpkg/meta.json
    scp -o StrictHostKeyChecking=accept-new (Join-Path $root 'tools\kpkg-server\kpkg-gen.py') kpkg@10.0.0.73:/tmp/kpkg-gen.py
    ssh -o StrictHostKeyChecking=accept-new kpkg@10.0.0.73 "printf '%s\n' '$pw' | sudo -S install -m 755 /tmp/kpkg-gen.py /usr/local/bin/kpkg-gen && rm -f /tmp/kpkg-gen.py && printf '%s\n' '$pw' | sudo -S /usr/local/bin/kpkg-gen && curl -s http://127.0.0.1/index.txt"
} finally {
    Remove-Item $ask -Force -ErrorAction SilentlyContinue
}
