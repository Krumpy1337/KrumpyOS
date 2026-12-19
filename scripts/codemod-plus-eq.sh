#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: scripts/codemod-plus-eq.sh [--dry-run | --apply]

Rewrites precedence-safe self-assignments (`x = x <op> y` for +, -, *, |, &)
into compound assignments (`x <op>= y`) across kernel/**/*.k.

Modes:
  --dry-run   Default. Print rewrite counts and unified diff without modifying files.
  --apply     Build kcore.elf before and after rewriting, run k lint, and fail
              (restoring all original files) unless kcore.elf is byte-identical (cmp).
  -h, --help  Show this help message.
EOF
}

mode="dry-run"
for arg in "$@"; do
    case "$arg" in
        --dry-run|-n) mode="dry-run" ;;
        --apply)      mode="apply" ;;
        -h|--help)    usage; exit 0 ;;
        *)
            echo "error: unknown argument '$arg'" >&2
            usage >&2
            exit 2
            ;;
    esac
done

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
k_bin="${K_BIN:-$root/target/k}"

# Collect all kernel/**/*.k files in deterministic order:
# start with the canonical order in scripts/kernel-srcs.txt (if present),
# then append any additional kernel/**/*.k files on disk.
collect_kernel_srcs() {
    python3 - "$root" <<'PY'
import glob, os, re, sys

root = sys.argv[1]
ordered = []
seen = set()

lst = os.path.join(root, "scripts", "kernel-srcs.txt")
if os.path.isfile(lst):
    with open(lst, "r", encoding="utf-8") as fh:
        for rel in fh.read().split():
            full = os.path.join(root, rel)
            if os.path.isfile(full) and rel not in seen:
                ordered.append(rel)
                seen.add(rel)

for full in sorted(glob.glob(os.path.join(root, "kernel", "**", "*.k"), recursive=True)):
    rel = os.path.relpath(full, root).replace(os.sep, "/")
    if rel not in seen:
        ordered.append(rel)
        seen.add(rel)

for rel in ordered:
    print(rel)
PY
}

run_codemod_py() {
    local action="$1"
    python3 - "$root" "$action" <<'PY'
import difflib, glob, os, re, sys

root = sys.argv[1]
action = sys.argv[2]

PREC = {
    "*": 5, "/": 5, "%": 5,
    "+": 4, "-": 4,
    "<<": 3, ">>": 3,
    "<": 2, ">": 2, "<=": 2, ">=": 2,
    "==": 1, "!=": 1,
    "&": 0, "^": -1, "|": -2,
    "&&": -3, "||": -4,
}

STMT_RE = re.compile(
    r"(^|[;{}])(\s*)([A-Za-z_][A-Za-z0-9_]*(?:\[[^\]]+\])?)\s*=\s*\3\s*([+\-*|&])\s*([^;{}]+);"
)

def split_comment(line):
    in_str = False
    for i in range(len(line) - 1):
        ch = line[i]
        if ch == '"' and (i == 0 or line[i - 1] != "\\"):
            in_str = not in_str
        elif not in_str and line[i:i + 2] == "//":
            return line[:i], line[i:]
    return line, ""

def in_string_literal(prefix):
    in_str = False
    for i, ch in enumerate(prefix):
        if ch == '"' and (i == 0 or prefix[i - 1] != "\\"):
            in_str = not in_str
    return in_str

def top_level_ops(expr):
    ops = []
    depth = 0
    in_str = False
    i = 0
    while i < len(expr):
        ch = expr[i]
        if ch == '"' and (i == 0 or expr[i - 1] != "\\"):
            in_str = not in_str
        elif not in_str:
            if ch in "([":
                depth += 1
            elif ch in ")]":
                depth -= 1
            elif depth == 0:
                two = expr[i:i + 2]
                if two in ("<<", ">>", "==", "!=", "<=", ">=", "&&", "||"):
                    ops.append(two)
                    i += 2
                    continue
                if ch in "+-*/%&|^<>=":
                    if not (ch in "+-~!" and expr[:i].strip() == ""):
                        ops.append(ch)
        i += 1
    return ops

def is_precedence_safe(op, rhs):
    op_prec = PREC[op]
    for other in top_level_ops(rhs):
        if PREC.get(other, -99) <= op_prec:
            return False
    return True

def rewrite_text(text):
    out_lines = []
    counts = {"+": 0, "-": 0, "*": 0, "|": 0, "&": 0}
    for line in text.splitlines(True):
        code, comment = split_comment(line)

        def repl(m):
            if in_string_literal(code[:m.start()]):
                return m.group(0)
            sep, ws, lhs, op, rhs = m.group(1), m.group(2), m.group(3), m.group(4), m.group(5)
            rhs_s = rhs.strip()
            if op in ("|", "&") and rhs_s.startswith(op):
                return m.group(0)
            if not is_precedence_safe(op, rhs_s):
                return m.group(0)
            counts[op] += 1
            return f"{sep}{ws}{lhs} {op}= {rhs_s};"

        new_code = code
        while True:
            updated = STMT_RE.sub(repl, new_code)
            if updated == new_code:
                break
            new_code = updated
        out_lines.append(new_code + comment)
    return "".join(out_lines), counts

files = sorted(glob.glob(os.path.join(root, "kernel", "**", "*.k"), recursive=True))
totals = {"+": 0, "-": 0, "*": 0, "|": 0, "&": 0}
changed_files = 0

for path in files:
    rel = os.path.relpath(path, root).replace(os.sep, "/")
    with open(path, "r", encoding="utf-8") as fh:
        orig = fh.read()
    updated, counts = rewrite_text(orig)
    file_total = sum(counts.values())
    if file_total == 0:
        continue
    changed_files += 1
    for k, v in counts.items():
        totals[k] += v
    if action == "dry-run":
        diff = difflib.unified_diff(
            orig.splitlines(True),
            updated.splitlines(True),
            fromfile=f"a/{rel}",
            tofile=f"b/{rel}",
        )
        sys.stdout.writelines(diff)
    elif action == "apply":
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(updated)

grand_total = sum(totals.values())
print(
    f"codemod ({action}): {grand_total} rewrites across {changed_files} files "
    f"(+=: {totals['+']}, -=: {totals['-']}, *=: {totals['*']}, |=: {totals['|']}, &=: {totals['&']})"
)
PY
}

