#!/usr/bin/env python3
import argparse
import datetime
import hashlib
import html
import json
from pathlib import Path

BASE_CSS = """
* { box-sizing: border-box; }
body {
  margin: 0;
  padding: 24px 14px 48px;
  background: #9fb6d1;
  color: #141414;
  font-family: "Helvetica Neue", Helvetica, Arial, sans-serif;
  font-size: 13px;
  line-height: 1.45;
}
a { color: #114488; text-decoration: none; }
a:hover { text-decoration: underline; }
.win {
  max-width: 860px;
  margin: 0 auto;
  background: #eae6e2;
  border: 1px solid #111;
  box-shadow: 4px 4px 0 #4a5a70;
}
.titlebar {
  background: #222;
  color: #fff;
  padding: 5px 8px;
  font-weight: bold;
  font-size: 12px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  border-bottom: 1px solid #111;
}
.tb-left { display: flex; align-items: center; gap: 8px; }
.wbtn {
  display: inline-block;
  width: 13px;
  height: 13px;
  background: #c8c4c0;
  border: 1px solid #111;
  box-shadow: inset 1px 1px 0 #fff, inset -1px -1px 0 #666360;
}
.menubar {
  background: #d8d4d0;
  border-bottom: 1px solid #8a8682;
  padding: 4px 10px;
  display: flex;
  flex-wrap: wrap;
  gap: 14px;
  font-size: 12px;
}
.menubar a { color: #141414; font-weight: bold; }
.menubar a:hover { color: #114488; }
.body { padding: 14px 16px 18px; }
.box {
  background: #fff;
  border: 1px solid #666360;
  box-shadow: inset 1px 1px 0 #999;
  padding: 10px 12px;
  margin-bottom: 14px;
}
pre.cmd {
  margin: 0;
  background: #141414;
  color: #e6e6e6;
  padding: 10px 12px;
  border: 1px solid #111;
  font-family: "Courier New", Courier, monospace;
  font-size: 12px;
  overflow-x: auto;
}
.toolbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  margin: 12px 0;
}
input.search {
  flex: 1;
  min-width: 200px;
  padding: 5px 8px;
  background: #fff;
  border: 1px solid #444;
  box-shadow: inset 1px 1px 0 #aaa;
  font-family: inherit;
  font-size: 13px;
  color: #141414;
  outline: none;
}
table.pkgs {
  width: 100%;
  border-collapse: collapse;
  background: #fff;
  border: 1px solid #111;
  font-size: 12px;
}
table.pkgs th {
  text-align: left;
  background: #d8d4d0;
  border-bottom: 1px solid #111;
  border-right: 1px solid #8a8682;
  padding: 5px 8px;
  font-weight: bold;
}
table.pkgs td {
  padding: 6px 8px;
  border-bottom: 1px solid #ccc8c4;
  border-right: 1px solid #ddd9d5;
  vertical-align: top;
}
table.pkgs tr:hover td { background: #f2eef4; }
.mono { font-family: "Courier New", Courier, monospace; }
.btn {
  display: inline-block;
  padding: 5px 12px;
  background: #d4c4cc;
  color: #141414;
  border: 1px solid #111;
  box-shadow: inset 1px 1px 0 #fff, inset -1px -1px 0 #666360;
  font-weight: bold;
  font-size: 12px;
}
.btn:hover { background: #dfd0d8; text-decoration: none; }
.btn.sec { background: #d8d4d0; }
.kv {
  display: grid;
  grid-template-columns: 120px 1fr;
  gap: 6px 12px;
  margin: 12px 0;
  font-size: 12px;
}
.kv dt { font-weight: bold; color: #333; }
.kv dd { margin: 0; font-family: "Courier New", Courier, monospace; word-break: break-all; }
.status {
  background: #d8d4d0;
  border-top: 1px solid #8a8682;
  padding: 4px 10px;
  font-size: 11px;
  color: #333;
  display: flex;
  justify-content: space-between;
}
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
            "version": m.get("version", "0.2.0"),
            "kind": kind,
            "arch": "x86_64",
            "size": len(data),
            "size_human": fmt_size(len(data)),
            "sha256": sha256,
            "summary": m.get("summary", f"{kind} package for kOS"),
            "description": m.get("description", f"Installable {kind} package for kOS."),
            "author": m.get("author", "Krumpy1337"),
            "repo": m.get("repo", "https://github.com/Krumpy1337/kbin"),
            "source": m.get("source", ""),
            "install_path": f"/bin/{p.name}" if is_elf else p.name,
            "download_url": f"/pkgs/{p.name}",
            "updated": datetime.datetime.fromtimestamp(p.stat().st_mtime, datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        })
    return pkgs


def render_index_html(pkgs, updated: str) -> str:
    rows = []
    for p in pkgs:
        rows.append(
            f'<tr class="prow" data-name="{html.escape(p["name"].lower())}" data-desc="{html.escape(p["summary"].lower())}">'
            f'<td class="mono"><a href="/{html.escape(p["name"])}"><b>{html.escape(p["name"])}</b></a></td>'
            f'<td class="mono">{html.escape(p["kind"])}</td>'
            f'<td class="mono">{html.escape(p["version"])}</td>'
            f'<td class="mono">{html.escape(p["size_human"])}</td>'
            f'<td>{html.escape(p["summary"])}</td>'
            f'</tr>'
        )
    total_bytes = sum(p["size"] for p in pkgs)
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>pkg.krumpy.xyz - kOS Packages</title>
<style>{BASE_CSS}</style>
</head>
<body>
<div class="win">
  <div class="titlebar">
    <div class="tb-left"><span class="wbtn"></span><span>pkg.krumpy.xyz - kOS x86_64 Repository</span></div>
    <span class="wbtn"></span>
  </div>
  <div class="menubar">
    <a href="/">Packages</a>
    <a href="/index.txt">index.txt</a>
    <a href="/api/packages.json">packages.json</a>
    <a href="https://github.com/Krumpy1337/KrumpyOS">KrumpyOS</a>
    <a href="https://github.com/Krumpy1337/kbin">kbin</a>
    <a href="https://github.com/Krumpy1337/k">k</a>
  </div>
  <div class="body">
    <pre class="cmd">kpkg update
kpkg list
kpkg install kfetch
/bin/kfetch</pre>

    <div class="toolbar">
      <input id="q" class="search" type="search" placeholder="Filter packages..." autocomplete="off">
      <span class="mono"><span id="count">{len(pkgs)}</span> packages ({fmt_size(total_bytes)})</span>
    </div>

    <table class="pkgs">
      <thead>
        <tr><th>Package</th><th>Format</th><th>Version</th><th>Size</th><th>Description</th></tr>
      </thead>
      <tbody>
        {"".join(rows)}
      </tbody>
    </table>
  </div>
  <div class="status">
    <span>pkg.krumpy.xyz</span>
    <span>Updated {updated}</span>
  </div>
</div>
<script>
const q = document.getElementById('q');
const rows = [...document.querySelectorAll('.prow')];
const count = document.getElementById('count');
q.addEventListener('input', () => {{
  const v = q.value.trim().toLowerCase();
  let shown = 0;
  for (const r of rows) {{
    const ok = !v || r.dataset.name.includes(v) || r.dataset.desc.includes(v);
    r.style.display = ok ? '' : 'none';
    if (ok) shown++;
  }}
  count.textContent = shown;
}});
</script>
</body>
</html>
"""


