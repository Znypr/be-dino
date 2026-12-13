#!/usr/bin/env python3
"""BD-1394 one screen at a time (Config.MenuManagerEnabled, src/shared/MenuManagerRules.luau, src/client/MenuManager.luau,
src/client/MenuManagerWatch.client.luau). Owner playtest 2026-12-10: "menus are also overlapping with bars, it doesnt look like a real game"
(the Dino Index under the hatch's purple bar) and "menus are poorly placed, bad to read, small icons, overlapping with others".

Runs the REAL MenuManagerRules and PhoneHudLayout in the pinned Luau runtime and checks:
  * nothing opens over the hatch: a tapped menu is refused, a run summary / crystal reveal / tutorial / starter card waits and opens once the
    hatch is no longer the screen; the hatch's own steps (next egg, Eggs, the batch summary) go on; flag off = everything opens as before;
  * the hatch stage needs the hatch to BE the screen (the pooled effect layer alone kept it up over Eggs and the Index); flag off = the old rule;
  * the HUD hides only with the flag and only while a menu is up; every HUD piece draws under the menu cover (ZIndex);
  * the right tiles: icon readable at 64 px (tile >= 85 px) on every desktop canvas, and the phone HUD layout still has no overlap anywhere;
  * the Goals panel ends a gap left of the right tiles and never moves right;
  * BD-1453: the Tasks pill (ObjectivesPanel) ends a gap left of that shifted Goals header, clear of SHOP / DINOS on its row (Studio 2026-12-11);
  * Settings wears the gear (an uploaded owner picture, AssetSlots station_settings) only with the flag.
Source guards: the flag ships false, off in default, ON in playtest and the rehearsal list; Bootstrap.client is untouched; every reader keys on the
flag; the one PhoneHud line passes minTile only with the flag. Then every mutant of the rules must fail.
Usage: python tools/verify_menu_manager.py --runner luau.exe [--picture out.png]"""
from pathlib import Path
import argparse
import json
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DESKTOP = [(1274, 423), (1920, 1000), (1279, 684), (1366, 705)]
PHONES = [(1029, 444), (873, 357), (667, 339)]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
-- open decisions
for _, name in {"collection", "auras", "potions", "settings", "fusion", "detail", "home", "food"} do
    check(R.openDecision(true, "hatch", name) == "refuse", name .. " is refused while the hatch is the screen")
    check(R.openDecision(true, "eggs", name) == "open", name .. " opens when the hatch is not the screen")
    check(R.openDecision(false, "hatch", name) == "open", name .. " opens as before with the flag off")
    check(R.mayLeaveHatch(true, "hatch", name) == false and R.mayLeaveHatch(true, "", name) == true, name .. ": rail press rule")
end
for _, name in {"hatch", "eggs", "batchSummary"} do
    check(R.openDecision(true, "hatch", name) == "open", name .. " is a hatch step and goes on")
end
for _, name in {"results", "crystalReveal", "tutorial", "starter"} do
    check(R.openDecision(true, "hatch", name) == "queue", name .. " waits for the hatch")
    check(R.openDecision(true, "", name) == "open", name .. " opens at once outside the hatch")
end
check(R.flush(true, "hatch", "results") == nil, "nothing flushes while the hatch is the screen")
check(R.flush(true, "eggs", "results") == "results" and R.flush(true, "", "results") == "results", "the waiting screen opens after the hatch")
check(R.flush(true, "eggs", nil) == nil and R.flush(false, "eggs", "results") == nil, "no queue, no flag: nothing")
-- the hatch stage
check(R.hatchStageOn(true, true, "hatch", true) == true, "stage on the hatch screen")
check(R.hatchStageOn(true, true, "eggs", true) == false and R.hatchStageOn(true, true, "collection", true) == false, "the pooled layer alone never keeps the stage up")
check(R.hatchStageOn(true, false, "hatch", true) == false and R.hatchStageOn(true, true, "hatch", false) == false, "no cover or no layer: no stage")
check(R.hatchStageOn(false, true, "collection", true) == true and R.hatchStageOn(false, false, "hatch", true) == false, "flag off: the old rule")
-- the HUD and z-order
check(R.menuOpen(true, false) and R.menuOpen(false, true) and not R.menuOpen(false, false), "a menu is the cover or Fusion")
check(R.hudHidden(true, true) and not R.hudHidden(true, false) and not R.hudHidden(false, true), "the HUD hides only with the flag and a menu")
-- BD-1462 (Studio QA 2026-12-11): the run's DINOS n/5 catch counter (WildCatchHud, DisplayOrder 30, above BeDinoUI) hides with a menu
check(R.hidesWithMenu("WildCatchHud", 30, 0), "the DINOS n/5 catch counter hides with a menu (it covered menu titles and the GOLD tab)")
check(R.hidesWithMenu("SomeHud", 0, 0) and R.hidesWithMenu("SomeHud", -1, 0), "a gui at or under BeDinoUI hides as before")
check(not R.hidesWithMenu("GiftsGui", 6, 0) and not R.hidesWithMenu("Popup", 40, 0), "other guis above BeDinoUI are left alone")
check(not R.hidesWithMenu("BeDinoFusionUI", 0, 0) and not R.hidesWithMenu("HatchStoryboardUI", -5, 0), "menus and the hatch stage never hide")
check(R.HudMaxZ < R.MenuZ and R.hudUnderMenu(R.HudMaxZ) and not R.hudUnderMenu(R.MenuZ), "HUD under the menu cover")
for _, z in HudZ do check(R.hudUnderMenu(z, MenuZ), "a HUD piece at ZIndex " .. z .. " draws over the menu cover " .. MenuZ) end
check(R.MenuZ == MenuZ, "MenuManagerRules.MenuZ matches Bootstrap's ModalScrim ZIndex")
for _, name in {"ModalScrim", "Toasts", "HatchUiLayer", "HatchTapCatcher", "RevealFlash"} do check(not R.isHudPiece(name), name .. " stays with a menu") end
for _, name in {"PhoneHud", "GoalsPanel", "NextGoal", "HomeButton", "BuildBadge"} do check(R.isHudPiece(name), name .. " is HUD") end
check(R.KeepGuis.BeDinoFusionUI and R.KeepGuis.HatchStoryboardUI, "the Fusion menu and the hatch stage are never hidden as HUD")
-- BD-1458: the Gifts / Codes panel is a managed menu (Studio QA 2026-12-11: no tap-outside close, the HUD stayed around it)
do
    local on, shut, off = R.giftsState(true, true), R.giftsState(true, false), R.giftsState(false, true)
    check(on.cover and on.veil and not on.button, "Gifts open: the cover (tap outside closes), the HUD hidden, its Codes button hidden")
    check(not shut.cover and not shut.veil and shut.button, "Gifts shut: no cover, the HUD back, the Codes button back")
    check(not off.cover and not off.veil and off.button, "flag off: the old Gifts panel (no cover, no veil)")
    check(R.GiftsCover > 0 and R.GiftsCover < 1, "the cover dims the world but is not opaque")
