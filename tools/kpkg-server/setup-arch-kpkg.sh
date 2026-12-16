#!/usr/bin/env bash
# Setup script for a blank Arch Linux VM hosting the kcore kpkg HTTP repository.
# Usage (as root on Arch): bash setup-arch-kpkg.sh
set -euo pipefail

REPO_DIR="/srv/kpkg"
mkdir -p "$REPO_DIR/pkgs"

echo "=== Installing nginx on Arch Linux ==="
pacman -Sy --noconfirm nginx

cat >/etc/nginx/nginx.conf <<'EOF'
worker_processes 1;
events { worker_connections 128; }
http {
    include mime.types;
    default_type application/octet-stream;
    sendfile on;
    server {
        listen 80 default_server;
        server_name _;
        root /srv/kpkg;
        autoindex on;
        location / {
            try_files $uri $uri/ =404;
        }
    }
}
EOF

# Copy any prebuilt packages alongside this script into /srv/kpkg
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -d "$SCRIPT_DIR/pkgs" ]; then
    cp -v "$SCRIPT_DIR/pkgs/"* "$REPO_DIR/pkgs/" 2>/dev/null || true
fi
if [ -f "$SCRIPT_DIR/index.txt" ]; then
    cp -v "$SCRIPT_DIR/index.txt" "$REPO_DIR/index.txt"
else
    cat >"$REPO_DIR/index.txt" <<'EOF'
kfetch   ELF64  system info tool (/bin/kfetch)
hello    ELF64  hello world binary (/bin/hello)
fib      ELF64  fibonacci benchmark (/bin/fib)
kcalc    ELF64  integer calculator (/bin/kcalc)
EOF
fi

systemctl enable --now nginx
IP="$(ip -4 addr show scope global | awk '/inet / {print $2}' | cut -d/ -f1 | head -n1)"
echo ""
echo "=== kpkg repository is LIVE ==="
echo "  URL:  http://${IP:-<arch-vm-ip>}/"
echo "  Root: $REPO_DIR"
echo ""
echo "Inside kcore run:"
echo "  kpkg repo ${IP:-<arch-vm-ip>}"
echo "  kpkg update"
echo "  kpkg list"
echo "  kpkg install kfetch"
echo "  exec /bin/kfetch"
