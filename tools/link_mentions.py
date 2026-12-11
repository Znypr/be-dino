"""Turn plain-text mentions in the docs into real markdown links, so the Obsidian graph shows the relations.

Obsidian draws a line only for a link. The docs say "BD-226", "docs/72" and "doc 72" as plain text, so most notes
(about 960 board rows included) were isolated dots in the graph. This script rewrites those mentions as standard
markdown links (the kind tools/verify_doc_links.py already checks):

  BD-226 / BD-0226   -> [BD-226](kanban/rows/BD-0226.md)   only when that row file exists
  docs/72, doc 72,   -> [docs/72](72-name.md)              only when exactly one docs/NN-*.md file starts with that number
  docs/72-name.md

Scope: docs/**/*.md except docs/evidence/, docs/catalog/ (generated) and docs/.obsidian/, plus AGENTS.md.
Paths: inside docs/kanban/rows/ a link is written relative to docs/ (the rows are rendered into docs/07-kanban.md, like
the rows' existing links); everywhere else relative to the linking file.

Never touched: code fences, `inline code`, text already inside a link, URLs and <...>, headings, YAML frontmatter, tool-written blocks (<!-- name:begin --> ... <!-- name:end -->), the
first table cell of a row file (tools/kanban.py parses it), the bold title at the start of a row's text cell (docs/191),
a note's mention of itself. Only the FIRST mention per file and target is linked, and a file that already links to a
target gets no extra link to it, so a second run changes nothing.

  python tools/link_mentions.py            # rewrite (run it before a PR: links your new mentions)
  python tools/link_mentions.py --check    # exit 1 if a run would change anything (changes nothing)
  python tools/link_mentions.py --orphans  # count notes with no incoming link, offline (evidence excluded)
"""
from __future__ import annotations

import argparse
import posixpath
import re
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
ROWS_DIR = "docs/kanban/rows"
SKIP_PREFIXES = ("docs/evidence/", "docs/catalog/", "docs/.obsidian/")
EXTRA_FILES = ("AGENTS.md",)

FENCE = re.compile(r"^\s*(`{3,}|~{3,})")
HEADING = re.compile(r"^\s{0,3}#{1,6}(\s|$)")
ROW_PREFIX = re.compile(r"^(\|[^|]*\|[^|]*\|[^|]*\|)(\s*\*\*.*?\*\*)?")
ROW_LINE = re.compile(r"^\|\s*BD-\d+\s*\|")
ANY_MD_LINK = re.compile(r"(?<!!)\[[^\]\n]*\]\(<?([^)\s>]+)>?(?:\s+\"[^\"]*\")?\)")
GENERATED = re.compile(r"<!--\s*([\w-]+):(?:begin|start)\s*-->")
INLINE_CODE =re.compile(r"`+[^`\n]*?`+")

SCAN = re.compile(
    r"""
    (?P<prot>
        `+[^`\n]*?`+                      # inline code
      | !?\[[^\]\n]*\]\([^)\n]*\)         # markdown link or image
      | !?\[\[[^\]\n]*\]\]                # wiki link
      | (?:https?|file)://[^\s)>\]]+      # web address
      | <[^>\n]+>                         # autolink or html tag
    )
  | (?<![\w/\[.-])BD-(?P<bd>\d{1,5})(?![\w-]|\.\d)
  | (?<![\w/\[.-])(?P<docword>docs/|[Dd]ocs?[ ])(?P<doc>\d{1,3})
        (?:-(?P<slug>[A-Za-z0-9][A-Za-z0-9-]*)(?:\.md)?)?(?![\w/]|\.\w)
    """,
    re.X,
)


def md_files(root: Path) -> list[str]:
    """Repo-relative posix paths of the notes in scope for linking (sorted)."""
    out = []
    docs = root / "docs"
    if docs.is_dir():
        for p in docs.rglob("*.md"):
            rel = p.relative_to(root).as_posix()
            if not rel.startswith(SKIP_PREFIXES):
                out.append(rel)
    for extra in EXTRA_FILES:
        if (root / extra).is_file():
            out.append(extra)
    return sorted(out)


