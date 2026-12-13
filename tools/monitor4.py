#!/usr/bin/env python3
"""Keep agent windows (Roblox Studio, Blender, the Edge window the browser tools drive) on the virtual monitor (docs/158, BD-1059).

Owner request 2026-10-18: "always open Studio, Blender and Edge on monitor 4, so I can edit my videos on the other screens."

  python tools/monitor4.py list                    # monitors and the windows this tool would care about (changes nothing)
  python tools/monitor4.py place                   # move matching windows that are NOT on the virtual monitor onto it
  python tools/monitor4.py place --dry-run         # say what it would move
  python tools/monitor4.py launch studio build/BeDino-Build020-playtest.rbxlx   # start Studio, place its new window, MAXIMISE it (default for studio)
  python tools/monitor4.py launch studio file.rbxlx --no-maximize               # keep the window size Studio chose (a small 500 x 465 viewport)
  python tools/monitor4.py place --maximize        # also maximise studio/blender windows already on the virtual monitor (BD-995)
  python tools/monitor4.py launch blender [file.blend]
  python tools/monitor4.py watch                   # keep placing new windows every few seconds until Ctrl+C

SAFETY RULES (memory: owner-place1-window, studio-focus):
  * Never touches a window whose title contains "Place1" (the owner's own Studio window), never minimises, never makes a window
    topmost, never closes anything, never takes focus (SWP_NOACTIVATE | SWP_NOZORDER).
  * Skips the window that has keyboard focus right now (the owner is using it) and any maximised/fullscreen window on another
    monitor unless --force-foreground is given.
  * Edge: the owner's own Edge windows are NOT moved. Only an Edge window whose title contains the marker given with
    --edge-title (default "Claude") is moved; `--edge-title "*"` moves every Edge window (use only when the owner says so),
    and a window started with `launch edge` is placed as well.
  * --maximize (BD-995, so layouts are checked at a real viewport): only windows classified studio or blender are maximised, and only
    after they were put on the virtual monitor (SW_SHOWNORMAL, SetWindowPos onto the monitor, then SW_MAXIMIZE). Place1 and every Edge
    window are never maximised. No topmost, no focus steal (SW_SHOWMAXIMIZED is used where possible: it does not activate).
  * Windows only (ctypes, no extra packages). Does nothing on other systems.
The virtual monitor is the display whose size is 1280 x 720 (override with --size 1920x1080 or --index N).
"""
from __future__ import annotations

import argparse
import ctypes
import os
import subprocess
import sys
import time
from ctypes import wintypes

PROTECTED_TITLES = ("Place1",)
SWP_NOZORDER = 0x0004
SWP_NOACTIVATE = 0x0010
SW_SHOWMAXIMIZED = 3
SW_SHOWNORMAL = 1
SW_SHOWNOACTIVATE = 4
MAXIMIZE_KINDS = ("studio", "blender")  # never "edge" (the owner's browser), never Place1 (classify returns None for it)
VIRTUAL_SIZE = (1280, 720)
STUDIO_EXE_GLOB = "C:/Users/{user}/AppData/Local/Roblox/Versions"


def is_protected(title: str) -> bool:
    return any(p.lower() in title.lower() for p in PROTECTED_TITLES)


def classify(title: str, exe: str, edge_title: str = "Claude") -> str | None:
    """Which kind of agent window is this? None = not ours (leave alone). Pure, tested."""
    low = exe.lower()
    if is_protected(title):
        return None
    if low.startswith("robloxstudiobeta"):
        return "studio"
    if low.startswith("blender"):
        return "blender"
    if low.startswith("msedge") and edge_title is not None and (edge_title == "*" or (edge_title and edge_title.lower() in title.lower())):
        return "edge"
    return None


def is_splash(title: str) -> bool:
    """Studio first shows a small splash window titled just "RobloxStudio"; the real window comes later (BD-995)."""
    return title.strip().lower() == "robloxstudio"


def is_launched_window(title: str, only: str | None) -> bool:
    """Pure, tested. `launch` passes only=<file name stem>: it then touches just the window it started (plus the Studio splash,
    which has no file name yet). 2026-12-14: launch maximised the owner's own review Studio (shop-test) onto monitor 4."""
    if not only:
        return True
    return is_splash(title) or only.lower() in title.lower()


def may_maximize(kind: str | None, title: str) -> bool:
    """Pure, tested: only studio/blender windows, never the owner's Place1."""
    return kind in MAXIMIZE_KINDS and not is_protected(title)


