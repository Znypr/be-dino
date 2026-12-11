#!/usr/bin/env python3
"""BD-1467 run HUD v3 (Config.RunHudV3Enabled; OWNER 2026-12-11 "Yes, build it" for the mock build/hud-mock; lead answers in docs/115).
src/shared/RunHudRules.luau, src/shared/PhoneHudLayout.luau (p.runHud), src/client/RunHud.luau, src/client/PhoneHud.client.luau.

Runs the REAL RunHudRules, PhoneHudLayout, WildCatchRules, HubScaleRules and GrowthStarRules in the pinned Luau runtime and checks:
  * layout guards on the Studio canvases of 1280 x 720, 848 x 423 (desktop) and 667 x 375 (phone, touch) plus the real phone canvases: in a run
    the card, the DINOS n/5 chip, the size number, CRYSTALS, EGGS, the potion timers, LEAP / CHOMP, the right tiles, the jump button and the
    thumbstick ring never touch (BD-1447: the counters leave the thumb zone), nothing is off the canvas (the card stays inside the safe canvas),
    the card is out of the middle box, the toast lane covers none of them, every text is >= 14 px (>= 19 on touch);
  * the event line (even the longest rare-spawn line beside a card with three chips) never touches the card, the DINOS chip or a tile, stays on
    the canvas and keeps its words at or above the text floor;
  * on a phone the DINOS chip sits UNDER the card; the size number sits one row above CRYSTALS;
  * flag off = the old HUD: without p.runHud the layout is exactly the old one (no card, no size row, counters at the old spot);
  * the size number IS WildCatchRules.playerNumber (BD-1452) for every species, word, BIG trait and growth; "+N", "BIG!" pops; chips that apply;
    the rarity card; the weather line; the first-run cue (starter run only, gone after a catch / 25 s, only a SMALLER dino within 60 studs).
Source guards: the flag ships false, off in default, ON in playtest and the rehearsal list; PhoneHud loads RunHud and passes runHud only with the
flag; the SIZE plate, hint, banner and GROWN! call-out are off in a run only with the flag; JuicePass and the Tell us chip key on the flag;
WildTagClient is untouched; Bootstrap.client is untouched; no remote is fired. Then every mutant of the rules and the layout must fail.
Usage: python tools/verify_run_hud.py --runner luau.exe"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# (W, H, inset, touch): the BeDinoUI canvas in Studio (58 px top bar) for the three asked sizes, then real phones (36 px top bar)
CANVASES = [(1280, 662, 58, False), (848, 365, 58, False), (667, 297, 58, True),
            (667, 339, 36, True), (873, 357, 36, True), (1029, 444, 36, True), (1920, 1022, 58, False)]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local function tw(text, size) return #text * size * 0.56 end -- FredokaOne is about 0.5 em a character; 0.56 = a safe wide estimate
local LONG = "Mythic Red Quetzalcoatlus has spawned!"
for _, c in Canvases do
    local W, H, inset, touch = c[1], c[2], c[3], c[4]
    for _, chomp in {true, false} do
        for _, timers in {0, 3} do
            local tag = string.format("%dx%d inset %d touch=%s chomp=%s timers=%d", W, H, inset, tostring(touch), tostring(chomp), timers)
            local p = {W = W, H = H, touch = touch, tiles = 3, chomp = chomp, timers = timers, inset = inset, calm = true, star = true, minTile = 85}
            local old = L.compute(p)
            local q = table.clone(p) q.runHud = true
            local lay = L.compute(q)
            -- Studio draws a 58 px top bar even on a phone: that canvas is shorter than any real phone, so (like verify_phone_hud's TINY canvas)
            -- only the middle-box share is not asked there; overlaps, edges and text floors are
            local studioPhone = touch and inset == 58
            for _, pr in L.runProblems(lay) do check(studioPhone and string.find(pr, "middle box", 1, true) ~= nil, tag .. ": " .. pr) end
            -- the old layout is untouched without the flag
            check(old.card == nil and old.sizeCounter == nil and old.dinos == nil and old.thumbZone == nil, tag .. ": flag off draws no run HUD piece")
            local q2 = table.clone(p) q2.runHud = false
            local off = L.compute(q2)
            check(off.crystals.x == old.crystals.x and off.crystals.y == old.crystals.y and off.eggs.x == old.eggs.x and off.squares[1].x == old.squares[1].x, tag .. ": runHud=false = the old layout")
            if not touch then
                check(lay.crystals.x == old.crystals.x and lay.crystals.y == old.crystals.y and lay.eggs.y == old.eggs.y, tag .. ": desktop counters stay put")
            end
            -- the size number is one row above CRYSTALS, in the same column
            check(lay.sizeCounter.x == lay.crystals.x and lay.sizeCounter.y + lay.sizeCounter.h <= lay.crystals.y and lay.crystals.y - (lay.sizeCounter.y + lay.sizeCounter.h) < lay.unit * 3, tag .. ": the size number sits right above CRYSTALS")
            -- the card: top-left, inside the safe canvas
            check(lay.card.x >= 0 and lay.card.y >= 0 and lay.card.x < W * 0.1, tag .. ": the card is top-left inside the canvas")
            check(lay.card.chipsY + lay.card.chipH <= lay.card.tile and lay.card.nameH <= lay.card.chipsY, tag .. ": name and chips fit beside the tile")
            if touch and inset == 36 then -- a real phone: LEAP / CHOMP step aside first; the counter words shrink only on the smallest screens
                check(lay.text.counter == old.text.counter or W <= 700, tag .. ": counter words shrank although LEAP / CHOMP could step aside")
                if L.overlaps({x = lay.crystals.x, y = old.action.y, w = old.crystals.w + lay.unit, h = old.action.h}, old.action) then
                    check(lay.action.x > old.action.x, tag .. ": LEAP / CHOMP step right of the moved counters")
                end
            end
            if touch then
                check(lay.dinos.y >= lay.card.y + lay.card.h and lay.dinos.x == lay.card.x, tag .. ": on a phone DINOS n/5 sits under the card")
                local th = L.thumbGuess(W, H)
                for _, r in {lay.sizeCounter, lay.crystals, lay.eggs} do check(not L.overlaps(r, th), tag .. ": BD-1447 a counter is under the thumbstick") end
            end
            -- the event line, short and long, beside the reserved card and beside a card with three chips
            for _, text in {"Rain is here!", "Legendary T-Rex has spawned!", LONG} do
                for _, right in {lay.card.x + lay.card.tile + 120, lay.card.x + lay.card.w} do
                    local e = L.eventLine(lay, tw(text, lay.text.event), right)
                    local etag = tag .. " event '" .. text .. "' card to " .. right
                    check(e.size >= (if touch then L.PhoneFloor else L.MinText), etag .. ": words under the floor")
                    check(e.x >= 0 and e.y >= 0 and e.x + e.w <= W + 0.5, etag .. ": off the canvas")
                    check(not L.overlaps(e, {x = lay.card.x, y = lay.card.y, w = right - lay.card.x, h = lay.card.h}), etag .. ": touches the card")
                    check(not L.overlaps(e, lay.dinos), etag .. ": touches DINOS n/5")
                    for i, t in lay.tiles do check(not L.overlaps(e, t), etag .. ": touches tile " .. i) end
                    -- it drops under the card only when even the floor-size words do not fit beside it (smaller words come first)
                    local fl = if touch then L.PhoneFloor else L.MinText
                    local atFloor = L.eventLine(lay, tw(text, lay.text.event) * fl / lay.text.event, right)
                    check(e.y == lay.card.y or atFloor.y ~= lay.card.y, etag .. ": dropped under the card although smaller words fit beside it")
                end
            end
            local short = L.eventLine(lay, tw("Legendary T-Rex has spawned!", lay.text.event), lay.card.x + lay.card.tile + 120)
            if not touch then check(math.abs(short.x + short.w / 2 - W / 2) <= 2, tag .. ": the event line is centred when it fits") end
        end
    end
end
-- BD-1447: the measured thumbstick moves the counters (and only on touch)
do
    local lay = L.compute({W = 667, H = 297, touch = true, tiles = 3, chomp = false, timers = 0, inset = 58, calm = true, runHud = true, thumb = {x = 29, y = 204, w = 74, h = 74}})
    check(lay.crystals.x > 29 + 74, "measured thumb: counters right of the ring (" .. lay.crystals.x .. ")")
    local far = L.compute({W = 667, H = 297, touch = true, tiles = 3, chomp = false, timers = 0, inset = 58, calm = true, runHud = true, thumb = {x = 400, y = 10, w = 20, h = 20}})
    local base = L.compute({W = 667, H = 297, touch = true, tiles = 3, chomp = false, timers = 0, inset = 58, calm = true})
    check(far.crystals.x == base.crystals.x, "a thumbstick away from the counters moves nothing")
    local g = L.thumbGuess(667, 297)
    check(g.x == 29 and g.y == 204 and g.w == 74, "thumb guess = the Studio measurement (29, H - 93, 74)")
end

-- the size number = WildCatchRules.playerNumber (BD-1452)
local cfgs = {{SpeciesRarities = Rar, SmallSpawnEnabled = true, SmallSpawnScale = 0.6}, {SpeciesRarities = Rar, SmallSpawnEnabled = false}}
for _, cfg in cfgs do
    for species in Rar do
        for _, big in {true, false} do
            for _, tag in {"tiny", "small", "normal", "big", "gigantic", "jurassic", nil, "junk"} do
                for _, growth in {0, 1, 7.5, 40, 300, 1e6} do
                    local want = Wild.playerNumber(species, Wild.playerWord(big, tag), growth, cfg, Hub)
                    check(R.number(species, big, tag, growth, cfg, Hub) == want, "size number = playerNumber for " .. species .. " " .. tostring(tag) .. " " .. growth)
                end
            end
        end
    end
end
-- the card
check(R.cardSlot(1) == "toybox_card_common" and R.cardSlot(3) == "toybox_card_rare" and R.cardSlot(5) == "toybox_card_legendary", "rarity card slots")
check(R.cardSlot(nil) == "toybox_card_common" and R.cardSlot(9) == "toybox_card_legendary", "bad rarity: common / clamped")
local function texts(list) local t = {} for _, c in list do table.insert(t, c.text .. ":" .. c.colour) end return table.concat(t, ",") end
check(texts(R.chips({word = "normal"})) == "Normal:grey", "a plain dino: one chip, Normal grey (" .. texts(R.chips({word = "normal"})) .. ")")
check(texts(R.chips({word = "big"})) == "BIG:green", "the BIG word: BIG green")
check(texts(R.chips({word = "small", shiny = true, mutation = "ember", mutationName = "Ember"})) == "Small:grey,Shiny:gold,Ember:red", "chips that apply, in order")
check(texts(R.chips({word = "gigantic", mutation = "nope"})) == "GIGANTIC:green", "an unknown mutation draws no chip")
check(#R.chips({word = "normal", shiny = false, mutation = ""}) == 1, "only chips that apply")
for id in MutationIds do check(R.MutationButton[id] ~= nil, "mutation " .. id .. " has a chip colour") end
check(R.name("compy", {compy = "Compy"}) == "Compy" and R.name("pachy", {}) == "Pachy", "card name")
-- pops
check(R.plusText(3) == "+3" and R.plusText(0) == nil and R.plusText(0.4) == nil and R.plusText(-2) == nil, "+N text")
check(R.bigPop(0, 1e9, "normal", "normal", true) ~= nil, "growing across a step pops")
check(R.bigPop(0, 1e9, "normal", "normal", false) == nil, "never outside a run")
check(R.bigPop(nil, 1e9, "normal", "normal", true) == nil, "never on the first reading")
check(R.bigPop(5, 5, "normal", "big", true) == "BIG!", "the word growing to Big pops BIG!")
check(R.bigPop(5, 5, "big", "normal", true) == nil, "a smaller word never pops")
local stepWords = {}
for i = 2, #Star.Steps do
    local before, after = nil, nil
    for g = 0, 2000, 0.25 do
        if Star.stepFor(g) == i - 1 then before = g end
        if Star.stepFor(g) == i and after == nil then after = g end
    end
    if before and after then
        local w = R.bigPop(before, after, "normal", "normal", true)
        check(w == Star.Steps[i].word .. "!", "step " .. i .. " pops its word (" .. tostring(w) .. ")")
        table.insert(stepWords, w)
    end
end
check(table.find(stepWords, "BIG!") ~= nil, "the BIG step pops BIG! (the mock's pop)")
-- the event line words
check(R.weatherLine("clear", "rain", "Rain") == "Rain is here!" and R.weatherLine("rain", "rain", "Rain") == nil and R.weatherLine("rain", "clear", "") == nil, "weather news only when an event starts")
check(R.EventSeconds == 4, "the event line lasts 4 s")
-- the first-run cue
local base = {starter = true, runState = "Active", caught = 0, shown = 0, menuOpen = false, done = false}
check(R.cueOn(base) == true, "first run, in a run: the cue")
for k, v in {starter = false, runState = "Sanctuary", caught = 1, shown = 25, menuOpen = true, done = true} do
    local s = table.clone(base) s[k] = v
    check(R.cueOn(s) == false, "no cue when " .. k .. " = " .. tostring(v))
end
check(R.CueText == "Catch dinos smaller than you!", "cue words")
check(R.cueTarget(40, {{number = 50, distance = 5}, {number = 39, distance = 30}, {number = 20, distance = 10}}) == 3, "the nearest SMALLER dino")
check(R.cueTarget(40, {{number = 40, distance = 5}, {number = 60, distance = 1}}) == nil, "equal or bigger: no cue")
check(R.cueTarget(40, {{number = 10, distance = 61}}) == nil, "too far: no cue")
check(R.cueTarget(40.4, {{number = 40, distance = 5}}) == nil, "the SHOWN numbers decide (40 vs 40)")
if #fails > 0 then for _, f in fails do print("FAIL: " .. f) end error("run HUD checks failed") end
print("Run HUD checks passed (" .. #Canvases .. " canvases)")
'''

MUTANTS = {
    'number ignores the word': ('return Wild.playerNumber(speciesId, Wild.playerWord(big, sizeTag), growth, cfg, hub)', 'return Wild.playerNumber(speciesId, "normal", growth, cfg, hub)'),
    'card slot off by one': ('math.clamp(math.floor(rank), 1, #R.CardSlots)', 'math.clamp(math.floor(rank) + 1, 1, #R.CardSlots)'),
    'shiny chip always': ('if t.shiny == true then table.insert(out, R.ShinyChip) end', 'table.insert(out, R.ShinyChip)'),
    'BIG chip grey': ('return {text = string.upper(Wild.WordNames[w]), colour = "green"}', 'return {text = string.upper(Wild.WordNames[w]), colour = "grey"}'),
    'plus zero': ('gained < 1 or', 'gained < 0 or'),
    'pop outside a run': ('    if not running then return nil end\n    local step', '    local step'),
    'smaller word pops': ('Wild.WordRank[wordAfter] > Wild.WordRank[wordBefore]', 'Wild.WordRank[wordAfter] ~= Wild.WordRank[wordBefore]'),
    'weather clear pops': ('if now == nil or now == "" or now == "clear" or now == before then return nil end', 'if now == nil or now == before then return nil end'),
    'cue every run': ('if s.starter ~= true or s.runState ~= "Active" then return false end', 'if s.runState ~= "Active" then return false end'),
    'cue after a catch': ('if typeof(s.caught) == "number" and s.caught > 0 then return false end', ''),
    'cue on bigger dinos': ('Wild.canCatch(mine, w.number)', 'Wild.canCatch(w.number, mine)'),
    'event line 6 s': ('R.EventSeconds = 4', 'R.EventSeconds = 6'),
}
LAYOUT_MUTANTS = {
    'no thumb move': ('                for _, r in {out.sizeCounter, out.crystals, out.eggs} do r.x = x end\n', ''),
    'dinos never under the card': ('if touch or L.overlaps(dinos, out.card) then', 'if false then'),
    'size row on crystals': ('out.sizeCounter = {x = m, y = out.crystals.y - S.counter.gap * u - counterRow,', 'out.sizeCounter = {x = m, y = out.crystals.y,'),
    'squares stay on the counters': ('            out.action.x += dx\n            for _, r in out.squares do r.x += dx end\n', ''),
    'event line on the card': ('    local x, y = math.max(left, (W - w) / 2), lay.card.y', '    local x, y = (W - w) / 2, lay.card.y'),
    'event words never shrink': ('        if fit >= floor then', '        if false then'),
    'tiny chip words': ('L.textSize(R.chip, H, touch)', 'math.floor(R.chip * u)'),
    'card at the screen edge': ('out.card = {x = m, y = chipY,', 'out.card = {x = m, y = -inset,'),
    'thumb guess wrong': ('local size = if small then 74 else 127', 'local size = if small then 20 else 127'),
}


def module(name, body):
    body = re.sub(r'require\(script\.Parent\.(\w+)\)', r'MOD_\1', body)
    return 'local MOD_%s = (function()\n%s\nend)()\n' % (name, body)


def script(rules=None, layout=None):
    parts = []
    for name in ('WildCatchRules', 'HubScaleRules', 'HudRules', 'PlayCuesRules', 'GrowthStarRules'):
        parts.append(module(name, read('src/shared/%s.luau' % name)))
    parts.append(module('RunHudRules', rules if rules is not None else read('src/shared/RunHudRules.luau')))
    parts.append(module('PhoneHudLayout', layout if layout is not None else read('src/shared/PhoneHudLayout.luau')))
    config = read('src/shared/Config.luau')
    m = re.search(r'\n    SpeciesRarities = (\{.*?\n    \}),', config, re.S)
    rar = m.group(1) if m else '{compy = 1}'
    look = read('src/shared/MutationLook.luau')
    ids = re.search(r'Look\.Order = (\{[^}]*\})', look).group(1)
    canv = '{' + ','.join('{%d,%d,%d,%s}' % (w, h, i, 'true' if t else 'false') for w, h, i, t in CANVASES) + '}'
    parts.append('local Wild, Hub, Star, R, L = MOD_WildCatchRules, MOD_HubScaleRules, MOD_GrowthStarRules, MOD_RunHudRules, MOD_PhoneHudLayout\n')
    parts.append('local Rar = %s\nlocal MutationIds = {}\nfor _, id in %s do MutationIds[id] = true end\nlocal Canvases = %s\n' % (rar, ids, canv))
    parts.append(LUAU)
    return ''.join(parts)


def run(runner, source):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'run_hud.luau'
        path.write_text(source, encoding='utf-8')
        result = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
    return result.returncode == 0 and 'Run HUD checks passed' in result.stdout, result


def source_checks():
    errors = []
    config = read('src/shared/Config.luau')
    if '    RunHudV3Enabled = false,\n' not in config:
        errors.append('Config.RunHudV3Enabled must ship false')
    profiles = read('tools/release_profiles.py')
    if ('_flag_off("RunHudV3Enabled"' not in profiles or 'Rule("RunHudV3Enabled", "set", True' not in profiles
            or '("RunHudV3Enabled", "BD-1467' not in profiles or '"RunHudV3Enabled"' not in read('tools/release_playtest.py')):
        errors.append('RunHudV3Enabled: off in default, on in playtest, in the rehearsal list and FLAG_KEYS')
    phone = read('src/client/PhoneHud.client.luau')
    for needle, why in (
        ('local runHud = (Config :: any).RunHudV3Enabled == true', 'PhoneHud reads the flag'),
        ('local RunHud: any = if runHud then require(script.Parent:WaitForChild("RunHud")) else nil', 'RunHud is loaded only with the flag'),
        ('runHud = runHud, thumb = thumb,', 'the layout gets the run HUD only with the flag'),
        ('local v3Run = runHud and running', 'the run HUD state keys on the flag'),
        ('banner.Visible = not v3Run', 'the weather banner leaves the top middle in a run (flag on only)'),
        ('plate.Visible = running and not v3Run', 'the SMALL / BIGGER plate is off the run HUD (flag on only)'),
        ('hintLabel.Visible = hint ~= nil and hint.Visible and running and not v3Run', 'the grow hint is off the run HUD (flag on only)'),
        ('if not runHud then grownCallout(step) end', 'the GROWN! call-out yields to the BIG! pop (flag on only)'),
        ('if not runHud then return nil end', 'the thumbstick is read only with the flag'),
    ):
        if needle not in phone:
            errors.append('PhoneHud: ' + why)
    if 'if (Config :: any).RunHudV3Enabled == true then return end' not in read('src/client/JuicePass.client.luau'):
        errors.append('JuicePass: the SIZE plate "+N" float is off with the run HUD (its plate is gone)')
    if 'and not (active and (Config :: any).RunHudV3Enabled == true)' not in read('src/client/FeedbackClient.client.luau'):
        errors.append('FeedbackClient: Tell us waits for home while the dino card owns the corner')
    client = read('src/client/RunHud.luau')
    for needle, why in (
        ('return Rules.number(c:GetAttribute("SpeciesId"), c:GetAttribute("BigDinosaur"), c:GetAttribute("SizeTag"), c:GetAttribute("GrowthScore"), Config, HubScale)', 'the size number comes from RunHudRules.number (= playerNumber)'),
        ('A.kit(f, "Tile", Rules.cardSlot(s.rank)', 'the card tile is the rarity kit card'),
        ('Preview.add(holder, s.species, "base")', 'the portrait is the 3D preview (Index method)'),
        ('f.Parent = ctx.root', 'the card lives in the PhoneHud layer (MenuManager hides it with a menu)'),
        ('box.Parent = ctx.root', 'the event line lives in the PhoneHud layer'),
        ('t.Parent = ctx.root', 'the pops live in the PhoneHud layer'),
        ('menuOpen = menuOpen()', 'the world cue hides while a menu is open'),
        ('Rare.lineFromPayload(data)', 'rare news words come only from the checked payload'),
    ):
        if needle not in client:
            errors.append('RunHud: ' + why)
    for path in ('src/client/RunHud.luau', 'src/shared/RunHudRules.luau'):
        text = read(path)
        for bad in (':FireServer', ':InvokeServer', 'DataStore', 'SetAttribute('):
            if bad in text:
                errors.append(path + ' is presentation only: ' + bad)
    if 'RunHud' in read('src/client/Bootstrap.client.luau'):
        errors.append('Bootstrap.client must not change (size ceiling)')
    if 'RunHud' in read('src/client/WildTagClient.client.luau'):
        errors.append('WildTagClient is not changed: the DINOS chip is moved from RunHud')
    return errors


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    problems = source_checks()
    for p in problems:
        print('FAIL:', p)
    ok, result = run(args.runner, script())
    print(result.stdout, end='')
    if not ok:
        print(result.stderr, file=sys.stderr)
        raise SystemExit(1)
    rules, layout = read('src/shared/RunHudRules.luau'), read('src/shared/PhoneHudLayout.luau')
    caught = 0
    for name, (old, new) in MUTANTS.items():
        assert old in rules, 'mutant target missing: ' + name
        if run(args.runner, script(rules=rules.replace(old, new, 1)))[0]:
            problems.append('mutant survived: ' + name)
        else:
            caught += 1
    for name, (old, new) in LAYOUT_MUTANTS.items():
        assert old in layout, 'layout mutant target missing: ' + name
        if run(args.runner, script(layout=layout.replace(old, new, 1)))[0]:
            problems.append('layout mutant survived: ' + name)
        else:
            caught += 1
    for p in problems:
        print('FAIL:', p)
    if problems:
        raise SystemExit(1)
    print('Run HUD passed: rules, layout on %d canvases, source wiring, %d mutants caught' % (len(CANVASES), caught))


if __name__ == '__main__':
    main()