end
-- tiles
check(R.readableTile() * R.TileIconShare >= R.ReadableIcon, "a readable tile holds a 64 px icon")
check(R.readableTile() <= 90, "the readable tile is not oversized")
check(R.tileSide(60, true) == R.readableTile() and R.tileSide(100, true) == 100 and R.tileSide(60, false) == 60, "tile side rule")
for _, c in Desktops do
    for _, tiles in {5, 4, 3} do
        local lay = L.compute({W = c[1], H = c[2], touch = false, tiles = tiles, chomp = true, timers = 3, inset = 36, calm = true, minTile = R.readableTile()})
        for _, p in L.problems(lay) do table.insert(fails, string.format("%dx%d tiles=%d: %s", c[1], c[2], tiles, p)) end
        if c[2] >= 600 then
            for _, t in lay.tiles do check(t.h * R.TileIconShare >= R.ReadableIcon - 0.01, string.format("%dx%d: tile %d px holds a %d px icon", c[1], c[2], t.h, R.ReadableIcon)) end
        end
        local old = L.compute({W = c[1], H = c[2], touch = false, tiles = tiles, chomp = true, timers = 3, inset = 36, calm = true})
        check(lay.tiles[1].h >= old.tiles[1].h, "tiles never get smaller with the flag")
    end
end
for _, c in Phones do
    for _, tiles in {5, 3} do
        local lay = L.compute({W = c[1], H = c[2], touch = true, tiles = tiles, chomp = true, timers = 3, inset = 36, calm = true, minTile = R.readableTile()})
        for _, p in L.problems(lay) do table.insert(fails, string.format("phone %dx%d tiles=%d: %s", c[1], c[2], tiles, p)) end
    end
end
-- Goals panel
check(R.goalsShift(800, 260, 1100) == 0, "a panel already left of the tiles stays")
check(R.goalsShift(1000, 260, 1100) == -172, "the panel ends 12 px left of the tiles: " .. R.goalsShift(1000, 260, 1100))
check(R.goalsShift(1000, 260, nil) == 0, "no tiles: no move")
check(R.goalsShift(50, 260, 200, 12, 0) == -50, "never further left than the screen edge")
for x = 0, 1200, 37 do check(R.goalsShift(x, 260, 1100) <= 0, "never moves right") end
-- BD-1453: the Tasks pill keeps left of the SHIFTED Goals header. Studio QA 2026-12-11 measured (BeDinoUI px): pill / Goals header / SHOP
local function clearOf(a, b) return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y end
for _, c in {
    {name = "1279x718", tasks = {x = 691, y = 79, w = 300, h = 44}, goals = {x = 886, y = 79, w = 260, h = 44}, hud = {{x = 31, y = 120, w = 226, h = 79}}},
    {name = "848x423", tasks = {x = 366, y = 72, w = 300, h = 44}, goals = {x = 561, y = 65, w = 170, h = 44}, hud = {{x = 23, y = 61, w = 171, h = 60}}},
    {name = "667x375", tasks = {x = 278, y = 72, w = 206, h = 44}, goals = {x = 392, y = 65, w = 169, h = 44}, hud = {{x = 21, y = 47, w = 152, h = 53}}},
} do
    local left = R.rowLeftLimit(c.tasks, c.hud, c.goals.x - R.TasksGap)
    local t = R.tasksRow(c.tasks, c.goals, left)
    check(clearOf(t, c.goals) and t.x + t.w <= c.goals.x - R.TasksGap + 0.01, c.name .. ": the pill ends a gap left of the Goals header (it hid GOALS (tap))")
    for _, b in c.hud do check(clearOf(t, b), c.name .. ": the pill stays clear of SHOP / DINOS") end
    check(t.w >= R.TasksMinW and t.w <= c.tasks.w and t.y == c.tasks.y and t.h == c.tasks.h, c.name .. ": same row, never wider, readable width")