def is_maximised_on(mon: tuple, win: tuple) -> bool:
    """A maximised window's rect covers the monitor (it may extend a few pixels past it for the frame)."""
    return win[0] <= mon[0] + 16 and win[1] <= mon[1] + 16 and win[2] >= mon[2] - 16 and win[3] >= mon[3] - 100


def contains(outer: tuple, x: int, y: int) -> bool:
    return outer[0] <= x < outer[2] and outer[1] <= y < outer[3]


def target_rect(mon: tuple, win: tuple) -> tuple:
    """New (x, y, w, h) for a window on the monitor: keep its size if it fits, else fit to the monitor; centred in the work area."""
    mw, mh = mon[2] - mon[0], mon[3] - mon[1]
    w = min(win[2] - win[0], mw)
    h = min(win[3] - win[1], mh)
    if w < 400 or h < 300:  # a tiny window is made usable
        w, h = mw, mh
    return mon[0] + (mw - w) // 2, mon[1] + (mh - h) // 2, w, h


# ----------------------------------------------------------------------------------------------- Windows glue
def _windows():
    return ctypes.windll.user32, ctypes.windll.kernel32


def monitors() -> list[dict]:
    user32, _ = _windows()
    found: list[dict] = []
    MONITORENUMPROC = ctypes.WINFUNCTYPE(ctypes.c_int, wintypes.HMONITOR, wintypes.HDC, ctypes.POINTER(wintypes.RECT), wintypes.LPARAM)

    def cb(h, dc, rect, data):
        r = rect.contents
        found.append({"index": len(found) + 1, "rect": (r.left, r.top, r.right, r.bottom), "size": (r.right - r.left, r.bottom - r.top)})
        return 1

    user32.EnumDisplayMonitors(None, None, MONITORENUMPROC(cb), 0)
    return found


def pick_virtual(mons: list[dict], size=VIRTUAL_SIZE, index: int | None = None) -> dict | None:
    if index:
        return next((m for m in mons if m["index"] == index), None)
    hits = [m for m in mons if tuple(m["size"]) == tuple(size)]
    return hits[0] if hits else None


OFFSCREEN_GAP = 400


def offscreen_rect(mons: list[dict], size=VIRTUAL_SIZE) -> dict:
    """Pure, tested. A pretend monitor past the right edge of every real one (owner 2026-11-16: agent Studio 'on monitor 4, or hidden').
    Used only with --hidden when the virtual monitor is gone; a window there is on no screen. Never maximised (that would jump to a real one)."""
    right = max((m["rect"][2] for m in mons), default=0)
    top = min((m["rect"][1] for m in mons), default=0)
    x = right + OFFSCREEN_GAP
    return {"index": 0, "rect": (x, top, x + size[0], top + size[1]), "size": tuple(size), "offscreen": True}


def target_monitor(mons: list[dict], args) -> dict | None:
    """The virtual monitor if there is one; else, with --hidden, the off-screen rect; else None (STOP)."""
    virt = pick_virtual(mons, args.size, args.index)
    if virt or not getattr(args, "hidden", False):
        return virt
    return offscreen_rect(mons, args.size)


def exe_of(pid: int) -> str:
    _, k32 = _windows()
    h = k32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
    if not h:
        return ""
    try:
        buf = ctypes.create_unicode_buffer(1024)
        size = wintypes.DWORD(1024)
        if k32.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(size)):
            return os.path.basename(buf.value)
        return ""
    finally:
        k32.CloseHandle(h)


def top_windows(edge_title: str = "Claude") -> list[dict]:
    user32, _ = _windows()
    out: list[dict] = []
    fg = user32.GetForegroundWindow()
    WNDENUMPROC = ctypes.WINFUNCTYPE(ctypes.c_int, wintypes.HWND, wintypes.LPARAM)

    def cb(hwnd, data):
        if not user32.IsWindowVisible(hwnd) or user32.IsIconic(hwnd):
            return 1
        n = user32.GetWindowTextLengthW(hwnd)
        if n == 0:
            return 1
        buf = ctypes.create_unicode_buffer(n + 1)
        user32.GetWindowTextW(hwnd, buf, n + 1)
        pid = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        exe = exe_of(pid.value)
        kind = classify(buf.value, exe, edge_title)
        if not kind:
            return 1
        r = wintypes.RECT()
        user32.GetWindowRect(hwnd, ctypes.byref(r))
        out.append({"hwnd": hwnd, "title": buf.value, "exe": exe, "kind": kind, "rect": (r.left, r.top, r.right, r.bottom),
                    "foreground": hwnd == fg, "maximised": bool(user32.IsZoomed(hwnd))})
        return 1

    user32.EnumWindows(WNDENUMPROC(cb), 0)
    return out