def render_pkg_html(p) -> str:
    run_cmd = f"exec {p['install_path']}" if p["kind"] == "ELF64" else f"k run {p['install_path']}"
    src_row = f'<dt>Source</dt><dd><a href="{html.escape(p["repo"])}/blob/main/{html.escape(p["source"])}">{html.escape(p["source"])}</a></dd>' if p["source"] else ""
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(p["name"])} - pkg.krumpy.xyz</title>
<style>{BASE_CSS}</style>
</head>
<body>
<div class="win">
  <div class="titlebar">
    <div class="tb-left"><span class="wbtn"></span><span>{html.escape(p["name"])} ({html.escape(p["kind"])})</span></div>
    <span class="wbtn"></span>
  </div>
  <div class="menubar">
    <a href="/">&lt; Back</a>
    <a href="/index.txt">index.txt</a>
    <a href="{html.escape(p["download_url"])}" download>Download</a>
  </div>
  <div class="body">
    <div class="box">
      <p style="margin:0 0 10px">{html.escape(p["description"])}</p>
      <pre class="cmd">kpkg install {html.escape(p["name"])}
{html.escape(run_cmd)}</pre>
      <dl class="kv">
        <dt>Version</dt><dd>{html.escape(p["version"])}</dd>
        <dt>Arch</dt><dd>{html.escape(p["arch"])}</dd>
        <dt>Format</dt><dd>{html.escape(p["kind"])}</dd>
        <dt>Install Path</dt><dd>{html.escape(p["install_path"])}</dd>
        <dt>Size</dt><dd>{html.escape(p["size_human"])} ({p["size"]} bytes)</dd>
        <dt>SHA-256</dt><dd>{html.escape(p["sha256"])}</dd>
        <dt>Updated</dt><dd>{html.escape(p["updated"])}</dd>
        {src_row}
      </dl>
      <a class="btn" href="{html.escape(p["download_url"])}" download>Download {html.escape(p["name"])}</a>
      <a class="btn sec" href="{html.escape(p["repo"])}">Repository</a>
    </div>
  </div>
  <div class="status">
    <span>pkg.krumpy.xyz/{html.escape(p["name"])}</span>
    <span>kOS x86_64</span>
  </div>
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

    idx_lines = [
        f'{p["name"].ljust(8)} {p["kind"].ljust(6)} {p["summary"]} [{p["size"]} B]'
        for p in pkgs
    ]
    (out_dir / "index.txt").write_text("\n".join(idx_lines) + "\n", encoding="utf-8")

    (out_dir / "api" / "packages.json").write_text(
        json.dumps({"updated": now, "packages": pkgs}, indent=2) + "\n",
        encoding="utf-8",
    )

    (out_dir / "index.html").write_text(render_index_html(pkgs, now), encoding="utf-8")

    for p in pkgs:
        pdir = out_dir / p["name"]
        pdir.mkdir(parents=True, exist_ok=True)
        (pdir / "index.html").write_text(render_pkg_html(p), encoding="utf-8")

    print(f"kpkg-gen: generated site for {len(pkgs)} packages in {out_dir}")


if __name__ == "__main__":
    main()
