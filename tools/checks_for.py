#!/usr/bin/env python3
"""List (and optionally run) every check CI will run for a set of changed files, flag variants included (docs/254 s6 item 4).

Why: local runs of "the verifier I touched" miss CI-only variants (2026-12-03: `verify_food_hosts --veg2` was caught only in CI).
CI lines are read from .github/workflows/build-generated-place.yml (the CI_LUAU_CHECKS block, via tools/ci_shard.py), so every
line of a script (each flag variant) is listed, in CI order, after the fast checks from CLAUDE.md.

    python tools/checks_for.py                       # changed files = origin/main...HEAD + uncommitted + untracked
    python tools/checks_for.py src/shared/BiomeRotation.luau tools/verify_food_hosts.py
    python tools/checks_for.py --run [FILES...]      # run them, print pass/fail with timings (exit 1 on any failure)

A Luau check is relevant when its own script changed, or its script source mentions a changed file (path, file name, or for
.luau/.py files the module name as a whole word). A changed .github/ file or tools/ci_shard.py makes every check relevant.
Luau paths: env LUAU_RUNNER, LUAU_COMPILE, LUAU_AST; unset ones print as <luau>, <luau-compile>, <luau-ast>. With --run, unset
ones fall back to ~/.cache/be-dino/luau-0.741 when it exists; commands that still lack a path are skipped (and counted).
"""
from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ci_shard  # noqa: E402

ROOT = ci_shard.ROOT
RUNNER_CI, COMPILE_CI, AST_CI = "/tmp/luau/luau", "/tmp/luau/luau-compile", "/tmp/luau/luau-ast"
SCRIPT_RE = re.compile(r"tools/[\w/]+\.py")
SKIP_STEMS = {"init", "main", "config", "init.client", "init.server"}  # too generic to match by name alone, path/name still match

# CLAUDE.md "Checks": fast, every change
FAST = [
    "python tools/verify_no_conflict_markers.py",
    "python tools/verify_doc_ids.py",
    "python tools/verify_kanban_rows.py",
    "python tools/verify_handbook.py",
    "python tools/lint_kid_text.py --baseline",
    "python tools/bind_artwork.py --check",
]
LUAU_SOURCES = "python tools/verify_sources.py --compiler {compile}"
PR_BUILD = ["python tools/build.py", "python tools/verify_release.py --profile default"]
KANBAN_MERGE = "python tools/verify_kanban_merge.py --base origin/main --head HEAD"


def git_lines(*args: str) -> list[str]:
    out = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True)
    return [l.strip().replace("\\", "/") for l in out.stdout.splitlines() if l.strip()] if out.returncode == 0 else []


def changed_files() -> list[str]:
    """origin/main...HEAD, plus uncommitted (staged or not) and untracked files; sorted, unique."""
    found = set(git_lines("diff", "--name-only", "origin/main...HEAD"))
    found.update(git_lines("diff", "--name-only", "HEAD"))
    found.update(git_lines("ls-files", "--others", "--exclude-standard"))
    return sorted(found)


def norm(path: str) -> str:
    p = path.replace("\\", "/")
    try:
        p = Path(p).resolve().relative_to(ROOT).as_posix() if Path(p).is_absolute() else p
    except ValueError:
        pass
    return p[2:] if p.startswith("./") else p


def luau_paths(for_run: bool) -> dict[str, str | None]:
    """CI path -> local path (None = placeholder)."""
    runner, comp, ast = (os.environ.get(k) for k in ("LUAU_RUNNER", "LUAU_COMPILE", "LUAU_AST"))
    if for_run:
        base = Path.home() / ".cache/be-dino/luau-0.741"
        exe = ".exe" if os.name == "nt" else ""
        runner = runner or (str(base / f"luau{exe}") if (base / f"luau{exe}").is_file() else None)
        comp = comp or (str(base / f"luau-compile{exe}") if (base / f"luau-compile{exe}").is_file() else None)
        ast = ast or (str(base / f"luau-ast{exe}") if (base / f"luau-ast{exe}").is_file() else None)
    fix = lambda v: v.replace("\\", "/") if v else v
    return {RUNNER_CI: fix(runner), COMPILE_CI: fix(comp), AST_CI: fix(ast)}


def localize(line: str, paths: dict[str, str | None]) -> tuple[str, bool]:
    """Swap the CI luau paths for local ones (longest first). Returns (command, complete); incomplete = a placeholder remains."""
    complete = True
    names = {RUNNER_CI: "<luau>", COMPILE_CI: "<luau-compile>", AST_CI: "<luau-ast>"}
    for ci in (COMPILE_CI, AST_CI, RUNNER_CI):
        if ci in line:
            local = paths.get(ci)
            if local is None:
                complete = False
            line = line.replace(ci, local or names[ci])
    return line, complete


def _source(script: str, cache: dict[str, str]) -> str:
    if script not in cache:
        p = ROOT / script
        cache[script] = p.read_text(encoding="utf-8", errors="replace") if p.is_file() else ""
    return cache[script]