def place(args) -> int:
    user32, _ = _windows()
    mons = monitors()
    virt = target_monitor(mons, args)
    if not virt:
        print("STOP: no %dx%d monitor found. Monitors: %s" % (args.size[0], args.size[1], [(m["index"], m["size"]) for m in mons]))
        return 2
    moved = 0
    maximised = 0
    want_max = getattr(args, "maximize", False) and not virt.get("offscreen")
    only = getattr(args, "only", None)
    for w in top_windows(args.edge_title):
        if not is_launched_window(w["title"], only):
            continue
        splash = is_splash(w["title"])  # owner 2026-11-16: the splash is moved too (it showed on the owner's screen); never maximised
        cx, cy = (w["rect"][0] + w["rect"][2]) // 2, (w["rect"][1] + w["rect"][3]) // 2
        on_virtual = contains(virt["rect"], cx, cy)
        do_max = want_max and not splash and may_maximize(w["kind"], w["title"]) and not (on_virtual and w["maximised"])
        if on_virtual and not do_max:
            continue
        # owner 2026-11-16 "stop putting them in my face": an agent Studio window (never Place1, classify() drops that one) is moved even
        # when it has focus - a freshly launched Studio grabs focus, and skipping it left it on the owner's screen
        if w["foreground"] and not args.force_foreground and w["kind"] != "studio":
            print("skip (has focus, owner may be using it): %s" % w["title"][:70])
            continue
        if not on_virtual:
            x, y, ww, hh = target_rect(virt["rect"], w["rect"])
            print("%s %s [%s] -> monitor %d at %d,%d %dx%d" % ("would move" if args.dry_run else "moving", w["kind"], w["title"][:60], virt["index"], x, y, ww, hh))
            if not args.dry_run:
                if w["maximised"]:
                    user32.ShowWindow(w["hwnd"], SW_SHOWNORMAL)  # a maximised window cannot be moved to another monitor
                user32.SetWindowPos(w["hwnd"], None, x, y, ww, hh, SWP_NOZORDER | SWP_NOACTIVATE)
                moved += 1
        if do_max:
            print("%s %s [%s] on monitor %d" % ("would maximise" if args.dry_run else "maximising", w["kind"], w["title"][:60], virt["index"]))
            if not args.dry_run:
                user32.ShowWindow(w["hwnd"], SW_SHOWMAXIMIZED)  # SW_SHOWMAXIMIZED = maximise without activating
                maximised += 1
    print("done: %d window(s) %s%s" % (moved, "would be moved" if args.dry_run else "moved",
                                      (", %d %s" % (maximised, "would be maximised" if args.dry_run else "maximised")) if want_max else ""))
    return 0


def list_cmd(args) -> int:
    mons = monitors()
    virt = pick_virtual(mons, args.size, args.index)
    for m in mons:
        print("monitor %d: %dx%d at %s%s" % (m["index"], m["size"][0], m["size"][1], m["rect"][:2], "   <- virtual (target)" if virt and m is virt else ""))
    for w in top_windows(args.edge_title):
        on = ""
        if virt:
            cx, cy = (w["rect"][0] + w["rect"][2]) // 2, (w["rect"][1] + w["rect"][3]) // 2
            on = "on virtual" if contains(virt["rect"], cx, cy) else "ELSEWHERE"
        print("  %-8s %-10s %s%s" % (w["kind"], on, w["title"][:70], "  (focus)" if w["foreground"] else ""))
    return 0


def find_studio_exe() -> str | None:
    root = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Roblox", "Versions")
    if not os.path.isdir(root):
        return None
    best = None
    for d in sorted(os.listdir(root)):
        p = os.path.join(root, d, "RobloxStudioBeta.exe")
        if os.path.isfile(p):
            best = p
    return best


def find_blender_exe() -> str | None:
    import glob, shutil
    return os.environ.get("BLENDER_EXE") or shutil.which("blender") or (sorted(glob.glob("C:/Program Files/Blender Foundation/*/blender.exe")) or [None])[-1]