end
do
    local apart = {x = 100, y = 79, w = 300, h = 44}
    check(R.tasksRow(apart, {x = 886, y = 79, w = 260, h = 44}, 0) == apart, "a pill already left of the Goals header stays")
    check(R.tasksRow(apart, {x = 200, y = 300, w = 260, h = 44}, 0) == apart, "a pill on another row stays")
    check(R.tasksRow(apart, nil, 0) == apart, "no Goals header: no move")
    local tight = {x = 150, y = 79, w = 300, h = 44}
    check(R.tasksRow(tight, {x = 260, y = 79, w = 169, h = 44}, 180) == tight, "no room for a readable pill: it keeps its place")
    check(R.rowLeftLimit({x = 300, y = 79, w = 300, h = 44}, {{x = 20, y = 300, w = 200, h = 50}}, 500) == 0, "a piece on another row is no limit")
    local left = R.rowLeftLimit({x = 300, y = 79, w = 300, h = 44}, {{x = 20, y = 70, w = 200, h = 50}}, 500)
    check(left == 232, "a piece on the row: the pill starts a gap right of it (" .. left .. ")")
    -- BD-1483: HUD v3 playtest, 1280 x 720 hub, measured in Studio: the Tasks pill sat ON the Goals header because the unseen banner / SIZE plate
    -- rects (PhoneHud_banner, PhoneHud_sizePlate) were counted as limits. Folded and open pill both end a gap left of the Goals header.
    local pill = {x = 691, y = 79.65, w = 300, h = 44}
    local gh = {x = 915, y = 79, w = 260, h = 44}
    local published = {
        PhoneHud_banner = {x = 379.1, y = 14, w = 520.8, h = 68.6}, PhoneHud_sizePlate = {x = 460.3, y = 88.2, w = 358.4, h = 53.2},
        PhoneHud_tellUs = {x = 31.9, y = 14, w = 100, h = 44}, PhoneHud_hud3_slot3 = {x = 568.5, y = 579.2, w = 64, h = 64},
    }
    for _, runHud in {true, false} do
        local counted = {}
        for name, b in published do if R.rowPieceCounts(name, runHud) then table.insert(counted, b) end end
        local t = R.tasksRow(pill, gh, R.rowLeftLimit(pill, counted, gh.x - R.TasksGap))
        if runHud then
            check(t ~= pill and t.x + t.w <= gh.x - R.TasksGap + 0.01 and clearOf(t, gh), "run HUD v2 hub: ONE header, the pill ends a gap left of GOALS (tap) (" .. t.x .. " + " .. t.w .. ")")
            local open = {x = t.x, y = t.y, w = t.w, h = 190}
            check(t.x + open.w <= gh.x - R.TasksGap + 0.01, "the open pill stays left of the Goals header too")
        else
            check(t == pill, "flag off: the old banner / SIZE plate limits still count (pill keeps its place when squeezed)")
        end
    end
    check(not R.rowPieceCounts("PhoneHud_banner", true) and not R.rowPieceCounts("PhoneHud_sizePlate", true), "undrawn pieces are no limit")
    check(R.rowPieceCounts("PhoneHud_shop", true) and R.rowPieceCounts("PhoneHud_tellUs", true) and R.rowPieceCounts("PhoneHud_banner", false), "drawn pieces still limit")
    -- BD-1483: 667 x 375 HUD v3 playtest (measured in Studio): Shop / Index / Music leave 100 px left of the Goals header, so the pill drops under it.
    do
        local phonePill = {x = 278.4, y = 72, w = 206.6, h = 44}
        local phoneGoals = {x = 418, y = 65, w = 169, h = 44}
        local phoneBoxes = {
            {x = 20.2, y = 98, w = 116, h = 44}, {x = 20.2, y = 148, w = 116, h = 44}, {x = 142.2, y = 98, w = 104, h = 44}, {x = 250.2, y = 98, w = 44, h = 44},
            {x = 20.2, y = 58, w = 103, h = 24}, {x = 126.2, y = 48, w = 44, h = 44}, {x = 448.5, y = 159.3, w = 119, h = 73.5}, {x = 599.3, y = 100.3, w = 44, h = 44},
            {x = 599.3, y = 152.7, w = 44, h = 44}, {x = 571, y = 207, w = 70, h = 70}, {x = 162, y = 236.4, w = 50, h = 50},
        }
        local left = R.rowLeftLimit(phonePill, phoneBoxes, phoneGoals.x - R.TasksGap)
        check(R.tasksRow(phonePill, phoneGoals, left) == phonePill, "phone: no room beside the Goals header (the old fix kept the pill on it)")
        check(not clearOf(phonePill, phoneGoals), "phone: the unmoved pill really lies on the Goals header (the case is real)")
        local below = R.tasksBelow(phonePill, phoneGoals, phoneBoxes)
        check(below ~= phonePill and clearOf(below, phoneGoals), "phone: ONE header, the pill drops clear of the Goals header")
        check(below.x + below.w <= phoneGoals.x + phoneGoals.w + 0.01 and below.y >= phoneGoals.y + phoneGoals.h, "phone: under the Goals header, right edges aligned")
        check(below.w >= R.TasksMinW and below.w <= phonePill.w and below.h == phonePill.h, "phone: readable width, never wider")
        for _, b in phoneBoxes do check(clearOf(below, b), "phone: the dropped pill stays clear of every HUD piece") end
        check(R.tasksBelow(phonePill, {x = 700, y = 65, w = 169, h = 44}, phoneBoxes) == phonePill, "a pill clear of the Goals header does not move")
        check(R.tasksBelow(phonePill, phoneGoals, {{x = 300, y = 113, w = 288, h = 44}}) == phonePill, "no clear spot under the header: it keeps its place")
        check(R.tasksBelow(phonePill, nil, phoneBoxes) == phonePill, "no Goals header: no move")
        local wide = R.tasksBelow({x = 278.4, y = 72, w = 400, h = 44}, phoneGoals, phoneBoxes)
        check(wide.y > phoneGoals.y and wide.x >= 306 - 0.01 and wide.w <= 281.01, "a wide pill is squeezed between the Music gear and the header end, not dropped on them")
    end
    local squeezed = R.tasksRow({x = 300, y = 79, w = 300, h = 44}, {x = 512, y = 79, w = 169, h = 44}, left)
    check(squeezed.x >= 232 and squeezed.x + squeezed.w <= 500, "squeezed between SHOP and the Goals header")
