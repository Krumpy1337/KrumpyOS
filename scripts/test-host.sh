#!/usr/bin/env sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
k="$root/target/k"
out=$(mktemp -d "${TMPDIR:-/tmp}/krumpy-host-tests.XXXXXX")
trap 'rm -rf "$out"' EXIT
t="$root/tests"
h="$t/host"
s="$root/kernel/shell"
lim="$root/kernel/limits.k"
path="$root/kernel/fs/path.k"
vfs="$root/kernel/console/vfs.k"

"$k" build "$lim" "$root/kernel/console/pty.k" "$t/pty_test.k" -o "$out/pty_test"
"$out/pty_test"

"$k" build "$lim" "$path" "$t/path_test.k" -o "$out/path_test"
"$out/path_test"

"$k" build "$lim" "$t/vfs_stubs.k" "$path" "$vfs" "$root/kernel/fs/kfs.k" "$t/vfs_test.k" -o "$out/vfs_test"
"$out/vfs_test"

"$k" build "$lim" "$h/ksh_stubs.k" "$s/ksh_util.k" "$h/ksh_util_test.k" -o "$out/ksh_util_test"
"$out/ksh_util_test"

set -- "$lim" "$path" "$vfs" "$h/ksh_base_stubs.k" "$s/ksh_util.k" "$s/ksh_coreutils.k" "$s/ksh_apps.k"
"$k" build "$@" "$h/ksh_fs_stubs.k" "$h/ksh_fs_test.k" -o "$out/ksh_fs_test"
"$out/ksh_fs_test"
"$k" build "$@" "$h/ksh_exec_stubs.k" "$s/ksh.k" "$s/ksh_cmds.k" "$h/ksh_exec_test.k" -o "$out/ksh_exec_test"
"$out/ksh_exec_test"

echo "host tests ok"
