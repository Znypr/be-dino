#!/usr/bin/env python3
"""BD-1534: the Dino Index as ONE scroll through every biome, behind Config.IndexScrollEnabled (on top of IndexZonesEnabled).

Runs the REAL Shared/IndexScrollRules in the pinned Luau runtime and checks:
  * the geometry: four columns that fill the width exactly (never past the right edge), the sections' tops and heights for the real zone
    sizes (6 / 5 / 7 / 4 species), the gap between sections, the canvas height, the nth card's rect;
  * the order inside a biome: by rarity (Common first), then by name, then the old order for equal pairs;
  * "the biome in view": the section that crosses the line at a third of the view, the LAST biome at the very end of the scroll, the first when
    everything fits; a zone button scrolls to its section and never past the end of the canvas;
  * the scroll rect inside the one-zone layout's eight cards; the header words;
  * source guards: the flag ships false once and is pinned off / on in the profiles; the Index scroll branch is behind the flag and the flag-off
    path is the one-zone page call; the rewards still come from Shared/IndexZones and the IndexZoneAction claim (no amount in the scroll rules,
    no Robux, no random item).
The mutants put each defect back and a check must fail. NOT Studio evidence.
Usage: python tools/verify_index_scroll.py --runner luau.exe [--no-mutants]"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    'rules': 'src/shared/IndexScrollRules.luau', 'zones': 'src/shared/IndexZones.luau', 'client': 'src/client/DinoIndexZones.luau',
    'kit': 'src/client/DinoIndexKit.luau', 'config': 'src/shared/Config.luau', 'profiles': 'tools/release_profiles.py',
}


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local R = require("IndexScrollRules")
-- geometry
local geo = R.geo(400, 90, 8, 30)
check(geo.cols == 4 and geo.sectionGap == 16 and geo.pad == 8, "geo numbers")
check(R.cardW(geo) == 94 and 4 * R.cardW(geo) + 3 * geo.gap <= 400, "four columns fill the width, never past it")
check(R.cardW(R.geo(401, 90, 8, 30)) == 94 and R.cardW(R.geo(403, 90, 8, 30)) == 94 and R.cardW(R.geo(404, 90, 8, 30)) == 95, "card width floors")
local sections, canvas = R.sections({6, 5, 7, 4}, geo)
check(#sections == 4, "four sections")
check(sections[1].top == 0 and sections[1].gridTop == 38 and sections[1].rows == 2 and sections[1].height == 226, "section 1: head, gap, two rows")
check(sections[2].top == 242 and sections[3].top == 484 and sections[4].top == 726, "section tops: height + the gap between sections")
check(sections[4].rows == 1 and sections[4].height == 128, "4 species = one row")
check(canvas == 862, "canvas = last bottom + pad")
for i = 2, #sections do check(sections[i].top >= sections[i - 1].top + sections[i - 1].height, "sections never overlap") end
local one, canvasOne = R.sections({0}, geo)
check(one[1].rows == 1 and canvasOne > 0, "an empty biome still has a row")
local a, b = R.cardRect(sections[1], geo, 1), R.cardRect(sections[1], geo, 4)
check(a.x == 0 and a.y == 38 and a.w == 94 and a.h == 90, "first card")
check(b.x == 3 * (94 + 8) and b.x + b.w <= geo.width, "the 4th card ends inside the width")
local e = R.cardRect(sections[1], geo, 5)
check(e.x == 0 and e.y == 38 + 90 + 8, "the 5th card starts the second row")
local last = R.cardRect(sections[3], geo, 7)
check(last.y + last.h <= sections[3].top + sections[3].height, "every card is inside its section")
-- order by rarity, then name
local tier = {a = 3, b = 1, c = 1, d = 2, e = 1}
local nm = {a = "Zed", b = "Beta", c = "Alpha", d = "Mid", e = "Alpha"}
local sorted = R.order({"a", "b", "c", "d", "e"}, function(id) return tier[id] end, function(id) return nm[id] end)
check(table.concat(sorted, ",") == "c,e,b,d,a", "rarity first, then name, then the old order: " .. table.concat(sorted, ","))
local input = {"a", "b"}
R.order(input, function() return 1 end, function() return "x" end)
check(input[1] == "a" and input[2] == "b", "the input list is not changed")
-- in view
check(R.inView(sections, 0, 300, canvas) == 1, "top: biome 1")
check(R.inView(sections, 200, 300, canvas) == 2, "the line (a third down) passed biome 2")
check(R.inView(sections, 450, 300, canvas) == 3, "biome 3")
check(R.inView(sections, 562, 300, canvas) == 4 and R.inView(sections, 560, 300, canvas) == 4, "the end of the scroll: the last biome")
check(R.inView(sections, 400, 900, canvas) == 1, "everything fits: biome 1")
check(R.inView({}, 0, 300, 0) == 1, "no sections")
check(R.inView(sections, 99, 300, canvas) == 1 and R.inView(sections, 143, 300, canvas) == 2, "exactly on the line")
-- scroll to
check(R.scrollTarget(sections[2], canvas, 300) == 242, "a zone button scrolls to the section top")
check(R.scrollTarget(sections[4], canvas, 300) == 562, "never past the end of the canvas")
check(R.scrollTarget(sections[1], canvas, 300) == 0 and R.scrollTarget(sections[3], 100, 300) == 0, "never negative")
-- the scroll rect from the one-zone layout
local cards = {}
for r = 0, 1 do for c = 0, 3 do table.insert(cards, {x = 100 + c * 80, y = 50 + r * 70, w = 72, h = 64}) end end
local rect = R.scrollRect(cards)
check(rect ~= nil and rect.x == 100 and rect.y == 50 and rect.w == 3 * 80 + 72 and rect.h == 70 + 64, "scroll rect = the 4 x 2 grid box")
check(R.scrollRect({}) == nil and R.scrollRect({cards[1]}) == nil, "no cards, no rect")
check(R.headWords("Meadow", 4, 6) == "Meadow  4/6", "header words")
if #fails > 0 then print("FAIL " .. table.concat(fails, "; ")) else print("OK") end
'''


def run(runner, texts):
    shim = [
        'local loaders, cache = {}, {}',
        'local function require(name) if cache[name] == nil then cache[name] = loaders[name]() end return cache[name] end',
        'loaders["IndexScrollRules"] = function()\n%s\nend' % texts['rules'].replace('--!strict', ''),
    ]
    source = '\n'.join(shim) + '\n' + LUAU
    with tempfile.NamedTemporaryFile('w', suffix='.luau', delete=False, encoding='utf-8') as handle:
        handle.write(source)
        path = handle.name
    result = subprocess.run([runner, path], capture_output=True, text=True, timeout=60)
    Path(path).unlink(missing_ok=True)
    out = (result.stdout + result.stderr).strip()
    return out.splitlines()[-1] if out else 'FAIL no output'


def code_of(text):
    return '\n'.join(line.split('--', 1)[0] for line in text.splitlines())


def guards(t):
    problems = []
    if len(re.findall(r'^    IndexScrollEnabled = false,', t['config'], re.M)) != 1:
        problems.append('Config.IndexScrollEnabled must ship false exactly once')
    for needle in ('_flag_off("IndexScrollEnabled",', 'Rule("IndexScrollEnabled", "set", True,'):
        if needle not in t['profiles']:
            problems.append('release_profiles.py is missing ' + needle)
    client = t['client']
    if 'local scrollMode = Config.IndexScrollEnabled == true' not in client:
        problems.append('the scroll must be behind Config.IndexScrollEnabled == true')
    if ('            if scrollMode then return drawScroll(window, lay, holder) end -- BD-1534: every biome in one scroll\n'
            '            return drawParts(window, lay, holder, true, nil)\n') not in client:
        problems.append('the content must branch on the flag only, and flag off must draw the one-zone page exactly as before')
    if 'local ScrollRules = require(Shared.IndexScrollRules)' not in client:
        problems.append('the screen must use Shared/IndexScrollRules')
    if 'for slot = 1, (if withCards then Zones.PerPage else 0) do' not in client:
        problems.append('the one-zone cards must stay behind withCards')
    if '(Config :: any).IndexZonesEnabled == true then return require(script.Parent.DinoIndexZones).build(body, d) end' not in t['kit']:
        problems.append('the Index kit must still choose the zones look only with IndexZonesEnabled (the scroll sits on top of it)')
    # rewards: the claim and the amounts stay the zones' (server validated); the scroll rules know no amount
    rules_code = code_of(t['rules'])
    if re.search(r'crystal|Crystal|claim|Claim', rules_code):
        problems.append('IndexScrollRules must not know rewards (they come from IndexZones / the server)')
    if 'IndexZoneAction' not in client or 'claim(zone.id, step)' not in client:
        problems.append('the CLAIM button must still go through the IndexZoneAction claim')
    for banned in ('Robux', 'MarketplaceService', 'ProductId', 'PromptPurchase', 'math.random', 'Random.new'):
        if banned in rules_code + code_of(client):
            problems.append('no paid line, no random item: ' + banned)
    if re.search(r'Zones\.Crystals\[[^\]]*\]\s*=[^=]', code_of(client)):
        problems.append('the screen never sets an amount')
    return problems


MUTANTS = {
    'columns past the edge': ('rules', 'math.floor((geo.width - (geo.cols - 1) * geo.gap) / geo.cols)', 'math.ceil((geo.width - (geo.cols - 1) * geo.gap) / geo.cols) + 1'),
    'no gap between sections': ('rules', '        y += height + geo.sectionGap\n', '        y += height\n'),
    'canvas without the pad': ('rules', 'math.max(0, y - geo.sectionGap) + geo.pad', 'math.max(0, y - geo.sectionGap)'),
    'rarity order reversed': ('rules', 'if ta ~= tb then return ta < tb end', 'if ta ~= tb then return ta > tb end'),
    'order ignores names': ('rules', '        if na ~= nb then return na < nb end\n', ''),
    'line at the top': ('rules', 'M.LineShare = 0.33', 'M.LineShare = 0'),
    'no end rule': ('rules', '    if canvasY >= canvasH - viewH - M.EndSlack then return #sections end\n', ''),
    'scroll past the end': ('rules', 'return math.clamp(section.top, 0, math.max(0, canvasH - viewH))', 'return section.top'),
    'rows round down': ('rules', 'math.ceil(math.max(0, count) / geo.cols)', 'math.floor(math.max(0, count) / geo.cols)'),
    'the grid is not the rect': ('rules', 'return {x = first.x, y = first.y, w = right.x + right.w - first.x, h = last.y + last.h - first.y}', 'return {x = first.x, y = first.y, w = first.w, h = first.h}'),
    'flag ignored': ('client', 'local scrollMode = Config.IndexScrollEnabled == true', 'local scrollMode = true'),
    'flag off draws the scroll': ('client', '            return drawParts(window, lay, holder, true, nil)\n', '            return drawScroll(window, lay, holder)\n'),
    'a reward in the scroll rules': ('rules', 'M.Cols = 4', 'M.Cols = 4\nM.Crystals = 100'),
}
RUN_SIDES = ('rules',)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    texts = {k: read(v) for k, v in FILES.items()}
    out = run(args.runner, texts)
    problems = guards(texts)
    if out != 'OK' or problems:
        print('verify_index_scroll FAILED:', out, problems)
        return 1
    if not args.no_mutants:
        survived = []
        for name, (where, old, new) in MUTANTS.items():
            assert old in texts[where], 'mutant target missing: ' + name
            mutated = dict(texts)
            mutated[where] = texts[where].replace(old, new, 1)
            killed = bool(guards(mutated)) or (where in RUN_SIDES and run(args.runner, mutated) != 'OK')
            if not killed:
                survived.append(name)
        if survived:
            print('verify_index_scroll FAILED: mutants survived:', survived)
            return 1
        print('verify_index_scroll: %d mutants killed' % len(MUTANTS))
    print('verify_index_scroll OK: geometry, order, biome in view, scroll targets, flag off = one-zone page, rewards stay the server\'s')
    return 0


if __name__ == '__main__':
    sys.exit(main())
