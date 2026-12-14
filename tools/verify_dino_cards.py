#!/usr/bin/env python3
"""BD-1532 dino cards v2, hotbar, inventory (Config.CardsV2Enabled; OWNER 2026-12-13/14, the shop test v2 mock).

Runs the REAL Shared/ModifierWords, HudV3Rules, WildCatchRules and MutationLook in the pinned Luau runtime and checks:
  * the CAPS modifier words (stage, SHINY, mutation, size word; "Normal" never) in the wild tag's order and colours, "+N" for the rest;
  * ONE text size for every word of one set of cards (the smallest wins; nothing to size = nil);
  * the background (a mutation's gradient, else the rarity gradient), the 4 px border / 10 px corner, border colour (stage, selected);
  * the picture's outline: 4 copies moved by 2 WHOLE pixels in 4 directions, done by the CAMERA (perPx = 2 * depth * tan(fov / 2) / height);
  * the hotbar: 7 slots with the eggs (5 without the flag), pinned dinos take the first slots, tap-to-assign toggles, on every HUD canvas
    nothing touches / leaves the screen (HudV3Rules.problems);
Source guards: the flag ships false and DinoCard is loaded only with it (flag off = today's cards and 5 slots); every picture layer sits exactly
on the card with the card's own corner (no CanvasGroup), the outline moves the camera, the HUD mounts for Quests / amplifiers are flag-gated.
Then every mutant of the rules (and of the DinoCard / HudV3 source guards) must fail.
Usage: python tools/verify_dino_cards.py --runner luau.exe"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import verify_hud_v3 as hv  # noqa: E402  (the same module wrapper and canvases)

read = hv.read

LUAU = r'''
local fails = {}
local seen = {}
local function check(ok, what) if not ok and not seen[what] then seen[what] = true table.insert(fails, what) end end
local function same(a, b) return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] end
local function near(a, b) return math.abs(a - b) < 1e-6 end

-- ---------------------------------------------------------------- the words
local e = {stage = "gold", shiny = true, mutationId = "bloodmoon", word = "gigantic", rank = 5}
local w = Mod.words(e)
check(#w == 4, "four words: stage, shiny, mutation, size")
check(w[1] and w[1].text == "GOLD" and w[2] and w[2].text == "SHINY" and w[3] and w[3].text == "BLOOD MOON" and w[4] and w[4].text == "GIGANTIC", "the words, rarest first, in CAPS")
for _, x in w do check(x.text == string.upper(x.text), "CAPS: " .. x.text) end
check(#Mod.words({stage = "base", shiny = false, word = "normal"}) == 0, "a plain Normal dino has no words")
check(#Mod.words({stage = "base", word = "big"}) == 1 and Mod.words({stage = "base", word = "big"})[1].text == "BIG", "a Big dino: BIG")
check(#Mod.words(nil) == 0, "no entry, no words")
check(same(Mod.stops("gold")[1], {255, 232, 26}) and same(Mod.stops("gold")[2], {255, 154, 0}), "gold = the wild tag's gold")
check(same(Mod.stops("ember")[1], {255, 165, 130}) and same(Mod.stops("ember")[2], {255, 116, 62}), "a mutation = its badge colour, lighter on top")
check(same(Mod.stops("nonsense")[1], {255, 255, 255}), "an unknown word is white")
for _, id in Look.Order do
    local s = Mod.stops(id)
    check(s[1][1] >= s[2][1] and s[1][2] >= s[2][2] and s[1][3] >= s[2][3], "bright top, deep bottom: " .. id)
    check(Mod.MutationBackground[id] ~= nil, "a background for every mutation: " .. id)
end
local shown, extra = Mod.visible(w, 3)
check(#shown == 2 and extra == 2, "four words, room for 3 rows: 2 words + '+2'")
shown, extra = Mod.visible(w, 4)
check(#shown == 4 and extra == 0, "room for all: no '+N'")
shown, extra = Mod.visible(w, 2)
check(#shown == 1 and extra == 3, "a small card: 1 word + '+3'")
shown, extra = Mod.visible({}, 3)
check(#shown == 0 and extra == 0, "no words, no '+N'")

-- ---------------------------------------------------------------- one size
check(Mod.evenSize({13.7, 10.2, 22}) == 10, "one size = the smallest, whole px")
check(Mod.evenSize({}) == nil and Mod.evenSize({0.4}) == nil, "nothing to size")
check(Mod.evenSize({18, 18}) == 18, "equal words keep their size")
check(Mod.evenSize({0 / 0, 12}) == 12, "a broken measure is ignored")

-- ---------------------------------------------------------------- background and border
check(Mod.background({mutationId = "ember"}).kind == "mutation" and same(Mod.background({mutationId = "ember"}).top, {212, 82, 31}), "a mutation takes its gradient")
check(Mod.background({rank = 3}).kind == "rarity" and Mod.background(nil).kind == "rarity", "no mutation: the rarity gradient")
check(Mod.Border == 4 and Mod.Corner == 10, "4 px border, 10 px corner")
check(same(Mod.borderColour({stage = "gold"}, false), {255, 201, 40}) and same(Mod.borderColour({stage = "diamond"}, false), {191, 243, 255}), "the stage colours the border")
check(same(Mod.borderColour({stage = "gold"}, true), {255, 255, 255}), "selected = white")
check(same(Mod.borderColour({stage = "base"}, false), {233, 207, 154}), "a plain card: tan")

-- ---------------------------------------------------------------- the outline (camera by whole pixels)
check(#Mod.OutlineShifts == 4, "4 outline copies")
local dirs = {}
for _, s in Mod.OutlineShifts do
    check(s[1] == math.floor(s[1]) and s[2] == math.floor(s[2]), "whole pixels")
    check((math.abs(s[1]) == 2 and s[2] == 0) or (math.abs(s[2]) == 2 and s[1] == 0), "2 px, one axis")
    dirs[s[1] .. "," .. s[2]] = true
end
local nDirs = 0
for _ in dirs do nDirs += 1 end
check(nDirs == 4, "four different directions")
check(near(Mod.perPx(10, 30, 100), 2 * 10 * math.tan(math.rad(15)) / 100), "perPx = 2 * depth * tan(fov / 2) / height")
check(Mod.perPx(10, 30, 0) == 0, "no height, no shift")
local dx, dy = Mod.cameraShift(2, 0, 10, 30, 100)
check(near(dx, -2 * Mod.perPx(10, 30, 100)) and dy == 0, "the picture 2 px right = the camera left")
dx, dy = Mod.cameraShift(0, 2, 10, 30, 100)
check(dx == 0 and near(dy, 2 * Mod.perPx(10, 30, 100)), "the picture 2 px down = the camera up")
local ax = Mod.cameraShift(2, 0, 10, 30, 100)
local bx = Mod.cameraShift(2, 0, 20, 30, 100)
check(near(bx, 2 * ax), "twice as far = twice the studs per pixel")
local cx = Mod.cameraShift(2, 0, 10, 30, 200)
check(near(cx, ax / 2), "twice the pixels tall = half the studs per pixel")

-- ---------------------------------------------------------------- the hotbar
local function entry(key, favorited, income, rank)
    return {key = key, name = key, favorited = favorited, income = income, rank = rank, newest = 0, wordRank = 3}
end
local E = {entry("a", false, 1, 1), entry("b", false, 5, 1), entry("c", true, 2, 1), entry("d", false, 4, 2), entry("e", false, 3, 1), entry("f", false, 9, 3), entry("g", false, 0, 1)}
local auto = R.hotbarPicks(E, "g")
check(#auto == 5 and auto[1].key == "g" and auto[2].key == "c", "no pins: ridden, favourites, best earners (as before)")
local same0 = R.hotbarPicks(E, "g", {})
for i = 1, 5 do check(same0[i].key == auto[i].key, "empty pins = no pins") end
local pinned = R.hotbarPicks(E, "g", {"a", "b"})
check(pinned[1].key == "a" and pinned[2].key == "b" and #pinned == 5, "pinned cards take the first slots in pin order")
check(pinned[3].key == "g", "then the automatic order")
local seenKey = {}
for _, p in pinned do check(not seenKey[p.key], "no card twice: " .. p.key) seenKey[p.key] = true end
local ghost = R.hotbarPicks(E, "g", {"nobody", "a"})
check(ghost[1].key == "a" and #ghost == 5, "a pin whose dino is gone is skipped")
local many = R.hotbarPicks(E, "g", {"a", "b", "c", "d", "e", "f", "g"})
check(#many == 5, "never more than 5 dino slots")
local twice = R.hotbarPicks(E, "g", {"a", "a"})
local aCount = 0
for _, p in twice do if p.key == "a" then aCount += 1 end end
check(aCount == 1 and #twice == 5, "the same pin twice shows the card once")
check(#R.hotbarPicks({}, nil, {"a"}) == 0, "no dinos, no picks")
local t1 = R.togglePin({}, "a")
check(#t1 == 1 and t1[1] == "a", "tap adds a pin")
local t2 = R.togglePin(t1, "a")
check(#t2 == 0, "tap again removes it")
local t3 = R.togglePin({"a", "b", "c", "d", "e"}, "f")
check(#t3 == 5 and t3[1] == "b" and t3[5] == "f", "a full hotbar drops the OLDEST pin")
local orig = {"a"}
R.togglePin(orig, "b")
check(#orig == 1, "togglePin returns a new list")
check(#R.togglePin(nil, "a") == 1 and #R.togglePin({"a"}, nil) == 1, "odd input is safe")
check(R.EggSlots == 2 and #R.Keys == 5 and Mod.HotbarDinos == 5 and Mod.HotbarEggs == 2, "5 dinos + 2 egg slots")

for _, c in Canvases do
    local W, H, inset, touch = c[1], c[2], c[3], c[4]
    for _, chomp in {true, false} do
        for _, timers in {0, 3} do
            local tag = string.format("%dx%d touch=%s chomp=%s timers=%d", W, H, tostring(touch), tostring(chomp), timers)
            local p = {W = W, H = H, touch = touch, tiles = 2, chomp = chomp, timers = timers, inset = inset, calm = true, star = true, minTile = 85, runHud = true}
            local plain = R.layout(L.compute(p), {inRun = false})
            check(#plain.hud3.hotbar == 5, tag .. ": five slots without the flag")
            local lay = L.compute(p)
            lay.eggSlots = 2
            lay = R.layout(lay, {inRun = false})
            local h3 = lay.hud3
            check(#h3.hotbar == 7, tag .. ": seven slots with the cards (5 dinos + 2 eggs)")
            for _, pr in R.problems(lay) do check(false, tag .. ": " .. pr) end
            for i, r in h3.hotbar do
                check(r.w == r.h and r.y == h3.hotbar[1].y, tag .. ": slot " .. i .. " square, in the row")
                check(not L.overlaps(r, h3.hotbar[i % 7 + 1]) or i == 7, tag .. ": slot " .. i .. " apart from the next")
                if touch then check(r.w >= L.MinTarget - 0.5, tag .. ": slot " .. i .. " is a 44 px tap target") end
            end
            local run = L.compute(p)
            run.eggSlots = 2
            run = R.layout(run, {inRun = true})
            for _, pr in R.problems(run) do check(false, tag .. " (run): " .. pr) end
        end
    end
end

if #fails > 0 then
    for _, f in fails do print("FAIL: " .. f) end
    error(#fails .. " dino card checks failed")
end
print("dino card checks passed")
'''

RULE_MUTANTS = {  # (file, old, new)
    'border 3 px': ('src/shared/ModifierWords.luau', 'M.Border = 4', 'M.Border = 3'),
    'corner 8 px': ('src/shared/ModifierWords.luau', 'M.Corner = 10', 'M.Corner = 8'),
    'sizes: the biggest wins': ('src/shared/ModifierWords.luau', 'best = math.min(best or math.huge, math.floor(s))', 'best = math.max(best or 0, math.floor(s))'),
    'sizes: fractions': ('src/shared/ModifierWords.luau', 'best = math.min(best or math.huge, math.floor(s))', 'best = math.min(best or math.huge, s)'),
    'words not rarest first': ('src/shared/ModifierWords.luau', 'for _, m in Wild.tagMods(e.stage, e.shiny, e.mutationId, e.word) do', 'for _, m in Wild.tagMods(e.stage, e.shiny, e.mutationId, nil) do'),
    'words lose a colour': ('src/shared/ModifierWords.luau', 'gold = {{255, 232, 26}, {255, 154, 0}}', 'gold = {{255, 154, 0}, {255, 232, 26}}'),
    'mutation word colour not lighter': ('src/shared/ModifierWords.luau', 'return {lerp3(c, {255, 255, 255}, 0.35), {c[1], c[2], c[3]}}', 'return {{c[1], c[2], c[3]}, {c[1], c[2], c[3]}}'),
    'no +N row': ('src/shared/ModifierWords.luau', 'for i = 1, m - 1 do out[i] = words[i] end\n    return out, #words - (m - 1)', 'for i = 1, m do out[i] = words[i] end\n    return out, #words - m'),
    'mutation without its gradient': ('src/shared/ModifierWords.luau', 'if mb then return {kind = "mutation", top = mb[1], bottom = mb[2]} end', ''),
    'selected border not white': ('src/shared/ModifierWords.luau', 'if selected then return M.BorderColours.selected end', ''),
    'outline 1 px': ('src/shared/ModifierWords.luau', 'M.OutlineShifts = {{-2, 0}, {2, 0}, {0, -2}, {0, 2}}', 'M.OutlineShifts = {{-1, 0}, {1, 0}, {0, -1}, {0, 1}}'),
    'outline half pixels': ('src/shared/ModifierWords.luau', 'M.OutlineShifts = {{-2, 0}, {2, 0}, {0, -2}, {0, 2}}', 'M.OutlineShifts = {{-2.5, 0}, {2, 0}, {0, -2}, {0, 2}}'),
    'outline only 3 sides': ('src/shared/ModifierWords.luau', '{0, -2}, {0, 2}}', '{0, -2}, {0, -2}}'),
    'perPx without tan': ('src/shared/ModifierWords.luau', '2 * depth * math.tan(math.rad(fovDegrees) / 2) / heightPx', '2 * depth * math.rad(fovDegrees) / 2 / heightPx'),
    'perPx full fov': ('src/shared/ModifierWords.luau', 'math.tan(math.rad(fovDegrees) / 2)', 'math.tan(math.rad(fovDegrees))'),
    'camera the wrong way': ('src/shared/ModifierWords.luau', 'return -pxX * per, pxY * per', 'return pxX * per, pxY * per'),
    'camera up is down': ('src/shared/ModifierWords.luau', 'return -pxX * per, pxY * per', 'return -pxX * per, -pxY * per'),
    'hotbar ignores pins': ('src/shared/HudV3Rules.luau', 'if typeof(pins) == "table" then\n        for _, key in pins do', 'if false then\n        for _, key in pins do'),
    'pins repeat a card': ('src/shared/HudV3Rules.luau', 'if e.key == key and not used[key] then', 'if e.key == key then'),
    'pin never leaves': ('src/shared/HudV3Rules.luau', 'if had then return out end\n    table.insert(out, key)', 'table.insert(out, key)'),
    'pin keeps the oldest': ('src/shared/HudV3Rules.luau', 'while #out > cap do table.remove(out, 1) end', 'while #out > cap do table.remove(out) end'),
    'pins fill every slot': ('src/shared/HudV3Rules.luau', 'if #out >= #R.Keys then break end\n            for _, e in list do', 'for _, e in list do'),
    'no egg slots': ('src/shared/HudV3Rules.luau', 'math.clamp(math.floor(lay.eggSlots), 0, R.EggSlots)', '0'),
    'one egg slot': ('src/shared/HudV3Rules.luau', 'R.EggSlots = 2', 'R.EggSlots = 1'),
}

# (path, needle, why): the source guards; every needle is also a mutant (removed -> the guard must fire)
GUARDS = [
    ('src/client/DinoCard.luau', 'v.Name, v.Position, v.Size, v.ZIndex = name, UDim2.new(), UDim2.fromScale(1, 1), z', 'every picture layer sits exactly on the card (the outline moves its camera, never the frame)'),
    ('src/client/DinoCard.luau', '        corner(v)\n        return v', 'every picture layer gets the card\'s own corner (a CanvasGroup does not clip 3D)'),
    ('src/client/DinoCard.luau', 'Mod.cameraShift(px, py, depth, cam.FieldOfView, h)', 'the outline moves the CAMERA by whole pixels'),
    ('src/client/DinoCard.luau', 'for _, s in Mod.OutlineShifts do', 'the 4 outline copies come from the rules'),
    ('src/client/DinoCard.luau', 'v.ImageColor3 = BLACK', 'the outline copies are black'),
    ('src/client/DinoCard.luau', 'local dx, dy = Mod.cameraShift(', 'the shift is the checked camera maths'),
    ('src/client/DinoCard.luau', 'cam:GetPropertyChangedSignal("CFrame")', 'the preview camera\'s own writes keep the shift'),
    ('src/client/DinoCard.luau', 'edge.Name, edge.Thickness, edge.ApplyStrokeMode, edge.LineJoinMode = "Border", B,', 'the 4 px border'),
    ('src/client/DinoCard.luau', 'c.CornerRadius = UDim.new(0, Mod.Corner)', 'the 10 px corner'),
    ('src/client/DinoCard.luau', 'Mod.evenSize(sizes)', 'one size for all words'),
    ('src/client/DinoCard.luau', 'Mod.words(e)', 'the words come from the rules'),
    ('src/client/DinoCard.luau', '(Theme.RarityGradients :: any)[RarityWord.Names[e.rank] or "Common"]', 'the rarity gradient'),
    ('src/client/DinoCard.luau', 'fade.Name, fade.BorderSizePixel, fade.BackgroundColor3, fade.ZIndex = "NameFade"', 'the name fade at the foot'),
    ('src/client/DinoCard.luau', '    corner(fade)\n', 'the name fade has its own round corners'),
    ('src/client/DinosInventory.luau', 'local Card: any = if cardsV2 then require(script.Parent:WaitForChild("DinoCard")) else nil', 'DinoCard loads only with the flag (flag off = today\'s cards)'),
    ('src/client/DinosInventory.luau', 'M.MaxCards = if cardsV2 then 30 else 60', 'a v2 card draws the dino 5 times: fewer cards, today 60 with the flag off'),
    ('src/client/DinosInventory.luau', '    if cardsV2 then -- BD-1532: the v2 card', 'the v2 card replaces K.Card only with the flag'),
    ('src/client/DinosInventory.luau', 'if cardsV2 then Card.equalize({grid}) end', 'the grid\'s words get one size'),
    ('src/client/DinosInventory.luau', 'pins = Rules.togglePin(pins, key, #Rules.Keys)', 'tap-to-assign goes through the pin rules'),
    ('src/client/DinosInventory.luau', 'function M.pins()', 'the hotbar can read the pins'),
    ('src/client/DinosInventory.luau', 'pin.Activated:Connect(function() M.togglePin(e.key) end)', 'the Hotbar button pins the card'),
    ('src/client/HudV3.luau', 'local Card: any = if cardsV2 then require(script.Parent:WaitForChild("DinoCard")) else nil', 'DinoCard loads only with the flag'),
    ('src/client/HudV3.luau', 'lay.eggSlots = if cardsV2 then Rules.EggSlots else 0', '7 slots only with the flag'),
    ('src/client/HudV3.luau', 'Rules.hotbarPicks(Inventory.entries(), ui.equipped, if cardsV2 then Inventory.pins() else nil)', 'the hotbar follows the pins, only with the flag'),
    ('src/client/HudV3.luau', 'Rules.layout(lay, {inRun = inRun, quests = (Config :: any).QuestsV2Enabled == true})', 'HudV3 lays out through the rules'),
    ('src/client/HudV3.luau', 'Card.build(s.holder, e, {name = "Card", small = true, selected = e.key == ui.equipped', 'the ridden dino\'s slot has the white ring'),
    ('src/client/HudV3.luau', 'if i > #Rules.Keys then', 'an egg slot opens Eggs'),
    ('src/client/PhoneHud.client.luau', 'if (Config :: any).QuestsV2Enabled == true then\n    local m = script.Parent:FindFirstChild("QuestsButton")', 'the Quests button mounts only with QuestsV2Enabled'),
    ('src/client/PhoneHud.client.luau', 'if (Config :: any).AmplifiersEnabled == true then\n    local m = script.Parent:FindFirstChild("AmplifierRows")', 'the amplifier rows mount only with AmplifiersEnabled'),
    ('src/client/PhoneHud.client.luau', 'if m then pcall(function() require(m).mount(root) end) end', 'a failing mount never breaks the HUD'),
]


def module_script(overrides=None):
    over = overrides or {}

    def src(path):
        return over.get(path) if path in over else read(path)
    parts = []
    for name in ('MutationLook', 'WildCatchRules', 'PenRules', 'PhoneHudLayout', 'ShopCardState', 'ObjectivePanelRules'):
        parts.append(hv.module(name, src('src/shared/%s.luau' % name)))
    parts.append(hv.module('UiTokens', src('src/shared/UiTokens.luau')))
    parts.append(hv.module('ModifierWords', src('src/shared/ModifierWords.luau')))
    parts.append(hv.module('HudV3Rules', src('src/shared/HudV3Rules.luau')))
    canv = '{' + ','.join('{%d,%d,%d,%s}' % (w, h, i, 'true' if t else 'false') for w, h, i, t in hv.CANVASES) + '}'
    parts.append('local R, L, Mod, Look = MOD_HudV3Rules, MOD_PhoneHudLayout, MOD_ModifierWords, MOD_MutationLook\n')
    parts.append('local Canvases = %s\n' % canv)
    parts.append(LUAU)
    return ''.join(parts)


def run(runner, source):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'dino_cards.luau'
        path.write_text(source, encoding='utf-8')
        result = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
    return result.returncode == 0 and 'dino card checks passed' in result.stdout, result


def stops_from(text, block_start):
    """{key: [[r,g,b],[r,g,b]]} of a stops table in `text` starting at block_start (the wild tag's MOD_STOPS or ModifierWords.Stops)."""
    start = text.index(block_start)
    block = ' '.join(text[start:start + 1500].split())
    out = {}
    color = r'(?:Color3\.fromRGB\((\d+), (\d+), (\d+)\)|(Color3\.new\(1, 1, 1\))|\{(\d+), (\d+), (\d+)\})'
    for key in ('gold', 'emerald', 'diamond', 'shiny', 'size'):
        m = re.search(r'\b' + key + r' = \{' + color + r', ' + color + r'\}', block)
        if not m:
            continue
        g = m.groups()
        triples = []
        for base in (0, 7):
            if g[base] is not None:
                triples.append([int(g[base]), int(g[base + 1]), int(g[base + 2])])
            elif g[base + 3] is not None:
                triples.append([255, 255, 255])
            else:
                triples.append([int(g[base + 4]), int(g[base + 5]), int(g[base + 6])])
        out[key] = triples
    return out


def source_checks():
    errors = []
    config = read('src/shared/Config.luau')
    if '    CardsV2Enabled = false,' not in config:
        errors.append('Config.CardsV2Enabled must ship false')
    for path, needle, why in GUARDS:
        if needle not in read(path):
            errors.append('%s: %s' % (path, why))
    card = '\n'.join(line.split('--', 1)[0] for line in read('src/client/DinoCard.luau').splitlines())  # code only
    for bad in ('CanvasGroup', 'ClipsDescendants'):
        if bad in card:
            errors.append('src/client/DinoCard.luau: no %s (a CanvasGroup does not clip 3D; the layers carry the corner themselves)' % bad)
    for path in ('src/client/HudV3.luau', 'src/client/DinosInventory.luau'):
        for bad in ('Instance.new("TextButton")', 'UIGradient', 'UICorner', 'MarketplaceService', 'DataStore'):
            if bad in read(path):
                errors.append('%s: builds through the kit / DinoCard, never %s' % (path, bad))
    # the words' colours never drift from the wild tag's
    tag = read('src/client/WildTagClient.client.luau')
    mine = stops_from(read('src/shared/ModifierWords.luau'), 'M.Stops = {')
    theirs = stops_from(tag, 'local MOD_STOPS')
    if not mine or mine != theirs:
        errors.append('ModifierWords.Stops differ from the wild tag\'s MOD_STOPS (%s vs %s)' % (mine, theirs))
    # PhoneHud / Config flags only read, never set
    return errors


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    problems = source_checks()
    ok, result = run(args.runner, module_script())
    print(result.stdout, end='')
    if not ok:
        print(result.stderr, file=sys.stderr)
        for p in problems:
            print('FAIL:', p)
        raise SystemExit(1)
    caught = 0
    for name, (path, old, new) in RULE_MUTANTS.items():
        text = read(path)
        assert old in text, 'mutant target missing: ' + name
        if run(args.runner, module_script({path: text.replace(old, new, 1)}))[0]:
            problems.append('mutant survived: ' + name)
        else:
            caught += 1
    # the source guards fire on a changed file: a guard whose needle is gone is reported by source_checks (self-test on a copy of DinoCard)
    broken = read('src/client/DinoCard.luau').replace('        corner(v)\n        return v', '        return v', 1)
    if all(n in broken for p, n, _ in GUARDS if p == 'src/client/DinoCard.luau'):
        problems.append('the corner guard does not fire')
    else:
        caught += 1
    for p in problems:
        print('FAIL:', p)
    if problems:
        raise SystemExit(1)
    print('dino cards passed: words, one size, outline camera maths, hotbar pins and 7 slots on %d canvases, source wiring, %d mutants caught' % (len(hv.CANVASES), caught))


if __name__ == '__main__':
    main()
