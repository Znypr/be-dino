#!/usr/bin/env python3
"""BD-1479 HUD v3 + the Dinos inventory (Config.HudV3InventoryEnabled, on top of the HUD v2 run HUD; OWNER 2026-12-11 "match closer hud and
ui to this reference ... we also need an inventory ... adding money or other stuff, and directing to shop"). docs/267 is the look.
src/shared/HudV3Rules.luau, src/shared/UiTokens.luau, src/shared/PhoneHudLayout.luau, src/shared/UiKit.luau, src/client/HudV3.luau,
src/client/DinosInventory.luau, src/client/PhoneHud.client.luau.

Runs the REAL HudV3Rules, PhoneHudLayout, PenRules, WildCatchRules and UiTokens in the pinned Luau runtime and checks:
  * layout guards in the hub and in a run on the Studio canvases 1280 x 720, 848 x 423 (desktop), 667 x 375 (phone, touch) plus real phone
    and big desktop canvases, with and without CHOMP and potion timers: Shop, Index, the Music switch, the gear, the stat rows and their "+",
    the right squares, the hub hotbar / run hotbar, the biome + weather timers, the potion timers, the chips, Roblox's jump button and
    thumbstick never touch; nothing is off the canvas; the toast lane covers nothing; on touch every tap target is >= 44 px; every text >= 14
    (>= 19 on touch); Shop / Index sit left-middle, the "+" right of its row, the timers bottom-right, the hub hotbar bottom;
  * the Dinos panel on every canvas: on the canvas, header pieces apart, 44 px targets on touch, the tabs outside the right edge;
  * rules: "+" routes (crystals -> the Shop crystals page, size -> potions; never Robux), the earn card, the Music switch, kid timer words,
    entries (copies grouped by what they ride, pen income from PenRules), sort (rarity / size / newest), search + Size filter, the count text,
    the tooltip (Pen only with the pens on), the equipped entry, the hotbar picks (ridden first, favourites, best earners), short names,
    the tooltip spot, the right tiles per state; docs/267 tokens (outline px, lighter-top gradients, 13 % header, opaque panels);
Source guards: the flag ships false, off in default, ON in playtest + the rehearsal list + FLAG_KEYS; PhoneHud loads HudV3 only with the
flag; the inventory uses MenuManager.acquire and closes on X / backdrop / Escape / another menu; Ride fires the existing EquipSpecies path
with the size word; the "+" never touches MarketplaceService; every screen piece comes from UiKit; Bootstrap.client is untouched. Then every
mutant of the rules and the layout must fail.
Usage: python tools/verify_hud_v3.py --runner luau.exe"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# (W, H, inset, touch): the BeDinoUI canvas in Studio (58 px top bar) for the three asked sizes, then real phones (36 px top bar), a big desktop
CANVASES = [(1280, 662, 58, False), (848, 365, 58, False), (667, 297, 58, True),
            (667, 319, 58, True), (667, 339, 36, True), (873, 357, 36, True), (1029, 444, 36, True), (1920, 1022, 58, False)]


def read(path):
    p = ROOT / path
    return p.read_text(encoding='utf-8').replace('\r\n', '\n') if p.exists() else ''


LUAU = r'''
local fails = {}
local seenFail = {}
local function check(ok, what) if not ok and not seenFail[what] then seenFail[what] = true table.insert(fails, what) end end
-- ---------------------------------------------------------------- the HUD layout
for _, c in Canvases do
    local W, H, inset, touch = c[1], c[2], c[3], c[4]
    for _, inRun in {false, true} do
        for _, chomp in {true, false} do
            for _, timers in {0, 3} do
                local tag = string.format("%dx%d inset %d touch=%s run=%s chomp=%s timers=%d", W, H, inset, tostring(touch), tostring(inRun), tostring(chomp), timers)
                local p = {W = W, H = H, touch = touch, tiles = 2, chomp = chomp, timers = timers, inset = inset, calm = true, star = true, minTile = 85, runHud = true}
                -- (QuestsV2Enabled on in the chomp cases, off in the others: every canvas, with and without potion timers, checks both
                -- the Quests button and the goals pill it replaces)
                local lay = R.layout(L.compute(p), {inRun = inRun, quests = chomp})
                for _, pr in R.problems(lay) do check(false, tag .. ": " .. pr) end
                local h3 = lay.hud3
                -- QA 2026-12-14: the Quests button tops the left stack (Shop's size, right above Shop), or on a short phone sits right
                -- after Shop; never in a run, never on another piece
                if inRun then
                    check(h3.quests == nil, tag .. ": no Quests button in a run")
                elseif not chomp then
                    check(h3.quests == nil, tag .. ": Quests flag off: no Quests button")
                else
                    local q, s = h3.quests, lay.left[1]
                    check(q ~= nil, tag .. ": the hub has a Quests button")
                    if q then
                        local chip = lay.testChip
                        local above = not h3.questsTop and q.x == s.x and q.w == s.w and q.y + q.h <= s.y and s.y - (q.y + q.h) <= 3 * lay.unit + 12
                        local afterShop = h3.questsTop == true and h3.chipBeside == true and q.y == s.y and q.x > s.x + s.w and q.x - (s.x + s.w) <= 12
                        local afterChip = h3.questsTop == true and not h3.chipBeside and q.y == chip.y and q.x > chip.x + chip.w and q.x - (chip.x + chip.w) <= 12
                        check(above or afterShop or afterChip, tag .. ": Quests tops the left stack (or joins the top-left row when there is no room)")
                        if not touch then check(not h3.questsTop or H < 400, tag .. ": a desktop of 400+ px has room for Quests on top of the stack") end
                        check(q.y >= 0 and q.x >= 0 and q.y + q.h <= H and q.x + q.w <= W, tag .. ": Quests is on the canvas")
                        for _, it in R.pieces(lay) do
                            local r = it.rect
                            if it.name ~= "quests" and r.x + r.w > 0 and r.y + r.h > 0 then
                                local hit = q.x < r.x + r.w and r.x < q.x + q.w and q.y < r.y + r.h and r.y < q.y + q.h
                                check(not hit, tag .. ": Quests overlaps " .. it.name)
                            end
                        end
                    end
                end
                -- BD-1521: the Settings row for Codes / Tell us! is there at home AND in a run
                check(h3.chipsInSettings == true, tag .. ": Codes / Tell us! stay reachable in Settings")
                -- QA 2026-12-14: the amplifier rows (all three) sit left of the right column, top-aligned, on nothing and on the canvas
                local ar = h3.ampRows
                check(ar ~= nil, tag .. ": the amplifier rows have a place")
                if ar then
                    check(ar.x >= 0 and ar.y >= 0 and ar.x + ar.w <= W and ar.y + ar.h <= H, tag .. ": the amplifier rows are on the canvas")
                    local col = lay.tiles[1]
                    check(col ~= nil and ar.x + ar.w <= col.x and math.abs(ar.y - col.y) <= 1 or (h3.gearRight and ar.y <= col.y),
                        tag .. ": the amplifier rows stand left of the right column, at its top")
                    local others = {{"the hotbar", h3.hotbarRow}, {"the timers", h3.timers}, {"the potion timers", if lay.timers.h > 0 then lay.timers else nil},
                        {"the jump button", if touch then lay.jump else nil}}
                    for _, it in R.pieces(lay) do table.insert(others, {it.name, it.rect}) end
                    for _, o in others do
                        local r = o[2]
                        if r and r.w > 0 and r.x + r.w > 0 then check(not L.overlaps(ar, r), tag .. ": the amplifier rows overlap " .. o[1]) end
                    end
                end
                -- a run: the "+" right of its row, the same height line (Ride a Dino's stat stack)
                if inRun then
                    for _, pair in {{lay.sizeCounter, h3.plusSize}, {lay.crystals, h3.plusCrystals}} do
                        local row, plus = pair[1], pair[2]
                        check(plus.x > row.x + row.w and plus.x - (row.x + row.w) <= 2 * lay.unit + 3, tag .. ": the + sits right of its row")
                        check(math.abs((plus.y + plus.h / 2) - (row.y + row.h / 2)) <= 1, tag .. ": the + is centred on its row")
                        check(plus.w == plus.h, tag .. ": the + is square")
                    end
                else
                    -- BD-1486 (OWNER 2026-12-13): Ride a Dino's counters bottom-left: a dark plate per row, the green "+" right of it
                    check(h3.plateCounters == true, tag .. ": the hub counters sit on plates (Ride a Dino)")
                    local cr, sr = lay.crystals, lay.sizeCounter
                    check(cr.x <= math.max(6, W * 0.012) + 0.5 and sr.x == cr.x, tag .. ": the counters hug the left edge (" .. cr.x .. ")")
                    check(sr.y + sr.h <= cr.y, tag .. ": the size row over the money row")
                    if touch then
                        check(cr.y + cr.h <= h3.thumbZone.y and cr.y + cr.h >= h3.thumbZone.y - 2 * L.MinTarget, tag .. ": the counters sit right above the thumbstick")
                    else
                        check(cr.y + cr.h >= H - H * 0.05, tag .. ": the counters at the bottom-left (" .. (cr.y + cr.h) .. ")")
                    end
                    -- RaD 09: the number ~3.1 % of the height on a desktop (the phone text floor), one size for both rows
                    check(lay.text.counter >= (if touch then 19 else math.floor(H * 0.03)) and lay.text.counter <= math.max(19, math.ceil(H * 0.035)), tag .. ": the counter numbers are RaD-sized (" .. lay.text.counter .. ")")
                    check(lay.text.counterMoney == lay.text.counter, tag .. ": both numbers one size (RaD)")
                    check(sr.h == cr.h and sr.w == cr.w and cr.icon < cr.h and cr.pad > 0, tag .. ": two equal plates, the icon inside")
                    if not touch then check(cr.w >= W * 0.1 and cr.w <= W * 0.16 and cr.h >= H * 0.05 and cr.h <= H * 0.075, tag .. ": a desktop plate is RaD-sized (" .. cr.w .. " x " .. cr.h .. ")") end
                    for _, pair in {{sr, h3.plusSize}, {cr, h3.plusCrystals}} do
                        local row, plus = pair[1], pair[2]
                        check(plus.x > row.x + row.w and plus.x - (row.x + row.w) <= math.max(8, row.h * 0.25), tag .. ": the + sits right of its plate")
                        check(math.abs((plus.y + plus.h / 2) - (row.y + row.h / 2)) <= 1, tag .. ": the + is centred on its plate")
                        check(plus.w == plus.h and h3.plusVisual <= plus.w and h3.plusVisual <= row.h, tag .. ": the + is a square no taller than its plate")
                        if touch then check(plus.w >= 44, tag .. ": the + taps 44 px") end
                    end
                    if not touch then check(h3.hotbarRow.x - h3.stackRight <= 4 * lay.unit + 1, tag .. ": the hotbar starts right after the counters (RaD)") end
                end
                if not inRun then
                    local shop, index = lay.left[1], lay.left[2]
                    check(shop.x < (if touch then W * 0.35 else W * 0.1) and index.x + index.w < W * 0.75, tag .. ": Shop / Index on the left")
                    check((touch or shop.y > H * 0.08) and shop.y < H * 0.62 and index.y + index.h <= h3.stackTop, tag .. ": Shop / Index left, over the counters (" .. math.floor(shop.y) .. ")")
                    -- BD-1486 (OWNER 2026-12-13 "in the middle of the screen is floating codes, catch a dino, music settings"): every hub piece
                    -- touches an edge band (the hotbar is the bottom row; the potion timers come and go)
                    for _, item in R.pieces(lay) do
                        local r = item.rect
                        local named = string.match(item.name, "^hot") or item.name == "potionTimers" or item.name == "jump" or item.name == "thumbstick"
                        if not named then
                            check(r.x <= W * 0.25 or r.x + r.w >= W * 0.75 or r.y <= H * 0.15 or r.y + r.h >= H * 0.85, tag .. ": " .. item.name .. " floats mid-screen")
                        end
                    end
                    -- BD-1486 (OWNER 2026-12-14 "codes and tell us should be hidden inside the settings menu"): no Codes / Tell us! on the HUD
                    check(h3.chipsInSettings == true and lay.chips.codes.x + lay.chips.codes.w <= 0 and lay.chips.tellUs.x + lay.chips.tellUs.w <= 0,
                        tag .. ": Codes / Tell us! are Settings rows, off the HUD")
                    for _, it in R.pieces(lay) do
                        check(it.name ~= "codes" and it.name ~= "tellUs", tag .. ": " .. it.name .. " is not a HUD piece any more")
                    end
                    -- BD-1489 gate: the gear is the last piece of the left stack (Music's left edge, the stack's gap) or tops EGG / PAW
                    local gr = h3.gear
                    if h3.gearRight then
                        local t1 = lay.tiles[1]
                        local t2 = lay.tiles[2] or t1
                        check(t1 ~= nil and gr.x + gr.w == t1.x + t1.w and gr.y + gr.h < t1.y and math.abs(t1.y - (gr.y + gr.h) - math.max(0, t2.y - (t1.y + t1.h))) <= 1
                            and gr.y <= H * 0.05,
                            tag .. ": the gear tops the EGG / PAW column from the top-right corner, same edge and gap")
                    elseif h3.gearBelow then
                        check(gr.x == h3.toggle.x and gr.y - (h3.toggle.y + h3.toggle.h) == index.y - (shop.y + shop.h) and gr.y + gr.h <= h3.stackTop,
                            tag .. ": the gear sits under the Music row on the stack's edge and gap")
                    end
                    if touch then check(h3.gearRight or h3.gearBelow, tag .. ": a phone's gear is in the left stack or the EGG / PAW column") end
                    local chip = lay.testChip
                    -- (OWNER 2026-12-13 "keep this hud, also for mobile": the test chip top-left on both sizes; a 297 px phone: right after Shop)
                    -- (BD-1520: right after Shop, the chip is centred on Shop's row, within 1 px)
                    -- (Quests in the top row right after Shop: the chip follows Quests instead)
                    local before = if h3.questsTop and h3.chipBeside and h3.quests then h3.quests else shop
                    check((chip.y <= H * 0.05 and chip.x <= W * 0.02)
                        or (h3.chipBeside and chip.x > before.x + before.w and chip.x - (before.x + before.w) <= 8
                            and math.abs((chip.y + chip.h / 2) - (before.y + before.h / 2)) <= 1),
                        tag .. ": the test chip sits top-left")
                    check(chip.y + chip.h <= shop.y or chip.x >= shop.x + shop.w, tag .. ": the test chip clears Shop")
                    -- the timers: right-aligned to the edge (a squeezed phone: to the EGG / PAW column), right above the jump button on a phone
                    local tm = h3.timers
                    if touch then
                        check(tm.y + tm.h <= lay.jump.y and tm.y + tm.h >= lay.jump.y - 8, tag .. ": the phone timers sit right above the jump button")
                        if h3.timersSqueezed then
                            check(math.abs(tm.x + tm.w - (lay.tiles[1].x - lay.unit)) <= 1, tag .. ": squeezed timers end at the EGG / PAW column")
                        else
                            check(math.abs(tm.x + tm.w - (W - L.Spec.marginR * lay.unit)) <= 1, tag .. ": the phone timers end at the screen edge")
                        end
                        if H >= 330 then check(not h3.timersSqueezed, tag .. ": a real phone has room for the timers at the edge") end
                    end
                    check(shop.w > shop.h * 1.6, tag .. ": Shop is a wide labelled button")
                    check(index.y >= shop.y and (index.y > shop.y or index.x > shop.x + shop.w), tag .. ": Index after Shop")
                    if touch then check(string.sub(h3.mode, 1, 7) == "stacked", tag .. ": a phone stacks Shop over Index left-middle (" .. h3.mode .. ")") end
                    if not touch then check(h3.mode == "stacked",tag .. ": a desktop stacks Shop over Index over the switch (" .. h3.mode .. ")") end
                    check(h3.toggle.y >= index.y or (h3.mode == "stacked2" and h3.toggle.x >= shop.x + shop.w)
                        or (h3.mode == "stackedChips" and h3.toggle.x + h3.toggle.w < 0), tag .. ": the Music switch follows Index (a short phone: in Settings)")
                    if h3.toggle.x >= 0 and h3.mode == "stacked" then check(h3.toggle.x == shop.x and h3.toggle.y - (index.y + index.h) == index.y - (shop.y + shop.h), tag .. ": the Music row on the stack's edge and gap") end
                    -- BD-1486 (a): a phone's left column = Steal an Egg 20 proportions (<= 1/5 of the width), Shop / Index drawn about half
                    if touch then
                        check(h3.columnRight <= W * 0.2 + 0.5, tag .. ": the phone left column ends at " .. h3.columnRight .. " (> 1/5 of " .. W .. ")")
                        for _, r in {lay.sizeCounter, lay.crystals, h3.plusSize, h3.plusCrystals, shop, index} do
                            check(r.x + r.w <= W * 0.2 + 0.5, tag .. ": a left-column piece reaches past 1/5 of the width")
                        end
                        if h3.mode == "stacked" then check(h3.toggle.x + h3.toggle.w <= W * 0.2 + 0.5 and (h3.gearRight or h3.gear.x + h3.gear.w <= W * 0.2 + 0.5), tag .. ": the Music row reaches past 1/5 of the width") end
                        check(shop.face ~= nil and shop.face <= 32 and shop.w <= 100 and shop.w * shop.face <= 3000, tag .. ": Shop / Index drawn about half their BD-1479 size (" .. shop.w .. " x " .. tostring(shop.face) .. ")")
                        check(shop.h >= 44 and index.h >= 44 and h3.toggle.h >= 44 and h3.gear.h >= 44, tag .. ": the left column taps stay 44 px")
                        check(h3.toggleLabelAbove and h3.switch.h + math.ceil(lay.text.toggle * 1.15) + 4 <= h3.toggle.h, tag .. ": the Music word sits above its switch")
                    end
                    -- BD-1486 (b): the Dinos panel leaves the stat rows, the hotbar and the timers in sight (Ride a Dino 01)
                    local room = R.panelRoom(lay)
                    check(room ~= nil, tag .. ": a hub has a panel room")
                    if touch and H >= 300 and room then check(room.y >= h3.chipBottom, tag .. ": the Dinos panel starts under the chip row (its X on Tell us!)") end
                    local PR = R.panel(W, H, touch, room)
                    for _, pr in R.panelProblems(PR, W, H) do check(false, tag .. ": the panel in its room: " .. pr) end
                    -- BD-1528 / QA 2026-12-14 (a 297 px phone had no Sell button): with SellDinosEnabled every canvas gets one
                    local PS = R.panel(W, H, touch, room, true)
                    check(PS.sell ~= nil, tag .. ": the Dinos panel has a Sell button")
                    for _, pr in R.panelProblems(PS, W, H) do check(false, tag .. ": the panel with Sell: " .. pr) end
                    check(PR.sell == nil, tag .. ": no Sell button with the flag off")
                    local covers = {PR.panel, PR.tabs[1], PR.tabs[2]}
                    local kept = {{"the size row", lay.sizeCounter}, {"the crystals row", lay.crystals}, {"the size +", h3.plusSize}, {"the crystals +", h3.plusCrystals},
                        {"the hotbar", h3.hotbarRow}}
                    if not h3.timersSqueezed then table.insert(kept, {"the timers", h3.timers}) end
                    if touch then table.insert(kept, {"the jump button", lay.jump}) end
                    for _, k in kept do
                        for _, c in covers do check(not L.overlaps(k[2], c), tag .. ": the Dinos panel covers " .. k[1]) end
                    end
                    for _, c in covers do check(c.x >= room.x - 0.5 and c.y >= room.y - 0.5 and c.x + c.w <= room.x + room.w + 0.5 and c.y + c.h <= room.y + room.h + 0.5, tag .. ": the panel stays in its room") end
                    -- BD-1486 (c, d): the ONE goals pill shows every task name whole and touches nothing; the open sheet stays off the hotbar / timers
                    local tr = h3.tasksRoom
                    check(tr ~= nil and tr.w > 0, tag .. ": a hub has a goals room")
                    local size = if touch then R.PillText.touch else R.PillText.desktop
                    local others = R.pieces(lay)
                    -- (QuestsV2Enabled: the Quests button is the quests view and the goals pill stays hidden, ObjectivesPanel BD-1534)
                    for _, name in (if h3.quests then {} else TaskNames) do
                        for _, has in {{chip = true, chevron = true, arrow = true}, {chip = true, chevron = true, star = true}, {chip = true}} do
                            local content = R.pillContent(Obj.textWidth(name, size), has)
                            local pill = R.tasksPill(tr, content)
                            check(R.pillFits(pill, content), tag .. ": the goals pill cuts '" .. name .. "'")
                            -- (a short phone: EGG / PAW start right under the chip row; the pill sits left of them, under the chips)
                            local col = lay.tiles[1]
                            local pillEdge = if h3.gearRight then col.x - R.Spec.tasks.gap - 1 else W - 8 * lay.unit
                            local clear = if h3.gearRight then pill.x + pill.w <= col.x else pill.y + pill.h <= col.y
                            check(pill.x + pill.w >= pillEdge and pill.y >= h3.chipBottom and clear, tag .. ": the goals pill on the right edge, under the chips, over EGG / PAW")
                            local hl = Obj.headerLayout(pill.w, {chevron = has.chevron, arrow = has.arrow, star = has.star, chip = has.chip, open = false})
                            check(Obj.fitWords(name, hl.titleW, size) == name, tag .. ": '" .. name .. "' would end in ... (title " .. math.floor(hl.titleW) .. " px)")
                            local sheet = R.tasksSheet(h3.sheetRoom, pill)
                            check(sheet.w >= 190, tag .. ": the open Tasks sheet is only " .. sheet.w .. " px wide")
                            check(sheet.h >= R.Spec.tasks.minSheet, tag .. ": the open Tasks sheet is " .. sheet.h .. " px (< header + a row)")
                            for _, o in others do
                                check(not L.overlaps(pill, o.rect), tag .. ": the goals pill overlaps " .. o.name)
                                check(not L.overlaps(sheet, o.rect), tag .. ": the open Tasks sheet overlaps " .. o.name)
                            end
                            check(not L.overlaps(sheet, h3.hotbarRow), tag .. ": the open Tasks sheet covers the hotbar")
                        end
                    end
                    check(#h3.hotbar == 5, tag .. ": five hub slots")
                    for i, r in h3.hotbar do
                        check(r.w == r.h and r.y == h3.hotbar[1].y, tag .. ": hub slot " .. i .. " square, in the row")
                    end
                    check(h3.hotbar[1].y + h3.hotbar[1].h > H - lay.unit * 6, tag .. ": the hub hotbar sits at the bottom")
                    check(#lay.tiles == 2, tag .. ": exactly two right squares in the hub")
                else
                    check(lay.left[1].x < 0 and lay.left[2].x < 0, tag .. ": Shop / Index are off in a run")
                end
                if inRun or not (h3.gearBelow or h3.gearRight) then
                    check(h3.gear.x > h3.toggle.x + h3.toggle.w and h3.gear.y == h3.toggle.y, tag .. ": the gear closes the switch row")
                end
                check(h3.timers.x + h3.timers.w > W * 0.6 and h3.timers.y + h3.timers.h > H * 0.55, tag .. ": the timers bottom-right")
                if not touch then check(h3.timers.x + h3.timers.w >= W - 8 * lay.unit, tag .. ": desktop timers at the right edge") end
                -- the right squares: docs/267 gap = a third of a button is the HUD v2 column; mid-right
                local lastT = lay.tiles[#lay.tiles]
                local mid = (lay.tiles[1].y + lastT.y + lastT.h) / 2
                check(mid > H * 0.25 and mid < H * 0.75, tag .. ": the right squares sit mid-right")
                check(lay.text.leftWord >= (if touch then 19 else 14), tag .. ": Shop / Index words readable")
            end
        end
    end
    -- the Dinos panel
    local P = R.panel(W, H, touch)
    for _, pr in R.panelProblems(P, W, H) do check(false, string.format("%dx%d panel: %s", W, H, pr)) end
    check(P.tabs[1].x >= P.panel.x + P.panel.w, string.format("%dx%d: the Eggs | Dinos tabs sit outside the right edge", W, H))
    check(math.abs(P.header.h - math.max(math.floor(P.panel.h * 0.13 + 0.5), if touch then 44 else 36)) <= 0, string.format("%dx%d: header = 13 %% of the panel", W, H))
    check(P.close.x + P.close.w <= P.panel.w and P.close.y >= 0 and P.close.y + P.close.h <= P.header.h, string.format("%dx%d: the X sits inside the header", W, H))
    check(P.cols >= (if touch or W < 1000 then 2 else 3),string.format("%dx%d: card columns %d", W, H, P.cols))
    local tip = R.tooltipAt({x = P.grid.w - 20, y = P.panel.h - 30, w = P.card.w, h = P.card.h}, P.tip.w, P.tip.h, P.panel.w, P.panel.h)
    check(tip.x >= 0 and tip.x + tip.w <= P.panel.w and tip.y >= 0 and tip.y + tip.h <= P.panel.h, string.format("%dx%d: the tooltip stays in the panel", W, H))
end
-- measured thumbstick / jump on a phone
do
    local base = {W = 667, H = 297, touch = true, tiles = 2, chomp = false, timers = 3, inset = 58, calm = true, runHud = true}
    local a = table.clone(base) a.thumb = {x = 120, y = 190, w = 74, h = 74}
    local lay = R.layout(L.compute(a), {inRun = false})
    for _, pr in R.problems(lay) do check(false, "measured thumb: " .. pr) end
    check(lay.hud3.hotbarRow.x >= 120 + 74, "measured thumb: the hub hotbar moves right of the ring")
end
-- ---------------------------------------------------------------- rules
check(R.on({HudV3InventoryEnabled = true, RunHudV3Enabled = true, PhoneHudZonesEnabled = true}), "on with its parents")
check(not R.on({HudV3InventoryEnabled = true, RunHudV3Enabled = false, PhoneHudZonesEnabled = true}), "needs the run HUD")
check(not R.on({HudV3InventoryEnabled = false, RunHudV3Enabled = true, PhoneHudZonesEnabled = true}), "off = off")
local rc = R.plusRoute("crystals")
check(rc and rc.screen == "auras" and rc.tab == "crystals", "crystals + opens the Shop crystals page")
local rs = R.plusRoute("size")
check(rs and rs.screen == "potions", "size + opens the potions page")
for _, route in R.PlusRoutes do
    for k, v in route do check(not string.find(string.lower(tostring(v)), "robux") and not string.find(string.lower(tostring(v)), "product"), "a + route is never a Robux prompt") end
end
check(R.plusRoute("eggs") == nil, "no + for unknown rows")
local t1, l1 = R.earnCard(true)
check(t1 == "Earn crystals!" and string.find(l1, "pen") ~= nil, "earn card names the pen")
check(not string.find(l1, "%d"), "the earn card has no price")
check(R.musicOn(0.7) and not R.musicOn(0) and not R.musicOn(nil), "music on")
check(R.musicToggle(0.7, 0.5) == 0, "a tap mutes")
check(R.musicToggle(0, 0.5) == 0.5 and R.musicToggle(0, nil) == 0.7 and R.musicToggle(0, 0) == 0.7, "a tap brings the last level back")
check(R.timerText(170) == "in 3 min" and R.timerText(40) == "in 40 s" and R.timerText(nil) == nil and R.timerText(-1) == nil, "kid timer words")
check(R.tileShown("eggs", false) and R.tileShown("paw", false) and not R.tileShown("potions", false) and not R.tileShown("home", false), "hub tiles: egg + paw")
do local t = R.tooltipAt({x = 50, y = 10, w = 100, h = 100}, 300, 100, 320, 400) check(t.x >= 0 and t.x + t.w <= 320, "a wide tooltip stays in a narrow panel") end
check(R.tileShown("settings", true) and not R.tileShown("settings", false), "the gear is a right square in a run only")
check(R.tileShown("home", true) and R.tileShown("potions", true) and not R.tileShown("paw", true) and not R.tileShown("fusion", false) and not R.tileShown("settings", false), "run tiles: home + potions; fusion / settings never")
-- entries
local deps = {
    request = function(d) return {speciesId = d.speciesId, variantKey = if d.shiny then "k:" .. d.instanceId else "plain", sizeTag = d.sizeTag} end,
    shiny = function(d) return d.shiny == true or d.wildShiny == true end,
    mutation = function(d) if d.mutationId and d.mutationId ~= "" then return d.mutationId end return d.wildMutationId end,
    rarities = {compy = 1, raptor = 1, trex = 5, stego = 2}, names = {compy = "Compy", raptor = "Raptor", trex = "T. rex", stego = "Stegosaurus"},
}
local dinos = {
    {instanceId = "u/d:1", speciesId = "compy", stage = "base", sizeTag = "small"},
    {instanceId = "u/d:2", speciesId = "compy", stage = "base", sizeTag = "small"},
    {instanceId = "u/d:3", speciesId = "compy", stage = "base", sizeTag = "big"},
    {instanceId = "u/d:9", speciesId = "trex", stage = "base"},
    {instanceId = "u/d:5", speciesId = "stego", stage = "gold", favorited = true},
    {instanceId = "u/d:7", speciesId = "raptor", stage = "base", shiny = true},
    {instanceId = "u/d:8", speciesId = "raptor", stage = "base", wildShiny = true, sizeTag = "tiny"},
    "junk", {speciesId = 5},
}
local E = R.entries(dinos, deps)
check(#E == 6, "copies that ride the same share a card (" .. #E .. ")")
local byName = {}
for _, e in E do byName[e.name .. "|" .. e.word] = e end
check(byName["Compy|small"] and byName["Compy|small"].count == 2, "two small Compies = one card x2")
check(R.countBadge(2) == "x2" and R.countBadge(1) == nil, "count badge")
check(R.countText(E) == "Dinos: 7", "the count counts copies (" .. R.countText(E) .. ")")
check(byName["T. rex|normal"].income == Pen.income({rarity = 5}), "pen income from PenRules")
check(byName["Compy|big"].income == Pen.income({rarity = 1, sizeTag = "big"}), "size word counts in the income")
check(byName["Raptor|tiny"].shiny == true and byName["Raptor|tiny"].income == Pen.income({rarity = 1, sizeTag = "tiny", shiny = true}), "a caught Shiny counts")
check(byName["Stegosaurus|normal"].income == Pen.income({rarity = 2, stage = "gold"}), "a Gold copy counts")
check(R.incomeText(5) == "+5 / min", "income words")
local sorted = R.sort(E, "rarity")
check(sorted[1].name == "T. rex", "rarity: rarest first")
check(sorted[#sorted].rank == 1, "rarity: commons last")
local bySize = R.sort(E, "size")
check(bySize[1].word == "big" and bySize[#bySize].word == "tiny", "size: biggest word first")
local newest = R.sort(E, "newest")
check(newest[1].name == "T. rex" and newest[2].name == "Raptor", "newest: latest copy first")
check(R.sort(E, "nonsense")[1].name == "T. rex", "an unknown sort = rarity")
check(#R.filter(E, "comp", "all") == 2 and #R.filter(E, " COMPY ", nil) == 2, "search: part of the name, any case")
check(#R.filter(E, "", "small") == 1 and #R.filter(E, "rap", "tiny") == 1 and #R.filter(E, "zzz", "all") == 0, "the Size filter")
local opts = R.sizeOptions(E)
check(opts[1] == "all" and opts[2] == "tiny" and opts[#opts] == "big", "size options smallest first")
check(R.nextSize(opts, "big") == "all" and R.nextSize(opts, "all") == "tiny", "the Size button cycles")
check(R.sizeLabel("all") == "Size: All" and R.sizeLabel("big") == "Size: Big", "size words")
local tipOn = R.tooltip(byName["T. rex|normal"], {"Common", "Uncommon", "Rare", "Epic", "Legendary"}, true)
check(tipOn.rarity == "Legendary" and tipOn.name == "T. rex" and tipOn.earn == "Earns in pen" and tipOn.income == R.incomeText(byName["T. rex|normal"].income) and tipOn.ride == "Ride" and tipOn.pen == "Pen", "the tooltip")
local tipOff = R.tooltip(byName["T. rex|normal"], {}, false)
check(tipOff.pen == nil and tipOff.income == nil and tipOff.ride == "Ride", "no Pen and no income without the pens")
check(R.equippedKey(E, {speciesId = "compy", sizeTag = "big"}) == byName["Compy|big"].key, "the ridden caught Compy")
check(R.equippedKey(E, {speciesId = "raptor", variantKey = "k:u/d:7"}) == byName["Raptor|normal"].key, "the ridden variant")
check(R.equippedKey(E, {speciesId = "nobody"}) == nil, "nothing ridden")
local picks = R.hotbarPicks(E, byName["Compy|small"].key)
check(#picks == 5, "five hotbar picks")
check(picks[1].key == byName["Compy|small"].key, "the ridden dino first")
check(picks[2].name == "Stegosaurus", "then favourites")
check(picks[3].name == "T. rex", "then the best earners")
check(#R.hotbarPicks({}, nil) == 0, "no dinos, no picks")
check(R.shortName("Pachycephalosaurus", 7) == "Pachyc." and R.shortName("Compy", 7) == "Compy", "short names")
check(R.serial("u/d:42") == 42 and R.serial(nil) == 0, "copy serial")
-- docs/267 tokens
check(Tok.Outline.panelPx >= 2 and Tok.Outline.panelPx <= 3 and Tok.Outline.buttonPx >= 2 and Tok.Outline.buttonPx <= 3, "dark 2-3 px outlines")
for name in Tok.Roles do check(Tok.lighterTop(name), "role " .. name .. " is lighter on top") end
check(Tok.Header.share == 0.13 and Tok.Header.closeShare == 0.75 and Tok.Header.titleShare == 0.55, "header 13 %, X 75 %, title 55 %")
check(Tok.Panel.body == "#2d2d36", "slate panel")
check(Tok.textStroke(20) == 2 and Tok.textStroke(40) == 4, "text stroke ~10 %")
check(Tok.corner(50, 50) == 4, "small radius (8 % of the short side)")
check(Tok.ColumnGap > 0.3 and Tok.ColumnGap < 0.34, "gaps a third of a button")
check(Tok.PlateTransparency == 0.25, "only the HUD plates are see-through")
if #fails > 0 then
    for _, f in fails do print("FAIL: " .. f) end
    error(#fails .. " HUD v3 checks failed")
end
print("HUD v3 checks passed")
'''

MUTANTS = {
    'plus to robux': ('crystals = {screen = "auras", tab = "crystals", travel = "auras"}', 'crystals = {screen = "auras", tab = "robux", travel = "auras"}'),
    'size plus to the wrong page': ('size = {screen = "potions", travel = "potions"}', 'size = {screen = "auras", travel = "potions"}'),
    'music never comes back': ('    return 0.7\nend', '    return 0\nend'),
    'timer clock words': ('return "in " .. L.duration(seconds)', 'return "in " .. tostring(seconds)'),
    'grouping off': ('local e = byKey[key]', 'local e = nil'),
    'income ignores size': ('sizeTag = d.sizeTag, big = d.big, shiny = shiny', 'sizeTag = nil, big = d.big, shiny = shiny'),
    'rarity commons first': ('if a.rank ~= b.rank then return a.rank > b.rank end\n            if a.income', 'if a.rank ~= b.rank then return a.rank < b.rank end\n            if a.income'),
    'newest oldest first': ('if a.newest ~= b.newest then return a.newest > b.newest end', 'if a.newest ~= b.newest then return a.newest < b.newest end'),
    'search case': ('local name = string.lower(string.gsub(e.name, "%s", ""))', 'local name = string.gsub(e.name, "%s", "")'),
    'size filter off': ('local okSize = size == nil or size == R.SizeAll or e.word == size', 'local okSize = true'),
    'count counts cards': ('for _, e in entries do n += e.count end', 'for _, e in entries do n += 1 end'),
    'pen without pens': ('pen = if pensOn then R.PenWord else nil', 'pen = R.PenWord'),
    'hotbar ignores ridden': ('if ea ~= eb then return ea end', ''),
    'hotbar ignores favourites': ('if a.favorited ~= b.favorited then return a.favorited end', ''),
    'potions tile in the hub': ('if destination == "home" or destination == "potions" or destination == "settings" then return inRun end', 'if destination == "home" or destination == "settings" then return inRun end\n    if destination == "potions" then return true end'),
    'run hides the gear': ('destination == "potions" or destination == "settings" then return inRun end', 'destination == "potions" then return inRun end'),
    'chips not in settings': ('    h3.chipsInSettings = true\n', ''),
    'amp rows on the timers': ('then box.x, moved = b.x - A.gap - box.w, true end', 'then moved = false end'),
    'amp rows at the top edge': ('rect(colLeft - A.gap - A.w, colTop, A.w,', 'rect(colLeft - A.gap - A.w, 0, A.w,'),
    'short phone drops sell': ('            out.sell = rect(pad, by + 2 * (rowH + g), sortW, rowH)\n', ''),
    'sell on the size button': ('            out.sell = rect(pad, by + 2 * (rowH + g), sortW, rowH)', '            out.sell = rect(pad, by + rowH + g, sortW, rowH)'),
    'phone pair over the counters': ('limit = if inRun then thumb.y - u else stackTop - gap', 'limit = if inRun then thumb.y - u else H'),
    # (BD-1486: a phone run uses the hub's plates, so these two mutate that path)
    'small phone plus': ('local tap = math.max(target, visual)', 'local tap = visual'),
    'tight plus rows': ('if touch then pitch = math.max(rowH, tap) + 2 end', 'if touch then pitch = rowH + 2 end'),
    'music row in the middle': ('        if y0 + four <= limit then', '        if true then'),
    # BD-1486 (OWNER 2026-12-13)
    'counters back up top': ('local bottom = H - math.max(6, math.floor(H * C.bottom + 0.5))', 'local bottom = H * 0.45'),
    'counters without plates': ('h3.plateCounters = true', 'h3.plateCounters = false'),
    'small counter numbers': ('local size = if touch then floor else math.max(floor, math.floor(H * C.size + 0.5))', 'local size = floor'),
    'money bigger again': ('t.counter, t.counterMoney = size, size', 't.counter, t.counterMoney = size, math.floor(size * 1.2)'),
    'plus on the plate': ('local function plusFor(r: any): any return rect(r.x + r.w + gp,', 'local function plusFor(r: any): any return rect(r.x + r.w - tap,'),
    'small phone plus tap': ('local tap = math.max(target, visual)', 'local tap = visual'),
    'hotbar centred on a desktop': ('else math.min(left + 2 * u, math.max(left, right - total))', 'else math.clamp((W - total) / 2, left, math.max(left, right - total))'),
    'counters away from the edge': ('local cm = if touch then P.margin else math.max(6, math.floor(W * C.edge + 0.5))', 'local cm = if touch then P.margin else 60'),
    'hub timers left of the jump': ('tx, ty = W - mr - timersW, jump.y - tgap - timersH', 'tx, ty = jump.x - u - timersW, H - S.timers.bottom * u - timersH'),
    'tiles never move up': ('                for _, r in tiles do r.y += dy end\n', ''),
    'pill left of the egg column': ('h3.tasksRoom = rect(left, top, math.max(0, edge - left), TS.h)', 'h3.tasksRoom = rect(left, top, math.max(0, colLeft - left), TS.h)'),
    'codes back on the HUD': ('        lay.chips.codes = rect(-2000, -2000, 0, 0)\n', '        lay.chips.codes = rect(W - mr - 68, top0, 68, chipH)\n'),
    'tell us back on the HUD': ('lay.chips.tellUs.x, lay.chips.tellUs.y, lay.chips.tellUs.w, lay.chips.tellUs.h = -2000, -2000, 0, 0',
                                'lay.chips.tellUs.x, lay.chips.tellUs.y, lay.chips.tellUs.w, lay.chips.tellUs.h = W - mr - 160, top0, 88, chipH'),
    'test chip mid-screen': ('chip.x, chip.y = if h3.chipBeside then (if q then q.x + q.w + cg else m + bw + cg) else m, top0', 'chip.x, chip.y = W / 2 - chip.w, H / 2'),
    'quests not on the stack': ('then rect(m, shop.y - qrow, bw, bh) else nil', 'then rect(W / 2, H / 2, bw, bh) else nil'),
    'quests over shop': ('local qrow = if quests then bh + gap + math.floor((bh - face) / 2) else 0', 'local qrow = 0'),
    'test chip over shop': ('y0 = if phoneHub then top0 + lay.testChip.h + 4 else top0', 'y0 = top0'),
    'panel over the chip row': ('        if under and under.h >= low and under.w >= 330 then return under end', ''),
    'gear floats left of the egg column': ('            h3.gear = rect(W - mr - gearSide, top0, gearSide, gearSide)\n', '            h3.gear = rect(W - mr - gearSide - 80, top0, gearSide, gearSide)\n'),
    'gear beside the music row': ('h3.gear = if h3.gearBelow then rect(toggle.x, toggle.y + th + gap, gearSide, gearSide)', 'h3.gear = if h3.gearBelow then rect(toggle.x + toggle.w + gearGap, toggle.y, gearSide, gearSide)'),
    # BD-1486
    'wide phone column': ('if touch then rowW = math.min(rowW, math.floor(W * P.share) - cm - gp - tap)', 'if touch then rowW = math.floor(W * 0.3)'),
    'full-size phone faces': ('local face = if phoneHub then P.face else bh', 'local face = bh'),
    'music word beside the switch': ('    if phoneHub then -- Steal an Egg\'s "Slow Mode"', '    if false then -- '),
    'panel ignores the HUD room': ('    if typeof(room) == "table" then\n        pw = math.min', '    if false then\n        pw = math.min'),
    'goals pill cut short': ('local w = math.min(math.ceil(content), room.w)', 'local w = math.min(math.ceil(content) - 40, room.w)'),
    'rooms ignore the hotbar and timers': ('if b and b.w > 0 and b.h > 0 and L.overlaps(box, b) then', 'if false then'),
    'tasks sheet over the potion timers': ('if pt.h > 0 then pt else nil, if touch then lay.jump else nil}, TS.minSheet', 'nil, if touch then lay.jump else nil}, TS.minSheet'),
    'goals pill on the chips': ('local top = h3.chipBottom + TS.gap', 'local top = TS.gap'),
    'tasks sheet on the egg column': ('        for _, r in lay.tiles do colLeft = math.min(colLeft, r.x - TS.gap) end\n', ''),
    'small phone buttons': ('if touch then bh = target end', 'if touch then bh = 36 end'),
    'potion timers stay': ('            pt.y = top - u - pt.h\n', '            break\n'),
    'phone timers on the jump': ('        tx, ty = W - mr - timersW, jump.y - tgap - timersH\n        local tiles = lay.tiles',
                                 '        tx, ty = W - mr - timersW, jump.y\n        local tiles = lay.tiles'),
    'run timers on the row': ('                for _, r in tiles do r.y -= over end\n', '                tx, ty = W - mr - timersW - 2 * u, action.y\n'),
    'tooltip leaves the panel': ('x = math.clamp(x, 4, math.max(4, panelW - 4 - tipW))', 'x = x'),
    'tabs inside the panel': ('out.tabs[i] = rect(px + pw + tabGap,', 'out.tabs[i] = rect(px + pw - tabsW,'),
    'small phone close': ('local closeS = math.max(math.floor(hh * T.Header.closeShare + 0.5), if touch then L.MinTarget else 0)', 'local closeS = math.floor(hh * 0.5 + 0.5)'),
}
TOKEN_MUTANTS = {
    'thin outline': ('panelPx = 3,', 'panelPx = 1,'),
    'darker top': ('egg = {top = "#fc525b", bottom = "#db272a"}', 'egg = {top = "#db272a", bottom = "#fc525b"}'),
    'thin text stroke': ('T.TextStrokeShare = 0.10', 'T.TextStrokeShare = 0.03'),
    'pill corners': ('T.CornerShare = 0.08', 'T.CornerShare = 0.5'),
    'glass plates': ('T.PlateTransparency = 0.25', 'T.PlateTransparency = 0.6'),
}


def module(name, body):
    body = re.sub(r'require\(script\.Parent\.(\w+)\)', r'MOD_\1', body)
    return 'local MOD_%s = (function()\n%s\nend)()\n' % (name, body)


def script(rules=None, tokens=None):
    parts = []
    for name in ('WildCatchRules', 'PenRules', 'PhoneHudLayout', 'ShopCardState', 'ObjectivePanelRules'):
        parts.append(module(name, read('src/shared/%s.luau' % name)))
    parts.append(module('UiTokens', tokens if tokens is not None else read('src/shared/UiTokens.luau')))
    parts.append(module('HudV3Rules', rules if rules is not None else read('src/shared/HudV3Rules.luau')))
    canv = '{' + ','.join('{%d,%d,%d,%s}' % (w, h, i, 'true' if t else 'false') for w, h, i, t in CANVASES) + '}'
    parts.append('local R, L, Pen, Tok = MOD_HudV3Rules, MOD_PhoneHudLayout, MOD_PenRules, MOD_UiTokens\n')
    parts.append('local Canvases = %s\n' % canv)
    # BD-1486 (d): every task name of the catalogue must show whole in the goals pill
    names = re.findall(r'name = "([^"]+)"', read('src/shared/ObjectiveConfig.luau'))
    parts.append('local Obj = MOD_ObjectivePanelRules\nlocal TaskNames = {%s}\n' % ', '.join('"%s"' % n for n in names))
    parts.append(LUAU)
    return ''.join(parts)


def run(runner, source):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'hud_v3.luau'
        path.write_text(source, encoding='utf-8')
        result = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
    return result.returncode == 0 and 'HUD v3 checks passed' in result.stdout, result


SOURCE_GUARDS = []  # (path, needle, why): filled in below


def source_checks():
    errors = []
    config = read('src/shared/Config.luau')
    if '    HudV3InventoryEnabled = false,\n' not in config:
        errors.append('Config.HudV3InventoryEnabled must ship false')
    profiles = read('tools/release_profiles.py')
    if ('_flag_off("HudV3InventoryEnabled"' not in profiles or 'Rule("HudV3InventoryEnabled", "set", True' not in profiles
            or '("HudV3InventoryEnabled", "BD-1479' not in profiles or '"HudV3InventoryEnabled"' not in read('tools/release_playtest.py')):
        errors.append('HudV3InventoryEnabled: off in default, on in playtest, in the rehearsal list and FLAG_KEYS')
    for path, needle, why in SOURCE_GUARDS:
        if needle not in read(path):
            errors.append('%s: %s' % (path, why))
    for path in ('src/client/HudV3.luau', 'src/client/DinosInventory.luau', 'src/shared/HudV3Rules.luau', 'src/shared/UiKit.luau'):
        text = read(path)
        for bad in ('MarketplaceService', 'PromptProductPurchase', 'PromptPurchase', 'DataStore'):
            if bad in text:
                errors.append(path + ' never prompts Robux or stores: ' + bad)
    for path in ('src/client/HudV3.luau', 'src/client/DinosInventory.luau'):
        text = read(path)
        for bad in ('Instance.new("TextButton")', 'Instance.new("ImageButton")', 'UIGradient', 'UICorner'):
            if bad in text:
                errors.append(path + ' builds every piece through UiKit (found %s)' % bad)
    if 'HudV3' in read('src/client/Bootstrap.client.luau'):
        errors.append('Bootstrap.client must not change (size ceiling)')
    return errors


SOURCE_GUARDS += [
    ('src/client/PhoneHud.client.luau', 'local hud3 = runHud and (Config :: any).HudV3InventoryEnabled == true', 'PhoneHud reads the flag (on top of the run HUD)'),
    ('src/client/PhoneHud.client.luau', 'local HudV3: any = if hud3 then require(script.Parent:WaitForChild("HudV3")) else nil', 'HudV3 is loaded only with the flag'),
    ('src/client/PhoneHud.client.luau', 'runHud = runHud and (inRun or hud3),', 'the stat plates show in the hub only with the flag'),
    ('src/client/PhoneHud.client.luau', 'if HudV3 then HudV3.layout(lay, inRun) end', 'HUD v3 places its pieces from HudV3Rules.layout'),
    ('src/client/HudV3.luau', 'Rules.layout(lay, {inRun = inRun, quests = (Config :: any).QuestsV2Enabled == true})', 'HudV3 lays out through the rules'),
    ('src/client/HudV3.luau', 'place(quests, h3.quests or OFF)', 'HudV3 places the Quests button from the rules (QA 2026-12-14)'),
    ('src/client/HudV3.luau', 'require(script.Parent:WaitForChild("WeatherForecast")).toggle()', 'a tap on the HUD v3 timers opens the Weather window (QA 2026-12-14)'),
    ('src/client/HudV3.luau', 'place(ui.timersTap, {x = tr.x, y = tr.y, w = tr.w, h = 2 * tr.row + tr.gap})', 'the timers tap area covers both timer rows'),
    ('src/client/HudV3.luau', 'Rules.plusRoute(', 'the + goes through the checked routes'),
    ('src/client/HudV3.luau', 'Shop.openPage(route.tab, route.screen)', 'the + opens the Shop page through ShopScreens'),
    ('src/client/HudV3.luau', 'Rules.musicToggle(', 'the Music switch follows the rules'),
    ('src/client/HudV3.luau', 'Model.set("music"', 'the Music switch saves through SettingsModel'),
    ('src/client/DinosInventory.luau', 'MenuManager.acquire(', 'the inventory hides the HUD (MenuManager)'),
    ('src/client/DinosInventory.luau', 'Enum.KeyCode.Escape', 'Escape closes the inventory'),
    ('src/client/DinosInventory.luau', 'GetAttributeChangedSignal("Screen")', 'another menu closes the inventory'),
    ('src/client/DinosInventory.luau', 'M.ride(', 'Ride rides'),
    ('src/client/DinosInventory.luau', ':FireServer(q.speciesId, Http:GenerateGUID(false), q.variantKey, q.sizeTag)', 'Ride fires the existing EquipSpecies path with the size word'),
    ('src/client/DinosInventory.luau', 'Rules.tooltip(', 'the tooltip words come from the rules'),
    ('src/client/DinosInventory.luau', 'Rules.panel(', 'the panel layout comes from the rules'),
    ('src/client/DinosInventory.luau', 'MenuManager.blocks("collection")', 'the inventory never opens over the hatch'),
    ('src/client/DinoIndexPanels.luau', 'Panels.loadAll = loadAll', 'the inventory shares the My dinos copy list'),
    ('src/client/DinoIndexPanels.luau', 'if (Config :: any).HudV3InventoryEnabled == true and Panels.openInventory then', 'ONE inventory: the Index species page points to the Dinos panel'),
    ('src/client/ShopScreens.luau', 'function Shop.openPage(', 'ShopScreens opens a shop page for the +'),
    # BD-1486 (a) the phone faces, (b) the HUD stays behind the Dinos panel, (c, d) the ONE goals pill and its sheet
    ('src/client/PhoneHud.client.luau', 'local fh = math.min(r.face or r.h, r.h)', 'Shop / Index draw their smaller phone face in the 44 px row'),
    ('src/client/HudV3.luau', 'local panelRoom = Rules.panelRoom(lay)\n    Inventory.setRoom(panelRoom)', 'the Dinos panel opens in the room the HUD leaves'),
    ('src/client/HudV3.luau', 'ctx.gui:SetAttribute("HudV3PanelRoom", asRect(penRoom))', 'the pen panel gets the same room, under the chips (QA 2026-12-14)'),
    ('src/client/PenPanel.luau', 'hud:GetAttribute("HudV3PanelRoom")', 'the pen panel docks in the HUD\'s panel room'),
    ('src/client/HudV3.luau', 'local a = h3.ampRows or OFF', 'the amplifier rows go where the rules put them'),
    ('src/client/HudV3.luau', 'ctx.gui:SetAttribute("HudV3TasksRoom", asRect(h3.tasksRoom))', 'HudV3 publishes the goals pill room'),
    ('src/client/HudV3.luau', 'ctx.gui:SetAttribute("HudV3SheetRoom", asRect(h3.sheetRoom))', 'HudV3 publishes the Tasks sheet room'),
    ('src/client/DinosInventory.luau', 'Rules.panel(size.X, size.Y, touchMode(), room, (Config :: any).SellDinosEnabled == true)', 'the panel stays in its HUD room'),
    ('src/client/DinosInventory.luau', 'local searchRect, sellRect = p.search, p.sell', 'the Sell button sits where the rules put it (QA 2026-12-14)'),
    ('src/client/DinosInventory.luau', 'MenuManager.acquire(beDino, "dinos", {p.panel, p.tabs[1], p.tabs[2]})', 'only the HUD the panel covers hides'),
    ('src/client/DinosInventory.luau', 'K.Cover(g, "DinosCover", room ~= nil)', 'a clear backdrop only over the room (the HUD keeps its taps)'),
    ('src/client/MenuManager.luau', 'if not Rules.keepBehind(keepMenu, {x = at.X, y = at.Y, w = size.X, h = size.Y}, covers, canvas) then hold(piece, "Visible") end', 'the veil keeps what the Dinos panel does not cover'),
    ('src/client/MenuManager.luau', 'hideAll(gui, Rules.keepingMenu(names), covers)', 'one plain menu still hides the whole HUD'),
    ('src/client/ObjectivesPanel.luau', 'local pill = Hud3.tasksPill(roomBox, content)', 'the goals pill is placed by HudV3Rules'),
    ('src/client/ObjectivesPanel.luau', 'local sheet = Hud3.tasksSheet(Stack.fromRect(gui:GetAttribute("HudV3SheetRoom")) or roomBox, pill)', 'the open sheet stays above the hotbar / timers'),
    ('src/client/ObjectivesPanel.luau', 'Kit.reskin(root, "dark")', 'the goals pill has the kit look'),
    ('src/client/GoalsPanel.luau', 'if hud3Pill then', 'ONE goals block: the old GOALS header hides with HUD v3'),
    ('src/client/ShopScreens.luau', 'cardRules.earnCard(', 'the crystals page shows the ways to earn while packs are off'),
    # BD-1486 (OWNER 2026-12-13, Ride a Dino 01 / 09): counters and timers on dark plates, the "+" right of its plate, no key hint on PAW
    ('src/client/PhoneHud.client.luau', 'local plated = lay.hud3 ~= nil and lay.hud3.plateCounters == true', 'PhoneHud draws the hub counters on plates'),
    ('src/client/PhoneHud.client.luau', 'plateFrame.Visible, plateFrame.Size = lay.run2 == true or plated,', 'the plate behind a hub counter'),
    ('src/client/PhoneHud.client.luau', 'HudV3.counterLook(number, false)', 'the hub counter numbers: the kit counter look, white'),
    ('src/client/HudV3.luau', 'local plate = K.StatPlate(frame, "Plate")', 'each timer sits on the HUD plate'),
    ('src/client/HudV3.luau', 'frame.Position = UDim2.fromOffset(tr.x + tr.w - w,', 'the timer plates end at the right edge'),
    ('src/client/HudV3.luau', 'alignTimer(frame, text)', 'the timer plate follows its words'),
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    problems = source_checks()
    ok, result = run(args.runner, script())
    print(result.stdout, end='')
    if not ok:
        print(result.stderr, file=sys.stderr)
        for p in problems:
            print('FAIL:', p)
        raise SystemExit(1)
    rules, tokens = read('src/shared/HudV3Rules.luau'), read('src/shared/UiTokens.luau')
    caught = 0
    for name, (old, new) in MUTANTS.items():
        assert old in rules, 'mutant target missing: ' + name
        if run(args.runner, script(rules=rules.replace(old, new, 1)))[0]:
            problems.append('mutant survived: ' + name)
        else:
            caught += 1
    for name, (old, new) in TOKEN_MUTANTS.items():
        assert old in tokens, 'token mutant target missing: ' + name
        if run(args.runner, script(tokens=tokens.replace(old, new, 1)))[0]:
            problems.append('token mutant survived: ' + name)
        else:
            caught += 1
    for p in problems:
        print('FAIL:', p)
    if problems:
        raise SystemExit(1)
    print('HUD v3 passed: rules, layout in the hub and a run on %d canvases, the Dinos panel, source wiring, %d mutants caught' % (len(CANVASES), caught))


if __name__ == '__main__':
    main()