def launch(args) -> int:
    if args.what == "studio":
        exe = find_studio_exe()
        cmd = [exe] + ([args.file] if args.file else [])
    elif args.what == "blender":
        exe = find_blender_exe()
        cmd = [exe] + ([args.file] if args.file else [])
    else:
        exe = os.path.join(os.environ.get("ProgramFiles(x86)", "C:/Program Files (x86)"), "Microsoft/Edge/Application/msedge.exe")
        cmd = [exe, "--new-window"] + ([args.file] if args.file else [])
    if not exe or not os.path.isfile(exe):
        print("STOP: could not find %s" % args.what)
        return 2
    # 2026-12-03: check for the virtual monitor BEFORE starting anything. The old order started Studio first and only then found no
    # monitor (after a restart the virtual display was gone), which left a test Studio window on the owner's screen.
    mons = monitors()
    if not target_monitor(mons, args):
        print("STOP: no %dx%d monitor found, nothing started (add --hidden to open it off-screen). Monitors: %s" % (
            args.size[0], args.size[1], [(m["index"], m["size"]) for m in mons]))
        return 2
    print("starting:", " ".join(cmd))
    si = subprocess.STARTUPINFO()
    si.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    si.wShowWindow = SW_SHOWNOACTIVATE  # first window shows without taking focus from the owner
    subprocess.Popen(cmd, startupinfo=si)
    if args.what == "edge":
        args.edge_title = "*"  # a window we start ourselves is ours
    if args.file and args.what in ("studio", "blender"):
        args.only = os.path.splitext(os.path.basename(args.file))[0]  # touch only the window we started, never other Studio windows
    want_max = not getattr(args, "no_maximize", False) and args.what == "studio"
    # owner 2026-11-16 "stop putting them in my face": move the window the moment it appears (every 0.5 s, quietly), not after it loaded
    quiet = argparse.Namespace(**{**vars(args), "maximize": False})
    deadline = time.time() + 150
    seen_real = None
    while time.time() < deadline:
        time.sleep(0.5)
        with open(os.devnull, "w") as null:
            old, sys.stdout = sys.stdout, null
            try:
                place(quiet)
            finally:
                sys.stdout = old
        if any(w["kind"] == args.what and not (args.what == "studio" and is_splash(w["title"])) for w in top_windows(args.edge_title)):
            seen_real = seen_real or time.time()
            if time.time() - seen_real > 4:  # keep re-placing a few seconds while Studio resizes itself while it loads
                break
    if want_max:
        args.maximize = True  # BD-995: a maximised Studio gives a real 1280 x 720 style viewport instead of 500 x 465
    return place(args)


def watch(args) -> int:
    print("watching every %ds, Ctrl+C to stop" % args.every)
    try:
        while True:
            place(args)
            time.sleep(args.every)
    except KeyboardInterrupt:
        return 0


def main(argv=None) -> int:
    try:
        sys.stdout.reconfigure(errors="replace")  # window titles hold odd characters
    except Exception:
        pass
    if sys.platform != "win32":
        print("monitor4.py works on Windows only")
        return 0
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("list", "place", "watch", "launch"):
        p = sub.add_parser(name)
        p.add_argument("--size", type=lambda s: tuple(int(x) for x in s.lower().split("x")), default=VIRTUAL_SIZE)
        p.add_argument("--index", type=int, default=None, help="monitor number instead of size matching")
        p.add_argument("--edge-title", default="Claude", help="only Edge windows whose title contains this are moved")
        p.add_argument("--dry-run", action="store_true")
        p.add_argument("--force-foreground", action="store_true")
        if name in ("place", "launch", "watch"):
            p.add_argument("--hidden", action="store_true",
                           help="no virtual monitor: put agent windows off-screen (right of all monitors, 1280x720, never maximised)")
            p.add_argument("--maximize", action="store_true", help="also maximise studio/blender windows on the virtual monitor (never Place1, never Edge)")
        if name == "launch":
            p.add_argument("--no-maximize", action="store_true", help="launch studio without maximising it (the default for studio is to maximise)")
        if name == "watch":
            p.add_argument("--every", type=int, default=5)
        if name == "launch":
            p.add_argument("what", choices=["studio", "blender", "edge"])
            p.add_argument("file", nargs="?")
    args = ap.parse_args(argv)
    return {"list": list_cmd, "place": place, "watch": watch, "launch": launch}[args.cmd](args)


if __name__ == "__main__":
    sys.exit(main())