def doc_numbers(files: list[str]) -> dict[int, list[str]]:
    """int(NN) -> the top-level docs/NN-*.md files that start with it (a link is made only when there is exactly one)."""
    nums: dict[int, list[str]] = {}
    for f in files:
        m = re.match(r"^docs/(\d+)-[^/]*\.md$", f)
        if m:
            nums.setdefault(int(m.group(1)), []).append(f)
    return nums


def base_dir(path: str) -> str:
    """Folder a link in this file is written from (board rows: docs/, see verify_doc_links.py)."""
    if path.startswith(ROWS_DIR + "/"):
        return "docs"
    return posixpath.dirname(path) or "."


def resolve(path: str, target: str) -> str:
    target = unquote(target.split("#", 1)[0].split("?", 1)[0])
    return posixpath.normpath(posixpath.join(base_dir(path), target)) if target else ""


def code_free_lines(text: str):
    """Yield (index, line) for lines outside code fences and frontmatter."""
    lines = text.split("\n")
    i = 0
    if lines and lines[0].strip() == "---":
        j = 1
        while j < len(lines) and lines[j].strip() != "---":
            j += 1
        if j < len(lines):
            i = j + 1
    fence = None
    generated = None  # name of a tool-written block <!-- name:begin --> ... <!-- name:end -->: a checker compares it byte for byte
    while i < len(lines):
        line = lines[i]
        if generated:
            if re.search(r"<!--\s*%s:end\s*-->" % re.escape(generated), line):
                generated = None
            i += 1
            continue
        gm = GENERATED.search(line)
        if gm and fence is None:
            generated = gm.group(1)
            i += 1
            continue
        m = FENCE.match(line)
        if m:
            marker = m.group(1)
            if fence is None:
                fence = marker[0]
            elif marker[0] == fence and line.strip().startswith(marker[0] * 3):
                fence = None
            i += 1
            continue
        if fence is None:
            yield i, line
        i += 1


def link_text(path: str, text: str, rows: set[str], docs: dict[int, list[str]], stats: dict | None = None) -> str:
    """Return the text of one note with first mentions linked."""
    is_row = path.startswith(ROWS_DIR + "/")
    own_bd = None
    if is_row:
        m = re.match(r"^\|\s*BD-(\d+)\s*\|", text)
        own_bd = int(m.group(1)) if m else None
    base = base_dir(path)
    seen: set[str] = set()
    lines = text.split("\n")
    work = list(code_free_lines(text))
    for _, line in work:  # targets this note already links to count as done
        for m in ANY_MD_LINK.finditer(INLINE_CODE.sub("", line)):
            seen.add(resolve(path, m.group(1)))

    def make_link(label: str, target: str) -> str:
        seen.add(target)
        return "[%s](%s)" % (label, posixpath.relpath(target, base))

    def repl(m: re.Match) -> str:
        if m.group("prot"):
            return m.group(0)
        if m.group("bd"):
            n = int(m.group("bd"))
            target = "%s/BD-%04d.md" % (ROWS_DIR, n)
            if target not in rows or target == path or (own_bd is not None and n == own_bd) or target in seen:
                return m.group(0)
            if stats is not None:
                stats.setdefault("bd", set()).add(n)
                stats["bd_links"] = stats.get("bd_links", 0) + 1
            return make_link(m.group(0), target)
        num = int(m.group("doc"))
        if m.group("docword") != "docs/" and len(m.group("doc")) < 2:
            return m.group(0)  # "doc 3" may be a count; only "doc 03" / "doc 72" / "docs/3" are doc numbers
        cands = docs.get(num, [])
        if len(cands) != 1:
            return m.group(0)
        target = cands[0]
        slug = m.group("slug")
        if slug and not posixpath.basename(target).startswith("%s-%s" % (m.group("doc"), slug)) \
                and not posixpath.basename(target).startswith("%02d-%s" % (num, slug)):
            return m.group(0)  # a stale name: do not guess
        if target == path or target in seen:
            return m.group(0)
        if stats is not None:
            stats.setdefault("doc", set()).add(num)
            stats["doc_links"] = stats.get("doc_links", 0) + 1
        return make_link(m.group(0), target)

    for i, line in work:
        if HEADING.match(line):
            continue
        head = ""
        body = line
        if is_row:
            if not ROW_LINE.match(line):
                continue
            pm = ROW_PREFIX.match(line)
            if not pm:
                continue
            head = pm.group(0)  # id, status, priority cells and the bold title stay as they are
            body = line[len(head):]
        lines[i] = head + SCAN.sub(repl, body)
    return "\n".join(lines)