end
-- the hatch reveal: (a) the rarity ribbon clears the dino's head on every canvas, for both layouts (storyboard, plain stage), normal and big
for _, c in RevealCanvases do
    for _, lay in Layouts do
        for _, big in {false, true} do
            local top = R.dinoTop(c[2], if big then lay.dinoYBig else lay.dinoY, if big then lay.dinoHBig else lay.dinoH)
            local r = R.ribbon(true, c[1], c[2], top)
            local tag = string.format("%dx%d %s big=%s", c[1], c[2], lay.name, tostring(big))
            check(r.cy + r.h / 2 + 8 <= top + r.push + 0.01, tag .. ": the ribbon ends above the dino's head (bottom " .. (r.cy + r.h / 2) .. ", head " .. (top + r.push) .. ")")
            check(r.w >= math.min(R.RibbonMinW, math.min(c[1] * 0.3, 520 * math.min(1, c[2] / 793))) - 0.01, tag .. ": the ribbon stays readable")
            check(r.push <= c[2] * 0.1, tag .. ": the dino's head comes down at most 10 % of the screen (" .. r.push .. ")")
            -- the pushed dino: its head comes down by push, its feet stay on the pedestal
            local H = c[2] * (if big then lay.dinoHBig else lay.dinoH)
            local cy = c[2] * (if big then lay.dinoYBig else lay.dinoY)
            local p = R.dinoPush(r.push, H)
            local newTop, newFeet = cy + p.down - p.height * R.DinoFill / 2, cy + p.down + p.height * R.DinoFill / 2
            check(math.abs(newTop - (top + r.push)) < 0.5, tag .. ": the head comes down by the push")
            check(math.abs(newFeet - (cy + H * R.DinoFill / 2)) < 0.5, tag .. ": the feet stay on the pedestal")
            check(r.push == 0 or p.height >= H * 0.8, tag .. ": the dino stays big (" .. p.height / H .. ")")
            local old = R.ribbon(false, c[1], c[2], top)
            check(r.w <= old.w + 0.01, tag .. ": never bigger than before")
        end
    end
end
do
    local old = R.ribbon(false, 1280, 720, 78)
    check(math.abs(old.w - 384) < 0.01 and old.push == 0 and math.abs(old.cy - (384 * 167 / 444 / 2 + 6)) < 0.01, "flag off: the old ribbon")
    check(old.cy + old.h / 2 > 78, "the owner picture: flag off the ribbon reaches over the storyboard dino's head (so the rule matters)")
end
-- (b) NEXT never shows with PLAY AGAIN / HOME; the reveal's NEXT never touches a right HUD tile
check(R.showNext(true, false) and not R.showNext(true, true) and R.showNext(false, true), "NEXT gives way to the end row only with the flag")
for _, c in Desktops do
    local lay = L.compute({W = c[1], H = c[2], touch = false, tiles = 5, chomp = true, timers = 3, inset = 36, calm = true, minTile = R.readableTile()})
    local nextH = math.max(44, c[2] * 0.14)
    local plateW = math.min(c[1] * 0.45, c[2] * 0.16 * 439 / 137)
    local nextW = math.max(nextH * 2.5, plateW)
    local nx = {x = c[1] / 2 - nextW / 2, y = c[2] * StoryNextY - nextH / 2, w = nextW, h = nextH}
    for i, t in lay.tiles do check(not R.overlaps(nx, t), string.format("%dx%d: NEXT touches tile %d", c[1], c[2], i)) end
