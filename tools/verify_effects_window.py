#!/usr/bin/env python3
"""BD-1527: the My Effects window (Config.KitMenusV2Enabled).
Runs the pure rules of src/shared/EffectsWindowRules.luau (the real ProgressionConfig.Auras and Trails) with the pinned Luau runtime: only the
two effect kinds the game has (aura, trail), Off + one tile per item, owned / chosen / locked states, taps (equip, shop for a locked tile,
nothing for the chosen one), kid words ("+15% Growth", never "1.15x"), one name size, layouts for desktop and phone. Static checks: the flag
is off in source, the window sends only the existing equipAura / equipTrail through ProgressionAction (no new remote, no server change),
is built through Shared/UiKit with no colour of its own, and a locked tile opens the existing shop. Then each defect is put back (mutants).
NOT Studio evidence (look, phone). Usage: python tools/verify_effects_window.py --runner luau.exe [--no-mutants]"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/EffectsWindowRules.luau'
CLIENT = 'src/client/EffectsWindow.luau'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def module(path, replacements=None):
    source = read(path)
    for old, new in (replacements or {}).get(path, []):
        assert old in source, 'mutant target missing in %s: %s' % (path, old)
        source = source.replace(old, new)
    return '(function()\n' + source + '\nend)()'


BODY = r'''
local AURA, TRAIL = R.Kinds[1], R.Kinds[2]
-- only the kinds the game has, only the existing equip actions
assert(#R.Kinds == 2 and AURA.kind == "aura" and TRAIL.kind == "trail", "Footsteps / Finisher / Teleport are not in the game")
assert(AURA.action == "equipAura" and TRAIL.action == "equipTrail" and R.Actions.equipAura and R.Actions.equipTrail)
local n = 0 for _ in R.Actions do n += 1 end
assert(n == 2, "no other action")
assert(#P.Auras == 3 and #P.Trails == 10)
-- the flag gate
assert(R.enabled({KitMenusV2Enabled = true}) and not R.enabled({KitMenusV2Enabled = false}) and not R.enabled({}) and not R.enabled(nil))
-- perks: kid words from the real data
assert(R.perk("aura", P.Auras[1]) == "+15% Growth" and R.perk("aura", P.Auras[3]) == "+70% Growth", R.perk("aura", P.Auras[3]))
assert(R.perk("trail", P.Trails[2]) == "+2% Speed" and R.perk("trail", P.Trails[10]) == "+18% Speed")
assert(R.perk("trail", P.Trails[1]) == "", "the starter trail adds nothing")
for _, list in {{AURA, P.Auras}, {TRAIL, P.Trails}} do
    for _, item in list[2] do
        local perk = R.perk(list[1].kind, item)
        assert(perk == "" or string.match(perk, "^%+%d+%% %a+$"), "short perk words: " .. perk)
        assert(not string.find(perk, "%d%.%d") and not string.find(perk, "x"), "never 1.15x: " .. perk)
    end
end
-- tiles: Off first, then every item in the game's order; owned / chosen / locked
local tiles = R.tiles(AURA, P.Auras, {meadow = true, tidal = true}, "tidal")
assert(#tiles == 4 and tiles[1].off and tiles[1].id == "" and tiles[1].name == "Off" and tiles[1].state == "owned" and tiles[1].icon == nil)
assert(tiles[2].id == "meadow" and tiles[2].state == "owned" and tiles[2].icon == "aura_meadow" and tiles[2].perk == "+15% Growth")
assert(tiles[3].id == "tidal" and tiles[3].state == "on", "the chosen tile is ON")
assert(tiles[4].id == "royal" and tiles[4].state == "locked" and tiles[4].rank == 5, "not owned = locked, Legendary rank 5")
local none = R.tiles(AURA, P.Auras, {meadow = true}, "")
assert(none[1].state == "on" and none[2].state == "owned", "Off is ON when nothing is chosen")
assert(R.tiles(AURA, P.Auras, nil, nil)[1].state == "on" and R.tiles(AURA, P.Auras, nil, nil)[2].state == "locked", "no data: only Off, the rest locked")
local owned = R.tiles(TRAIL, P.Trails, {white = true, fern = true}, "white")
assert(#owned == 11 and owned[2].state == "on" and owned[3].state == "owned" and owned[4].state == "locked" and owned[3].icon == "trail_fern")
local chosenCount = 0 for _, t in tiles do if t.state == "on" then chosenCount += 1 end end
assert(chosenCount == 1, "exactly one tile is ON")
-- a chosen item that is not owned (stale data) is still locked: never shown as ON
assert(R.tiles(AURA, P.Auras, {meadow = true}, "royal")[4].state == "locked")
-- taps
local shop = R.tap(AURA, tiles[4])
assert(shop.open == "shop" and shop.tab == "auras" and shop.action == nil, "a locked tile opens the shop page, no purchase")
assert(R.tap(TRAIL, owned[4]).tab == "trails")
local eq = R.tap(AURA, tiles[2])
assert(eq.action == "equipAura" and eq.id == "meadow" and eq.open == nil)
local off = R.tap(AURA, tiles[1])
assert(off.action == "equipAura" and off.id == "", "Off sends the empty id, as the shop does")
assert(R.tap(AURA, tiles[3]) == nil, "the chosen tile does nothing")
assert(R.tap(TRAIL, owned[3]).action == "equipTrail")
-- one name size per row
local size = R.nameSize(owned, 100)
assert(size >= 10 and size <= 17 and size == R.nameSize(owned, 100))
assert(R.nameSize(owned, 40) == 10 and R.nameSize(owned, 600) == 17 and R.nameSize(owned, 70) <= R.nameSize(owned, 110))
assert(R.canvasWidth(11, {w = 100, gap = 8}) == 1180 and R.canvasWidth(0, {w = 100, gap = 8}) == 0)
-- layouts: inside the screen, rows do not overlap, tiles fit the row
for _, s in {{1280, 720}, {1920, 1080}, {844, 390}, {390, 844}, {360, 640}, {640, 360}} do
    local L = R.layout(s[1], s[2], 2)
    local p = L.panel
    assert(p.x >= 0 and p.y >= 0 and p.x + p.w <= s[1] and p.y + p.h <= s[2], "panel inside the screen " .. s[1] .. "x" .. s[2])
    assert(#L.rows == 2 and L.rows[1].label.y >= L.headerH, "rows start under the header")
    assert(L.rows[1].strip.y + L.rows[1].strip.h <= L.rows[2].label.y, "rows do not overlap")
    assert(L.rows[2].strip.y + L.rows[2].strip.h <= p.h, "rows inside the panel " .. s[1] .. "x" .. s[2])
    assert(L.tile.w >= 64 and L.tile.h >= 50 and L.tile.w <= L.rows[1].strip.w, "tiles are tappable")
end
print("effects window ok")
'''


def script(replacements=None):
    s = 'local P=' + module('src/shared/ProgressionConfig.luau', replacements) + '\n'
    s += 'script={Parent={}}\n'
    s += 'local R=' + module(RULES, replacements) + '\n'
    return s + BODY


def mut(old, new):
    return {RULES: [(old, new)]}


MUTANTS = {
    'perks say 1.15x': mut('string.format("+%d%% %s", p, if kind == "aura"', 'string.format("%.2fx %s", p, if kind == "aura"'),
    'the starter trail shows a perk': mut('if p <= 0 then return "" end', 'if p < 0 then return "" end'),
    'a not owned tile is not locked': mut('local state = if not own then "locked" elseif', 'local state = if false then "locked" elseif'),
    'a stale chosen id shows ON': mut('local own = owns[item.id] == true', 'local own = owns[item.id] == true or item.id == chosen'),
    'Off is never ON': mut('state = if chosen == "" then "on" else "owned", icon = nil', 'state = "owned", icon = nil'),
    'the tiles lose their order': mut('for _, item in items do\n        local own', 'for _, item in table.clone(items) do\n        local own = owns[item.id] == true if item.id == "meadow" then continue end\n        local own2'),
    'a locked tap equips': mut('if tile.state == "locked" then return {open = "shop", tab = spec.shopTab} end', 'if tile.state == "locked" then return {action = spec.action, id = tile.id} end'),
    'the chosen tile sends again': mut('if tile.state == "on" then return nil end', 'if tile.state == "on" then return {action = spec.action, id = tile.id} end'),
    'Off sends no id': mut('return {action = spec.action, id = tile.id}', 'return {action = spec.action, id = if tile.off then "off" else tile.id}'),
    'a Footsteps row is added': mut('    {kind = "trail", title = "Trail"', '    {kind = "steps", title = "Footsteps", action = "equipSteps", shopTab = "steps", list = "Trails", iconPrefix = "steps_"},\n    {kind = "trail", title = "Trail"'),
    'a new action is allowed': mut('R.Actions = {equipAura = true, equipTrail = true}', 'R.Actions = {equipAura = true, equipTrail = true, buyAura = true}'),
    'the trail equips as an aura': mut('action = "equipTrail"', 'action = "equipAura"'),
    'the flag gate is open': mut('config.KitMenusV2Enabled == true', 'true'),
    'name size is not clamped': mut('return math.clamp(math.floor((tileW - 8) / (longest * 0.62)), 10, 17)', 'return math.floor((tileW - 8) / (longest * 0.62))'),
    'the panel can leave the screen': mut('local pw = math.clamp(math.floor(sw - 24), 260, 640)', 'local pw = 640'),
}


def check_sources(overrides=None):
    def src(path):
        if overrides and path in overrides:
            return overrides[path]
        return read(path)
    if 'KitMenusV2Enabled = false,' not in src('src/shared/Config.luau'):
        return 'KitMenusV2Enabled must be false in source'
    win = src(CLIENT)
    code = '\n'.join(line.split('--', 1)[0] for line in win.splitlines())
    if 'require(Shared:WaitForChild("UiKit"))' not in win:
        return 'the window does not build through Shared/UiKit'
    for pattern, why in [(r'Color3\.', 'a colour literal'), (r'Instance\.new\(\s*"(UIStroke|UICorner|UIGradient)"', 'an outline/corner/gradient of its own'),
                         (r'Font\.new|Enum\.Font', 'a font of its own'), (r'TextStrokeTransparency', 'the old text stroke'),
                         (r'\.(BackgroundColor3|TextColor3|ImageColor3)\s*=', 'a colour set by hand'), (r'Theme\.decorate', 'Theme.decorate')]:
        if re.search(pattern, code):
            return 'EffectsWindow has ' + why
    for needle in ('Rules.enabled(Config)', 'MenuManager.acquire(beDino)', 'Theme.icon(b, tile.icon)', 'if not Rules.Actions[action]',
                   'FireServer(action, id, token, false)', '"ProgressionAction"', 'openPage(what.tab, "auras")', 'K.recolour(header, "paw")',
                   'Rules.tiles(spec, (ProgressionConfig :: any)[spec.list]', 'function M.open()'):
        if needle not in win:
            return 'EffectsWindow lost: ' + needle
    remotes = set(re.findall(r'FindFirstChild\("(\w+)"\)', code)) | set(re.findall(r'WaitForChild\("(\w+)"', code))
    if not remotes >= {'ProgressionAction'} or any(r in remotes for r in ('EquipEffect', 'SetEffect', 'EffectsAction')):
        return 'the window must use the existing ProgressionAction remote only'
    if code.count('FireServer') != 1:
        return 'one send point only (the shop request)'
    if re.search(r'"(buyAura|buyTrail|usePotion|buyEgg)"', code):
        return 'the window never buys anything'
    if 'SetAttribute' in code or 'DataStore' in code:
        return 'the window stores nothing'
    for kind in ('equipAura', 'equipTrail'):
        if kind not in read('src/client/ShopScreens.luau'):
            return 'the shop no longer sends ' + kind
    return None


SOURCE_MUTANTS = {
    'the flag is on in the source': ('src/shared/Config.luau', 'KitMenusV2Enabled = false,', 'KitMenusV2Enabled = true,'),
    'the window sends an unchecked action': (CLIENT, 'if not Rules.Actions[action]', 'if false'),
    'the window uses a new remote': (CLIENT, '"ProgressionAction"', '"EffectsAction"'),
    'the window has a second send': (CLIENT, 'local M = {}', 'local M = {}\nlocal y = game:FindFirstChild("X"):FireServer(1)'),
    'the window buys': (CLIENT, 'local M = {}', 'local M = {}\nlocal z = "buyAura"'),
    'the window draws its own colour': (CLIENT, 'local M = {}', 'local M = {}\nlocal c = Color3.fromRGB(1, 2, 3)'),
    'the icons are lost': (CLIENT, 'Theme.icon(b, tile.icon)', 'nil'),
    'the locked tile does not open the shop': (CLIENT, 'openPage(what.tab, "auras")', 'nothing()'),
}


def run(runner, replacements=None):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'effects_window.luau'
        path.write_text(script(replacements), encoding='utf-8')
        result = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return result.returncode == 0 and 'effects window ok' in result.stdout, result.stdout + result.stderr


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    problem = check_sources()
    if problem:
        print('FAIL', problem)
        sys.exit(1)
    ok, out = run(args.runner)
    print(out, end='')
    if not ok:
        sys.exit(1)
    if not args.no_mutants:
        for name, replacements in MUTANTS.items():
            passed, _ = run(args.runner, replacements)
            assert not passed, 'MUTANT SURVIVED: ' + name
            print('  mutant caught: ' + name)
        for name, (path, old, new) in SOURCE_MUTANTS.items():
            source = read(path)
            assert old in source, 'mutant target missing in %s: %s' % (path, old)
            assert check_sources({path: source.replace(old, new, 1)}) is not None, 'SOURCE MUTANT SURVIVED: ' + name
            print('  source mutant caught: ' + name)
    print('Effects window passed: 2 kinds, tiles, states, taps, kid words, even names, layouts, existing actions only, %d mutants caught'
          % (0 if args.no_mutants else len(MUTANTS) + len(SOURCE_MUTANTS)))


if __name__ == '__main__':
    main()