def run(root: Path, write: bool, stats: dict | None = None) -> list[str]:
    """Link every file under root; return the changed paths."""
    files = md_files(root)
    rows = {f for f in files if f.startswith(ROWS_DIR + "/")}
    docs = doc_numbers(files)
    changed = []
    for f in files:
        p = root / f
        try:
            raw = p.read_bytes().decode("utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        new = link_text(f, raw, rows, docs, stats)
        if new != raw:
            changed.append(f)
            if write:
                p.write_bytes(new.encode("utf-8"))
    return changed


def orphans(root: Path) -> tuple[int, int, int]:
    """(orphans without evidence, notes without evidence, orphans counting evidence too).
    A note is an orphan when no other note in docs/ links to it (markdown links as verify_doc_links resolves them,
    wiki links by file name)."""
    docs = root / "docs"
    all_md = sorted(p.relative_to(root).as_posix() for p in docs.rglob("*.md") if ".obsidian" not in p.parts)
    by_name: dict[str, list[str]] = {}
    for f in all_md:
        by_name.setdefault(posixpath.basename(f)[:-3].lower(), []).append(f)
    existing = set(all_md)
    linked: set[str] = set()
    for f in all_md:
        try:
            text = (root / f).read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        for _, line in code_free_lines(text):
            line = INLINE_CODE.sub("", line)
            for m in ANY_MD_LINK.finditer(line):
                t = m.group(1)
                if re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*:", t) or t.startswith("#"):
                    continue
                r = resolve(f, t)
                if r != f and r in existing:
                    linked.add(r)
            for m in re.finditer(r"\[\[([^\]\n|#]*)(?:#[^\]\n|]*)?(?:\|[^\]\n]*)?\]\]", line):
                name = m.group(1).strip().split("/")[-1].lower()
                name = name[:-3] if name.endswith(".md") else name
                for r in by_name.get(name, []):
                    if r != f:
                        linked.add(r)
    notes = [f for f in all_md if not f.startswith("docs/evidence/")]
    return (sum(1 for f in notes if f not in linked), len(notes), sum(1 for f in all_md if f not in linked))


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--check", action="store_true", help="exit 1 if a run would change anything; write nothing")
    ap.add_argument("--orphans", action="store_true", help="count notes with no incoming link (offline) and exit")
    ap.add_argument("--root", default=str(ROOT), help="repo root (default: this checkout)")
    a = ap.parse_args(argv)
    root = Path(a.root)
    if a.orphans:
        o, n, o_all = orphans(root)
        print("orphans (evidence excluded): %d of %d notes; counting evidence too: %d" % (o, n, o_all))
        return 0
    stats: dict = {}
    changed = run(root, write=not a.check, stats=stats)
    summary = "%d file(s) %s, %d BD link(s) (%d ids), %d doc link(s) (%d docs)" % (
        len(changed), "would change" if a.check else "changed", stats.get("bd_links", 0), len(stats.get("bd", ())),
        stats.get("doc_links", 0), len(stats.get("doc", ())))
    print(summary)
    if a.check and changed:
        print("run `python tools/link_mentions.py` to link them; first: " + ", ".join(changed[:5]))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
