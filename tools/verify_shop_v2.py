#!/usr/bin/env python3
"""BD-1531 (owner 2026-12-14, shop test v2 brought into the game): the shop v2 window behind Config.ShopV2Enabled.

Runs the REAL Shared/ShopV2Rules.luau (with SaeFrameRules.luau for the window) in the pinned Luau runtime and checks:
  - the bundle catalog: Fire and Electric, five parts each in the mock's order (Effect, Trail, Footsteps, Finisher, Teleport), the three provisional
    perks (+10 growth, +15 speed, +20 food, none on Finisher / Teleport), 399 Robux, the art slot names (v3_fxprev2_<fire|elec>_<part>, _hero);
    four crystal packs and four growth packs in rising order with the v3_crys_pack / v3_grow_gpack slots; perkFor (BD-1535 reads it);
  - PAID rule: every tap kind except the egg answers "soon"; the words are short (no more than 14 characters per tile word);
  - the scroll plan at widths 480 to 1200: every rect inside its card and the canvas, part tiles never overlap and keep their 14 px names, the
    bundle cards side by side from 900 px and stacked below, packs 4 wide from 900 and 2 x 2 below, every button 44+ px, the price words fit;
  - the window: widen() keeps the window on the screen with the rail beside it at 1280x720 and on phone sizes, the scroll area inside.
Source guards: the flag ships false in Config; the ShopScreens hook is behind it (flag off = nothing runs); the ShopV2 client files have no
MarketplaceService, no prompt, no remote, no colour literal but the one rgb() helper, no outline / corner / gradient of their own, no asset id.
Mutants put each defect back and the checks must fail (--no-mutants skips them).
NOT Studio evidence: nobody saw a pixel (see the BD-1531 row).
Usage: python tools/verify_shop_v2.py --runner luau.exe [--no-mutants]"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FILES = ['src/client/ShopV2Window.luau', 'src/client/ShopV2Bundles.luau', 'src/client/ShopV2Packs.luau']
RULES = 'src/shared/ShopV2Rules.luau'
FRAME = 'src/shared/SaeFrameRules.luau'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def code_only(text):
    return '\n'.join(line.split('--', 1)[0] for line in text.splitlines())


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local function inside(r, box) return r.x >= 0 and r.y >= 0 and r.x + r.w <= box.w and r.y + r.h <= box.h end
local function apart(a, b) return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y end

-- the catalog
check(#R.Bundles == 2 and R.Bundles[1].id == "fire" and R.Bundles[2].id == "electric", "bundles: fire then electric")
local order = {"effect", "trail", "steps", "finisher", "teleport"}
local words = {"Effect", "Trail", "Footsteps", "Finisher", "Teleport"}
for _, b in R.Bundles do
    check(#b.parts == 5, b.id .. ": five parts")
    check(b.robux == 399, b.id .. ": 399 Robux")
    check(b.art == (if b.id == "fire" then "fire" else "elec"), b.id .. ": art key")
    for i, id in order do
        check(b.parts[i] and b.parts[i].id == id and b.parts[i].word == words[i], b.id .. ": part " .. i .. " is " .. id)
        check(R.partSlot(b, id) == "v3_fxprev2_" .. b.art .. "_" .. id, b.id .. ": slot of " .. id)
        check(#words[i] <= 14, "part word short: " .. words[i])
    end
    check(R.heroSlot(b) == "v3_fxprev2_" .. b.art .. "_hero", b.id .. ": hero slot")
    check(string.match(b.bg, "^v3_bgs_bg_%a+$") ~= nil, b.id .. ": background slot")
    local pk = R.perkFor(b.id)
    check(#pk == 3 and pk[1].part == "effect" and pk[1].kind == "growth" and pk[1].percent == 10
        and pk[2].part == "trail" and pk[2].kind == "speed" and pk[2].percent == 15
        and pk[3].part == "steps" and pk[3].kind == "food" and pk[3].percent == 20, b.id .. ": perks +10 growth, +15 speed, +20 food")
    check(b.parts[4].perk == nil and b.parts[5].perk == nil, b.id .. ": Finisher and Teleport are look-only")
    local big, small = R.perkLines(b.parts[3])
    check(big == "+20%" and small == "Food", b.id .. ": perk words")
    local none = R.perkLines(b.parts[4])
    check(none == nil, b.id .. ": no perk words on a look-only part")
end
check(#R.perkFor("nope") == 0, "perkFor an unknown bundle is empty")
local last = 0
for i, p in R.CrystalPacks do
    check(p.amount > last and p.slot == "v3_crys_pack" .. i and p.robux > 0, "crystal pack " .. i)
    last = p.amount
end
check(#R.CrystalPacks == 4 and R.CrystalPacks[1].amount == 500 and R.CrystalPacks[4].amount == 15000, "four crystal packs 500 .. 15,000")
last = 0
for i, p in R.GrowthPacks do
    check(p.amount > last and p.slot == "v3_grow_gpack" .. i and p.robux > 0, "growth pack " .. i)
    last = p.amount
end
check(#R.GrowthPacks == 4 and R.growthName(R.GrowthPacks[1]) == "+1M Growth" and R.growthName(R.GrowthPacks[4]) == "+100M Growth", "growth pack words")
check(R.crystalName(R.CrystalPacks[2]) == "2,000 Crystals" and R.crystalName(R.CrystalPacks[4]) == "15,000 Crystals", "crystal pack words")
check(R.priceWord(1199) == "1,199 Robux", "price words")
check(R.GiftSlot == "v3_hd2_gift", "gift slot")
check(#R.Sections == 4 and R.Sections[1] == "featured" and R.Sections[2] == "bundles" and R.Sections[3] == "crystals" and R.Sections[4] == "growth", "four sections in order")
for _, s in R.Sections do check(R.SectionWords[s] ~= nil and R.SectionColours[s] ~= nil, "section words and colour " .. s) end

-- PAID: nothing but the egg goes on; every Robux price, gift and Try it says Soon
check(R.SoonWord == "Soon!", "the word is Soon!")
for _, kind in {"price", "gift", "try", "bundle", "crystals", "growth", "robux", ""} do check(R.tap(kind) == "soon", "a " .. kind .. " tap says soon") end
check(R.tap("egg") == "egg", "the egg goes on to the crystal screen")
check(#R.TryWord <= 14 and #R.GiftWord <= 14 and #R.SoonWord <= 14, "button words short")

-- the scroll plan
for _, w in {480, 560, 640, 760, 859, 899, 900, 940, 1000, 1200} do
    local p = R.plan(w)
    local box = {w = w, h = p.canvasH}
    local tag = " at " .. w
    check(p.canvasH > 0, "canvas" .. tag)
    check(p.sections.featured < p.sections.bundles and p.sections.bundles < p.sections.crystals and p.sections.crystals < p.sections.growth, "sections in order" .. tag)
    for name, t in p.titles do check(inside(t, box) and t.h >= 30, "title " .. name .. tag) end
    check(inside(p.featured.card, box) and p.featured.card.y >= p.titles.featured.y + p.titles.featured.h, "featured card under its title" .. tag)
    for _, k in {"art", "name", "line", "button"} do check(inside(p.featured[k], {w = p.featured.card.w, h = p.featured.card.h}), "featured " .. k .. " inside" .. tag) end
    check(p.featured.button.h >= 44 and p.featured.button.w >= 44, "egg button 44+" .. tag)
    check(#p.bundles == 2, "two bundle cards" .. tag)
    local side = w >= R.StackBelow
    check((p.bundles[1].card.y == p.bundles[2].card.y) == side, "bundles " .. (if side then "side by side" else "stacked") .. tag)
    check(apart(p.bundles[1].card, p.bundles[2].card), "bundle cards apart" .. tag)
    for i, b in p.bundles do
        local cb = {w = b.card.w, h = b.card.h}
        check(inside(b.card, box) and b.card.y >= p.titles.bundles.y + p.titles.bundles.h, "bundle card " .. i .. " in the canvas" .. tag)
        for _, k in {"hero", "name", "line", "try", "gift", "price"} do check(inside(b[k], cb), "bundle " .. i .. " " .. k .. " inside" .. tag) end
        check(#b.tiles == 5, "five part tiles" .. tag)
        for k, t in b.tiles do
            check(inside(t, cb), "part tile " .. k .. " inside the card" .. tag)
            check(apart(t, b.hero) and apart(t, b.try) and apart(t, b.gift) and apart(t, b.price), "part tile " .. k .. " clear of hero and buttons" .. tag)
            if k > 1 then check(apart(t, b.tiles[k - 1]), "part tiles apart" .. tag) end
            local word = R.Bundles[i].parts[k].word
            check(R.textWidth(word, R.MinText) <= t.w - 4, "part name " .. word .. " fits its tile at 14 px" .. tag)
            check(R.textWidth("+20%", 16) <= t.w - 4 and R.textWidth("Growth", 14) <= t.w - 4, "perk words fit" .. tag)
            check(t.h >= 60, "part tile tall enough" .. tag)
        end
        check(apart(b.try, b.gift) and apart(b.gift, b.price) and apart(b.try, b.price), "buttons apart" .. tag)
        for _, k in {"try", "gift", "price"} do check(b[k].h >= 44 and b[k].w >= 44, "bundle button " .. k .. " 44+" .. tag) end
        check(R.textWidth(R.TryWord, 19) <= b.try.w - 16, "Try it fits its button" .. tag)
        local priceText = R.priceText(399, b.price.w)
        check(R.textWidth(priceText, 19) <= b.price.w - 16, "bundle price fits" .. tag)
        check(R.textWidth(b.name == nil and "" or R.Bundles[i].name, 24) <= b.name.w, "bundle name fits at 24 px" .. tag)
    end
    for _, row in {{"crystals", R.CrystalPacks}, {"growth", R.GrowthPacks}} do
        local tiles = p[row[1]]
        check(#tiles == 4, row[1] .. ": four tiles" .. tag)
        check(tiles[1].card.y >= p.titles[row[1]].y + p.titles[row[1]].h, row[1] .. " under its title" .. tag)
        check((tiles[1].card.y == tiles[4].card.y) == (w >= R.FourWide), row[1] .. " four wide from " .. R.FourWide .. tag)
        for i, t in tiles do
            local ct = {w = t.card.w, h = t.card.h}
            check(inside(t.card, box), row[1] .. " tile " .. i .. " in the canvas" .. tag)
            for _, k in {"name", "art", "gift", "price"} do check(inside(t[k], ct), row[1] .. " " .. k .. " inside" .. tag) end
            check(t.art.h >= 40 and t.gift.h >= 44 and t.price.h >= 44 and t.gift.w >= 44, row[1] .. " art and buttons big enough" .. tag)
            check(apart(t.gift, t.price) and apart(t.name, t.gift) and apart(t.art, t.gift), row[1] .. " parts apart" .. tag)
            if i > 1 then check(apart(t.card, tiles[i - 1].card), row[1] .. " tiles apart" .. tag) end
            local nameText = if row[1] == "crystals" then R.crystalName(row[2][i]) else R.growthName(row[2][i])
            check(R.textWidth(nameText, 19) <= t.name.w + 20, row[1] .. " name fits at 19 px (the words may squeeze)" .. tag)
            local pt = R.priceText(row[2][i].robux, t.price.w)
            check(string.find(pt, "^[%d,]+$") ~= nil or R.textWidth(pt, 19) <= t.price.w - 16, "pack price fits or is the bare number" .. tag)
            check(#nameText <= 16, "pack word short" .. tag)
        end
    end
    check(p.growth[#p.growth].card.y + p.growth[#p.growth].card.h <= p.canvasH, "the canvas holds the last tile" .. tag)
end
check(R.priceText(1199, 300) == "1,199 Robux" and R.priceText(1199, 110) == "R$ 1,199" and R.priceText(1199, 70) == "1,199", "price words squeeze: Robux, R$, number")

-- scroll targets
local p = R.plan(940)
check(R.scrollTarget(p, nil, 300) == 0 and R.scrollTarget(p, "featured", 300) == 0, "no section: top")
check(R.scrollTarget(p, "crystals", 300) == math.max(0, math.min(p.sections.crystals - 8, p.canvasH - 300)), "crystals target")
check(R.scrollTarget(p, "growth", 99999) == 0 and R.scrollTarget(p, "growth", 300) <= p.canvasH - 300, "never past the end")
check(R.scrollTarget(p, "nope", 300) == 0, "unknown section: top")

-- the window
for _, size in {{1280, 720}, {1920, 1080}, {844, 390}, {667, 375}, {1024, 768}, {2560, 1440}} do
    local sw, sh = size[1], size[2]
    local lay = F.layout(sw, sh, 1, 0)
    local old = lay.window.w
    local oldH = lay.window.h
    R.widen(lay, sw)
    local win = lay.window
    local tag = " at " .. sw .. "x" .. sh
    check(win.w >= old and win.h == oldH and win.x >= 0 and win.x + win.w <= sw, "window wider, on the screen" .. tag)
    check(lay.rail.x >= win.x + win.w and lay.rail.slots[1].x >= win.x + win.w, "rail right of the window" .. tag)
    check(lay.rail.x + lay.rail.colW <= sw, "rail on the screen" .. tag)
    local a = lay.cards[1]
    check(#lay.cards == 1 and a.x >= 0 and a.y >= lay.headerInset + lay.headerH and a.x + a.w <= win.w and a.y + a.h <= win.h and a.w > 200 and a.h > 100, "scroll area inside the window" .. tag)
    if sw >= 1280 then check(win.w >= old * 1.3, "wide window on a desktop" .. tag) end
end
local desk = F.layout(1280, 720, 1, 0)
R.widen(desk, 1280)
check(R.plan(desk.cards[1].w - 8).bundles[1].card.y == R.plan(desk.cards[1].w - 8).bundles[2].card.y, "at 1280x720 the two bundles sit side by side")

if #fails > 0 then
    for _, f in fails do print("FAIL: " .. f) end
    error("shop v2 failed")
end
print("shop v2 passed")
'''


def module(rel, text=None):
    body = text if text is not None else read(rel)
    return '(function()\n' + body.replace('export type', 'type') + '\nend)()\n'


def run_luau(runner, rules_text=None, frame_text=None):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'shop_v2.luau'
        path.write_text('local R=' + module(RULES, rules_text) + 'local F=' + module(FRAME, frame_text) + LUAU, encoding='utf-8')
        result = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
        return result.returncode == 0 and 'shop v2 passed' in result.stdout, result.stdout + result.stderr


GATE = 'if Config.ShopV2Enabled==true and (ShopTiles.landing or cosmeticTab=="crystals") then'


def source_problems(src, cfg, screens):
    out = []
    if len(re.findall(r'^    ShopV2Enabled = false,', cfg, re.M)) != 1:
        out.append('Config.ShopV2Enabled must ship false (one line)')
    if screens.count(GATE) != 1:
        out.append('ShopScreens: the shop v2 hook must be one block behind Config.ShopV2Enabled')
    elif screens.count('require(script.Parent.ShopV2Window)') != 1:
        out.append('ShopScreens: ShopV2Window is required once, inside the hook')
    else:
        block = screens[screens.index(GATE):]
        block = block[:block.index('        if ShopTiles.landing then')]
        if 'require(script.Parent.ShopV2Window)' not in block:
            out.append('ShopScreens: ShopV2Window is required outside the flag block')
        for bad in ('Marketplace', 'PromptProductPurchase', 'transact('):
            if bad in code_only(block):
                out.append('ShopScreens: the shop v2 hook must not buy or prompt: ' + bad)
        if 'notify("Soon!"' not in block or 'open("eggPurchase")' not in block:
            out.append('ShopScreens: the hook answers Soon! and opens the egg purchase confirm')
    for name, text in src.items():
        code = code_only(text)
        for bad in ('MarketplaceService', 'PromptProductPurchase', 'PromptPurchase', 'PromptGamePassPurchase', 'PromptBundlePurchase', 'FireServer', 'InvokeServer',
                    'RemoteEvent', 'RemoteFunction', 'DataStore', 'ProgressionAction', 'BeDinoRemotes', 'Heartbeat', 'Instance.new("UIStroke")',
                    'Instance.new("UICorner")', 'Instance.new("UIGradient")', 'Enum.Font', 'Font.new', 'Color3.fromHex', 'Color3.new', 'TextStrokeTransparency'):
            if bad in code:
                out.append(f'{name}: must not use {bad} (paid rule / kit rule)')
        if re.search(r'rbxassetid://\d', code):
            out.append(f'{name}: an asset id is written in code (use AssetSlots.image)')
        for m in re.finditer(r'Color3\.fromRGB', code):
            line = code[:m.start()].count('\n')
            if 'local function rgb' not in code.splitlines()[line]:
                out.append(f'{name}: a colour literal outside the rgb() helper')
        if 'Image' in code and 'AssetSlots' not in code and 'Slots' not in code and name.endswith(('ShopV2Bundles.luau', 'ShopV2Packs.luau')):
            out.append(f'{name}: pictures come from AssetSlots only')
    rules = code_only(src[RULES])
    for need in ('game', 'Instance', 'require(', 'task.', 'os.', 'tick(', 'math.random', 'Enum.', 'Color3', 'UDim'):
        if need in rules:
            out.append('ShopV2Rules is pure: ' + need)
    return out


def sources():
    return {f: read(f) for f in FILES + [RULES]}


# (name, file, old, new): luau mutants run the rules check, source mutants run the guards
LUAU_MUTANTS = {
    'the growth perk is 11': (RULES, 'perk = {kind = "growth", percent = 10}}', 'perk = {kind = "growth", percent = 11}}'),
    'the speed perk is food': (RULES, '{id = "trail", word = "Trail", perk = {kind = "speed", percent = 15}}', '{id = "trail", word = "Trail", perk = {kind = "food", percent = 15}}'),
    'Finisher gets a perk': (RULES, '{id = "finisher", word = "Finisher"}', '{id = "finisher", word = "Finisher", perk = {kind = "speed", percent = 5}}'),
    'a Robux tap buys': (RULES, '    if kind == "egg" then return "egg" end\n    return "soon"', '    if kind == "egg" then return "egg" end\n    return "buy"'),
    'the egg tap says soon': (RULES, '    if kind == "egg" then return "egg" end', '    if kind == "egg" then return "soon" end'),
    'the bundles never stack (parts squeezed)': (RULES, 'local stacked = w < M.StackBelow', 'local stacked = false'),
    'the pack rows stay four wide on a narrow window': (RULES, 'local perRow = if w >= M.FourWide then count else math.ceil(count / 2)', 'local perRow = count'),
    'the part tiles run out of the card': (RULES, 'local tile = math.floor((cardW - 2 * pad - 4 * tg) / 5)', 'local tile = math.floor(cardW / 4)'),
    'a button is 30 px high': (RULES, 'M.Pad, M.Gap, M.TitleH, M.SectionGap, M.ButtonH = 12, 14, 36, 18, 48', 'M.Pad, M.Gap, M.TitleH, M.SectionGap, M.ButtonH = 12, 14, 36, 18, 30'),
    'the Footsteps tile is not wide enough (stack at 760)': (RULES, 'M.StackBelow = 900', 'M.StackBelow = 760'),
    'the price words never squeeze': (RULES, '    local room = width - 16\n    if M.textWidth(full, 19) <= room then return full end', '    local room = width - 16\n    if true then return full end'),
    'the rail stays where the narrow window was': (RULES, '    lay.rail.x += shift\n', ''),
    'the window can run off the screen': (RULES, 'local newW = math.max(win.w, math.min(want, w - 16 - railRoom))', 'local newW = math.max(win.w, want)'),
    'the scroll target runs past the end': (RULES, 'math.max(0, math.min(plan.sections[section] - 8, plan.canvasH - viewH))', 'math.max(0, plan.sections[section] - 8)'),
    'a crystal pack has the wrong picture': (RULES, 'slot = "v3_crys_pack3"', 'slot = "v3_crys_pack9"'),
    'the growth words lose the M': (RULES, 'return tostring(n // 1000000) .. "M"', 'return tostring(n // 1000000)'),
    'one section missing from the order': (RULES, 'M.Sections = {"featured", "bundles", "crystals", "growth"}', 'M.Sections = {"featured", "bundles", "crystals"}'),
}
SOURCE_MUTANTS = {
    'the hook runs with the flag off': ('screens', GATE, 'if (ShopTiles.landing or cosmeticTab=="crystals") then'),
    'a Robux tap opens the Roblox purchase': ('src/client/ShopV2Packs.luau', 'KitButton.draw(parent, "Price", r.x', 'game:GetService("MarketplaceService"):PromptProductPurchase(nil, 0) KitButton.draw(parent, "Price", r.x'),
    'a bundle button sends a remote': ('src/client/ShopV2Bundles.luau', 'Packs.gift(card, p.gift, Z + 3, onSoon)', 'game.ReplicatedStorage:FindFirstChild("x"):FireServer()'),
    'a colour literal in a bundle': ('src/client/ShopV2Bundles.luau', 'local B = {}', 'local B = {} local bad = Color3.fromRGB(1, 2, 3)'),
    'a gradient of its own': ('src/client/ShopV2Window.luau', 'local M = {}', 'local M = {} local g = Instance.new("UIGradient")'),
    'an asset id in code': ('src/client/ShopV2Packs.luau', 'local P = {}', 'local P = {} local id = "rbxassetid://123"'),
    'the flag ships on': ('cfg', '    ShopV2Enabled = false,', '    ShopV2Enabled = true,'),
    'the hook buys': ('screens', 'open("eggPurchase")\n                end,\n                onTab', 'transact("buyEgg","random")\n                end,\n                onTab'),
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    src = sources()
    cfg, screens = read('src/shared/Config.luau'), read('src/client/ShopScreens.luau')
    problems = source_problems(src, cfg, screens)
    for p in problems:
        print('FAIL: ' + p)
    ok, out = run_luau(args.runner)
    for line in out.splitlines():
        if line.startswith('FAIL') or 'passed' in line:
            print(line)
    if problems or not ok:
        if not ok and not any(l.startswith('FAIL') for l in out.splitlines()):
            print(out[-1500:])
        sys.exit(1)
    if not args.no_mutants:
        base = {k: v for k, v in src.items()}
        for name, (rel, old, new) in LUAU_MUTANTS.items():
            assert old in base[rel], f'luau mutant {name!r}: the text is not in {rel}'
            passed, _ = run_luau(args.runner, rules_text=base[rel].replace(old, new, 1))
            assert not passed, 'MUTANT SURVIVED (the checks did not notice): ' + name
            print('  mutant caught: ' + name)
        for name, (where, old, new) in SOURCE_MUTANTS.items():
            s2, c2, sc2 = dict(src), cfg, screens
            if where == 'screens':
                assert old in sc2, f'source mutant {name!r}: the text is not in ShopScreens'
                sc2 = sc2.replace(old, new, 1)
            elif where == 'cfg':
                assert old in c2, f'source mutant {name!r}: the text is not in Config'
                c2 = c2.replace(old, new, 1)
            else:
                assert old in s2[where], f'source mutant {name!r}: the text is not in {where}'
                s2[where] = s2[where].replace(old, new, 1)
            assert source_problems(s2, c2, sc2), 'MUTANT SURVIVED (the guards did not notice): ' + name
            print('  mutant caught: ' + name)
    total = 0 if args.no_mutants else len(LUAU_MUTANTS) + len(SOURCE_MUTANTS)
    print('shop v2 passed: catalog, paid rule (every Robux tap says Soon), plan at 10 widths, window at 6 sizes, source guards, %d mutants caught' % total)


if __name__ == '__main__':
    main()
