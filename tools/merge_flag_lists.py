"""Resolve the playtest-flag merge conflicts after `git merge origin/main` (BD-1360).

Almost every feature PR adds one flag to the same lists, so two PRs in flight always conflict in the same few
files. Run this after a merge that stopped with conflicts:

    python tools/merge_flag_lists.py                 # every conflicted file in KNOWN_FILES
    python tools/merge_flag_lists.py path [path...]  # exactly these files
    python tools/merge_flag_lists.py --dry-run       # show what it would do, write nothing
    python tools/merge_flag_lists.py --stage         # also `git add` files that came out fully resolved

Per conflict block (main = the second section, `=======` ... `>>>>>>>`, as after `git merge origin/main`;
use --main-side first if your markers are the other way round):
  * one-line quoted flag list on both sides ("A", "B", ...): main's line plus the branch's extra flags, main's order;
  * `self.assertEqual(len(changed), N)  # +Flag (BD-n), ...`: main's line, N plus the branch's new "+Flag (BD-n)" notes,
    new notes at the front of the comment;
  * every other block where both sides are whole, self-contained lines (Rule(, _flag_off(, tuples, require lines, YAML
    verify lines, JSON entries, dict entries, Config flag blocks): both kept, main's first (JSON commas fixed);
  * anything else (same key edited on both sides, a half-open bracket, an empty side, diff3 base text...): the markers
    stay in the file, the block is listed, exit code 1. It never guesses.
Afterwards: no conflict markers left, JSON parses, .py files compile, and tools/release_profiles.py imports (this
catches broken calls such as _flag_off with three arguments).
Line endings are kept byte for byte; untouched lines are never rewritten.
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

KNOWN_FILES = [
    "src/shared/Config.luau",
    "tools/release_playtest.py",
    "tools/release_profiles.py",
    "tests/test_rehearsal.py",
    "tests/test_release.py",
    "src/server/Bootstrap.server.luau",
    ".github/workflows/build-generated-place.yml",
    "tools/ci_shard_times.json",
    "tools/verify_streaming_teleports.py",
]

MARK_START = "<<<<<<<"
MARK_BASE = "|||||||"
MARK_MID = "======="
MARK_END = ">>>>>>>"

TOKEN = re.compile(r'"\w+"')
# optional `NAME = (` prefix, quoted flags, optional closers/comma
FLAG_LINE = re.compile(
    r'^(?P<prefix>\s*(?:[\w.]+\s*=\s*[\(\[\{]\s*)?)'
    r'(?P<body>"\w+"(?:\s*,\s*"\w+")*)'
    r'(?P<tail>\s*,?\s*[\)\]\}]*\s*)$'
)
COUNT_LINE = re.compile(
    r'^(?P<pre>\s*self\.assertEqual\(len\(\w+\), )(?P<n>\d+)\)(?P<gap>\s*#\s*)?(?P<note>.*)$'
)
NOTE = re.compile(r'\+\w+ \(BD-\d+\)')
KEY_QUOTED = re.compile(r'''^\s*(?:[\w.]+\()?\(?\s*["']([^"']+)["']''')
KEY_ASSIGN = re.compile(r'^\s*(?:local\s+)?(\w+)\s*=[^=]')
KEY_REQUIRE = re.compile(r'require\([\w.]*?(\w+)\)')
TRIVIAL = re.compile(r'^[\s\)\]\}\(\[\{,;]*$|^\s*end[\s,;\)]*$')


class Unresolvable(Exception):
    pass


@dataclass
class Block:
    first: list[str]
    base: list[str] | None
    second: list[str]
    raw: list[str]
    line_no: int


@dataclass
class FileReport:
    path: str
    resolved: list[str] = field(default_factory=list)
    left: list[str] = field(default_factory=list)
    problems: list[str] = field(default_factory=list)
    changed: bool = False
    text: str | None = None


def split_eol(line: str) -> tuple[str, str]:
    if line.endswith("\r\n"):
        return line[:-2], "\r\n"
    if line.endswith("\n"):
        return line[:-1], "\n"
    return line, ""


def split_lines(text: str) -> list[str]:
    return re.findall(r"[^\n]*\n|[^\n]+", text)


def parse(lines: list[str]) -> list[object]:
    """Segments: plain line (str) or Block. Raises Unresolvable on broken marker structure."""
    out: list[object] = []
    i = 0
    while i < len(lines):
        line = lines[i]
        if line.startswith(MARK_START):
            start = i
            first: list[str] = []
            base: list[str] | None = None
            second: list[str] = []
            state = "first"
            j = i + 1
            while j < len(lines):
                l = lines[j]
                if l.startswith(MARK_START):
                    raise Unresolvable(f"nested conflict marker at line {j + 1}")
                if state == "first" and l.startswith(MARK_BASE):
                    state, base = "base", []
                elif state in ("first", "base") and split_eol(l)[0] == MARK_MID:
                    state = "second"
                elif state == "second" and l.startswith(MARK_END):
                    break
                else:
                    {"first": first, "base": base, "second": second}[state].append(l)  # type: ignore[union-attr]
                j += 1
            else:
                raise Unresolvable(f"conflict opened at line {start + 1} never closed")
            out.append(Block(first, base, second, lines[start:j + 1], start + 1))
            i = j + 1
        else:
            out.append(line)
            i += 1
    return out


# ---------------------------------------------------------------- classification helpers
def _strip_code(line: str, ext: str) -> tuple[str, bool]:
    """Line without strings and comments; second value False when a string never closes."""
    comment = {".luau": "--", ".lua": "--", ".json": None}.get(ext, "#")
    out, quote, k = [], None, 0
    while k < len(line):
        c = line[k]
        if quote:
            if c == "\\":
                k += 1
            elif c == quote:
                quote = None
        elif comment and line.startswith(comment, k):
            break
        elif c in "\"'":
            quote = c
        else:
            out.append(c)
        k += 1
    return "".join(out), quote is None


def self_contained(lines: list[str], ext: str) -> bool:
    depth = 0
    pairs = {")": "(", "]": "[", "}": "{"}
    stack: list[str] = []
    for raw in lines:
        code, closed = _strip_code(split_eol(raw)[0], ext)
        if not closed:
            return False
        for c in code:
            if c in "([{":
                stack.append(c)
            elif c in pairs:
                if not stack or stack.pop() != pairs[c]:
                    return False
        depth = len(stack)
    return depth == 0


def key_of(line: str) -> str | None:
    s = split_eol(line)[0]
    if not s.strip() or TRIVIAL.match(s) or s.strip().startswith(("--", "#")):
        return None
    m = KEY_ASSIGN.match(s)
    if m:
        return m.group(1)
    m = KEY_QUOTED.match(s)
    if m:
        return m.group(1)
    m = KEY_REQUIRE.search(s)
    if m:
        return m.group(1)
    return s.strip()


def flag_parts(line: str):
    body, eol = split_eol(line)
    m = FLAG_LINE.match(body)
    if not m:
        return None
    return m.group("prefix"), TOKEN.findall(m.group("body")), m.group("body"), m.group("tail"), eol


def merge_flag_list(main: str, branch: str, base: str | None) -> str:
    pm, pb = flag_parts(main), flag_parts(branch)
    assert pm and pb
    if pm[0] != pb[0] or pm[3] != pb[3]:
        raise Unresolvable("flag lists differ in prefix or line ending punctuation")
    base_tokens = set(flag_parts(base)[1]) if base and flag_parts(base) else set()
    extra = [t for t in pb[1] if t not in pm[1] and t not in base_tokens]
    if len(set(extra)) != len(extra):
        raise Unresolvable("duplicate flag in the branch list")
    if not extra:
        return main
    body = pm[2] + "".join(", " + t for t in extra)
    return pm[0] + body + pm[3] + pm[4]


def merge_count_line(main: str, branch: str, base: str | None) -> str:
    mm = COUNT_LINE.match(split_eol(main)[0])
    mb = COUNT_LINE.match(split_eol(branch)[0])
    assert mm and mb
    eol = split_eol(main)[1]
    if mm.group("pre") != mb.group("pre"):
        raise Unresolvable("count lines differ in code before the number")
    notes_m = NOTE.findall(mm.group("note"))
    notes_b = NOTE.findall(mb.group("note"))
    new = [n for n in notes_b if n not in notes_m]
    if base is not None:
        mbase = COUNT_LINE.match(split_eol(base)[0])
        if mbase:
            new = [n for n in new if n not in NOTE.findall(mbase.group("note"))]
            if int(mb.group("n")) - int(mbase.group("n")) != len(new):
                raise Unresolvable("branch count change does not match its new +Flag notes")
    if not new:
        if mm.group("n") != mb.group("n") and base is None:
            raise Unresolvable("counts differ but the branch has no new +Flag note")
        return main

    def residue(note: str) -> set[str]:
        return {p.strip() for p in NOTE.sub("", note).split(",") if p.strip()}

    allowed = residue(mm.group("note"))
    if base is not None:
        mbase = COUNT_LINE.match(split_eol(base)[0])
        allowed |= residue(mbase.group("note")) if mbase else set()
    if not residue(mb.group("note")) <= allowed:
        raise Unresolvable("branch changed comment text other than +Flag notes")
    count = int(mm.group("n")) + len(new)
    gap = mm.group("gap") or "  # "
    note = ", ".join(new) + (", " + mm.group("note") if mm.group("note") else "")
    return f"{mm.group('pre')}{count}){gap}{note}{eol}"


def classify(block: Block, main_first: bool, ext: str) -> tuple[str, list[str]]:
    main, branch = (block.first, block.second) if main_first else (block.second, block.first)
    base = block.base
    if not any(l.strip() for l in main) or not any(l.strip() for l in branch):
        raise Unresolvable("one side is empty (a delete against an add)")
    if main == branch:
        return "identical sides", list(main)
    single = len(main) == 1 and len(branch) == 1
    base1 = base[0] if base is not None and len(base) == 1 else None
    if single and COUNT_LINE.match(split_eol(main[0])[0]) and COUNT_LINE.match(split_eol(branch[0])[0]):
        return "count line", [merge_count_line(main[0], branch[0], base1)]
    if single:
        fm, fb = flag_parts(main[0]), flag_parts(branch[0])
        if fm and fb and (len(fm[1]) > 1 or len(fb[1]) > 1):
            return "flag list", [merge_flag_list(main[0], branch[0], base1)]
    # independent whole lines
    if base is not None and any(l.strip() for l in base):
        raise Unresolvable("both sides changed lines that exist in the base")
    for side in (main, branch):
        if not self_contained(side, ext):
            raise Unresolvable("a side has an open bracket or string (not whole lines)")
        for l in side:
            fp = flag_parts(l)
            if fp and len(fp[1]) > 1:
                raise Unresolvable("a flag-list line next to other lines")
            if COUNT_LINE.match(split_eol(l)[0]):
                raise Unresolvable("a count line next to other lines")
    keys_m = {k for k in map(key_of, main) if k}
    clash = sorted(k for k in map(key_of, branch) if k and k in keys_m)
    if clash:
        raise Unresolvable(f"same entry edited on both sides: {clash[0][:60]}")
    merged = list(main) + list(branch)
    merged = _fix_eols(merged, block)
    if ext == ".json":
        merged = _fix_json_commas(merged, main, branch)
    return "both kept, main first", merged


def _fix_eols(merged: list[str], block: Block) -> list[str]:
    eol = next((split_eol(l)[1] for l in block.raw if split_eol(l)[1]), "\n")
    return [l if split_eol(l)[1] or i == len(merged) - 1 else l + eol for i, l in enumerate(merged)]


def _fix_json_commas(merged: list[str], main: list[str], branch: list[str]) -> list[str]:
    def has_comma(l: str) -> bool:
        return split_eol(l)[0].rstrip().endswith(",")

    last = [l for l in main if l.strip()][-1], [l for l in branch if l.strip()][-1]
    if has_comma(last[0]) != has_comma(last[1]):
        raise Unresolvable("JSON entries disagree about a trailing comma")
    want_last = has_comma(last[0])
    idx = [i for i, l in enumerate(merged) if l.strip()]
    out = list(merged)
    for n, i in enumerate(idx):
        body, eol = split_eol(out[i])
        stripped = body.rstrip()
        if n == len(idx) - 1:
            if want_last and not stripped.endswith(","):
                body = stripped + "," + body[len(stripped):]
        elif not stripped.endswith(","):
            body = stripped + "," + body[len(stripped):]
        out[i] = body + eol
    return out


# ---------------------------------------------------------------- file level
def resolve_text(text: str, path: str, main_first: bool = False) -> FileReport:
    rep = FileReport(path)
    ext = Path(path).suffix.lower()
    try:
        segments = parse(split_lines(text))
    except Unresolvable as exc:
        rep.left.append(str(exc))
        return rep
    out: list[str] = []
    for seg in segments:
        if isinstance(seg, str):
            out.append(seg)
            continue
        try:
            kind, lines = classify(seg, main_first, ext)
        except Unresolvable as exc:
            out.extend(seg.raw)
            rep.left.append(f"line {seg.line_no}: {exc}")
            continue
        out.extend(lines)
        rep.resolved.append(f"line {seg.line_no}: {kind}")
    rep.text = "".join(out)
    rep.changed = bool(rep.resolved)
    return rep


def has_markers(text: str) -> bool:
    return any(l.startswith(MARK_START) or l.startswith(MARK_END) for l in split_lines(text))


def validate(root: Path, reports: list[FileReport]) -> list[str]:
    problems: list[str] = []
    for rep in reports:
        if rep.text is None or rep.left:
            continue
        if has_markers(rep.text):
            problems.append(f"{rep.path}: conflict markers still present")
        if rep.path.endswith(".json"):
            try:
                json.loads(rep.text)
            except ValueError as exc:
                problems.append(f"{rep.path}: JSON does not parse: {exc}")
        if rep.path.endswith(".py"):
            try:
                compile(rep.text, rep.path, "exec")
            except SyntaxError as exc:
                problems.append(f"{rep.path}: does not compile: {exc}")
    rp = root / "tools" / "release_profiles.py"
    pending = {r.path for r in reports if r.left}
    if rp.exists() and "tools/release_profiles.py" not in pending:
        proc = subprocess.run(
            [sys.executable, "-c", "import sys; sys.path.insert(0, 'tools'); import release_profiles"],
            cwd=root, capture_output=True, text=True, timeout=120,
        )
        if proc.returncode != 0:
            tail = (proc.stderr.strip().splitlines() or ["?"])[-1]
            problems.append(f"import release_profiles failed: {tail}")
    return problems


def git_conflicted(root: Path) -> list[str]:
    proc = subprocess.run(
        ["git", "diff", "--name-only", "--diff-filter=U"], cwd=root, capture_output=True, text=True, timeout=60
    )
    return [l.strip().replace("\\", "/") for l in proc.stdout.splitlines() if l.strip()]


def run(root: Path, paths: list[str] | None, dry_run: bool, stage: bool, main_first: bool, out=print) -> int:
    others: list[str] = []
    if paths:
        targets = paths
    else:
        conflicted = git_conflicted(root)
        targets = [p for p in conflicted if p in KNOWN_FILES]
        others = [p for p in conflicted if p not in KNOWN_FILES]
        if not conflicted:
            out("no conflicted files (git diff --diff-filter=U is empty)")
    reports: list[FileReport] = []
    for rel in targets:
        path = root / rel
        try:
            text = path.read_bytes().decode("utf-8")
        except (OSError, UnicodeDecodeError) as exc:
            r = FileReport(rel)
            r.left.append(f"cannot read as UTF-8: {exc}")
            reports.append(r)
            continue
        if not has_markers(text):
            r = FileReport(rel)
            r.text = text
            reports.append(r)
            out(f"{rel}: no conflict markers, skipped")
            continue
        reports.append(resolve_text(text, rel, main_first))
    for r in reports:
        for item in r.resolved:
            out(f"{r.path}: {'would resolve' if dry_run else 'resolved'} {item}")
        for item in r.left:
            out(f"{r.path}: LEFT {item}")
    for rel in others:
        out(f"{rel}: conflicted but not in the known list; resolve by hand")
    problems: list[str] = []
    if not dry_run:
        for r in reports:
            if r.changed and r.text is not None:
                (root / r.path).write_bytes(r.text.encode("utf-8"))
        problems = validate(root, reports)
        for p in problems:
            out(f"CHECK FAILED {p}")
        if stage and not problems:
            for r in reports:
                if r.changed and not r.left:
                    subprocess.run(["git", "add", r.path], cwd=root, timeout=60)
                    out(f"{r.path}: staged")
    n_ok = sum(len(r.resolved) for r in reports)
    n_left = sum(len(r.left) for r in reports)
    out(f"summary: {n_ok} block(s) {'would be ' if dry_run else ''}resolved, {n_left} left, {len(others)} other file(s)")
    return 0 if not (n_left or others or problems) else 1


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("files", nargs="*", help="files to resolve (default: conflicted files from the known list)")
    ap.add_argument("--root", default=str(Path(__file__).resolve().parents[1]), help="the checkout to work in")
    ap.add_argument("--dry-run", action="store_true", help="print what would happen, write nothing")
    ap.add_argument("--stage", action="store_true", help="git add files that came out fully resolved and valid")
    ap.add_argument("--main-side", choices=("second", "first"), default="second",
                    help="which marker section is origin/main (default second, as after `git merge origin/main`)")
    args = ap.parse_args(argv)
    return run(Path(args.root), args.files or None, args.dry_run, args.stage, args.main_side == "first")


if __name__ == "__main__":
    raise SystemExit(main())
