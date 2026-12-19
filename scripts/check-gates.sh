#!/usr/bin/env sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

hits=$(grep -rn --include='*.k' 'ramfs_alloc_slot(' kernel tools tests 2>/dev/null | grep -v '^kernel/console/vfs\.k:' || true)
if [ -n "$hits" ]; then
    echo "error: ramfs_alloc_slot( is private to kernel/console/vfs.k; use vfs_open_create or vfs_mkdir:" >&2
    echo "$hits" >&2
    exit 1
fi
tmp="${TMPDIR:-/tmp}"
find kernel -name '*.k' | sort > "$tmp/kernel-srcs.disk"
sort scripts/kernel-srcs.txt > "$tmp/kernel-srcs.listed"
if ! diff "$tmp/kernel-srcs.listed" "$tmp/kernel-srcs.disk" >&2; then
    echo "error: scripts/kernel-srcs.txt must list every kernel/**/*.k file exactly once; build-image.ps1 and run-kcore.ps1 build from it" >&2
    exit 1
fi
echo "gates ok"
