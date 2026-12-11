"""Fail when a doc gains a NEW broken link (BD-1468, docs/160 s6 Obsidian vault).

The docs/ folder is an Obsidian vault; Obsidian's `unresolved` command lists broken links, but CI cannot run
Obsidian. This check does the same offline, against the files git tracks (so a picture that exists only on
one PC does not count):

  * markdown links  [text](relative/path.md#heading)   resolved from the linking file's folder
                                                       (board rows: from docs/, where 07-kanban renders them)
  * wiki links      [[note]] / [[note#heading|alias]]  resolved by file name anywhere in docs/ (like Obsidian)

Links inside code fences and `inline code` are ignored, as are web links, mailto: and pure #anchors.
Today's broken links are listed in tools/doc_links_baseline.json; only links NOT in that list fail.
Fixing an old link is welcome: run with --update to shrink the baseline (never to hide a new break).

  python tools/verify_doc_links.py            # check (CI)
  python tools/verify_doc_links.py --update   # rewrite the baseline after you FIXED links
  python tools/verify_doc_links.py --list     # print every broken link
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
BASELINE = ROOT / "tools" / "doc_links_baseline.json"
SCAN_PREFIXES = ("docs/",)
SCAN_EXTRA = ("AGENTS.md",)
SKIP_PREFIXES = ("docs/evidence/", "docs/.obsidian/")

MD_LINK = re.compile(r"(?<!!)\[[^\]\n]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)|!\[[^\]\n]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")
WIKI_LINK = re.compile(r"!?\[\[([^\]\n|#]*)(?:#[^\]\n|]*)?(?:\|[^\]\n]*)?\]\]")
FENCE = re.compile(r"^\s*(```|~~~)")
INLINE_CODE = re.compile(r"`[^`\n]*`")


def tracked_files() -> list[str]:
    out = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True)
    return [p for p in out.stdout.decode("utf-8").split("\0") if p]


def scanned(path: str) -> bool:
    if not path.endswith(".md"):
        return False
    if path in SCAN_EXTRA:
        return True
    return path.startswith(SCAN_PREFIXES) and not path.startswith(SKIP_PREFIXES)


def link_targets(text: str):
    in_fence = False
    for line in text.splitlines():
        if FENCE.match(line):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        line = INLINE_CODE.sub("", line)
        for m in MD_LINK.finditer(line):
            yield "md", (m.group(1) or m.group(2))
        for m in WIKI_LINK.finditer(line):
            yield "wiki", m.group(1).strip()


def broken_links(files: list[str]) -> list[str]:
    tracked = set(files)
    dirs = {str(Path(p).parent).replace("\\", "/") for p in files}
    by_name: set[str] = set()
    for p in files:
        if p.startswith("docs/"):
            name = Path(p).name
            by_name.add(name.lower())
            if name.lower().endswith(".md"):
                by_name.add(name[:-3].lower())
    out: set[str] = set()
    for src in files:
        if not scanned(src):
            continue
        try:
            text = (ROOT / src).read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        # Board rows are rendered into docs/07-kanban.md, so their links are written relative to docs/.
        base = Path("docs") if src.startswith("docs/kanban/rows/") else Path(src).parent
        for kind, raw in link_targets(text):
            if kind == "md":
                target = raw.strip("<>")
                if re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*:", target) or target.startswith("#") or not target:
                    continue
                target = unquote(target.split("#", 1)[0].split("?", 1)[0])
                if not target:
                    continue
                parts: list[str] = []
                for piece in (base / target).as_posix().split("/"):
                    if piece in ("", "."):
                        continue
                    if piece == "..":
                        if parts:
                            parts.pop()
                        continue
                    parts.append(piece)
                resolved = "/".join(parts)
                if resolved in tracked or resolved.rstrip("/") in dirs:
                    continue
                out.add(f"{src} -> {raw}")
            else:
                name = raw.split("/")[-1].lower()
                if not name or name in by_name or f"{name}.md" in by_name:
                    continue
                out.add(f"{src} -> [[{raw}]]")
    return sorted(out)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--update", action="store_true", help="rewrite the baseline with today's broken links")
    ap.add_argument("--list", action="store_true", help="print every broken link")
    args = ap.parse_args()

    broken = broken_links(tracked_files())
    if args.list:
        print("\n".join(broken))
    if args.update:
        BASELINE.write_text(json.dumps(broken, indent=1) + "\n", encoding="utf-8")
        print(f"baseline written: {len(broken)} broken link(s)")
        return 0
    known = set(json.loads(BASELINE.read_text(encoding="utf-8"))) if BASELINE.exists() else set()
    new = [b for b in broken if b not in known]
    fixed = len(known - set(broken))
    if new:
        print(f"FAIL: {len(new)} new broken doc link(s) (fix the link, or the file name it points to):")
        for b in new:
            print("  " + b)
        return 1
    note = f"; {fixed} old link(s) fixed, run --update to shrink the baseline" if fixed else ""
    print(f"OK: no new broken doc links ({len(broken)} known in the baseline{note})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