end
check(R.overlaps({x = 0, y = 0, w = 10, h = 10}, {x = 5, y = 5, w = 10, h = 10}) and not R.overlaps({x = 0, y = 0, w = 10, h = 10}, {x = 10, y = 0, w = 5, h = 5}), "overlap test")
-- BD-1486: the Dinos panel keeps the HUD it does not cover; every other menu hides it all (as before)
do
    local panel, tabs = {x = 139, y = 6, w = 365, h = 224}, {x = 510, y = 50, w = 56, h = 54}
    local covers = {panel, tabs}
    local stats, hotbar, timers, chips = {x = 6, y = 12, w = 127, h = 80}, {x = 197, y = 236, w = 266, h = 50}, {x = 467, y = 239, w = 101, h = 46}, {x = 276, y = 2, w = 368, h = 44}
    for _, r in {stats, hotbar, timers} do
        check(R.keepBehind("dinos", r, covers), "the Dinos panel keeps the stat rows / hotbar / timers in sight")
        check(not R.keepBehind(nil, r, covers) and not R.keepBehind("shop", r, covers) and not R.keepBehind("eggs", r, covers), "every other menu hides the HUD as before")
    end
    check(not R.keepBehind("dinos", chips, covers), "a piece the panel covers hides")
    check(not R.keepBehind("dinos", {x = 600, y = 60, w = 20, h = 20}, {tabs, {x = 590, y = 55, w = 40, h = 40}}), "a piece under a tab hides")
    check(not R.keepBehind("dinos", {x = 0, y = 0, w = 0, h = 0}, covers), "an empty piece is not kept")
    local canvas = {x = 0, y = 0, w = 667, h = 297}
    check(R.keepBehind("dinos", stats, covers, canvas), "a piece on the screen stays")
    check(not R.keepBehind("dinos", {x = -2000, y = -2000, w = 44, h = 44}, covers, canvas), "a piece parked off the screen hides (it cannot come back under the panel)")
    check(R.keepingMenu({"dinos"}) == "dinos" and R.keepingMenu({"dinos", "dinos"}) == "dinos", "the Dinos panel alone keeps the HUD")
    check(R.keepingMenu({"dinos", false}) == nil and R.keepingMenu({false}) == nil and R.keepingMenu({"shop"}) == nil, "one plain menu hides it all")
    check(R.HudRoot == "PhoneHud", "the kept layer is the phone HUD")