if [ "$mode" = "dry-run" ]; then
    run_codemod_py "dry-run"
    exit 0
fi

# --apply mode: build before, back up, rewrite, lint, build after, cmp gate
if [ ! -x "$k_bin" ]; then
    echo "error: K compiler not found or not executable at $k_bin" >&2
    exit 1
fi

mapfile -t kernel_srcs < <(collect_kernel_srcs)
if [ "${#kernel_srcs[@]}" -eq 0 ]; then
    echo "error: no kernel/**/*.k files found" >&2
    exit 1
fi

tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/codemod-plus-eq.XXXXXX")
backup_dir="$tmp_dir/backup"
before_elf="$tmp_dir/kcore.before.elf"
after_elf="$tmp_dir/kcore.after.elf"
restored=0

restore_files() {
    if [ "$restored" -eq 0 ] && [ -d "$backup_dir/kernel" ]; then
        cp -a "$backup_dir/kernel/." "$root/kernel/"
        restored=1
        echo "codemod: restored original kernel/**/*.k files" >&2
    fi
}

cleanup() {
    rm -rf "$tmp_dir"
}

trap cleanup EXIT

echo "codemod: building baseline kcore.elf (${#kernel_srcs[@]} modules)..."
(cd "$root" && "$k_bin" build "${kernel_srcs[@]}" -o "$before_elf" x86_64-krumpyos)

mkdir -p "$backup_dir"
cp -a "$root/kernel" "$backup_dir/kernel"

if ! run_codemod_py "apply"; then
    restore_files
    exit 1
fi

echo "codemod: running k lint..."
if ! (cd "$root" && "$k_bin" lint "${kernel_srcs[@]}" >/dev/null); then
    echo "error: k lint failed after codemod" >&2
    restore_files
    exit 1
fi

echo "codemod: building post-codemod kcore.elf..."
if ! (cd "$root" && "$k_bin" build "${kernel_srcs[@]}" -o "$after_elf" x86_64-krumpyos); then
    echo "error: k build failed after codemod" >&2
    restore_files
    exit 1
fi

if ! cmp -s "$before_elf" "$after_elf"; then
    echo "error: kcore.elf is NOT byte-identical after codemod (cmp failed)" >&2
    cmp "$before_elf" "$after_elf" >&2 || true
    restore_files
    exit 1
fi

elf_bytes=$(wc -c < "$after_elf")
echo "codemod: PASS - kcore.elf is byte-identical ($elf_bytes bytes) and k lint passed"
