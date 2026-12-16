#!/usr/bin/env python3
"""
kpkg-gen.py: Scans /mnt/gdrive/kpkg/pkgs (or --pkgs-dir), reads meta.json,
and generates:
  - <out>/index.txt          (plain-text index for kcore `kpkg update`)
  - <out>/api/packages.json  (JSON manifest)
  - <out>/index.html         (pkg.krumpy.xyz package browser UI)
  - <out>/<pkg>/index.html   (pkg.krumpy.xyz/<pkg> package detail pages)
"""
import argparse
import datetime
import hashlib
import html
import json
import os
from pathlib import Path

BASE_CSS = """
:root {
  --bg: #0b0e14;
  --panel: #131924;
  --panel-hi: #1a2232;
  --border: #243047;
  --text: #e6edf3;
  --muted: #8b9bb4;
  --accent: #38bdf8;
  --accent2: #818cf8;
  --ok: #34d399;
  --mono: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
}
* { box-sizing: border-box; }
body {
  margin: 0;
  background: radial-gradient(1200px 600px at 20% -10%, #172033 0%, var(--bg) 60%);
  color: var(--text);
  font-family: Inter, system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
  line-height: 1.55;
  min-height: 100vh;
}
a { color: var(--accent); text-decoration: none; }
a:hover { text-decoration: underline; }
.wrap { max-width: 980px; margin: 0 auto; padding: 36px 20px 64px; }
header {
  display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between;
  gap: 16px; padding-bottom: 24px; border-bottom: 1px solid var(--border);
}
.brand { display: flex; align-items: center; gap: 14px; }
.logo {
  width: 42px; height: 42px; border-radius: 10px;
  background: linear-gradient(135deg, var(--accent), var(--accent2));
  color: #071019; font-weight: 800; font-family: var(--mono); font-size: 20px;
  display: grid; place-items: center; box-shadow: 0 6px 20px rgba(56,189,248,.25);
}
h1 { margin: 0; font-size: 24px; letter-spacing: -0.02em; }
.sub { margin: 2px 0 0; color: var(--muted); font-size: 14px; }
.nav { display: flex; gap: 14px; font-size: 14px; }
.nav a { color: var(--muted); }
.nav a:hover { color: var(--text); }
.quickstart {
  margin: 24px 0; padding: 16px 18px; border-radius: 12px;
  background: var(--panel); border: 1px solid var(--border);
}
.quickstart-title { font-size: 12px; text-transform: uppercase; letter-spacing: .08em; color: var(--muted); margin-bottom: 8px; }
pre.cmd {
  margin: 0; padding: 12px 14px; border-radius: 8px;
  background: #080b10; border: 1px solid #1d2638;
  font-family: var(--mono); font-size: 13px; color: #dbeafe; overflow-x: auto;
}
.search-row { display: flex; gap: 12px; margin: 24px 0 18px; }
input.search {
  flex: 1; padding: 11px 14px; border-radius: 10px;
  background: var(--panel); border: 1px solid var(--border);
  color: var(--text); font-size: 14px; outline: none;
}
input.search:focus { border-color: var(--accent); }
.stats { display: flex; align-items: center; gap: 10px; color: var(--muted); font-size: 13px; }
.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(290px, 1fr)); gap: 14px; }
.card {
  display: flex; flex-direction: column; justify-content: space-between;
  padding: 18px; border-radius: 12px;
  background: var(--panel); border: 1px solid var(--border);
  transition: border-color .15s, transform .15s, background .15s;
}
.card:hover { border-color: var(--accent); background: var(--panel-hi); transform: translateY(-2px); text-decoration: none; }
.card-top { display: flex; align-items: baseline; justify-content: space-between; gap: 10px; }
.pkg-name { font-family: var(--mono); font-size: 18px; font-weight: 700; color: var(--text); }
.badge {
  font-family: var(--mono); font-size: 11px; padding: 2px 8px; border-radius: 999px;
  background: rgba(56,189,248,.12); color: var(--accent); border: 1px solid rgba(56,189,248,.3);
}
.badge.ksrc { background: rgba(52,211,153,.12); color: var(--ok); border-color: rgba(52,211,153,.3); }
.desc { margin: 8px 0 14px; color: var(--muted); font-size: 14px; }
.meta { display: flex; justify-content: space-between; font-family: var(--mono); font-size: 12px; color: var(--muted); }
.detail-card {
  margin-top: 24px; padding: 24px; border-radius: 14px;
  background: var(--panel); border: 1px solid var(--border);
}
.kv { display: grid; grid-template-columns: 140px 1fr; gap: 10px 16px; margin: 18px 0; font-size: 14px; }
.kv dt { color: var(--muted); }
.kv dd { margin: 0; font-family: var(--mono); word-break: break-all; }
.btn-row { display: flex; flex-wrap: wrap; gap: 10px; margin-top: 20px; }
.btn {
  display: inline-flex; align-items: center; gap: 8px;
  padding: 10px 16px; border-radius: 9px; font-weight: 600; font-size: 14px;
  background: linear-gradient(135deg, var(--accent), var(--accent2)); color: #071019;
}
.btn:hover { text-decoration: none; opacity: .92; }
.btn.sec { background: #1a2232; color: var(--text); border: 1px solid var(--border); }
footer { margin-top: 48px; padding-top: 18px; border-top: 1px solid var(--border); color: var(--muted); font-size: 13px; display: flex; justify-content: space-between; flex-wrap: wrap; gap: 10px; }
"""