end
-- gear
check(R.settingsIcon(true) == "station_settings" and R.settingsIcon(false) == "shield", "Settings: the gear with the flag, the shield without")
if #fails > 0 then for _, f in fails do print("FAIL: " .. f) end error("menu manager checks failed") end
print("Menu manager checks passed")
local function dump(lay) local t = {} for _, r in lay.tiles do table.insert(t, string.format("[%d,%d,%d,%d]", r.x, r.y, r.w, r.h)) end return "[" .. table.concat(t, ",") .. "]" end
local a = L.compute({W = 1279, H = 684, touch = false, tiles = 4, chomp = true, timers = 3, inset = 36, calm = true})
local b = L.compute({W = 1279, H = 684, touch = false, tiles = 4, chomp = true, timers = 3, inset = 36, calm = true, minTile = R.readableTile()})
print("LAYOUT_JSON {\"before\":" .. dump(a) .. ",\"after\":" .. dump(b) .. "}")
'''

MUTANTS = {
    'Gifts: a tap outside does nothing': ('    return {cover = managed, veil = managed, button = not managed}', '    return {cover = false, veil = managed, button = not managed}'),
    'Gifts: the HUD stays': ('    return {cover = managed, veil = managed, button = not managed}', '    return {cover = managed, veil = false, button = not managed}'),
    'Gifts: managed with the flag off': ('    local managed = enabled and open\n', '    local managed = open\n'),
    'the hatch refuses nothing': ('if screen ~= R.HatchScreen then return "open" end', 'if true then return "open" end'),
    'any screen may interrupt the hatch': ('    if R.HatchFlow[name] then return "open" end\n', '    if name then return "open" end\n'),
    'Eggs is not a hatch step': ('R.HatchFlow = {hatch = true, eggs = true, batchSummary = true}', 'R.HatchFlow = {hatch = true, batchSummary = true}'),
    'the run summary is dropped': ('    if R.Deferred[name] then return "queue" end\n', ''),
    'flag off still refuses': ('    if not enabled then return "open" end\n    if screen', '    if screen'),
    'flush during the hatch': ('    if screen == R.HatchScreen then return nil end\n    return queued', '    return queued'),
    'the pooled layer keeps the stage': ('    return screen == R.HatchScreen\nend', '    return true\nend'),
    'the HUD hides with the flag off': ('    return enabled and menuOpen', '    return menuOpen'),
    'the HUD hides without a menu': ('    return enabled and menuOpen', '    return enabled'),
    'HUD may draw over the cover': ('    return hudZ < (menuZ or R.MenuZ)', '    return hudZ <= (menuZ or R.MenuZ) + 100'),
    'the toasts hide under a menu': ('R.Keep = {ModalScrim = true, Toasts = true,', 'R.Keep = {ModalScrim = true,'),
    'small tile icons': ('R.ReadableIcon = 64', 'R.ReadableIcon = 40'),
    'the tile rule ignores the flag': ('    if not enabled then return specSide end\n', ''),
    'the Goals panel stays under the tiles': ('    if over <= 0 then return 0 end\n    return -math.min', '    if over > -1e9 then return 0 end\n    return -math.min'),
    'the Goals panel touches the tiles': ('R.GoalsGap = 12', 'R.GoalsGap = 0'),
    'the Tasks pill stays under the Goals header': ('    if tasks.x + tasks.w <= right then return tasks end\n', '    if true then return tasks end\n'),
    'the Tasks pill touches the Goals header': ('R.TasksGap = 12', 'R.TasksGap = 0'),
    'the Tasks pill runs over SHOP': ('            left = math.max(left, b.x + b.w + (gap or R.TasksGap))', '            left = left'),
    'the Tasks pill ignores the row': ('    if tasks.y >= goals.y + goals.h or goals.y >= tasks.y + tasks.h then return tasks end -- not on the Goals row\n', ''),
    'a sliver of a Tasks pill': ('    if w < R.TasksMinW then return tasks end\n', ''),
    'the Tasks pill counts the undrawn banner (BD-1483)': ('    if runHud == true and R.HiddenWithRunHud[piece] == true then return false end\n', ''),
    'the undrawn pieces list is empty (BD-1483)': ('R.HiddenWithRunHud = {banner = true, sizePlate = true}', 'R.HiddenWithRunHud = {}'),
    'every piece is dropped (BD-1483)': ('    if runHud == true and R.HiddenWithRunHud[piece] == true then return false end\n    return true', '    return false'),
    'the dropped pill lands on the Goals header (BD-1483)': ('    local y = goals.y + goals.h + (gap or R.TasksBelowGap)', '    local y = goals.y'),
    'the dropped pill ignores the HUD pieces (BD-1483)': ('        if R.overlaps(moved, b) then return tasks end', '        if false then return tasks end'),
    'the dropped pill ignores Shop / Music (BD-1483)': ('    local w = math.min(tasks.w, right - R.rowLeftLimit(row, boxes, right))', '    local w = tasks.w'),
    'a pill that never touched the header drops (BD-1483)': ('    if not touches then return tasks end\n', ''),
    'the shield stays': ('R.GearIcon = "station_settings"', 'R.GearIcon = "shield"'),
    'the ribbon keeps its old size': ('    if bh > room then\n', '    if false then\n'),
    'the ribbon touches the head': ('R.RibbonGap = 8', 'R.RibbonGap = 0'),
    'the dino is never pushed': ('    local push = math.max(0, R.RibbonTop + bh + R.RibbonGap - dinoTop)', '    local push = 0'),
    'a tiny ribbon': ('        bw = math.max(math.min(bw, R.RibbonMinW), room / R.RibbonAspect)', '        bw = math.max(10, room / R.RibbonAspect)'),
    'the ribbon ignores the flag': ('    if not enabled then return {w = bw, h = bh, cy = bh / 2 + R.RibbonTop, push = 0} end\n', ''),
    'the pushed dino keeps its height (feet sink)': ('    return {height = math.max(height * 0.5, height - p / R.DinoFill), down = p / 2}', '    return {height = height, down = p}'),
    'the pushed dino does not move': ('    return {height = math.max(height * 0.5, height - p / R.DinoFill), down = p / 2}', '    return {height = height, down = 0}'),
    'NEXT over PLAY AGAIN / HOME': ('    return not (enabled and endsShown)', '    return true'),
    'NEXT hides with the flag off': ('    return not (enabled and endsShown)', '    return not endsShown'),
    'the catch counter stays over the menu': ('R.AboveHudGuis = {WildCatchHud = true}', 'R.AboveHudGuis = {}'),
    'every gui above BeDinoUI hides': ('    return displayOrder <= hudOrder or R.AboveHudGuis[guiName] == true', '    return true'),
    'the menus hide each other': ('    if R.KeepGuis[guiName] then return false end\n', ''),
    # BD-1486
    'every menu keeps the HUD': ('    if menu == nil or R.KeepBehind[menu] ~= true then return false end\n', '    if menu == nil then return false end\n'),
    'the Dinos panel hides the HUD': ('R.KeepBehind = {dinos = true}', 'R.KeepBehind = {}'),
    'the panel keeps what it covers': ('        if R.overlaps(rect, c) then return false end\n', ''),
    'a parked piece is kept': ('    if canvas and not R.overlaps(rect, canvas) then return false end\n', ''),
    'a plain menu keeps the HUD too':('        if typeof(h) ~= "string" or R.KeepBehind[h] ~= true then return nil end\n', ''),
}
LAYOUT_MUTANTS = {
    'minTile is ignored': ('local specTile = math.max(S.tile.side * u, if touch then 0 else (p.minTile or 0))', 'local specTile = S.tile.side * u'),
}


def source_checks():
    errors = []
    config = read('src/shared/Config.luau')
    if '    MenuManagerEnabled = false,\n' not in config:
        errors.append('Config.MenuManagerEnabled must ship false')
    profiles = read('tools/release_profiles.py')
    if ('_flag_off("MenuManagerEnabled"' not in profiles or 'Rule("MenuManagerEnabled", "set", True' not in profiles
            or '("MenuManagerEnabled", "BD-1394' not in profiles or '"MenuManagerEnabled"' not in read('tools/release_playtest.py')):
        errors.append('MenuManagerEnabled: off in default, on in playtest, in the rehearsal list and the playtest flag keys')
    boot = read('src/client/Bootstrap.client.luau')
    if 'MenuManager' in boot:
        errors.append('Bootstrap.client must not change (the lead owns it)')
    if 'if require(script.Parent.ModalGuard).routed(name,openFusion) then return end' not in boot:
        errors.append("Bootstrap's open() must still ask ModalGuard.routed first (the gate lives there)")
    guard = read('src/client/ModalGuard.luau')
    if 'local gate = Guard.gate\n    if gate and gate(name) then return true end' not in guard:
        errors.append('ModalGuard.routed asks the gate first')
    wiring = {
        'src/client/ShopScreens.luau': 'if Config.MenuManagerEnabled == true then require(script.Parent.MenuManager).attach(d.open) end',
        'src/client/HubTravelClient.luau': 'if Config.MenuManagerEnabled == true and require(script.Parent:WaitForChild("MenuManager")).blocks(destination) then return true end if ctx == nil',
        'src/client/HatchStageWatch.client.luau': 'ManagerRules.hatchStageOn(Manage, shade.Visible, gui:GetAttribute("Screen") :: any, layerFx ~= nil)',
        'src/client/KitWindow.luau': 'MenuManagerEnabled == true then require(script.Parent.MenuManager).acquire(gui :: ScreenGui) else veil(gui :: ScreenGui)',
        # BD-1462: the veil asks the rule (the HUD guis above BeDinoUI too)
        'src/client/MenuManager.luau': 'other.Enabled and Rules.hidesWithMenu(other.Name, other.DisplayOrder, gui.DisplayOrder) then',
        'src/client/WildTagClient.client.luau': 'gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder = "WildCatchHud", false, true, 30',
        'src/client/GoalsPanel.luau': 'MenuManagerEnabled == true then require(script.Parent:WaitForChild("MenuManager")) else nil',
        'src/client/PhoneHud.client.luau': 'minTile = if (Config :: any).MenuManagerEnabled == true then require(Shared.MenuManagerRules).readableTile() else nil',
        'src/client/MenuManagerWatch.client.luau': 'if (Config :: any).MenuManagerEnabled ~= true then return end',
        'src/client/HatchStage.luau': 'local Manage = (require(Shared:WaitForChild("Config")) :: any).MenuManagerEnabled == true',
        # BD-1453: the Tasks pill follows the shifted Goals header (flag off = TouchLayout's spot, untouched)
        'src/client/ObjectivesPanel.luau': 'local ManagerRules = if (require(Shared:WaitForChild("Config")) :: any).MenuManagerEnabled == true then require(Shared:WaitForChild("MenuManagerRules")) else nil',
    }
    objectives = read('src/client/ObjectivesPanel.luau')
    for needle in ('if ManagerRules and typeof(folded) == "Rect" then folded, openRect = besideGoals(gui, folded, openRect) end',
                   'local goals = Stack.fromRect(gui:GetAttribute("GoalsFoldedRect"))',
                   'rules.tasksRow(box, goals, rules.rowLeftLimit(box, boxes, goals.x - rules.TasksGap))',
                   'if moved == box then moved = rules.tasksBelow(box, goals, boxes) end',
                   'and rules.rowPieceCounts(name, runHud) then'): # BD-1483: undrawn banner / SIZE plate rects are no limit
        if needle not in objectives:
            errors.append('ObjectivesPanel BD-1453 wiring missing: ' + needle)
    stage = read('src/client/HatchStage.luau')
    for needle in ('local rib = ManagerRules.ribbon(Manage, screen.X, screen.Y, ManagerRules.dinoTop(',
                   'Vector2.new(rib.w, rib.h), Vector2.new(screen.X / 2, rib.cy)', 'Stage.growDino(s, rank, rib.push)',
                   'if nextShown or not ManagerRules.showNext(Manage, endMoved) then return end',
                   'if not ManagerRules.showNext(Manage, true) and nextButton then nextButton.Visible = false end'):
        if needle not in stage:
            errors.append('HatchStage reveal wiring missing: ' + needle)
    for path, needle in wiring.items():
        if needle not in read(path):
            errors.append(path + ': missing the flag-keyed wiring: ' + needle)
    gifts = read('src/client/GiftsPanel.client.luau')  # BD-1458: the Gifts panel joins the manager (flag-keyed)
    for needle in ('local Manager = if Config.MenuManagerEnabled == true then require(Shared:WaitForChild("MenuManagerRules")) else nil',
                   'coverButton.Activated:Connect(function() panel.Visible = false end)',
                   'release = require(script.Parent:WaitForChild("MenuManager")).acquire(u)',
                   'close.Activated:Connect(function() panel.Visible = false end)',
                   'open.Visible = allowed and (Manager == nil or Manager.giftsState(true, panel.Visible).button)',
                   # BD-1463: the dim covers the 58 px top bar too
                   'c.Position, c.Size = UDim2.fromOffset(0, -inset.Y), UDim2.new(1, 0, 1, inset.Y)'):
        if needle not in gifts:
            errors.append('GiftsPanel BD-1458 wiring missing: ' + needle)
    hs = read('src/client/HatchStageWatch.client.luau')
    if 'hatchStageOn(Manage' not in hs or 'local Manage = (Config :: any).MenuManagerEnabled == true' not in hs:
        errors.append('HatchStageWatch keys the stage rule on the flag')
    if 'HatchFlow' in read('src/client/MenuManager.luau') or 'RemoteEvent' in read('src/client/MenuManager.luau'):
        errors.append('MenuManager decides through MenuManagerRules only and sends nothing')
    slots = read('src/shared/AssetSlots.luau')
    m = re.search(r'station_settings = "(rbxassetid://\d+)"', slots)
    if not m:
        errors.append('the gear picture AssetSlots.Images.station_settings must be bound (no code-drawn icon)')
    return errors


def zindexes():
    phone = read('src/client/PhoneHud.client.luau')
    goals = read('src/client/GoalsPanel.luau')
    boot = read('src/client/Bootstrap.client.luau')
    hud = []
    m = re.search(r'root\.Name, root\.Size, root\.BackgroundTransparency, root\.ZIndex, root\.Active = "PhoneHud", [^,]+, [^,]+, (\d+),', phone)
    hud.append(int(m.group(1)) if m else 999)
    m = re.search(r'"GoalsPanel", UDim2\.fromOffset\(260, HEADER_H\), C\.panel, 0\.15, (\d+)', goals)
    hud.append(int(m.group(1)) if m else 999)
    m = re.search(r'local goalHUD=box\(gui,0,0,260,30,C\.panel,(\d+)\)', read('src/client/GoalHud.luau'))
    hud.append(int(m.group(1)) if m else 999)
    m = re.search(r'rail=box\(gui,14,0,186,382,C\.panel,(\d+)\)', boot)
    hud.append(int(m.group(1)) if m else 999)
    m = re.search(r'shade\.ZIndex,shade\.Parent = (\d+),gui', boot)
    menu = int(m.group(1)) if m else -1
    return hud, menu


def reveal_layouts():
    """The two reveal layouts as Luau tables: the storyboard's (HatchStoryboardRules.Reveal) and the plain stage's (HatchStage.Layout)."""
    out, next_y = [], None
    for name, path, pattern in (('storyboard', 'src/shared/HatchStoryboardRules.luau', r'R\.Reveal = \{([^}]*)\}'),
                                ('stage', 'src/client/HatchStage.luau', r'Stage\.Layout = \{([^}]*)\}')):
        m = re.search(pattern, read(path))
        assert m, 'reveal layout not found in ' + path
        vals = dict((k, float(v)) for k, v in re.findall(r'(\w+) = ([\d.]+)', m.group(1)))
        if name == 'storyboard':
            next_y = vals['nextY']
        out.append('{name="%s",dinoY=%s,dinoH=%s,dinoYBig=%s,dinoHBig=%s}' % (name, vals['dinoY'], vals['dinoH'], vals['dinoYBig'], vals['dinoHBig']))
    return '{' + ','.join(out) + '}', next_y


def program(rules_src, layout_src):
    hud, menu = zindexes()
    layouts, next_y = reveal_layouts()
    def table(items):
        return '{' + ','.join('{%d,%d}' % c for c in items) + '}'
    return ('local R=(function()\n' + rules_src + '\nend)()\nlocal L=(function()\n' + layout_src + '\nend)()\n'
            'local Desktops=' + table(DESKTOP) + '\nlocal Phones=' + table(PHONES) + '\nlocal RevealCanvases=' + table(DESKTOP + PHONES + [(757, 425), (1280, 720)]) +
            '\nlocal Layouts=' + layouts + '\nlocal StoryNextY=' + str(next_y) +
            '\nlocal HudZ={' + ','.join(map(str, hud)) + '}\nlocal MenuZ=' + str(menu) + '\n' + LUAU)


def run(runner, source):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'menu_manager.luau'
        path.write_text(source, encoding='utf-8')
        return subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')


def picture(out, layout_json):
    from PIL import Image, ImageDraw
    data = json.loads(layout_json)
    W, H = 1279, 684
    img = Image.new('RGB', (W * 2 + 30, H + 40), (235, 238, 242))
    d = ImageDraw.Draw(img)
    for i, key in enumerate(('before', 'after')):
        ox = i * (W + 30)
        d.rectangle([ox, 30, ox + W, 30 + H], fill=(120, 170, 120), outline=(20, 20, 20))
        d.text((ox + 8, 8), 'flag ' + ('off' if key == 'before' else 'on') + ': right tiles 1279x684 (icon = 76 % of the tile)', fill=(10, 10, 10))
        for x, y, w, h in data[key]:
            d.rectangle([ox + x, 30 + y, ox + x + w, 30 + y + h], fill=(250, 250, 250), outline=(16, 16, 11), width=3)
            s = int(h * 0.76)
            d.rectangle([ox + x + (w - s) // 2, 30 + y + (h - s) // 2, ox + x + (w + s) // 2, 30 + y + (h + s) // 2], outline=(200, 60, 60), width=2)
            d.text((ox + x - 70, 30 + y + h // 2), '%d px' % s, fill=(10, 10, 10))
        if key == 'after':
            left = min(t[0] for t in data[key])
            gx = left - 12 - 260
            d.rectangle([ox + gx, 30 + 60, ox + gx + 260, 30 + 104], fill=(60, 70, 90), outline=(10, 10, 10))
            d.text((ox + gx + 8, 30 + 75), 'Goals panel: ends 12 px left of the tiles', fill=(255, 255, 255))
    img.save(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    ap.add_argument('--picture')
    args = ap.parse_args()
    problems = source_checks()
    for p in problems:
        print('FAIL:', p)
    rules = read('src/shared/MenuManagerRules.luau')
    layout = read('src/shared/PhoneHudLayout.luau')
    result = run(args.runner, program(rules, layout))
    print(result.stdout, end='')
    if result.returncode or 'Menu manager checks passed' not in result.stdout or problems:
        print(result.stderr, file=sys.stderr)
        raise SystemExit(result.returncode or 1)
    caught = 0
    for name, (old, new) in MUTANTS.items():
        assert old in rules, 'mutant target missing: ' + name
        if run(args.runner, program(rules.replace(old, new, 1), layout)).returncode == 0:
            raise SystemExit('MUTANT SURVIVED: ' + name)
        caught += 1
    for name, (old, new) in LAYOUT_MUTANTS.items():
        assert old in layout, 'mutant target missing: ' + name
        if run(args.runner, program(rules, layout.replace(old, new, 1))).returncode == 0:
            raise SystemExit('MUTANT SURVIVED: ' + name)
        caught += 1
    if args.picture:
        line = next(l for l in result.stdout.splitlines() if l.startswith('LAYOUT_JSON '))
        picture(args.picture, line[len('LAYOUT_JSON '):])
        print('picture:', args.picture)
    print('Menu manager passed: rules, source wiring, %d mutants caught' % caught)


if __name__ == '__main__':
    main()
