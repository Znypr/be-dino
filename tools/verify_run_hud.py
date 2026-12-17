#!/usr/bin/env python3
"""BD-1473 run HUD v2 (Config.RunHudV3Enabled; OWNER 2026-12-11 rejected the BD-1467 card HUD: "copy ride a dino / steal an egg").
src/shared/RunHudRules.luau, src/shared/PhoneHudLayout.luau (p.runHud = flag on AND in a run), src/client/RunHud.luau, src/client/PhoneHud.client.luau,
src/client/WildTagClient.client.luau.

Runs the REAL RunHudRules, PhoneHudLayout, WildCatchRules, HubScaleRules and GrowthStarRules in the pinned Luau runtime and checks:
  * layout guards on the Studio canvases of 1280 x 720, 848 x 423 (desktop) and 667 x 375 (phone, touch) plus real phone and big desktop
    canvases, with and without CHOMP and potion timers: in a run the stat rows, the 5 hotbar slots, LEAP / CHOMP, the right squares, the potion
    timers, the test chip, the jump button and the thumbstick ring never touch; nothing is off the canvas (so nothing sits under Roblox's
    top-left buttons, which live above the canvas); the toast lane and the top-centre messages (biome strip, tip, big banner) cover no piece;
    on touch the hotbar sits between the thumbstick and the jump button and slots / squares are >= 44 px; every text is >= 14 px (>= 19 on touch);
  * the stat stack is bottom-left on a desktop (size over crystals, EGGS above) and top-left on touch (under the test chip; size, crystals, EGGS);
    the rows are tight (gap < 2 units) and the same width; the hotbar is centred on a desktop, at the bottom; the right squares are small
    (<= 11 units, >= 44 px) in one column; there is no BD-1467 card or DINOS chip;
  * flag off = the old HUD: without p.runHud the layout is exactly the old one (no hotbar, counters at the old spot);
  * measured thumbstick / jump: the hotbar moves to stay clear of both;
  * rules: the size number IS WildCatchRules.playerNumber (BD-1452); "+N"; EGGS only when > 0; catch notes fill the slots in order, the carried
    count trims them; short slot names; rarity ranks; the big banner words (growth steps, Rare-or-better catches); the biome strip on run start
    and biome change only; weather tips; the first-run cue (starter run only, gone after a catch / 25 s, only a SMALLER dino within 60 studs).
Source guards: the flag ships false, off in default, ON in playtest and the rehearsal list; PhoneHud loads RunHud and passes the run HUD only
with the flag and in a run; the plates exist only with the flag; WildTagClient hides its DINOS plate only with the flag; RunHud fills the hotbar
from the catch notes, draws portraits with DinosaurPreview and lives in the PhoneHud layer; JuicePass and the Tell us chip key on the flag;
Bootstrap.client is untouched; no remote is fired. Then every mutant of the rules and the layout must fail.
Usage: python tools/verify_run_hud.py --runner luau.exe"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# (W, H, inset, touch): the BeDinoUI canvas in Studio (58 px top bar) for the three asked sizes, then real phones (36 px top bar), a big desktop
CANVASES = [(1280, 662, 58, False), (848, 365, 58, False), (667, 297, 58, True),
            (667, 339, 36, True), (873, 357, 36, True), (1029, 444, 36, True), (1920, 1022, 58, False)]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
for _, c in Canvases do
    local W, H, inset, touch = c[1], c[2], c[3], c[4]
    for _, chomp in {true, false} do
        for _, timers in {0, 3} do
            local tag = string.format("%dx%d inset %d touch=%s chomp=%s timers=%d", W, H, inset, tostring(touch), tostring(chomp), timers)
            local p = {W = W, H = H, touch = touch, tiles = 3, chomp = chomp, timers = timers, inset = inset, calm = true, star = true, minTile = 85}
            local old = L.compute(p)
            local q = table.clone(p) q.runHud = true
            local lay = L.compute(q)
            for _, pr in L.runProblems(lay) do check(false, tag .. ": " .. pr) end
            -- the old layout is untouched without the flag (or at home)
            check(old.run2 == nil and old.hotbar == nil and old.sizeCounter == nil and old.thumbZone == nil and old.card == nil, tag .. ": flag off draws no run HUD piece")
            local q2 = table.clone(p) q2.runHud = false
            local off = L.compute(q2)
            check(off.crystals.x == old.crystals.x and off.crystals.y == old.crystals.y and off.eggs.x == old.eggs.x and off.squares[1].x == old.squares[1].x
                and off.tiles[1].w == old.tiles[1].w and off.testChip.y == old.testChip.y and off.text.counter == old.text.counter, tag .. ": runHud=false = the old layout")
            -- the stat stack: three same-width plates, tight, in one column
            local s, cr, e = lay.sizeCounter, lay.crystals, lay.eggs
            check(s.x == cr.x and cr.x == e.x and s.w == cr.w and cr.w == e.w and s.h == cr.h, tag .. ": the stat rows share one column and one size")
            if touch then
                check(s.y < cr.y and cr.y < e.y, tag .. ": phone stack top-down size, crystals, EGGS")
                check(s.y >= lay.testChip.y + lay.testChip.h and s.y < H * 0.25, tag .. ": phone stack top-left under the Roblox buttons and the test chip")
                check(cr.y - (s.y + s.h) < lay.unit * 2, tag .. ": phone rows tight")
            else
                check(e.y < s.y and s.y < cr.y, tag .. ": desktop stack bottom-up crystals, size, EGGS")
                check(cr.y + cr.h > H - lay.unit * 6 and cr.x < W * 0.1, tag .. ": desktop stack bottom-left")
                check(cr.y - (s.y + s.h) < lay.unit * 2, tag .. ": desktop rows tight")
            end
            check(s.x < W * 0.1, tag .. ": the stack is on the left")
            -- LEAD review of #806: wide plates, the icon and the number fill the plate height
            check(s.w >= 3.2 * s.h, tag .. ": stat plates are wide (" .. s.w .. " x " .. s.h .. ")")
            check(s.icon >= 0.85 * s.h, tag .. ": the stat icon fills the plate height")
            check(lay.text.counter >= 0.55 * s.h, tag .. ": the stat number fills the plate height (" .. lay.text.counter .. " in " .. s.h .. ")")
            if touch then
                check(lay.testChip.w <= 120 and lay.testChip.h <= 20 and (lay.testChip.text or 99) <= 12, tag .. ": the phone test chip is small")
                check(lay.testChip.y + lay.testChip.h + 2 <= s.y, tag .. ": the phone test chip sits clear above the stack")
            end
            -- the hotbar: 5 equal squares in one bottom row, LEAP / CHOMP after it
            check(#lay.hotbar == 5, tag .. ": five hotbar slots")
            for i, r in lay.hotbar do
                check(r.w == r.h and r.y == lay.hotbar[1].y and r.w == lay.hotbar[1].w, tag .. ": slot " .. i .. " square, in the row")
                if i > 1 then check(r.x > lay.hotbar[i - 1].x + lay.hotbar[i - 1].w, tag .. ": slots in order") end
            end
            check(lay.hotbar[1].y + lay.hotbar[1].h > H - lay.unit * 6, tag .. ": the hotbar sits at the bottom")
            check(#lay.squares == (if chomp then 2 else 1) and lay.squares[1].x > lay.hotbar[5].x + lay.hotbar[5].w and lay.squares[1].y == lay.hotbar[1].y, tag .. ": LEAP / CHOMP close the row")
            if not touch then
                check(math.abs(lay.action.x + lay.action.w / 2 - W / 2) <= 1, tag .. ": the desktop hotbar row is centred")
            else
                check(lay.hotbar[1].w < old.squares[1].h, tag .. ": phone slots are smaller than the old LEAP square")
            end
            -- the right column: small squares, one column
            for i, r in lay.tiles do
                check(r.w <= math.max(11 * lay.unit, 44) + 0.5 and r.w >= 44 and r.x == lay.tiles[1].x, tag .. ": tile " .. i .. " is a small square in one column")
            end
            check(lay.tiles[1].w < old.tiles[1].w or touch, tag .. ": desktop tiles are smaller than the old big tiles")
            if not touch then check(lay.tiles[1].w <= 56.5, tag .. ": desktop right buttons are about 56 px (" .. lay.tiles[1].w .. ")") end
            local lastT = lay.tiles[#lay.tiles]
            local mid = (lay.tiles[1].y + lastT.y + lastT.h) / 2
            check(mid > H * 0.3 and mid < H * 0.7, tag .. ": the right buttons sit mid-right (centre " .. math.floor(mid) .. ")")
            -- the top-centre messages
            check(math.abs(lay.strip.x + lay.strip.w / 2 - W / 2) <= 1 and lay.strip.w >= W * 0.4, tag .. ": the biome strip is a wide centred band")
            check(lay.big.y >= lay.strip.y + lay.strip.h and lay.big.y + lay.big.h <= lay.hotbar[1].y, tag .. ": the big banner sits under the strip, over the hotbar")
            check(lay.testChip.x < W * 0.1 and lay.testChip.y < H * 0.1 and lay.testChip.w <= 176 and lay.testChip.h <= 28, tag .. ": the test chip is small, top-left")
        end
    end
end
-- measured thumbstick / jump: the hotbar keeps clear of both
do
    local base = {W = 667, H = 297, touch = true, tiles = 3, chomp = false, timers = 3, inset = 58, calm = true, runHud = true}
    local a = table.clone(base) a.thumb = {x = 150, y = 200, w = 74, h = 74}
    local lay = L.compute(a)
    check(lay.action.x >= 150 + 74, "measured thumb: the hotbar moves right of the ring (" .. lay.action.x .. ")")
    for _, pr in L.runProblems(lay) do check(false, "measured thumb: " .. pr) end
    local b = table.clone(base) b.jump = {x = 480, y = 200, w = 70, h = 70}
    local lay2 = L.compute(b)
    check(lay2.action.x + lay2.action.w <= 480, "measured jump: the hotbar stays left of it (" .. (lay2.action.x + lay2.action.w) .. ")")
    for _, pr in L.runProblems(lay2) do check(false, "measured jump: " .. pr) end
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
check(R.plusText(3) == "+3" and R.plusText(0) == nil and R.plusText(0.4) == nil and R.plusText(-2) == nil, "+N text")
check(R.eggsShown(1, true) and not R.eggsShown(0, true) and not R.eggsShown(3, false) and not R.eggsShown(nil, true), "EGGS only while you carry eggs, in a run")
-- the hotbar
check(R.Slots == Wild.Config.CarryMax and R.Slots == 5, "one slot per carried catch")
local c1 = R.parseCatch("caught|small|raptor")
check(c1 ~= nil and c1.species == "raptor" and c1.word == "small", "a catch note parses")
check(R.parseCatch("too_big") == nil and R.parseCatch("caught|junk|raptor") == nil and R.parseCatch(nil) == nil, "other notes do not fill a slot")
local s = R.fill({}, 1, c1)
check(#s == 1 and s[1].species == "raptor", "the first catch fills slot 1")
s = R.fill(s, 2, {species = "compy", word = "tiny"})
check(#s == 2 and s[2].species == "compy" and s[1].species == "raptor", "the next catch fills the next slot, in order")
check(#R.fill(s, 2, nil) == 2, "no new catch: the slots stay")
check(#R.fill(s, 0, nil) == 0, "HOME / a new run empties the bar")
local padded = R.fill({}, 3, nil)
check(#padded == 3 and padded[1].species == nil, "a count above the notes fills unknown slots")
check(#R.fill(s, 99, nil) == 5, "never more than five slots")
local full = R.fill({{species = "a"}, {species = "b"}}, 2, {species = "c", word = "big"})
check(#full == 2 and full[1].species == "a" and full[2].species == "b", "a full, named bar ignores an extra note")
local late = R.fill(R.fill({{species = "raptor"}}, 2, nil), 2, {species = "compy", word = "tiny"})
check(#late == 2 and late[1].species == "raptor" and late[2].species == "compy", "the count first, the note later: the note names the open slot")
local named = {{species = "raptor"}}
check(R.place(named, {species = "compy"}) == false and named[1].species == "raptor", "the note first: no open slot yet, nothing overwritten (RunHud keeps it)")
local open = {{species = "raptor"}, {species = nil}}
check(R.place(open, {species = "compy"}) == true and open[2].species == "compy", "a kept note names the slot the count opened")
check(R.slotName("Compy", 6) == "Compy" and R.slotName("Pachycephalosaurus", 7) == "Pachyc." and #R.slotName("Pachycephalosaurus", 7) == 7, "short slot names with a dot")
check(R.slotRank(nil) == 1 and R.slotRank(4) == 4 and R.slotRank(9) == 5, "slot ranks")
-- the big banner
check(R.catchBanner(1) == nil and R.catchBanner(2) == nil and R.catchBanner(3) == "RARE!" and R.catchBanner(5) == "LEGENDARY!", "the banner for Rare-or-better catches only")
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
check(table.find(stepWords, "BIG!") ~= nil, "the BIG step pops BIG!")
-- the biome strip
local names = {meadow = "Sunny Meadow", jungle = "Jungle"}
check(R.biomeStrip(false, true, nil, "jungle", names) == "Jungle", "entering a run shows the biome")
check(R.biomeStrip(true, true, "jungle", "jungle", names) == nil, "the same biome in a run: nothing")
check(R.biomeStrip(true, true, "jungle", "meadow", names) == "Sunny Meadow", "the biome changing in a run shows it")
check(R.biomeStrip(true, false, "jungle", "meadow", names) == nil, "never outside a run")
check(R.biomeStrip(false, false, nil, "jungle", names) == nil, "the hub / cave homes room never shows the strip")
-- LEAD 2026-12-11: biome news only on the island in a run (the old banner covered the pen sign in the cave homes room)
check(R.oldBannerShown(false, true) == false, "home: the old banner never shows a biome line")
check(R.oldBannerShown(false, false) == true, "home: a weather event still shows on the old banner")
check(R.oldBannerShown(true, false) == false and R.oldBannerShown(true, true) == false, "in a run the old banner stays hidden")
check(R.biomeCardShown(true, "warning") and not R.biomeCardShown(false, "warning"), "Storm incoming only in a run")
check(not R.biomeCardShown(true, "arrival") and not R.biomeCardShown(false, "arrival"), "the <biome> time card never (the strip says it)")
-- LEAD review of #806: the catch tip is short, names the species only and never ends in "..."
local function roomFor(n) return function(text) return #text <= n end end
check(R.catchTip("Compy", roomFor(40)) == "Caught a Compy!", "catch tip: Caught a Compy!")
check(R.catchTip("Pachycephalosaurus", roomFor(20)) == "Caught a dino!", "catch tip: a long name that does not fit gives Caught a dino!")
check(R.catchTip(nil, nil) == "Caught a dino!" and R.catchTip("", nil) == "Caught a dino!", "catch tip: no name gives Caught a dino!")
for _, name in {"Compy", "Stegosaurus", "Quetzalcoatlus", "Pachycephalosaurus", "Parasaurolophus"} do
    for _, room in {14, 20, 30, 60} do
        local tip = R.catchTip(name, roomFor(room))
        check(string.find(tip, "...", 1, true) == nil and string.find(tip, "…", 1, true) == nil, "catch tip never has an ellipsis (" .. name .. ")")
        check(#tip <= room, "catch tip fits its room (" .. name .. ", " .. room .. ")")
        check(string.find(tip, "Normal", 1, true) == nil, "catch tip has no size word")
    end
end
-- the plate look: near-black, about half see-through, a thin light edge; white numbers
local P = R.Plate
check(P.rgb[1] <= 24 and P.rgb[2] <= 24 and P.rgb[3] <= 28 and math.abs(P.rgb[1] - P.rgb[2]) <= 6, "plates are near-black (not olive or khaki)")
check(P.transparency >= 0.2 and P.transparency <= 0.55, "plates are see-through (20-55 %, never solid)")
check(P.edge[1] >= 200 and P.edge[2] >= 200 and P.edge[3] >= 200 and P.edgePx <= 2 and P.edgeTransparency < 0.8, "plates and empty slots have a thin light edge")
check(R.NumberRGB[1] == 255 and R.NumberRGB[2] == 255 and R.NumberRGB[3] == 255, "numbers are white")
for id in names do check(R.BiomeIcons[id] ~= nil, "biome " .. id .. " has an icon") end
-- the first-run cue
local base = {starter = true, runState = "Active", caught = 0, shown = 0, menuOpen = false, done = false}
check(R.cueOn(base) == true, "first run, in a run: the cue")
for k, v in {starter = false, runState = "Sanctuary", caught = 1, shown = 25, menuOpen = true, done = true} do
    local t = table.clone(base) t[k] = v
    check(R.cueOn(t) == false, "no cue when " .. k .. " = " .. tostring(v))
end
check(R.CueText == "Catch dinos smaller than you!", "cue words")
check(R.cueTarget(40, {{number = 50, distance = 5}, {number = 39, distance = 30}, {number = 20, distance = 10}}) == 3, "the nearest SMALLER dino")
check(R.cueTarget(40, {{number = 40, distance = 5}, {number = 60, distance = 1}}) == nil, "equal or bigger: no cue")
check(R.cueTarget(40, {{number = 10, distance = 61}}) == nil, "too far: no cue")
if #fails > 0 then for _, f in fails do print("FAIL: " .. f) end error("run HUD checks failed") end
print("Run HUD checks passed (" .. #Canvases .. " canvases)")
'''

MUTANTS = {
    'number ignores the word': ('return Wild.playerNumber(speciesId, Wild.playerWord(big, sizeTag), growth, cfg, hub, rarity)', 'return Wild.playerNumber(speciesId, "normal", growth, cfg, hub, rarity)'),
    'plus zero': ('gained < 1 or', 'gained < 0 or'),
    'eggs at zero': ('eggs == eggs and eggs >= 1', 'eggs == eggs and eggs >= 0'),
    'fill never trims': ('        if i > n then break end\n', ''),
    'fill skips the catch': ('    R.place(out, caught)\n    return out', '    return out'),
    'place overwrites a named slot': ('        if s.species == nil then\n', '        if true then\n'),
    'place says placed when full': ('            return true\n        end\n    end\n    return false', '            return true\n        end\n    end\n    return true'),
    'strip shows at home': ('    if not running or typeof(now) ~= "string" then return nil end', '    if typeof(now) ~= "string" then return nil end'),
    'old banner shows the biome at home': ('    if running then return false end\n    return not biomeLine', '    if running then return false end\n    return true'),
    'old banner shows in a run': ('    if running then return false end\n    return not biomeLine', '    return not biomeLine'),
    'storm card at home': ('    return running and kind == "warning"', '    return kind == "warning"'),
    'arrival card comes back': ('    return running and kind == "warning"', '    return running'),
    'slot name no dot': ('return string.sub(text, 1, m - 1) .. "."', 'return string.sub(text, 1, m)'),
    'banner for commons': ('if r < R.RareCatchRank then return nil end', ''),
    'pop outside a run': ('    if not running then return nil end\n    local step', '    local step'),
    'smaller word pops': ('Wild.WordRank[wordAfter] > Wild.WordRank[wordBefore]', 'Wild.WordRank[wordAfter] ~= Wild.WordRank[wordBefore]'),
    'strip every tick': ('if wasRunning and now == before then return nil end', ''),
    'cue every run': ('if s.starter ~= true or s.runState ~= "Active" then return false end', 'if s.runState ~= "Active" then return false end'),
    'cue after a catch': ('if typeof(s.caught) == "number" and s.caught > 0 then return false end', ''),
    'cue on bigger dinos': ('Wild.canCatch(mine, w.number)', 'Wild.canCatch(w.number, mine)'),
    'catch tip keeps a long name': ('    if fits == nil or fits(full) then return full end', '    return full'),
    'catch tip size word': ('local full = "Caught a " .. speciesName .. "!"', 'local full = "Caught a Normal " .. speciesName .. "!"'),
    'olive plates': ('R.Plate = {rgb = {10, 10, 12}, transparency = 0.25', 'R.Plate = {rgb = {92, 88, 40}, transparency = 0.25'),
    'solid plates': ('rgb = {10, 10, 12}, transparency = 0.25,', 'rgb = {10, 10, 12}, transparency = 0.05,'),
    'gold numbers': ('R.NumberRGB = {255, 255, 255}', 'R.NumberRGB = {255, 220, 50}'),
    'parse any word': ('if kind ~= "caught" or not Wild.validWord(word) then return nil end', 'if kind ~= "caught" then return nil end'),
}
LAYOUT_MUTANTS = {
    'hotbar under the thumbstick': ('if out.thumbZone then left = out.thumbZone.x + out.thumbZone.w + u end', ''),
    'hotbar into the jump button': ('            right = jump.x - u\n', ''),
    'phone stack bottom-left': ('        if touch then\n            local y0', '        if false then\n            local y0'),
    'big right tiles': ('        specTile = math.max(S.run.tile * u, L.MinTarget)\n        if not touch then specTile = math.min(specTile, S.run.tileMax) end\n', ''),
    'right buttons over 56 px': ('if not touch then specTile = math.min(specTile, S.run.tileMax) end', ''),
    'thin stat numbers': ('math.floor(R2.row * u * R2.fill + 0.5)', '0'),
    'narrow plates': ('R2.chars * L.CharW * t.counter', '3 * L.CharW * t.counter'),
    'small stat icon': ('local icon = math.floor(row * R2.icon + 0.5)', 'local icon = math.floor(row * 0.7 + 0.5)'),
    'big phone chip': ('local chip = if touch then R2.chipTouch else R2.chip', 'local chip = R2.chip'),
    'phone chip on the stack': ('local y0 = out.testChip.y + out.testChip.h + math.max(4, 1.5 * u)', 'local y0 = out.testChip.y + out.testChip.h - 4'),
    'timers stay on the row': ('            out.timers.y = y - u - out.timers.h\n', ''),
    'strip over the phone stack': ('local sw = math.min(W * R2.strip.share, if touch then W - 2 * stackRight else W)', 'local sw = W * R2.strip.share'),
    'tiny slot words': ('L.textSize(R2.slotWord, H, touch), L.textSize(R2.strip.cap', 'math.floor(R2.slotWord * u), L.textSize(R2.strip.cap'),
    'loose rows': ('local gapR = math.max(2, math.floor(R2.rowGap * u + 0.5))', 'local gapR = math.floor(4 * u)'),
    'chip on the counters': ('if not run2 then out.testChip =', 'out.testChip ='),
    'flag off changes the counters': ('    local run2 = p.runHud == true\n', '    local run2 = true\n'),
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
    canv = '{' + ','.join('{%d,%d,%d,%s}' % (w, h, i, 'true' if t else 'false') for w, h, i, t in CANVASES) + '}'
    parts.append('local Wild, Hub, Star, R, L = MOD_WildCatchRules, MOD_HubScaleRules, MOD_GrowthStarRules, MOD_RunHudRules, MOD_PhoneHudLayout\n')
    parts.append('local Rar = %s\nlocal Canvases = %s\n' % (rar, canv))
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
            or '("RunHudV3Enabled", "BD-14' not in profiles or '"RunHudV3Enabled"' not in read('tools/release_playtest.py')):
        errors.append('RunHudV3Enabled: off in default, on in playtest, in the rehearsal list and FLAG_KEYS')
    phone = read('src/client/PhoneHud.client.luau')
    for needle, why in (
        ('local runHud = (Config :: any).RunHudV3Enabled == true', 'PhoneHud reads the flag'),
        ('local RunHud: any = if runHud then require(script.Parent:WaitForChild("RunHud")) else nil', 'RunHud is loaded only with the flag'),
        ('runHud = runHud and (inRun or hud3),', 'the layout gets the run HUD only with the flag and in a run (BD-1479: or in the hub with HUD v3)'),
        ('if runHud then\n    local row, number = counter("SizeCounter"', 'the size row and the plates exist only with the flag'),
        ('plateFrame.Visible, plateFrame.Size = lay.run2 == true', 'the plates show only in the run layout'),
        ('local v3Run = runHud and running', 'the run HUD state keys on the flag'),
        ('plate.Visible = running and not v3Run', 'the SMALL / BIGGER plate is off the run HUD (flag on only)'),
        ('hintLabel.Visible = hint ~= nil and hint.Visible and running and not v3Run', 'the grow hint is off the run HUD (flag on only)'),
        ('if not runHud then grownCallout(step) end', 'the GROWN! call-out yields to the big banner (flag on only)'),
        ('if runHud then eggsRow.Visible = if hud3 and not running then false else (not v3Run or RunHud.eggsShown(eggCount, running)) end','EGGS only while you carry eggs (flag on, in a run)'),
        ('if not runHud then return nil end', 'the thumbstick is read only with the flag'),
    ):
        if needle not in phone:
            errors.append('PhoneHud: ' + why)
    if 'if (Config :: any).RunHudV3Enabled == true then return end' not in read('src/client/JuicePass.client.luau'):
        errors.append('JuicePass: the SIZE plate "+N" float is off with the run HUD (its plate is gone)')
    if 'and not (active and (Config :: any).RunHudV3Enabled == true)' not in read('src/client/FeedbackClient.client.luau'):
        errors.append('FeedbackClient: Tell us waits for home in a run')
    wild = read('src/client/WildTagClient.client.luau')
    if ('local hotbarOn = (Config :: any).RunHudV3Enabled == true and (Config :: any).PhoneHudZonesEnabled == true' not in wild
            or 'plate.Visible = not hotbarOn' not in wild):
        errors.append('WildTagClient: the DINOS n/5 plate hides only while the run HUD hotbar is on')
    if 'notify(if hotbarOn then catchTip(name) else Rules.caughtText(word, name), C.gold, if hotbarOn then "wild_catch_" .. species else "wild_catch")' not in wild:
        errors.append('WildTagClient: with the run HUD the catch toast is RunHudRules.catchTip ("Caught a Compy!", never cut off)')
    for needle, why in (
        ('runFace(o, lay.run2 == true)', 'the right buttons wear the run HUD plate in a run (no gradient tiles)'),
        ('if shine then shine.Enabled = not lay.run2 end', 'the crystal number is white in a run (only the icon carries colour)'),
        ('words.TextSize = lay.testChip.text or Cohesion.Text.chip', 'the phone test chip words are smaller'),
        ('local look = RunHud.Plate', 'the stat plates use RunHudRules.Plate'),
    ):
        if needle not in phone:
            errors.append('PhoneHud: ' + why)
    if 'local f = plate(ctx.root, "HotbarSlot" .. i, 5, Rules.Plate.transparency)' not in read('src/client/RunHud.luau'):
        errors.append('RunHud: the hotbar slots use RunHudRules.Plate')
    weather = read('src/client/WeatherVisuals.client.luau')
    for needle, why in (
        ('local stripInRun=(require(Shared.Config)::any).RunHudV3Enabled==true', 'the biome card rule keys on the flag'),
        ('and (not stripInRun or RunHudRules.biomeCardShown(inRun,"warning")) then', '"Storm incoming" only in a run with the flag'),
        ('and (not stripInRun or RunHudRules.biomeCardShown(inRun,"arrival")) then', 'the "<biome> time" card never with the flag (the strip says it)'),
    ):
        if needle not in weather:
            errors.append('WeatherVisuals: ' + why)
    if 'banner.Visible = if runHud then RunHud.oldBannerShown(running, biomeOn and (id == "clear" or id == "")) else true' not in phone:
        errors.append('PhoneHud: with the flag the old banner never shows a biome line (hub / cave homes room) and hides in a run')
    if 'local shown = run and lay ~= nil and lay.run2 == true' not in read('src/client/RunHud.luau'):
        errors.append('RunHud: the strip, slots and banners show only in a run (never in the hub or the cave homes room)')
    client = read('src/client/RunHud.luau')
    for needle, why in (
        ('return Rules.number(c:GetAttribute("SpeciesId"), c:GetAttribute("BigDinosaur"), c:GetAttribute("SizeTag"), c:GetAttribute("GrowthScore"), Config, HubScale, c:GetAttribute("CatchRarity"))', 'the size number comes from RunHudRules.number (= playerNumber)'),
        ('caught = Rules.parseCatch(c:GetAttribute("WildCatchNote"))', 'the hotbar fills from the server catch notes'),
        ('filled = Rules.fill(filled, c:GetAttribute("WildCatchCount"), nil)', 'the carried count trims the hotbar'),
        ('while waiting[1] and Rules.place(filled, waiting[1]) do table.remove(waiting, 1) end', 'a note that came before its count still names its slot'),
        ('Preview.add(ui.holder, s.species, "base")', 'the slot portrait is the 3D preview (Index method)'),
        ('local f = plate(ctx.root, "HotbarSlot" .. i, 5, Rules.Plate.transparency)', 'the slots live in the PhoneHud layer (MenuManager hides them with a menu)'),
        ('f.Parent = ctx.root', 'the big banner lives in the PhoneHud layer'),
        ('local f = plate(ctx.root, "BiomeStrip", 6, 0.5)', 'the biome strip lives in the PhoneHud layer'),
        ('local t = label(ctx.root, "Tip", 8)', 'the tips live in the PhoneHud layer'),
        ('menuOpen = menuOpen()', 'the world cue hides while a menu is open'),
        ('Rare.lineFromPayload(data)', 'rare news words come only from the checked payload'),
        ('Rules.biomeStrip(wasRunning, shown, lastBiome, id, Biome.Names)', 'the biome strip follows RunHudRules.biomeStrip'),
    ):
        if needle not in client:
            errors.append('RunHud: ' + why)
    for bad in ('DinoCard', 'cardSlot', 'DinosCount', 'EventLine'):
        if bad in client:
            errors.append('RunHud: the BD-1467 piece %s is back (OWNER rejected it 2026-12-11)' % bad)
    for path in ('src/client/RunHud.luau', 'src/shared/RunHudRules.luau'):
        text = read(path)
        for bad in (':FireServer', ':InvokeServer', 'DataStore', 'SetAttribute('):
            if bad in text:
                errors.append(path + ' is presentation only: ' + bad)
    if 'RunHud' in read('src/client/Bootstrap.client.luau'):
        errors.append('Bootstrap.client must not change (size ceiling)')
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