def fmt_size(n: int) -> str:
    if n < 1024:
        return f"{n} B"
    if n < 1024 * 1024:
        return f"{n / 1024:.1f} KiB"
    return f"{n / (1024 * 1024):.2f} MiB"


def scan_packages(pkgs_dir: Path, meta_path: Path):
    meta = {}
    if meta_path.is_file():
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
    pkgs = []
    for p in sorted(pkgs_dir.iterdir()):
        if not p.is_file() or p.name.startswith("."):
            continue
        data = p.read_bytes()
        is_elf = len(data) >= 4 and data[:4] == b"\x7fELF"
        kind = "ELF64" if is_elf else "K-SRC"
        sha256 = hashlib.sha256(data).hexdigest()
        m = meta.get(p.name, {})
        pkgs.append({
            "name": p.name,
            "version": m.get("version", "0.1.0"),
            "kind": kind,
            "arch": "x86_64",
            "size": len(data),
            "size_human": fmt_size(len(data)),
            "sha256": sha256,
            "summary": m.get("summary", f"{kind} package for kcore"),
            "description": m.get("description", f"Installable {kind} package for kcore."),
            "author": m.get("author", "Krumpy1337"),
            "repo": m.get("repo", "https://github.com/Krumpy1337/kbin"),
            "source": m.get("source", ""),
            "install_path": f"/bin/{p.name}" if is_elf else p.name,
            "download_url": f"/pkgs/{p.name}",
            "updated": datetime.datetime.fromtimestamp(p.stat().st_mtime, datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        })
    return pkgs


def render_index_html(pkgs, updated: str) -> str:
    cards = []
    for p in pkgs:
        bcls = "badge" if p["kind"] == "ELF64" else "badge ksrc"
        cards.append(
            f'<a class="card" href="/{html.escape(p["name"])}" data-name="{html.escape(p["name"].lower())}" data-desc="{html.escape(p["summary"].lower())}">'
            f'<div><div class="card-top"><span class="pkg-name">{html.escape(p["name"])}</span>'
            f'<span class="{bcls}">{html.escape(p["kind"])}</span></div>'
            f'<p class="desc">{html.escape(p["summary"])}</p></div>'
            f'<div class="meta"><span>v{html.escape(p["version"])} · {p["arch"]}</span><span>{html.escape(p["size_human"])}</span></div>'
            f'</a>'
        )
    total_bytes = sum(p["size"] for p in pkgs)
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>kpkg — kcore Package Registry</title>
<style>{BASE_CSS}</style>
</head>
<body>
<div class="wrap">
  <header>
    <div class="brand">
      <div class="logo">k</div>
      <div>
        <h1>pkg.krumpy.xyz</h1>
        <p class="sub">Official kcore x86_64 package repository</p>
      </div>
    </div>
    <nav class="nav">
      <a href="/index.txt">index.txt</a>
      <a href="/api/packages.json">packages.json</a>
      <a href="https://github.com/Krumpy1337/KrumpyOS">kcore</a>
      <a href="https://github.com/Krumpy1337/kbin">kbin</a>
      <a href="https://github.com/Krumpy1337/k">k</a>
    </nav>
  </header>

  <section class="quickstart">
    <div class="quickstart-title">Install inside kcore</div>
    <pre class="cmd">kpkg repo pkg.krumpy.xyz
kpkg update
kpkg list
kpkg install kfetch
exec /bin/kfetch</pre>
  </section>

  <div class="search-row">
    <input id="q" class="search" type="search" placeholder="Filter packages by name or description..." autocomplete="off">
    <div class="stats"><span id="count">{len(pkgs)}</span> packages · {fmt_size(total_bytes)}</div>
  </div>

  <div id="grid" class="grid">
    {"".join(cards)}
  </div>

  <footer>
    <span>Hosted on kpkg-server · backed by Google Drive storage</span>
    <span>Updated {updated}</span>
  </footer>
</div>
<script>
const q = document.getElementById('q');
const cards = [...document.querySelectorAll('.card')];
const count = document.getElementById('count');
q.addEventListener('input', () => {{
  const v = q.value.trim().toLowerCase();
  let shown = 0;
  for (const c of cards) {{
    const ok = !v || c.dataset.name.includes(v) || c.dataset.desc.includes(v);
    c.style.display = ok ? '' : 'none';
    if (ok) shown++;
  }}
  count.textContent = shown;
}});
</script>
</body>
</html>
"""


def render_pkg_html(p) -> str:
    bcls = "badge" if p["kind"] == "ELF64" else "badge ksrc"
    run_cmd = f"exec {p['install_path']}" if p["kind"] == "ELF64" else f"k run {p['install_path']}"
    src_row = f'<dt>Source</dt><dd><a href="{html.escape(p["repo"])}/blob/main/{html.escape(p["source"])}">{html.escape(p["source"])}</a></dd>' if p["source"] else ""
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(p["name"])} — pkg.krumpy.xyz</title>
<style>{BASE_CSS}</style>
</head>
<body>
<div class="wrap">
  <header>
    <div class="brand">
      <a href="/" class="logo" style="text-decoration:none">k</a>
      <div>
        <h1>{html.escape(p["name"])} <span class="{bcls}" style="vertical-align:middle;margin-left:8px">{html.escape(p["kind"])}</span></h1>
        <p class="sub">{html.escape(p["summary"])}</p>
      </div>
    </div>
    <nav class="nav">
      <a href="/">&larr; All packages</a>
      <a href="/index.txt">index.txt</a>
    </nav>
  </header>

  <div class="detail-card">
    <p style="margin-top:0">{html.escape(p["description"])}</p>

    <div class="quickstart-title" style="margin-top:20px">Install &amp; Run in kcore</div>
    <pre class="cmd">kpkg install {html.escape(p["name"])}
{html.escape(run_cmd)}</pre>

    <dl class="kv">
      <dt>Version</dt><dd>{html.escape(p["version"])}</dd>
      <dt>Architecture</dt><dd>{html.escape(p["arch"])}</dd>
      <dt>Format</dt><dd>{html.escape(p["kind"])}</dd>
      <dt>Install Path</dt><dd>{html.escape(p["install_path"])}</dd>
      <dt>Size</dt><dd>{html.escape(p["size_human"])} ({p["size"]} bytes)</dd>
      <dt>SHA-256</dt><dd>{html.escape(p["sha256"])}</dd>
      <dt>Updated</dt><dd>{html.escape(p["updated"])}</dd>
      <dt>Author</dt><dd>{html.escape(p["author"])}</dd>
      {src_row}
    </dl>

    <div class="btn-row">
      <a class="btn" href="{html.escape(p["download_url"])}" download>Download {html.escape(p["name"])} ({html.escape(p["size_human"])})</a>
      <a class="btn sec" href="{html.escape(p["repo"])}">View Repository</a>
    </div>
  </div>

  <footer>
    <span>pkg.krumpy.xyz/{html.escape(p["name"])}</span>
    <span>kcore x86_64 package registry</span>
  </footer>
</div>
</body>
</html>
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pkgs-dir", default="/mnt/gdrive/kpkg/pkgs")
    ap.add_argument("--meta", default="/mnt/gdrive/kpkg/meta.json")
    ap.add_argument("--out-dir", default="/srv/kpkg-web")
    args = ap.parse_args()

    pkgs_dir = Path(args.pkgs_dir)
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "api").mkdir(parents=True, exist_ok=True)

    pkgs = scan_packages(pkgs_dir, Path(args.meta))
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")

    # 1. Plain-text index.txt for kcore `kpkg update`
    idx_lines = [
        f'{p["name"].ljust(8)} {p["kind"].ljust(6)} {p["summary"]} [{p["size"]} B]'
        for p in pkgs
    ]
    (out_dir / "index.txt").write_text("\n".join(idx_lines) + "\n", encoding="utf-8")

    # 2. JSON manifest
    (out_dir / "api" / "packages.json").write_text(
        json.dumps({"updated": now, "packages": pkgs}, indent=2) + "\n",
        encoding="utf-8",
    )

    # 3. Main website index.html
    (out_dir / "index.html").write_text(render_index_html(pkgs, now), encoding="utf-8")

    # 4. Individual pkg.krumpy.xyz/<pkg> info pages
    for p in pkgs:
        pdir = out_dir / p["name"]
        pdir.mkdir(parents=True, exist_ok=True)
        (pdir / "index.html").write_text(render_pkg_html(p), encoding="utf-8")

    print(f"kpkg-gen: generated site for {len(pkgs)} packages in {out_dir}")


if __name__ == "__main__":
    main()
