#!/usr/bin/env python3
"""HUD layout gate (docs/267 "HUD layout gate", owner 2026-12-13: "bad huds like this should fail, because it should be obvious that this is a
no go in a released game").

  python tools/verify_hud_layout.py build/qa-2026-12-13/hud-667x355-hub.json            # a live Studio dump (tools/studio/dump_hud_layout.luau)
  python tools/verify_hud_layout.py dump.json --context goal                            # a contextual piece's trigger was on (here: a goal)
  python tools/verify_hud_layout.py --offline --runner <luau>                           # the twin: HudV3Rules' own rects, no Studio
  python tools/verify_hud_layout.py --offline --runner <luau> --baseline tools/hud_layout_baseline.json   # CI: only NEW failures fail
  python tools/verify_hud_layout.py --selftest                                          # the mutants (moved, overlapped, shrunk pieces)

The rules live here, not in a builder's judgment (LEAD 2026-12-13). Coordinates are viewport pixels; the canvas is the viewport below the
Roblox top bar (y >= inset).
  R1 NO FLOATING   every piece sits within the edge margin (2 % of the width + a safe area) of a side edge, or of a top / bottom edge AND a
                   corner, or extends a stack along its edge (vertical on a side edge, horizontal in a corner row). Only the hotbar (bottom
                   centre), the banner (top centre), toasts and open modals may sit in the middle.
  R2 ZONES         counters (stats and their "+") bottom-left; Shop / Index / Music / gear one left-edge stack; egg / paw (and the run
                   column) a right-edge column; timers at the right edge, bottom (phone: directly above the jump button); Codes / Tell us /
                   the test chip in a top corner; the goal pill at the right edge.
  R3 NO OVERLAP    between pieces, or with Roblox's top-left buttons, the thumbstick or the jump button.
  R4 ALIGNMENT     one stack shares its left (right) edge within 2 px and has equal gaps (2 px).
  R5 TAP SIZE      on a phone every button is at least 44 x 44 px (its tap area).
  R6 LEFT COLUMN   on a phone the left column is at most 1/5 of the width.
  R7 VISIBILITY    only pieces marked ALWAYS ON in docs/267 "HUD element purposes" may show; a CONTEXTUAL piece only with its trigger
                   (--context); a piece with no known role always fails (give it the attribute HudRole).
Exit code 1 on any failure (with --baseline: on any failure not in the baseline).
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs" / "267-hud-ui-style-sheet.md"

# ------------------------------------------------------------------------------------------------ roles
# A piece's role: its HudRole attribute, else its PhoneHud Destination, else its name. Unknown = R7 failure.
DEST_ROLES = {"auras": "shop", "shop": "shop", "collection": "index", "eggs": "egg", "settings": "gear", "potions": "potions",
              "fusion": "fusion", "home": "home"}
NAME_ROLES = [
    (r"^(SizeCounter|Crystals|Eggs|EggsPlate|Coins)$", "stat"),
    (r"^Plus", "plus"),
    (r"^MusicToggle$", "music"),
    (r"^(PawButton|Paw)$", "paw"),
    (r"^(HubSlot|HotbarSlot|CatchSlot|Slot)\d*$", "hotbar"),
    (r"^FinderArrow$", "finder"),
    (r"^(BiomeTimer|WeatherTimer|PotionTimers?|EventTimer)$", "timers"),
    (r"^(GiftsButton|CodesButton|Codes)$", "codes"),
    (r"^(FeedbackButton|TellUs|FeedbackChip)$", "tellUs"),
    (r"^(AdminButton|AdminChip)$", "admin"),
    (r"^TestChip$", "testChip"),
    (r"^(TasksPill|ObjectivesPill|GoalPill|GoalsHeader|ObjectivesHeader)$", "goalPill"),
    (r"^(BigBanner|EventBanner|BiomeStrip|Banner)$", "banner"),
    (r"^(Toasts|ToastLane|Toast)$", "toast"),
    (r"^(ModalScrim|Cover|Veil)$", "modal"),
    (r"^(HomeButton)$", "home"),
    (r"^QuestsButton$", "quests"),
]
GUI_ROLES = {"WeatherTitle": "banner", "RareHatchGui": "banner"}

LEFT_STACK = ("shop", "index", "music", "gear")
# (QuestsV2Enabled: the Quests button tops the left stack; a phone too short for that row puts it in the top-left row right after Shop)
QUESTS = "quests"
RIGHT_COLUMN = ("egg", "paw", "potions", "home", "fusion")
CORNER_CHIPS = ("codes", "tellUs", "testChip", "admin")
MIDDLE_OK = ("hotbar", "banner", "toast", "modal")
NO_OVERLAP_SKIP = ("toast", "modal")
MIN_TAP = 44
ALIGN_PX = 2


def role_of(p: dict) -> str:
    if p.get("role"):
        return str(p["role"])
    if p.get("dest") in DEST_ROLES:
        return DEST_ROLES[p["dest"]]
    for pattern, role in NAME_ROLES:
        if re.search(pattern, p.get("name", "")):
            return role
    if p.get("gui") in GUI_ROLES:
        return GUI_ROLES[p["gui"]]
    return "unknown"


# ------------------------------------------------------------------------------------------------ geometry
def box(r):
    x, y, w, h = r
    return x, y, x + w, y + h


def overlaps(a, b, slack=0.5):
    ax0, ay0, ax1, ay1 = box(a)
    bx0, by0, bx1, by1 = box(b)
    return ax0 < bx1 - slack and bx0 < ax1 - slack and ay0 < by1 - slack and by0 < ay1 - slack


def is_badge(plus, stat):
    """A '+' badge ON its counter (OWNER 2026-12-13, Steal an Egg: a small '+' on the icon's corner): its centre inside the stat's rect."""
    if plus["role"] != "plus" or stat["role"] != "stat":
        return False
    x, y, w, h = plus["rect"]
    sx0, sy0, sx1, sy1 = box(stat["rect"])
    return sx0 <= x + w / 2 <= sx1 and sy0 <= y + h / 2 <= sy1


def label(p):
    t = (" '" + p["text"][:20] + "'") if p.get("text") else ""
    return "%s [%s%s] at %d,%d %dx%d" % (p["role"], p["name"], t, *[round(v) for v in p["rect"]])


class Screen:
    def __init__(self, dump: dict):
        self.W, self.H = dump["viewport"]
        self.top = dump.get("inset", [0, 0])[1]
        self.touch = bool(dump.get("touch"))
        safe = 16 if self.touch else 8
        self.m = 0.03 * self.W + safe          # the edge margin: 36 px on a 667 phone, 46 px at 1280
        self.gap = max(12, 0.02 * self.W)       # the most a stack may open between two pieces
        self.zones = dump.get("zones", {})
        self.pieces = []
        for p in dump.get("pieces", []):
            q = dict(p)
            q["role"] = role_of(p)
            self.pieces.append(q)

    def near_left(self, r): return r[0] <= self.m
    def near_right(self, r): return r[0] + r[2] >= self.W - self.m
    def near_top(self, r): return r[1] <= self.top + self.m
    def near_bottom(self, r): return r[1] + r[3] >= self.H - self.m


# ------------------------------------------------------------------------------------------------ the rules
def r1_floating(s: Screen):
    out = []
    anchored = {}
    for i, p in enumerate(s.pieces):
        r = p["rect"]
        if p["role"] in MIDDLE_OK:
            anchored[i] = "free"
        elif s.near_left(r):
            anchored[i] = "left"
        elif s.near_right(r):
            anchored[i] = "right"
    def in_corner(r):
        return (s.near_top(r) or s.near_bottom(r)) and (s.near_left(r) or s.near_right(r))
    # grow the stacks: a side stack only vertically and on the same edge (+-8 px), a corner row only horizontally along its top / bottom
    # edge, a "+" only beside its counter (and nothing hangs off a "+")
    changed = True
    while changed:
        changed = False
        for i, p in enumerate(s.pieces):
            if i in anchored:
                continue
            r = p["rect"]
            x0, y0, x1, y1 = box(r)
            for j, kind in list(anchored.items()):
                if kind in ("free", "attached"):
                    continue
                q = s.pieces[j]["rect"]
                qx0, qy0, qx1, qy1 = box(q)
                yover = min(y1, qy1) - max(y0, qy0)
                vgap = max(y0 - qy1, qy0 - y1)
                hgap = max(x0 - qx1, qx0 - x1)
                if kind == "left" and abs(x0 - qx0) <= 8 and 0 <= vgap <= s.gap:
                    anchored[i] = "left"
                elif kind == "right" and abs(x1 - qx1) <= 8 and 0 <= vgap <= s.gap:
                    anchored[i] = "right"
                elif p["role"] == "plus" and s.pieces[j]["role"] == "stat" and ((yover > 0 and 0 <= hgap <= s.gap) or is_badge(p, s.pieces[j])):
                    anchored[i] = "attached"
                elif in_corner(q) and yover > 0.5 * min(r[3], q[3]) and 0 <= hgap <= s.gap and (s.near_top(r) or s.near_bottom(r)):
                    anchored[i] = "corner"   # a corner row (chips) along the top / bottom edge
                elif kind == "corner" and yover > 0.5 * min(r[3], q[3]) and 0 <= hgap <= s.gap and (s.near_top(r) or s.near_bottom(r)):
                    anchored[i] = "corner"
                else:
                    continue
                changed = True
                break
    for i, p in enumerate(s.pieces):
        if i not in anchored:
            out.append(("R1", p, "floats: not at a side edge, not in a corner, not part of an edge stack (margin %d px)" % round(s.m)))
    return out


def r2_zones(s: Screen):
    out = []
    midx, midy = s.W / 2, s.top + (s.H - s.top) / 2
    jump = s.zones.get("jump")
    # (BD-1486, LEAD 2026-12-13 "the counters on phone sit mid-left above the thumbstick; fine for now": on a phone the counters' stack may
    # stand right on top of the thumbstick zone, its lowest piece within one stack gap of it)
    thumb = s.zones.get("thumbstick")
    counters = [q["rect"] for q in s.pieces if q["role"] in ("stat", "plus")]
    on_thumb = bool(s.touch and thumb and counters
                    and 0 <= thumb[1] - max(c[1] + c[3] for c in counters) <= s.gap)
    for p in s.pieces:
        r, role = p["rect"], p["role"]
        cx, cy = r[0] + r[2] / 2, r[1] + r[3] / 2
        if role in ("stat", "plus") and not (cx < midx and (cy > midy or on_thumb)):
            out.append(("R2", p, "counters belong in the bottom-left quadrant"))
        elif role == "gear" and s.near_right(r) and any(q["role"] in RIGHT_COLUMN for q in s.pieces):
            pass  # in a run the gear is the last square of the right column (HUD v2 run column)
        elif role == QUESTS:
            if not (s.near_left(r) or (s.near_top(r) and _row_reaches_side(s, p))):
                out.append(("R2", p, "the Quests button tops the left stack (or, on a short phone, sits in the top-left row after Shop)"))
        elif role in LEFT_STACK and not s.near_left(r):
            out.append(("R2", p, "Shop / Index / Music / gear form ONE left-edge stack (x <= %d)" % round(s.m)))
        elif role in RIGHT_COLUMN and not s.near_right(r):
            out.append(("R2", p, "egg / paw / run squares form the right-edge column"))
        elif role == "timers":
            if s.touch and jump:
                jx0, jy0, jx1, _ = box(jump)
                if not (jx0 - 4 <= cx <= jx1 + 4 and r[1] + r[3] <= jy0 + 0.5 and jy0 - (r[1] + r[3]) <= s.gap * 4):
                    out.append(("R2", p, "phone timers sit directly above the jump button"))
            elif not (s.near_right(r) and cy > midy):
                out.append(("R2", p, "timers sit at the right edge, bottom"))
        elif role in CORNER_CHIPS and not (s.near_top(r) and (s.near_left(r) or s.near_right(r))):
            # a chip in a corner row counts: R1 already lets a row grow from the corner; here the chip must at least be in the top band and
            # its row must reach a side edge
            if not (s.near_top(r) and _row_reaches_side(s, p)):
                out.append(("R2", p, "Codes / Tell us / the test chip belong in a top corner"))
        elif role == "goalPill" and not s.near_right(r):
            out.append(("R2", p, "the goal pill sits at the right edge"))
        elif role == "hotbar" and not s.near_bottom(r):
            out.append(("R2", p, "the hotbar sits at the bottom"))
    return out


def _row_reaches_side(s: Screen, p):
    # (BD-1486: a short phone's Shop starts at the very top-left; the test chip then sits right after it, so a Shop / Index piece in the
    # top band on the left edge also anchors the row)
    # (and a short phone's gear in the top-right corner, topping EGG / PAW, anchors it on the right)
    row = [q for q in s.pieces if (q["role"] in CORNER_CHIPS + (QUESTS,) or (q["role"] in ("shop", "index") and s.near_left(q["rect"]))
                                   or (q["role"] == "gear" and s.near_right(q["rect"])))
           and s.near_top(q["rect"])]
    row.sort(key=lambda q: q["rect"][0])
    # walk outwards from p through chips with gaps <= s.gap
    idx = row.index(p) if p in row else -1
    if idx < 0:
        return False
    for direction in (-1, 1):
        k = idx
        while True:
            r = row[k]["rect"]
            if (direction < 0 and s.near_left(r)) or (direction > 0 and s.near_right(r)):
                return True
            n = k + direction
            if n < 0 or n >= len(row):
                break
            a, b = row[min(k, n)]["rect"], row[max(k, n)]["rect"]
            if b[0] - (a[0] + a[2]) > s.gap:
                break
            k = n
    return False


def r3_overlap(s: Screen):
    out = []
    items = [p for p in s.pieces if p["role"] not in NO_OVERLAP_SKIP]
    for i, a in enumerate(items):
        for b in items[i + 1:]:
            if overlaps(a["rect"], b["rect"]) and not (is_badge(a, b) or is_badge(b, a)):
                out.append(("R3", a, "overlaps " + label(b)))
        for zname in ("robloxTopLeft", "jump", "thumbstick"):
            z = s.zones.get(zname)
            if z and (zname == "robloxTopLeft" or s.touch) and overlaps(a["rect"], z):
                out.append(("R3", a, "overlaps Roblox's %s zone %s" % (zname, [round(v) for v in z])))
    return out


def _stack_check(s: Screen, members, side, name):
    out = []
    if len(members) < 2:
        return out
    edge = (lambda r: r[0]) if side == "left" else (lambda r: r[0] + r[2])
    ref = (min if side == "left" else max)(edge(p["rect"]) for p in members)  # the stack's edge = the outermost piece's
    for p in members:
        if abs(edge(p["rect"]) - ref) > ALIGN_PX:
            out.append(("R4", p, "%s: %s edge %d is not the stack's %d (+-%d px)" % (name, side, round(edge(p["rect"])), round(ref), ALIGN_PX)))
    ordered = sorted(members, key=lambda p: p["rect"][1])
    gaps = [ordered[k + 1]["rect"][1] - (ordered[k]["rect"][1] + ordered[k]["rect"][3]) for k in range(len(ordered) - 1)]
    if gaps and max(gaps) - min(gaps) > ALIGN_PX:
        out.append(("R4", ordered[0], "%s: gaps differ %s (equal within %d px)" % (name, [round(g) for g in gaps], ALIGN_PX)))
    return out


def r4_alignment(s: Screen):
    out = []
    def right_gear(p):
        return p["role"] == "gear" and s.near_right(p["rect"])
    out += _stack_check(s, [p for p in s.pieces if (p["role"] in LEFT_STACK and not right_gear(p))
                            or (p["role"] == QUESTS and s.near_left(p["rect"]))], "left", "left stack")
    out += _stack_check(s, [p for p in s.pieces if p["role"] in RIGHT_COLUMN or right_gear(p)], "right", "right column")
    out += _stack_check(s, [p for p in s.pieces if p["role"] == "stat"], "left", "counters")
    hot = sorted([p for p in s.pieces if p["role"] == "hotbar"], key=lambda p: p["rect"][0])
    if len(hot) >= 2:
        y0 = hot[0]["rect"][1]
        for p in hot[1:]:
            if abs(p["rect"][1] - y0) > ALIGN_PX:
                out.append(("R4", p, "hotbar: slot top %d is not the row's %d" % (round(p["rect"][1]), round(y0))))
        gaps = [hot[k + 1]["rect"][0] - (hot[k]["rect"][0] + hot[k]["rect"][2]) for k in range(len(hot) - 1)]
        if max(gaps) - min(gaps) > ALIGN_PX:
            out.append(("R4", hot[0], "hotbar: gaps differ %s" % [round(g) for g in gaps]))
    return out


def r5_tap(s: Screen):
    out = []
    if not s.touch:
        return out
    for p in s.pieces:
        if p.get("button") or p["role"] in ("shop", "index", "music", "gear", "egg", "paw", "plus", "codes", "tellUs", "hotbar"):
            hit = p.get("hit") or p["rect"]
            if hit[2] < MIN_TAP - 0.5 or hit[3] < MIN_TAP - 0.5:
                out.append(("R5", p, "tap area %dx%d is under %d px" % (round(hit[2]), round(hit[3]), MIN_TAP)))
    return out


def r6_left_column(s: Screen):
    out = []
    if not s.touch:
        return out
    col = [p for p in s.pieces if p["role"] in LEFT_STACK + ("stat", "plus")
           and not (p["role"] == "gear" and s.near_right(p["rect"]))]  # (a gear topping the right column: R2 / R4 check it there)
    if not col:
        return out
    right = max(p["rect"][0] + p["rect"][2] for p in col)
    if right > s.W / 5 + 0.5:
        widest = max(col, key=lambda p: p["rect"][0] + p["rect"][2])
        out.append(("R6", widest, "the left column reaches x %d, more than 1/5 of the width (%d)" % (round(right), round(s.W / 5))))
    return out


def read_allowlist(doc: Path = DOC):
    """{role: (kind, trigger)} from the docs/267 'HUD element purposes' table (columns 'Role' and 'Shown'); None if missing."""
    if not doc.exists():
        return None
    text = doc.read_text(encoding="utf-8")
    m = re.search(r"^#+[^\n]*HUD element purposes[^\n]*\n(.*?)(?=^#+ |\Z)", text, re.S | re.M)
    if not m:
        return None
    rows = [ln for ln in m.group(1).splitlines() if ln.strip().startswith("|")]
    if len(rows) < 3:
        return None
    head = [c.strip().lower() for c in rows[0].strip().strip("|").split("|")]
    try:
        ri, si = head.index("role"), head.index("shown")
    except ValueError:
        return None
    out = {}
    for ln in rows[2:]:
        cells = [c.strip() for c in ln.strip().strip("|").split("|")]
        if len(cells) <= max(ri, si):
            continue
        roles = re.findall(r"`([A-Za-z0-9_]+)`", cells[ri])
        shown = cells[si]
        kind = "always" if shown.upper().startswith("ALWAYS ON") else "contextual" if shown.upper().startswith("CONTEXTUAL") else "never"
        trigger = shown.split(":", 1)[1].strip().lower() if ":" in shown else ""
        for role in roles:
            out[role] = (kind, trigger)
    return out or None


def r7_visibility(s: Screen, allow, context):
    out = []
    for p in s.pieces:
        if p["role"] == "unknown":
            out.append(("R7", p, "no role: set the attribute HudRole (docs/267 HUD element purposes)"))
    if allow is None:
        out.append(("R7", {"role": "-", "name": "docs/267", "rect": [0, 0, 0, 0]},
                    "no 'HUD element purposes' table with Role / Shown columns in docs/267: the allowlist cannot be read"))
        return out
    for p in s.pieces:
        role = p["role"]
        if role in ("unknown", "modal", "toast"):
            continue
        kind, trigger = allow.get(role, ("missing", ""))
        if kind == "always":
            continue
        if kind == "contextual" and any(c and c.lower() in trigger for c in context):
            continue
        why = {"missing": "is not in the docs/267 allowlist", "never": "is not ALWAYS ON or CONTEXTUAL in docs/267",
               "contextual": "is CONTEXTUAL (%s) but its trigger is not on (--context)" % (trigger or "no trigger written")}[kind]
        out.append(("R7", p, role + " " + why))
    return out


def check(dump: dict, context=(), allow="doc"):
    s = Screen(dump)
    if allow == "doc":
        allow = read_allowlist()
    fails = []
    for rule in (r1_floating, r2_zones, r3_overlap, r4_alignment, r5_tap, r6_left_column):
        fails += rule(s)
    fails += r7_visibility(s, allow, list(context))
    return s, fails


def line(f):
    rule, p, why = f
    return "%s %s: %s" % (rule, label(p) if "rect" in p and p.get("name") else p.get("name", "?"), why)


# ------------------------------------------------------------------------------------------------ offline twin (HudV3Rules' own rects)
OFFLINE_LUAU = r'''
local Http = {}
local function enc(v)
    local t = typeof(v)
    if t == "table" then
        if #v > 0 or next(v) == nil then
            local parts = {}
            for _, x in v do table.insert(parts, enc(x)) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local parts = {}
        for k, x in v do table.insert(parts, string.format("%q", tostring(k)) .. ":" .. enc(x)) end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then return string.format("%q", v)
    elseif t == "boolean" then return tostring(v)
    elseif t == "number" then return tostring(v)
    end
    return "null"
end
-- Studio canvases: viewport (W, H) with the 58 px top bar (the canvas is H - 58)
local NAME = {sizeCounter = "SizeCounter", crystals = "Crystals", eggs = "Eggs", plusSize = "PlusSize", plusCrystals = "PlusCrystals",
    timers = "BiomeTimer", potionTimers = "PotionTimers", testChip = "TestChip", toggle = "MusicToggle", gear = "Gear", shop = "Shop",
    index = "Index", tellUs = "TellUs", admin = "AdminChip", codes = "Codes", quests = "QuestsButton"}
local ROLE = {sizeCounter = "stat", crystals = "stat", eggs = "stat", plusSize = "plus", plusCrystals = "plus", timers = "timers",
    potionTimers = "timers", testChip = "testChip", toggle = "music", gear = "gear", shop = "shop", index = "index", tellUs = "tellUs",
    admin = "admin", codes = "codes", quests = "quests"}
local BUTTON = {plusSize = true, plusCrystals = true, toggle = true, gear = true, shop = true, index = true, tellUs = true, codes = true,
    quests = true}
local dumps = {}
for _, c in {{1280, 720, false}, {667, 355, true}} do
    for _, inRun in {false, true} do
        local W, H, touch = c[1], c[2], c[3]
        local inset = 58
        local p = {W = W, H = H - inset, touch = touch, tiles = 2, chomp = false, timers = 0, inset = inset, calm = true, star = true, minTile = 85, runHud = true}
        local lay = R.layout(L.compute(p), {inRun = inRun, quests = true}) -- (the playtest profile: QuestsV2Enabled on)
        local pieces = {}
        local zones = {robloxTopLeft = {0, 0, 144, inset}}
        for _, it in R.pieces(lay) do
            local r = it.rect
            local name = it.name
            if name == "jump" then zones.jump = {r.x, r.y + inset, r.w, r.h}
            elseif name == "thumbstick" then zones.thumbstick = {r.x, r.y + inset, r.w, r.h}
            elseif r.x + r.w > 0 and r.y + r.h > 0 and r.w > 0 and r.h > 0 then
                local role = ROLE[name]
                if string.match(name, "^hot") or string.match(name, "^slot") then role = "hotbar" end
                if string.match(name, "^tile") then role = if inRun then (({"home", "potions", "gear"})[tonumber(string.sub(name, 5))] or "home") else (if name == "tile1" then "egg" else "paw") end
                if string.match(name, "^square") then role = "hotbar" end -- the run row's action squares (CHOMP / LEAP) beside the slots
                -- BD-1520: like the live dump, a "+" is its DRAWN square (rect) with its 44 px tap area as hit, so twin and live agree
                local face = lay.hud3 and (if name == "plusSize" then lay.hud3.plusFaceSize elseif name == "plusCrystals" then lay.hud3.plusFaceCrystals else nil)
                -- (a phone hub's Shop / Index: the smaller face drawn centred in its 44 px tap row, lay.left[i].face)
                local side = if name == "shop" then lay.left[1] elseif name == "index" then lay.left[2] else nil
                if side and side.face and side.face < r.h then face = {x = r.x, y = r.y + math.floor((r.h - side.face) / 2), w = r.w, h = side.face} end
                local drawn = face or r
                table.insert(pieces, {name = NAME[name] or name, role = role or "unknown", rect = {drawn.x, drawn.y + inset, drawn.w, drawn.h},
                    hit = if BUTTON[name] then {r.x, r.y + inset, r.w, r.h} else nil,
                    button = BUTTON[name] == true or role == "hotbar" or role == "egg" or role == "paw" or role == "home" or role == "potions"})
            end
        end
        table.insert(dumps, {tag = string.format("%dx%d %s %s", W, H, if touch then "phone" else "desktop", if inRun then "run" else "hub"),
            viewport = {W, H}, inset = {0, inset}, touch = touch, zones = zones, pieces = pieces})
    end
end
print("HUDJSON" .. enc(dumps))
'''


def offline_dumps(runner: str):
    sys.path.insert(0, str(ROOT / "tools"))
    import verify_hud_v3 as v3  # the same module bundling the HUD v3 verifier uses
    parts = []
    for name in ("WildCatchRules", "PenRules", "PhoneHudLayout", "ShopCardState", "UiTokens", "HudV3Rules"):
        parts.append(v3.module(name, v3.read("src/shared/%s.luau" % name)))
    parts.append("local R, L = MOD_HudV3Rules, MOD_PhoneHudLayout\n")
    parts.append(OFFLINE_LUAU)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "hud_layout.luau"
        path.write_text("".join(parts), encoding="utf-8")
        res = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding="utf-8")
    m = re.search(r"HUDJSON(.*)", res.stdout)
    if res.returncode != 0 or not m:
        raise SystemExit("offline twin failed to run:\n" + res.stdout[-2000:] + res.stderr[-2000:])
    return json.loads(m.group(1))


# ------------------------------------------------------------------------------------------------ selftest (mutants)
def _good_phone():
    """A hand-made phone HUD that follows every rule (667 x 355 viewport, 58 px top bar)."""
    W, H, top = 667, 355, 58
    P = []
    def add(name, role, x, y, w, h, button=True, text=None):
        P.append({"name": name, "role": role, "rect": [x, y, w, h], "button": button, "text": text})
    add("TestChip", "testChip", 560, 60, 99, 20, False)
    add("Shop", "shop", 8, 100, 120, 44)
    add("Index", "index", 8, 150, 120, 44)
    add("MusicToggle", "music", 8, 200, 120, 44)
    add("SizeCounter", "stat", 8, 260, 76, 24, False)
    add("PlusSize", "plus", 88, 250, 44, 44)
    add("Crystals", "stat", 8, 306, 76, 24, False)
    add("PlusCrystals", "plus", 88, 296, 44, 44)
    add("Egg", "egg", 615, 100, 44, 44)
    add("Paw", "paw", 615, 150, 44, 44)
    for i in range(5):
        add("HubSlot%d" % (i + 1), "hotbar", 200 + i * 54, 300, 50, 50)
    add("BiomeTimer", "timers", 572, 226, 70, 18, False)
    add("WeatherTimer", "timers", 572, 245, 70, 18, False)
    return {"viewport": [W, H], "inset": [0, top], "touch": True,
            "zones": {"robloxTopLeft": [0, 0, 144, 58], "jump": [572, 265, 70, 70], "thumbstick": [140, 240, 50, 50]}, "pieces": P}


ALLOW_ALL = {r: ("always", "") for r in ("shop", "index", "music", "gear", "stat", "plus", "egg", "paw", "hotbar", "timers", "testChip",
                                         "codes", "tellUs", "goalPill", "banner", "potions", "home", "fusion", "admin", "quests")}


def selftest():
    import copy
    base = _good_phone()
    _, fails = check(base, allow=ALLOW_ALL)
    if fails:
        print("SELFTEST: the good phone HUD fails:\n  " + "\n  ".join(line(f) for f in fails))
        return 1

    def mutate(fn):
        d = copy.deepcopy(base)
        fn(d)
        return d

    def piece(d, name):
        return next(p for p in d["pieces"] if p["name"] == name)

    def set_rect(name, rect):
        return lambda d: piece(d, name).__setitem__("rect", rect)

    def drop_roles(d):
        for p in d["pieces"]:
            p.pop("role", None)

    mutants = {
        "Music beside Shop (floats)": ("R1", set_rect("MusicToggle", [134, 100, 104, 44])),
        "Codes chip top-middle": ("R1", lambda d: d["pieces"].append({"name": "Codes", "role": "codes", "rect": [300, 60, 76, 44], "button": True})),
        "goal pill mid-screen": ("R1", lambda d: d["pieces"].append({"name": "TasksPill", "role": "goalPill", "rect": [250, 150, 160, 30], "button": True})),
        "counters top-left": ("R2", lambda d: (set_rect("SizeCounter", [8, 60, 76, 24])(d), set_rect("PlusSize", [88, 50, 44, 44])(d))),
        "egg off the right edge": ("R2", set_rect("Egg", [500, 150, 44, 44])),
        "timers not above jump": ("R2", set_rect("BiomeTimer", [470, 300, 70, 18])),
        "test chip mid-top": ("R2", set_rect("TestChip", [276, 60, 112, 18])),
        "two pieces overlap": ("R3", set_rect("Paw", [615, 120, 44, 44])),
        "a '+' half on its counter (not a badge)": ("R3", set_rect("PlusSize", [70, 255, 44, 44])),
        "piece on the jump button": ("R3", set_rect("WeatherTimer", [580, 270, 70, 18])),
        "Index 6 px off the stack edge": ("R4", set_rect("Index", [14, 150, 120, 44])),
        "uneven stack gaps": ("R4", set_rect("MusicToggle", [8, 196, 120, 44])),
        "shrunk button": ("R5", set_rect("Paw", [623, 150, 36, 36])),
        "wide left column": ("R6", lambda d: [set_rect(n, [8, piece(d, n)["rect"][1], 160, 44])(d) for n in ("Shop", "Index", "MusicToggle")]),
        "unknown piece": ("R7", lambda d: d["pieces"].append({"name": "Frame", "rect": [615, 100, 44, 44], "button": True})),
        # BD-1486: counters above the middle that do NOT stand on the thumbstick still fail
        "counters mid-left, off the thumbstick": ("R2", lambda d: (d["zones"].__setitem__("thumbstick", [140, 300, 50, 50]),
                                                                   set_rect("SizeCounter", [8, 150, 76, 24])(d), set_rect("PlusSize", [88, 140, 44, 44])(d),
                                                                   set_rect("Crystals", [8, 196, 76, 24])(d), set_rect("PlusCrystals", [88, 186, 44, 44])(d))),
    }
    # good variants: the '+' as a badge on its counter's icon (BD-1486), a gear topping the right column
    for name, fn in {"'+' badge on its counter": set_rect("PlusSize", [10, 250, 44, 44]),
                     "gear tops EGG / PAW": lambda d: (set_rect("Egg", [615, 130, 44, 44])(d), set_rect("Paw", [615, 178, 44, 44])(d),
                                                       d["pieces"].append({"name": "Gear", "role": "gear", "rect": [615, 82, 44, 44], "button": True})),
                     # BD-1486: a short phone's counters stand right on the thumbstick (LEAD "fine for now")
                     "counters on the thumbstick": lambda d: (d["pieces"].remove(piece(d, "MusicToggle")),
                                                              d["zones"].__setitem__("thumbstick", [8, 248, 88, 88]),
                                                              set_rect("Shop", [8, 58, 120, 44])(d), set_rect("Index", [8, 104, 120, 44])(d),
                                                              set_rect("SizeCounter", [8, 160, 76, 24])(d), set_rect("PlusSize", [88, 150, 44, 44])(d),
                                                              set_rect("Crystals", [8, 206, 76, 24])(d), set_rect("PlusCrystals", [88, 196, 44, 44])(d))}.items():
        fails = check(mutate(fn), allow=ALLOW_ALL)[1]
        if fails:
            print("SELFTEST: the good variant '%s' fails:\n  %s" % (name, "\n  ".join(line(f) for f in fails)))
            return 1
    caught = 0
    missed = []
    for name, (rule, fn) in mutants.items():
        d = mutate(fn)
        _, fails = check(d, allow=ALLOW_ALL)
        if any(f[0] == rule for f in fails):
            caught += 1
        else:
            missed.append("%s (wanted %s, got %s)" % (name, rule, sorted({f[0] for f in fails}) or "nothing"))
    # R7: a CONTEXTUAL piece without its trigger, and the doc table parser
    d = mutate(lambda d: d["pieces"].append({"name": "TasksPill", "role": "goalPill", "rect": [615, 100, 44, 44], "button": True}))
    allow = dict(ALLOW_ALL, goalPill=("contextual", "active goal"))
    if any(f[0] == "R7" for f in check(d, allow=allow)[1]) and not any(f[0] == "R7" for f in check(d, ["goal"], allow=allow)[1]):
        caught += 1
    else:
        missed.append("contextual goal pill without / with its trigger")
    with tempfile.TemporaryDirectory() as tmp:
        doc = Path(tmp) / "267.md"
        doc.write_text("# x\n## 12. HUD element purposes\n| Role | Purpose | Shown |\n|---|---|---|\n| `shop` | buy | ALWAYS ON |\n"
                       "| `goalPill` | next goal | CONTEXTUAL: active goal |\n| `codes` | codes | hidden in the hub (Settings) |\n## 13. next\n",
                       encoding="utf-8")
        got = read_allowlist(doc)
        if got == {"shop": ("always", ""), "goalPill": ("contextual", "active goal"), "codes": ("never", "")}:
            caught += 1
        else:
            missed.append("allowlist parser: %r" % (got,))
    total = len(mutants) + 2
    if missed:
        print("SELFTEST: %d/%d mutants caught; missed:\n  %s" % (caught, total, "\n  ".join(missed)))
        return 1
    print("HUD layout selftest passed: the good phone HUD passes, %d/%d mutants caught" % (caught, total))
    return 0


# ------------------------------------------------------------------------------------------------ main
def key(tag, f):
    """A baseline line: canvas, rule, piece and reason WITHOUT pixel numbers, so a piece that moves but still fails stays 'known'."""
    rule, p, why = f
    return "%s | %s %s [%s]: %s" % (tag, rule, p.get("role", "-"), p.get("name", "?"), re.sub(r"-?\d+(\.\d+)?", "#", why))


def report(tag, s, fails, known=()):
    new = [f for f in fails if key(tag, f) not in known]
    print("== %s: %d pieces, %d failure(s)%s" % (tag, len(s.pieces), len(fails), (", %d new" % len(new)) if known else ""))
    for f in fails:
        print("  %s%s" % ("(known) " if key(tag, f) in known else "", line(f)))
    return new


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dumps", nargs="*", help="JSON dumps from tools/studio/dump_hud_layout.luau")
    ap.add_argument("--context", default="", help="comma list of contextual triggers that were on during the dump (e.g. goal,potion)")
    ap.add_argument("--offline", action="store_true", help="check HudV3Rules' own rects (phone 667 and desktop 1280, hub and run)")
    ap.add_argument("--runner", help="luau runner for --offline")
    ap.add_argument("--baseline", help="JSON list of known failure lines; only new ones fail (CI, until UI / HUD fixes them)")
    ap.add_argument("--write-baseline", help="write the current failure lines to this file")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args(argv)
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if a.selftest:
        return selftest()
    context = [c.strip() for c in a.context.split(",") if c.strip()]
    known = set(json.loads(Path(a.baseline).read_text(encoding="utf-8"))) if a.baseline else set()
    runs = []
    if a.offline:
        if not a.runner:
            ap.error("--offline needs --runner <luau>")
        for d in offline_dumps(a.runner):
            d["offline"] = True
            runs.append((d["tag"] + " (offline)", d))
    for path in a.dumps:
        d = json.loads(Path(path).read_text(encoding="utf-8-sig"))
        runs.append((path, d))
    if not runs:
        ap.error("give a dump, --offline or --selftest")
    keys, new_total, total = [], 0, 0
    for tag, d in runs:
        s, fails = check(d, context)
        if d.get("offline"):
            # the twin has no live tree (roles, what is visible), so it checks R1-R6; R7 needs a Studio dump
            fails = [f for f in fails if f[0] != "R7"]
        new = report(tag, s, fails, known)
        keys += [key(tag, f) for f in fails]
        new_total += len(new)
        total += len(fails)
    if a.write_baseline:
        Path(a.write_baseline).write_text(json.dumps(sorted(set(keys)), indent=1) + "\n", encoding="utf-8")
        print("wrote %d baseline line(s) to %s" % (len(set(keys)), a.write_baseline))
        return 0
    if a.baseline:
        print("HUD layout: %d failure(s), %d new (baseline %s)" % (total, new_total, a.baseline))
        return 1 if new_total else 0
    print("HUD layout: %s (%d failure(s))" % ("FAIL" if total else "PASS", total))
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