def why(changed: list[str], line: str, cache: dict[str, str]) -> str | None:
    """Reason this CI line is relevant to the changed files, or None."""
    scripts = SCRIPT_RE.findall(line)
    for path in changed:
        if path in scripts:
            return f"{path} changed"
        name, stem = Path(path).name, Path(path).stem
        for script in scripts:
            src = _source(script, cache)
            if not src:
                continue
            if path in src:
                return f"{script} reads {path}"
            if name in src:
                return f"{script} mentions {name}"
            if path.endswith((".luau", ".py")) and stem.lower() not in SKIP_STEMS and len(stem) >= 4 \
                    and re.search(r"(?<![\w])%s(?![\w])" % re.escape(stem), src):
                return f"{script} uses module {stem}"
            parts = Path(path).parts
            if parts[0] in ("src", "tools"):  # "src/shared" is in nearly every verifier: too coarse, name/module matches decide
                continue
            for n in range(len(parts) - 1, 1, -1):  # folders two levels deep or more (docs/catalog, docs/evidence/...)
                folder = "/".join(parts[:n])
                if folder in src:
                    return f"{script} reads folder {folder}"
    return None


def select(changed: list[str], lines: list[str] | None = None) -> list[tuple[str, str]]:
    """(CI command, reason) for every relevant Luau-list line, in CI order. All lines when the workflow or sharder changed."""
    lines = ci_shard.check_lines() if lines is None else lines
    if any(p.startswith(".github/") or p == "tools/ci_shard.py" for p in changed):
        return [(l, "workflow or sharder changed: CI runs everything") for l in lines]
    cache: dict[str, str] = {}
    out = []
    for line in lines:
        reason = why(changed, line, cache)
        if reason:
            out.append((line, reason))
    return out


def plan(changed: list[str], lines: list[str] | None = None) -> list[tuple[str, str]]:
    """Full ordered plan: (command with CI luau paths, reason)."""
    items: list[tuple[str, str]] = [(c, "fast check (CLAUDE.md)") for c in FAST]
    if any(p.endswith(".luau") for p in changed):
        items.append((LUAU_SOURCES.format(compile=COMPILE_CI), "Luau source changed"))
    if any(p.startswith("docs/kanban/") for p in changed):
        items.append((KANBAN_MERGE, "kanban rows changed (after committing)"))
    items += select(changed, lines)
    if any(p.startswith(("src/", "resources/", "assets/", "default.project.json")) for p in changed):
        items += [(c, "before a PR (CLAUDE.md)") for c in PR_BUILD]
    seen, out = set(), []
    for cmd, reason in items:
        if cmd not in seen:
            seen.add(cmd)
            out.append((cmd, reason))
    return out


def run_plan(items: list[tuple[str, str]], paths: dict[str, str | None], timeout: int) -> int:
    failed, skipped, start = [], [], time.time()
    for i, (cmd, _) in enumerate(items, 1):
        local, complete = localize(cmd, paths)
        if not complete:
            skipped.append(cmd)
            print(f"[{i}/{len(items)}]  skip (set LUAU_RUNNER / LUAU_COMPILE / LUAU_AST): {cmd}", flush=True)
            continue
        t0 = time.time()
        try:
            # bash like CI when present (needed for the `if command -v` line); else the platform shell (plain commands)
            argv = ["bash", "-c", local] if shutil.which("bash") else local
            res = subprocess.run(argv, shell=isinstance(argv, str), cwd=ROOT, capture_output=True, text=True, timeout=timeout)
            ok, tail = res.returncode == 0, (res.stdout + res.stderr).strip().splitlines()[-6:]
        except subprocess.TimeoutExpired:
            ok, tail = False, [f"TIMEOUT after {timeout} s"]
        print(f"[{i}/{len(items)}] {time.time() - t0:5.1f}s {'ok  ' if ok else 'FAIL'} {local}", flush=True)
        if not ok:
            failed.append(local)
            for t in tail:
                print("      " + t[:240], flush=True)
    ran = len(items) - len(skipped)
    print(f"{ran - len(failed)}/{ran} passed, {len(skipped)} skipped, {time.time() - start:.0f} s total", flush=True)
    for cmd in failed:
        print("FAILED:", cmd, flush=True)
    return 1 if failed else 0


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("files", nargs="*", help="changed files (default: git diff origin/main...HEAD + uncommitted + untracked)")
    ap.add_argument("--run", action="store_true", help="run the commands and print pass/fail with timings")
    ap.add_argument("--timeout", type=int, default=300, help="seconds per command with --run")
    a = ap.parse_args(argv)
    changed = [norm(f) for f in a.files] if a.files else changed_files()
    if not changed:
        print("# no changed files found (pass files as arguments)")
    items = plan(changed)
    if a.run:
        return run_plan(items, luau_paths(True), a.timeout)
    paths = luau_paths(False)
    print(f"# {len(changed)} changed file(s), {len(items)} checks CI will run for them")
    for cmd, reason in items:
        print(f"{localize(cmd, paths)[0]}   # {reason}")
    if any(v is None for v in paths.values()):
        print("# <luau>, <luau-compile>, <luau-ast>: set LUAU_RUNNER / LUAU_COMPILE / LUAU_AST (or use --run, which finds the pinned 0.741)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
