--!strict
-- BD-1479 HUD v3 + the Dinos inventory (Config.HudV3InventoryEnabled, on top of the HUD v2 run HUD, RunHudV3Enabled). OWNER 2026-12-11 with
-- the Ride a Dino frame: "match closer hud and ui to this reference. we also need an inventory, find out also where to open settings or
-- inventory in steal an egg and copy that. also feature for adding money or other stuff, and directing to shop." Layout and behaviour of the
-- two top games (reference only, none of their art, logos or names); the look is docs/267 (Shared/UiTokens, Shared/UiKit; docs/268 step 0).
-- The pure words, numbers and decisions; no Roblox services, no Instances: tools/verify_hud_v3.py runs it (and its mutants) in the pinned Luau
-- runner. client/PhoneHud + client/HudV3 draw the HUD, client/DinosInventory the panel.
--   * left middle: two big labelled buttons, Shop and Index, then ONE small "Music" switch and a tiny gear (the settings panel);
--   * the stat rows (HUD v2 plates, now in the hub too) each get a small green "+": crystals -> the Shop's crystals page (ways to earn),
--     size -> the Shop's potions page; never a Robux prompt;
--   * right middle in the hub: exactly two squares, the red EGG and the orange PAW (the inventory);
--   * bottom centre in the hub: the hotbar of your dinos (favourites, then the best earners); a tap rides that dino;
--   * bottom right: the next biome and weather as an icon + "in 3 min", no plate;
--   * the Dinos panel: header, search, sort column, card grid, tooltip card with Ride and Pen, Eggs | Dinos side tabs.
local L = require(script.Parent.PhoneHudLayout)
local Pen = require(script.Parent.PenRules)
local Wild = require(script.Parent.WildCatchRules)
local Tok = require(script.Parent.UiTokens)

local R = {}

function R.on(cfg: any): boolean
    return typeof(cfg) == "table" and cfg.HudV3InventoryEnabled == true and cfg.RunHudV3Enabled == true and cfg.PhoneHudZonesEnabled == true
end

-- ================================================================ the HUD layout
-- Measured on the Ride a Dino frame (1033 x 581, % of the screen height): Shop / Index 26 x 8.6 at 41 % from the top; the "+" square 80 % of
-- a stat row; the timers 6 % icons at the bottom right. gap = a third of a button (docs/267 s5).
R.Spec = {
    left = {top = 0.40, w = 26, h = 9, cap = 3.6, icon = 0.72},
    toggle = {share = 0.5, minH = 32, sw = 1.8, cap = 2.4},
    plus = {share = 0.8, gap = 0.8, cap = 3.4},
    timers = {icon = 6, cap = 3.4, chars = 8, rows = 2, bottom = 3.3},
    hotbar = {key = 2.6},
    -- BD-1486 (LEAD 2026-12-11, Steal an Egg frame 20): a phone hub's left column takes at most a fifth of the screen width. Shop / Index
    -- drawn about half their BD-1479 size (30 px faces in a 44 px tap row), the stat plates cut to the room left by the 44 px "+", the Music
    -- switch with its word ABOVE the switch (SaE's "Slow Mode") and the gear beside it; when that row does not fit above the thumbstick it
    -- joins the top-right chip row.
    phone = {share = 0.2, margin = 6, gap = 2, face = 30, icon = 0.72},
    -- BD-1486 (d): the ONE goals pill (the Tasks line, kit look) under the chip row, left of the EGG / PAW column; its open sheet stops above
    -- the hotbar and the timers (c). sheetW: the open sheet's width (the Tasks rows need it).
    tasks = {gap = 6, h = 44, sheetW = 300, minSheet = 44 + 64},
    -- BD-1486 (OWNER 2026-12-13: counters bottom-left; "use the other game for hud reference not steal an egg"): the hub counters are Ride
    -- a Dino's (01 / 09): a dark rounded plate per row, icon + a white number, a green square "+" right of the plate. size = the TextSize as a
    -- share of the canvas height; plateH / plateW = the plate (desktop); icon / pad / plus / plusGap / rowGap = shares of the plate height;
    -- edge / bottom = the margins; chars = the number room (a phone: what fits a fifth of the width with its 44 px "+").
    counter = {size = 0.031, plateH = 0.062, plateW = 0.12, icon = 0.72, pad = 0.2, plus = 0.74, plusGap = 0.15, rowGap = 0.18, edge = 0.01,
        bottom = 0.027, chars = 6, charsPhone = 4.5}, -- Ride a Dino 01 / 09 (BD-1486)
    -- the hub chips in the top-right corner: Codes in the corner (OWNER 2026-12-13 "Codes becomes a small top-right corner chip")
    chips = {admin = 80}, -- (BD-1486, OWNER 2026-12-14: Codes / Tell us! are Settings rows; only the test-build Admin chip is left)
}
R.LeftWords = {"Shop", "Index"}
R.Keys = {"1", "2", "3", "4", "5"}
R.InventoryKey = "Q" -- desktop: Q opens / closes the Dinos panel (its hint sits on the PAW button)

local function rect(x: number, y: number, w: number, h: number): any return {x = x, y = y, w = w, h = h} end
-- BD-1486: shrink `box` until no blocker touches it: each blocker cuts the bottom (the box keeps at least minH) or the right side (the box
-- ends left of it), whichever keeps more room. Blockers left of the box's left edge are never inside it (the left column limits the left).
local function fitRoom(box: any, blockers: {any}, minH: number, gap: number): any
    for _ = 1, 8 do
        local moved = false
        for _, b in blockers do
            if b and b.w > 0 and b.h > 0 and L.overlaps(box, b) then
                local h1, w1 = b.y - gap - box.y, b.x - gap - box.x
                if w1 <= 0 or (h1 >= minH and h1 * box.w >= w1 * box.h) then box.h = math.max(0, h1) else box.w = math.max(0, w1) end
                moved = true
            end
        end
        if not moved then break end
    end
    return box
end
local function lineH(size: number): number return math.ceil(size * 1.15) end

-- lay = PhoneHudLayout.compute(...) with p.runHud = true (the HUD v2 stat stack, hotbar and small right squares, in the hub too);
-- p = {inRun}. Writes lay.hud3 and moves the pieces HUD v3 owns (lay.left, the stat rows, the timers, the lane, the test chip). Returns lay.
function R.layout(lay: any, p: any): any
    local u, W, H, touch = lay.unit, lay.W, lay.H, lay.touch
    local inset = lay.inset or 0
    local Hs = H + inset
    local S = R.Spec
    local inRun = p.inRun == true
    local phoneHub = touch and not inRun -- BD-1486: the Steal an Egg sized left column
    local P = S.phone
    local m = if phoneHub then P.margin else L.Spec.margin * u
    local mr = L.Spec.marginR * u
    local floor = if touch then L.PhoneFloor else L.MinText
    local target = if touch then L.MinTarget else 0
    local h3: any = {inRun = inRun}
    lay.hud3 = h3
    local t = lay.text

    local thumb = nil
    if touch then
        thumb = lay.thumbZone or (function() local g = L.thumbGuess(W, H) return rect(g.x - 2 * u, g.y - 2 * u, g.w + 4 * u, g.h + 4 * u) end)()
        h3.thumbZone = thumb
    end
    local plus
    if inRun and not touch then
        -- a desktop run: HUD v2's stat stack (Ride a Dino's plates) bottom-left; each row's "+" square on its right
        local row = lay.crystals.h
        plus = math.max(math.floor(row * S.plus.share + 0.5), target)
        local gapR = math.max(2, math.floor(1.2 * u + 0.5))
        local gp = math.max(3, math.floor(S.plus.gap * u + 0.5))
        local pitch = math.max(row, plus) + gapR
        local overhang = math.max(0, math.ceil((plus - row) / 2)) -- a 44 px "+" reaches above / below its row
        if touch then
            local y0 = lay.sizeCounter.y + overhang
            lay.sizeCounter.y, lay.crystals.y = y0, y0 + pitch
            lay.eggs.y = lay.crystals.y + row + overhang + gapR -- EGGS has no "+": it sits right under the crystals "+"
        else
            lay.sizeCounter.y, lay.eggs.y = lay.crystals.y - pitch, lay.crystals.y - 2 * pitch
        end
        local function plusFor(r: any): any return rect(r.x + r.w + gp, r.y + math.floor((r.h - plus) / 2), plus, plus) end
        h3.plusSize, h3.plusCrystals = plusFor(lay.sizeCounter), plusFor(lay.crystals)
        h3.plusVisual = if touch then math.min(plus, math.max(row, 24)) else plus -- the drawn square; the tap area stays the 44 px "+" rect
        h3.plusFaceSize, h3.plusFaceCrystals = h3.plusSize, h3.plusCrystals -- (a desktop run: the drawn square is its whole tap area)
    else
        -- BD-1486 (OWNER 2026-12-13 "use the other game for hud reference": Ride a Dino 01 / 09): the hub counters bottom-left (a phone:
        -- right above the thumbstick), each on a small dark rounded plate (RunHud.Plate, the run's plate): icon + a white number, and a small
        -- green square "+" to the RIGHT of the plate. RaD at 1033 x 581: plate 134 x 38 (13 % x 6.5 %), number ~3.1 % of the height,
        -- "+" 28 px (0.74 of the plate) 6 px right of it, rows 7 px apart, the lower plate 2.7 % above the bottom.
        local C = S.counter
        local size = if touch then floor else math.max(floor, math.floor(H * C.size + 0.5))
        t.counter, t.counterMoney = size, size
        local rowH = if touch then lineH(size) + 8 else math.max(lineH(size) + 8, math.floor(H * C.plateH + 0.5))
        local icon = math.floor(rowH * C.icon + 0.5)
        local pad = if touch then 3 else math.max(3, math.floor(rowH * C.pad + 0.5))
        local cm = if touch then P.margin else math.max(6, math.floor(W * C.edge + 0.5))
        local gp = math.max(4, math.floor(rowH * C.plusGap + 0.5))
        local visual = math.floor(rowH * C.plus + 0.5) -- the drawn "+" square
        local tap = math.max(target, visual) -- its tap area (44 px on a phone, the drawn square centred in it)
        local rowW = pad + icon + math.ceil(0.8 * u) + math.ceil((if touch then C.charsPhone else C.chars) * 0.6 * size) + pad
        if touch then rowW = math.min(rowW, math.floor(W * P.share) - cm - gp - tap) -- R6: the plate, its gap and the 44 px "+" in 1/5 of the width
        else rowW = math.max(rowW, math.floor(W * C.plateW + 0.5)) end
        local pitch = math.max(rowH, tap) + math.max(2, math.floor(rowH * C.rowGap + 0.5))
        if touch then pitch = math.max(rowH, tap) + 2 end
        local bottom = H - math.max(6, math.floor(H * C.bottom + 0.5))
        if touch then -- a phone: right above the thumbstick; a thumbstick further right leaves them the bottom corner (narrower)
            local room = thumb.x - u - cm - gp - tap
            if room >= pad + icon + math.ceil(0.8 * u) + math.ceil(2 * 0.6 * size) + pad then rowW = math.min(rowW, room) else bottom = math.min(bottom, thumb.y - u) end
        end
        local slot = bottom - math.max(rowH, tap) -- the money row is the lowest (RaD: cash under the stamina row)
        -- (BD-1486 BD-1489 gate: a phone run uses the same plates above the thumbstick; EGGS, carried eggs, the third row on top, no "+")
        for i, r in (if inRun then {lay.crystals, lay.sizeCounter, lay.eggs} else {lay.crystals, lay.sizeCounter}) do
            r.x, r.y, r.w, r.h, r.icon, r.pad, r.textX = cm, slot - (i - 1) * pitch + math.floor((math.max(rowH, tap) - rowH) / 2), rowW, rowH, icon, pad, nil
        end
        local function plusFor(r: any): any return rect(r.x + r.w + gp, r.y + math.floor((r.h - tap) / 2), tap, tap) end
        h3.plusSize, h3.plusCrystals = plusFor(lay.sizeCounter), plusFor(lay.crystals)
        h3.plusVisual = visual
        -- BD-1520: the drawn "+" sits at the LEFT of its tap area, the gap gp right of the plate (Ride a Dino: ~6 px), not centred in the
        -- 44 px tap area (that put it 16 px off the plate on a phone and the live gate saw it float); the tap area is unchanged
        local function faceFor(r: any): any return rect(r.x, r.y + math.floor((r.h - visual) / 2), visual, visual) end
        h3.plusFaceSize, h3.plusFaceCrystals = faceFor(h3.plusSize), faceFor(h3.plusCrystals)
        h3.plateCounters = true -- PhoneHud: the run's dark plate behind each hub row, a white upright number
        plus = tap
        m = cm
    end
    t.plus = math.max(floor, L.textSize(S.plus.cap, H, touch))
    local stackRight = math.max(h3.plusSize.x + h3.plusSize.w, lay.crystals.x + lay.crystals.w, lay.sizeCounter.x + lay.sizeCounter.w)
    local rowsShown = if inRun then {lay.sizeCounter, lay.crystals, lay.eggs} else {lay.sizeCounter, lay.crystals}
    local stackTop, stackBottom = math.huge, -math.huge
    for _, r in rowsShown do stackTop, stackBottom = math.min(stackTop, r.y), math.max(stackBottom, r.y + r.h) end
    for _, r in {h3.plusSize, h3.plusCrystals} do stackTop, stackBottom = math.min(stackTop, r.y), math.max(stackBottom, r.y + r.h) end
    h3.stackRight, h3.stackTop, h3.stackBottom = stackRight, stackTop, stackBottom

    -- the left pair: Shop over Index (icon + bold word), then the Music switch and the gear
    -- a phone: smaller (the text floor, the 44 px tap height) and tighter, so the pair stays stacked left-middle (LEAD review of #813)
    t.leftWord = if touch then floor else math.max(floor, L.textSize(S.left.cap, H, touch))
    local bh = math.max(math.ceil(S.left.h * u), target, 40)
    if touch then bh = target end
    -- BD-1486: a phone hub draws a smaller face (P.face) centred in the 44 px tap row; face = the drawn height (nil = the whole rect)
    local face = if phoneHub then P.face else bh
    local icon = math.floor(face * (if phoneHub then P.icon else S.left.icon) + 0.5)
    local bw = if phoneHub then math.ceil(icon + 5 * 0.58 * t.leftWord + 0.6 * face)
        elseif touch then math.ceil(icon + 5 * 0.6 * t.leftWord + 0.6 * bh)
        else math.max(math.ceil(S.left.w * u), math.ceil(icon + 5 * 0.6 * t.leftWord + 0.75 * bh))
    local gap = if phoneHub then P.gap elseif touch then 6 else math.max(4, math.floor(bh / 3))
    t.toggle = math.max(floor, L.textSize(S.toggle.cap, H, touch))
    local th = math.max(math.ceil(bh * S.toggle.share), S.toggle.minH, target)
    local sh = math.max(math.min(th, math.ceil(bh * 0.45)), 18) -- the visible switch; the row keeps the 44 px tap height on touch
    local tw = math.ceil(sh * S.toggle.sw + 0.4 * sh + 5 * 0.58 * t.toggle + 4)
    if phoneHub then -- Steal an Egg's "Slow Mode": the word above a small switch, one narrow 44 px tap box
        sh = math.max(12, th - math.ceil(t.toggle * 1.15) - 6)
        tw = math.max(math.ceil(5 * 0.58 * t.toggle) + 8, math.ceil(sh * S.toggle.sw) + 8)
    end
    h3.switch = {w = math.ceil(sh * S.toggle.sw), h = sh}
    h3.toggleLabelAbove = phoneHub
    local y0, limit
    local top0 = math.max(2, math.floor(u * 0.5))
    local chipH = if touch then L.MinTarget else 30
    if touch then
        y0 = if phoneHub then top0 + lay.testChip.h + 4 else top0 -- (a phone hub: under the test chip, top-left as on a desktop)
        -- (the toast lane is narrowed below to start right of the whole left group, so it never limits the column)
        limit = if inRun then thumb.y - u else stackTop - gap -- the hub: Shop / Index / Music above the counters, which sit above the thumbstick
    else
        y0 = math.floor(math.max(S.left.top * Hs - inset, top0 + chipH + u))
        limit = stackTop - u
    end
    -- QA 2026-12-14 (Quests button never placed; at 667 it covered Shop): with p.quests (Config.QuestsV2Enabled) the hub's left stack
    -- starts with the Quests button, Shop's size, right above Shop (Ride a Dino "Daily Quests", mock studio-hud-badges-on-top). Its gap
    -- to Shop's drawn face equals the stack's face-to-face gap (a phone hub draws a 30 px face in the 44 px row). Every mode below
    -- then starts the stack one row lower. No room for that row (it would push Shop / Index out of their stacked mode): the Quests
    -- button joins the top-left corner row instead (h3.questsTop: after the test chip, or after Shop where Shop itself tops the screen).
    local quests = p.quests == true and not inRun
    local qrow = if quests then bh + gap + math.floor((bh - face) / 2) else 0
    if quests and y0 + qrow + (if touch then 2 * bh + gap else 2 * (bh + gap) + th) > limit then
        qrow = 0
        h3.questsTop = true
    end
    y0 += qrow
    local shop, index, toggle
    local mode
    local gearGap = if phoneHub then 4 else math.max(4, math.floor(gap / 2))
    if inRun then -- Shop and Index are hidden in a run (RailRun); the Music switch waits for home and the gear is a right square again
        toggle = rect(-2000, -2000, tw, th)
        mode = "run"
    elseif phoneHub then
        -- BD-1486 (OWNER 2026-12-13 "nothing floats mid-screen"; BD-1489 gate: Shop / Index / Music / gear form ONE left-edge stack):
        -- Shop over Index over the Music row (Steal an Egg's Slow Mode) over the gear, centred in the room above the counters. Less room:
        -- the gear tops the EGG / PAW column (the gate's run-column rule); a phone too short for the Music row too: the switch folds into
        -- Settings (its Music row, BD-1391) and the gear still tops EGG / PAW.
        local four, three = 3 * bh + th + 3 * gap, 3 * bh + 2 * gap
        if y0 + four <= limit then
            y0 += math.floor((limit - y0 - four) / 2)
            shop, index = rect(m, y0, bw, bh), rect(m, y0 + bh + gap, bw, bh)
            toggle = rect(m, index.y + bh + gap, tw, th)
            mode = "stacked"
            h3.gearBelow = true
        elseif y0 + three <= limit then
            y0 += math.floor((limit - y0 - three) / 2)
            shop, index = rect(m, y0, bw, bh), rect(m, y0 + bh + gap, bw, bh)
            toggle = rect(m, index.y + bh + gap, tw, th)
            mode = "stacked"
            h3.gearRight = true
        else
            if y0 + 2 * bh + gap > limit then -- (Studio's 297 px phone: no room under the test chip, which then sits right after Shop)
                y0 = top0 + qrow
                h3.chipBeside = true
            end
            y0 = math.max(y0, y0 + math.floor((limit - y0 - (2 * bh + gap)) / 2))
            shop, index = rect(m, y0, bw, bh), rect(m, y0 + bh + gap, bw, bh)
            toggle = rect(-2000, -2000, tw, th) -- in Settings
            mode = "stackedChips"
            h3.gearRight = true
        end
    elseif not touch and y0 + 2 * (bh + gap) + 2 * th + gap <= limit then
        -- BD-1486 (BD-1489 gate): the gear right under the Music row, the same left edge and gaps as the stack
        shop, index = rect(m, y0, bw, bh), rect(m, y0 + bh + gap, bw, bh)
        toggle = rect(m, index.y + bh + gap, tw, th)
        mode = "stacked"
        h3.gearBelow = true
    elseif y0 + 2 * (bh + gap) + th <= limit then
        shop, index = rect(m, y0, bw, bh), rect(m, y0 + bh + gap, bw, bh)
        toggle = rect(m, index.y + bh + gap, tw, th)
        mode = "stacked"
    elseif touch and y0 + 2 * bh + gap <= limit then
        -- a phone: Shop over Index left-middle, the Music switch and the gear beside Shop (LEAD review of #813: stacked, no top block;
        -- beside Index they would narrow the toast lane over the hotbar)
        shop, index = rect(m, y0, bw, bh), rect(m, y0 + bh + gap, bw, bh)
        toggle = rect(m + bw + gap, shop.y + math.floor((bh - th) / 2), tw, th)
        mode = "stacked2"
    elseif y0 + bh + gap + th <= limit then
        shop, index = rect(m, y0, bw, bh), rect(m + bw + gap, y0, bw, bh)
        toggle = rect(m, y0 + bh + gap, tw, th)
        mode = "pair"
    else
        shop, index = rect(m, y0, bw, bh), rect(m + bw + gap, y0, bw, bh)
        toggle = rect(index.x + bw + gap, y0 + math.floor((bh - th) / 2), tw, th)
        mode = "row"
    end
    h3.mode = mode
    h3.toggle = toggle
    h3.quests = if quests and shop and not h3.questsTop then rect(m, shop.y - qrow, bw, bh) else nil -- (questsTop: placed with the chips)
    local gearSide = th
    h3.gear = if h3.gearBelow then rect(toggle.x, toggle.y + th + gap, gearSide, gearSide)
        else rect(toggle.x + toggle.w + gearGap, toggle.y, gearSide, gearSide) -- (h3.gearRight: placed with EGG / PAW below)
    -- BD-1486 (OWNER 2026-12-14 "codes and tell us should be hidden inside the settings menu or so, not on the main screen"): Codes and
    -- Tell us! are rows in Settings (docs/267 s12), never HUD chips. The test chip top-left (a 297 px Studio phone: right after Shop), the
    -- Admin chip (admins only, a test-build tool) right of it. The top-right corner holds only a short phone's gear, right above EGG / PAW.
    if not inRun then
        local CS = S.chips
        local cg = math.max(4, math.floor(u + 0.5))
        local chipTop = top0
        if h3.gearRight then
            -- (BD-1489 gate R2: phone timers right above the jump button: the gear tops EGG / PAW from the very corner)
            h3.gear = rect(W - mr - gearSide, top0, gearSide, gearSide)
            chipTop = top0 + gearSide - chipH
        end
        lay.chips.codes = rect(-2000, -2000, 0, 0)
        lay.chips.tellUs.x, lay.chips.tellUs.y, lay.chips.tellUs.w, lay.chips.tellUs.h = -2000, -2000, 0, 0
        local chip = lay.testChip
        -- (h3.questsTop: the Quests button in the top-left row: right after Shop where Shop tops the screen, else right after the test chip)
        local q: any = nil
        if quests and h3.questsTop and shop then
            q = if h3.chipBeside then rect(shop.x + shop.w + cg, shop.y, bw, bh) else rect(m + chip.w + cg, top0, bw, bh)
            h3.quests = q
        end
        chip.x, chip.y = if h3.chipBeside then (if q then q.x + q.w + cg else m + bw + cg) else m, top0
        -- BD-1520: right after Shop, the chip is centred on Shop's drawn face (a phone: 30 px in its 44 px tap row), so it reads as one
        -- row with it (the live gate measured it 1 px short of half on the face when it hung from the tap area's top)
        -- (with the Quests button on top, the chip sits right after IT: the top row)
        local row = h3.quests or shop
        if h3.chipBeside and row then chip.y = row.y + math.floor((row.h - chip.h) / 2) end
        local admin = lay.chips.admin
        admin.x, admin.y, admin.w, admin.h = (if q and not h3.chipBeside then q.x + q.w else chip.x + chip.w) + cg, chip.y, CS.admin, chip.h -- (a test-build tool like the test chip: its short size)
        h3.chipBottom = chipTop + chipH -- (the goals pill and EGG / PAW start under it)
    end
    -- BD-1521: the Settings row for Codes / Tell us! is there in a run too (OWNER 2026-12-14 "hidden inside the settings menu", not
    -- "only at home"); each button still shows only when its panel can open (CodesAvailable: between runs; FeedbackAvailable)
    h3.chipsInSettings = true
    lay.left = {
        if shop then {x = shop.x, y = shop.y, w = shop.w, h = shop.h, icon = icon, face = face} else {x = -2000, y = -2000, w = bw, h = bh, icon = icon, face = face},
        if index then {x = index.x, y = index.y, w = index.w, h = index.h, icon = icon, face = face} else {x = -2000, y = -2000, w = bw, h = bh, icon = icon, face = face},
    }
    -- BD-1486: the right edge of the left column (the stat rows with their "+", Shop / Index, the Music row when it is there)
    local colRight = stackRight
    local inColumn = {lay.left[1], lay.left[2], h3.toggle}
    if not h3.gearRight then table.insert(inColumn, h3.gear) end
    if h3.quests and not h3.questsTop then table.insert(inColumn, h3.quests) end
    for _, r in inColumn do
        if r.x >= 0 then colRight = math.max(colRight, r.x + r.w) end
    end
    h3.columnRight = colRight
    lay.leftWords = R.LeftWords

    -- bottom right: the next biome and the next weather, each on a dark plate (Ride a Dino 09)
    t.eventTimer = math.max(floor, L.textSize(S.timers.cap, H, touch))
    local ticon = math.floor(S.timers.icon * u + 0.5)
    if phoneHub then ticon = math.min(ticon, lineH(t.eventTimer)) end -- a phone hub: rows as tall as the words (they stack over the jump button)
    -- (BD-1486, Ride a Dino 09: each timer on the counters' dark plate: the row a little taller than its words, a pad either side)
    local trow = math.max(ticon, lineH(t.eventTimer) + (if touch then 0 else 6)) -- (a phone: no taller, they share the edge with EGG / PAW)
    local tgap = math.max(2, math.floor(0.6 * u + 0.5))
    local tpad, tigap = if touch then 2 else math.max(4, math.floor(trow * 0.2)), if touch then 3 else 6 -- (a phone: tight, the Dinos panel needs the room)
    local timersW = math.ceil(ticon + tigap + S.timers.chars * 0.5 * t.eventTimer) + 2 * tpad
    local timersH = S.timers.rows * trow + (S.timers.rows - 1) * tgap
    local jump = lay.jump
    local tx, ty
    local action = lay.action
    if touch and inRun then
        -- BD-1486 (BD-1489 gate R2: phone timers sit directly above the jump button): right-aligned above it, the run column (Home /
        -- Potions / the gear) moves up to make room; a phone too short for both keeps the timers left of the jump button
        tx, ty = W - mr - timersW, jump.y - tgap - timersH
        local tiles = lay.tiles
        local placed = false
        if #tiles > 0 then
            local first, last = tiles[1], tiles[#tiles]
            local over = (last.y + last.h) - (ty - tgap)
            local top = math.max(2, math.floor(u * 0.5))
            if over <= 0 then placed = true
            elseif first.y - over >= top then
                for _, r in tiles do r.y -= over end
                placed = true
            end
        else
            placed = true
        end
        if not placed then
            tx = jump.x - u - timersW
            ty = action.y - u - timersH
        end
    elseif touch then
        -- BD-1486 (OWNER 2026-12-13 "the weather events should be further right"; SaE's "in 1m 59s" sits in the corner): right-aligned to the
        -- screen edge, right above the jump button; EGG / PAW move up to make room (never above the goals pill under the chips). A phone too
        -- short for both: the timers right-aligned against the EGG / PAW column instead.
        tx, ty = W - mr - timersW, jump.y - tgap - timersH
        local tiles = table.clone(lay.tiles)
        if #tiles > 0 then
            -- a short phone (gear in the chip row): EGG / PAW right under the gear at the column's gap; else under the goals pill
            local need = h3.chipBottom + S.tasks.gap + S.tasks.h + S.tasks.gap
            if h3.gearRight then
                local t1 = tiles[1]
                need = h3.gear.y + h3.gear.h + (if #tiles > 1 then tiles[2].y - (t1.y + t1.h) else gap)
                local dy = need - t1.y
                for _, r in tiles do r.y += dy end
            end
            local first, last = tiles[1], tiles[#tiles]
            local function shift(dy: number) for _, r in tiles do r.y += dy end end
            if first.y < need then shift(need - first.y) end
            local over = (last.y + last.h) - (ty - tgap)
            if over > 0 then
                local up = math.min(over, math.max(0, first.y - need))
                if up > 0 then shift(-up) end
                if last.y + last.h > ty - tgap then
                    tx = first.x - u - timersW
                    h3.timersSqueezed = true -- (the Dinos panel may cover them here: a squeezed phone has no room for both)
                end
            end
        end
    else
        tx = W - mr - timersW
        ty = H - S.timers.bottom * u - timersH
    end
    h3.timers = {x = tx, y = ty, w = timersW, h = timersH, row = trow, icon = ticon, gap = tgap, pad = tpad, iconGap = tigap}

    -- the hub hotbar: five of your dinos, same squares as the catch slots, between the stack / thumbstick and the timers
    local slot = lay.hotbar[1].w
    local sg = math.max(3, math.floor(L.Spec.run.slotGap * u + 0.5))
    local n = #R.Keys + (if typeof(lay.eggSlots) == "number" then math.clamp(math.floor(lay.eggSlots), 0, R.EggSlots) else 0) -- BD-1532: + the egg slots
    local left = if touch then h3.thumbZone.x + h3.thumbZone.w + u else stackRight + u
    local right = if touch then math.min(jump.x, tx) - u else tx - u
    local total = n * slot + (n - 1) * sg
    while total > right - left and slot > L.MinTarget do
        slot -= 1
        total = n * slot + (n - 1) * sg
    end
    -- (BD-1486, Ride a Dino 01 / 09: a desktop hub's hotbar starts right after the counters' "+" column; a phone keeps it centred between
    -- the thumbstick and the jump button)
    local hx = if touch or inRun then math.clamp((W - total) / 2, left, math.max(left, right - total)) else math.min(left + 2 * u, math.max(left, right - total))
    local hy = H - L.Spec.run.bottom * u - slot
    h3.hotbar = {}
    for i = 1, n do table.insert(h3.hotbar, rect(hx + (i - 1) * (slot + sg), hy, slot, slot)) end
    h3.hotbarRow = rect(hx, hy, total, slot)
    t.hotKey = math.max(floor, L.textSize(S.hotbar.key, H, touch))

    -- the potion timers: never on the event timers, the hotbar or the run row (they move up)
    local rowRect = if inRun then action else h3.hotbarRow
    local pt = lay.timers
    if pt.h > 0 then
        if touch and (not inRun or h3.timers.x + h3.timers.w >= W - mr - 1) then
            -- BD-1486 a phone: left of the biome / weather timers, bottom-aligned with them (EGG / PAW, a run's column, sit over them)
            pt.x, pt.y = tx - u - pt.w, ty + timersH - pt.h
        elseif touch then -- a phone run: right over the biome / weather timers
            pt.x, pt.y = tx + timersW - pt.w, math.min(pt.y, ty - u - pt.h)
        else
            pt.x = math.min(pt.x, tx - u - pt.w)
        end
        for _ = 1, 3 do
            local top: number? = nil
            for _, r in {h3.timers, rowRect, rect(rowRect.x, rowRect.y, rowRect.w, H - rowRect.y)} do
                if L.overlaps(pt, r) then top = math.min(top or math.huge, r.y) end
            end
            if top == nil then break end
            pt.y = top - u - pt.h
        end
    end

    -- BD-1486 (c, d; OWNER 2026-12-13 "in the middle of the screen is floating ... catch a dino"): the goals pill sits on the right edge right
    -- under the chip row, above EGG / PAW (tasksRoom = that one strip); its open Tasks sheet drops from there, left of EGG / PAW, above the
    -- hotbar, the biome / weather timers and the potion timers. nil in a run (the panel hides there).
    if not inRun then
        local TS = S.tasks
        local colLeft = W - mr
        for _, r in lay.tiles do colLeft = math.min(colLeft, r.x - TS.gap) end
        local edge = if h3.gearRight then colLeft else W - mr -- (a short phone: EGG / PAW start right under the chips; the pill ends left of them)
        local left = h3.columnRight + TS.gap
        local top = h3.chipBottom + TS.gap
        h3.tasksRoom = rect(left, top, math.max(0, edge - left), TS.h)
        local box = rect(left, top, math.max(0, colLeft - left), math.max(0, H - TS.gap - top))
        h3.sheetRoom = fitRoom(box, {h3.hotbarRow, h3.timers, if pt.h > 0 then pt else nil, if touch then lay.jump else nil}, TS.minSheet, TS.gap)
    end

    -- BD-1535 rows (Config.AmplifiersEnabled; QA 2026-12-14: they sat at y = 0 and at 667 ran under the run's Home / potion / gear column):
    -- "+10% Growth" ... stack right-aligned just left of the right column, top-aligned with it (mock studio-amplifier-hud-v1: the rows at
    -- the right, over the timers; our right column stands there). h3.ampRows is the box of all three rows (client/AmplifierRows draws 0-3).
    do
        local A = R.AmpRows
        local colLeft, colTop = math.huge, math.huge
        local col = table.clone(lay.tiles)
        if h3.gearRight and h3.gear then table.insert(col, h3.gear) end
        for _, r in col do
            if r.x >= 0 and r.w > 0 then colLeft, colTop = math.min(colLeft, r.x), math.min(colTop, r.y) end
        end
        if colLeft < math.huge then
            local rowH = if touch then A.rowH.touch else A.rowH.desktop
            local box = rect(colLeft - A.gap - A.w, colTop, A.w, A.rows * rowH + (A.rows - 1) * A.rowGap)
            -- (a phone run's timers, the potion timers: the rows slide left past them, their top stays)
            local blockers = {h3.timers, if pt.h > 0 then pt else nil, h3.hotbarRow, if touch then lay.jump else nil}
            for _ = 1, 4 do
                local moved = false
                for _, b in blockers do
                    if b and b.w > 0 and L.overlaps(box, b) then box.x, moved = b.x - A.gap - box.w, true end
                end
                if not moved then break end
            end
            h3.ampRows = box
        end
    end

    -- the toast lane above the row, as wide as the room between the stack and the timers
    local rightEdge = math.min(tx, if pt.h > 0 then pt.x else tx)
    local leftEdge = stackRight
    if not inRun then
        for _, r in inColumn do
            if r.x >= 0 and r.y + r.h > rowRect.y - L.Spec.toast.gap * u - lay.lane.h then leftEdge = math.max(leftEdge, r.x + r.w) end
        end
    end
    local laneHalf = math.min(rightEdge - u - W / 2, W / 2 - leftEdge - u)
    local laneW = math.max(0, math.min(L.Spec.toast.w * u, W * L.Spec.toast.share, 2 * laneHalf))
    lay.lane.w, lay.lane.x = laneW, (W - laneW) / 2
    lay.lane.y = rowRect.y - L.Spec.toast.gap * u - lay.lane.h
    if pt.h > 0 and L.overlaps(lay.lane, pt) then lay.lane.y = math.min(lay.lane.y, pt.y - u - lay.lane.h) end

    -- the run's top-centre messages stay clear of the wider stack (its "+" squares)
    if inRun and lay.strip then
        local room = W - 2 * (stackRight + u)
        for _, name in {"strip", "tip", "big"} do
            local r = lay[name]
            if r.w > room then r.w = math.max(0, room) r.x = (W - r.w) / 2 end
            if pt.h > 0 and L.overlaps(r, pt) then -- and of the potion timers (risen over the biome / weather timers on a phone)
                r.w = math.max(0, 2 * (pt.x - u - W / 2))
                r.x = (W - r.w) / 2
            end
        end
    end
    return lay
end

-- Every HUD v3 piece shown in this state, by name (Roblox's jump button and thumbstick are named "jump" / "thumbstick").
function R.pieces(lay: any): {{name: string, rect: any}}
    local h3 = lay.hud3
    local list = {
        {name = "sizeCounter", rect = lay.sizeCounter}, {name = "crystals", rect = lay.crystals},
        {name = "plusSize", rect = h3.plusSize}, {name = "plusCrystals", rect = h3.plusCrystals},
        {name = "timers", rect = h3.timers}, {name = "jump", rect = lay.jump}, {name = "testChip", rect = lay.testChip},
    }
    if h3.thumbZone and lay.touch then table.insert(list, {name = "thumbstick", rect = h3.thumbZone}) end
    if lay.timers.h > 0 then table.insert(list, {name = "potionTimers", rect = lay.timers}) end
    for i, r in lay.tiles do table.insert(list, {name = "tile" .. i, rect = r}) end
    if h3.inRun then
        table.insert(list, {name = "eggs", rect = lay.eggs})
        for i, r in lay.hotbar do table.insert(list, {name = "slot" .. i, rect = r}) end
        for i, r in lay.squares do table.insert(list, {name = "square" .. i, rect = r}) end
    else
        if h3.toggle.x + h3.toggle.w > 0 then table.insert(list, {name = "toggle", rect = h3.toggle}) end -- (a short phone: in Settings)
        table.insert(list, {name = "gear", rect = h3.gear})
        table.insert(list, {name = "shop", rect = lay.left[1]})
        table.insert(list, {name = "index", rect = lay.left[2]})
        if h3.quests then table.insert(list, {name = "quests", rect = h3.quests}) end -- (QuestsV2Enabled: the top of the left stack)
        for i, r in h3.hotbar do table.insert(list, {name = "hot" .. i, rect = r}) end
        for _, name in {"tellUs", "admin", "codes"} do -- (Codes / Tell us! live in Settings: off the canvas, not HUD pieces)
            local r = lay.chips[name]
            if r and r.x + r.w > 0 then table.insert(list, {name = name, rect = r}) end
        end
    end
    return list
end

local Badged = {plusSize = "sizeCounter", plusCrystals = "crystals"}
-- Problems of a HUD v3 layout (empty = fine): two pieces touch (Roblox's jump button and thumbstick may sit anywhere apart from each other),
-- one is off the canvas, the toast lane covers one, a tap target is under 44 px on touch, a text is under the floor, a run message covers one.
function R.problems(lay: any): {string}
    local out = {}
    local h3 = lay.hud3
    if not h3 then return {"no HUD v3 in this layout"} end
    local items = R.pieces(lay)
    local W, H = lay.W, lay.H
    local roblox = {jump = true, thumbstick = true}
    for i, a in items do
        local r = a.rect
        if not roblox[a.name] and (r.x < -0.5 or r.y < -0.5 or r.x + r.w > W + 0.5 or r.y + r.h > H + 0.5) then table.insert(out, a.name .. " is off the canvas") end
        for j = i + 1, #items do
            local b = items[j]
            local own = h3.bareCounters and (Badged[a.name] == b.name or Badged[b.name] == a.name) -- a hub "+" badge sits on its own row's icon (SaE)
            if not (roblox[a.name] and roblox[b.name]) and not own and L.overlaps(r, b.rect) then table.insert(out, a.name .. " overlaps " .. b.name) end
        end
        if not roblox[a.name] and L.overlaps(r, lay.lane) then table.insert(out, "the toast lane covers " .. a.name) end
        if h3.inRun and not roblox[a.name] and a.name ~= "testChip" then
            for _, msg in {"strip", "tip", "big"} do
                if lay[msg] and L.overlaps(r, lay[msg]) then table.insert(out, "the " .. msg .. " covers " .. a.name) end
            end
        end
    end
    if lay.touch then
        local taps = {"plusSize", "plusCrystals", "toggle", "gear", "shop", "index"}
        for _, item in items do
            if table.find(taps, item.name) or string.match(item.name, "^tile") or string.match(item.name, "^hot") then
                if item.rect.w < L.MinTarget - 0.5 or item.rect.h < L.MinTarget - 0.5 then table.insert(out, item.name .. " is under 44 px") end
            end
        end
    end
    local floor = if lay.touch then L.PhoneFloor else L.MinText
    for _, name in {"leftWord", "toggle", "plus", "eventTimer", "hotKey", "counter", "slotName"} do
        local size = lay.text[name]
        if typeof(size) ~= "number" or size < floor then table.insert(out, "text " .. name .. " is " .. tostring(size) .. " (< " .. floor .. ")") end
    end
    return out
end

-- ================================================================ BD-1486 (c, d): the goals pill and the open Tasks sheet
-- The ONE goals pill (Steal an Egg's top-right info line, kit look): as wide as its words need (`content` px: trophy, the WHOLE task name, the
-- progress chip; client/ObjectivesPanel measures it), never wider than the room, right-aligned in it, at its top. nil without a room.
function R.tasksPill(room: any, content: number): any?
    if typeof(room) ~= "table" or room.w <= 0 then return nil end
    local w = math.min(math.ceil(content), room.w)
    return rect(room.x + room.w - w, room.y, w, R.Spec.tasks.h)
end
-- The open sheet (room = lay.hud3.sheetRoom): from the pill's top down to the room's bottom (it scrolls), as wide as the rows need, right
-- edges aligned with the pill (or with the room when the potion timers / the jump button narrowed it). It never reaches the hotbar, the biome /
-- weather timers, the potion timers or the jump button (the room stops above or left of them).
function R.tasksSheet(room: any, pill: any): any?
    if typeof(room) ~= "table" or typeof(pill) ~= "table" then return nil end
    local right = math.min(pill.x + pill.w, room.x + room.w)
    local w = math.min(math.max(pill.w, R.Spec.tasks.sheetW), right - room.x)
    return rect(right - w, pill.y, math.max(0, w), math.max(0, room.y + room.h - pill.y))
end
-- The pill's fixed parts (ObjectivePanelRules.headerLayout: the trophy column 42 px, the 56 px chip, the chevron, the tutorial arrow, the
-- Done star, IconGap 4, 8 px right pad) and the name's TextSize (a phone keeps the 19 px floor, BD-1259).
R.PillParts = {titleX = 42, chip = 56 + 4, chevron = 24 + 4, arrow = 28 + 4, star = 24 + 4, right = 8}
R.PillText = {touch = 19, desktop = 17}
-- has = {chevron, arrow, star, chip}: the pieces drawn now; nameW = the measured name. The width the whole line needs.
function R.pillContent(nameW: number, has: any): number
    local P = R.PillParts
    local w = P.titleX + nameW + P.right
    if has.chip then w += P.chip end
    if has.chevron then w += P.chevron end
    if has.arrow then w += P.arrow elseif has.star and has.chip then w += P.star end
    return math.ceil(w)
end
-- The pill's words fit whole: content = the fixed parts + the measured name; true when nothing is cut ("Catch a dino", never "Catch...").
function R.pillFits(pill: any, content: number): boolean
    return typeof(pill) == "table" and pill.w + 0.5 >= content
end

-- ================================================================ BD-1486 (b): the Dinos panel over a HUD that stays
-- The room the Dinos panel may use so the stat rows (with their "+"), the left column, the hotbar and the timers stay in sight behind it
-- (Ride a Dino 01): right of the left column, left of the EGG / PAW column, above the hotbar and the timers. nil = the whole canvas.
function R.panelRoom(lay: any): any?
    local h3 = lay and lay.hud3
    if not h3 or h3.inRun then return nil end
    local gap = 6
    local left = h3.columnRight + gap
    local right = lay.W - gap
    for _, r in lay.tiles do right = math.min(right, r.x - gap) end
    local top = gap
    if not lay.touch then -- a desktop: the stat stack sits bottom-left; the column right of it is free from the top
        left = gap
        for _, r in {lay.left[1], lay.left[2], h3.toggle, if h3.gearRight then lay.left[1] else h3.gear} do if r.x >= 0 then left = math.max(left, r.x + r.w + gap) end end
    end
    -- the potion timers are not kept: the panel may cover them (they hide while it is open, like every covered piece)
    local minH = if lay.touch then R.PanelMinH.touch else R.PanelMinH.desktop
    local stack = rect(lay.sizeCounter.x, h3.stackTop, h3.stackRight - lay.sizeCounter.x, h3.stackBottom - h3.stackTop)
    local keep = {h3.hotbarRow, if h3.timersSqueezed then nil else h3.timers, stack, if lay.touch then lay.jump else nil}
    -- BD-1486 (Studio 667 shot: the X sat on "Tell us!"): under the chip row when it reaches over the panel's columns
    local chipsLeft = math.huge
    for _, r in {lay.chips.codes, lay.chips.tellUs, lay.testChip} do if r and r.w > 0 and r.y < 2 * gap + 50 then chipsLeft = math.min(chipsLeft, r.x) end end
    if lay.touch and h3.chipBottom and chipsLeft < right then
        local low = R.PanelMinH.under -- a header and one card row
        local under = fitRoom(rect(left, h3.chipBottom + gap, math.max(0, right - left), math.max(0, lay.H - 2 * gap - h3.chipBottom)), keep, low, gap)
        if under and under.h >= low and under.w >= 330 then return under end -- (330 = R.panel's touch width floor)
    end
    local box = rect(left, top, math.max(0, right - left), math.max(0, lay.H - gap - top))
    return fitRoom(box, keep, minH, gap)
end
R.PanelMinH = {touch = 200, desktop = 240, under = 190}
-- client/AmplifierRows' sizes (its M.RowW and rows of text + 14 px): the box HudV3 places them in
R.AmpRows = {w = 190, rowH = {touch = 33, desktop = 30}, rowGap = 4, rows = 3, gap = 8}

-- Which adopted right tiles show (Bootstrap still hides Eggs in a run): hub = EGG + PAW, a run = Home + Potions + the gear (HUD v2's run
-- column). Fusion lives in the Index, Potions in the Shop; in the hub Settings is the small gear after the Music switch.
function R.tileShown(destination: string, inRun: boolean): boolean
    if destination == "home" or destination == "potions" or destination == "settings" then return inRun end
    if destination == "eggs" or destination == "paw" then return not inRun end
    return false
end

-- ================================================================ the "+" routes (never a Robux prompt: a route is a free shop page)
R.PlusRoutes = {
    crystals = {screen = "auras", tab = "crystals", travel = "auras"}, -- the Shop's crystals page (ways to earn while packs are off)
    size = {screen = "potions", travel = "potions"}, -- the Shop's potions page (growth potions)
}
function R.plusRoute(stat: any): any?
    return R.PlusRoutes[stat]
end
-- The crystals page while paid packs are off: the ways to earn, never a price (ShopCardState.earnCard: the Shop draws it).
R.earnCard = require(script.Parent.ShopCardState).earnCard

-- ================================================================ the Music switch
-- on = the music level is above 0. A tap: on -> 0, off -> the last level you had (default 0.7).
function R.musicOn(level: any): boolean
    return typeof(level) == "number" and level == level and level > 0
end
function R.musicToggle(level: any, last: any): number
    if R.musicOn(level) then return 0 end
    if typeof(last) == "number" and last == last and last > 0 then return math.clamp(last, 0.1, 1) end
    return 0.7
end

-- ================================================================ the timers
-- "in 3 min" / "in 40 s" (kid timer words, docs/72: never "2:59" or "5m 0s"); nil when there is nothing to count to.
function R.timerText(seconds: any): string?
    if typeof(seconds) ~= "number" or seconds ~= seconds or seconds == math.huge or seconds < 0 then return nil end
    return "in " .. L.duration(seconds)
end

-- ================================================================ the Dinos inventory
R.SortKeys = {"rarity", "size", "newest"}
R.SortLabels = {rarity = "Rarity", size = "Size", newest = "Newest"}
R.SizeAll = "all"
R.Title = "Dinos"
R.EggsTab, R.DinosTab = "Eggs", "Dinos"
R.EarnLine = "Earns in pen"
R.RideWord, R.PenWord = "Ride", "Pen"
R.PenToast = "Your best dinos go in your pen by themselves!"
R.SearchHint = "search"

local function serial(id: any): number
    return tonumber(string.match(if typeof(id) == "string" then id else "", "/d:(%d+)$")) or 0
end
R.serial = serial

-- One card per group of copies that ride the same (same equip request, same look chips). dinos = the FusionAction list; deps =
-- {request = MyDinos.equipRequest, shiny = MyDinos.shinyOf, mutation = MyDinos.mutationOf, rarities = Config.SpeciesRarities,
-- names = Config.SpeciesDisplayNames}. Each entry: {key, speciesId, name, rank, word, wordRank, stage, shiny, mutationId, count, income,
-- newest (highest serial), favorited, request, first (the first copy)}.
function R.entries(dinos: any, deps: any): {any}
    local out, byKey = {}, {}
    for _, d in (if typeof(dinos) == "table" then dinos else {}) do
        if typeof(d) ~= "table" or typeof(d.speciesId) ~= "string" then continue end
        local request = deps.request(d)
        if not request then continue end
        local shiny = deps.shiny(d) == true
        local mutation = deps.mutation(d)
        local stage = if typeof(d.stage) == "string" then d.stage else "base"
        local word = Pen.sizeWord(d)
        local key = table.concat({d.speciesId, stage, tostring(request.variantKey), tostring(request.sizeTag), tostring(shiny), tostring(mutation), tostring(d.big == true)}, "|")
        local e = byKey[key]
        if not e then
            local rank = deps.rarities[d.speciesId]
            rank = if typeof(rank) == "number" then rank else 1
            e = {key = key, speciesId = d.speciesId, name = deps.names[d.speciesId] or d.speciesId, rank = rank, word = word,
                wordRank = Wild.WordRank[word] or 3, stage = stage, shiny = shiny, mutationId = mutation, count = 0, newest = 0,
                favorited = false, request = request, first = d, ids = {},
                income = Pen.income({rarity = rank, sizeTag = d.sizeTag, big = d.big, shiny = shiny, mutationId = mutation, stage = stage})}
            byKey[key] = e
            table.insert(out, e)
        end
        e.count += 1
        if typeof(d.instanceId) == "string" then e.ids[d.instanceId] = true end
        e.newest = math.max(e.newest, serial(d.instanceId))
        if d.favorited == true then e.favorited = true end
    end
    return out
end

local function tie(a: any, b: any): boolean
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
end
-- Sorted copy: rarity (rarest first, then the best earner), size (biggest word first, then rarity), newest (latest copy first).
function R.sort(entries: {any}, key: any): {any}
    local list = table.clone(entries)
    local k = if R.SortLabels[key] then key else "rarity"
    table.sort(list, function(a, b)
        if k == "rarity" then
            if a.rank ~= b.rank then return a.rank > b.rank end
            if a.income ~= b.income then return a.income > b.income end
        elseif k == "size" then
            if a.wordRank ~= b.wordRank then return a.wordRank > b.wordRank end
            if a.rank ~= b.rank then return a.rank > b.rank end
        else
            if a.newest ~= b.newest then return a.newest > b.newest end
        end
        return tie(a, b)
    end)
    return list
end
-- Search (part of the name, any case, spaces ignored) and the Size filter (one size word or "all").
function R.filter(entries: {any}, text: any, size: any): {any}
    local q = string.lower(string.gsub(if typeof(text) == "string" then text else "", "%s", ""))
    local out = {}
    for _, e in entries do
        local name = string.lower(string.gsub(e.name, "%s", ""))
        local okName = q == "" or string.find(name, q, 1, true) ~= nil
        local okSize = size == nil or size == R.SizeAll or e.word == size
        if okName and okSize then table.insert(out, e) end
    end
    return out
end
-- The Size filter's choices: "all", then the words you own, smallest first; the button cycles through them.
function R.sizeOptions(entries: {any}): {string}
    local have = {}
    for _, e in entries do have[e.word] = true end
    local out = {R.SizeAll}
    for _, w in Wild.Words do if have[w] then table.insert(out, w) end end
    return out
end
function R.nextSize(options: {string}, current: any): string
    local i = table.find(options, current) or 0
    return options[i % #options + 1] or R.SizeAll
end
function R.sizeLabel(size: any): string
    if size == nil or size == R.SizeAll then return "Size: All" end
    return "Size: " .. (Wild.WordNames[size] or "All")
end
-- The header count: "Dinos: 12" (every copy, not every card).
function R.countText(entries: {any}): string
    local n = 0
    for _, e in entries do n += e.count end
    return "Dinos: " .. tostring(n)
end
function R.countBadge(count: any): string?
    if typeof(count) ~= "number" or count < 2 then return nil end
    return "x" .. tostring(math.floor(count))
end
function R.incomeText(perMinute: any): string
    return Pen.rateText(if typeof(perMinute) == "number" then perMinute else 0)
end
-- The tooltip card: the rarity word big in its colour, the species, "Earns in pen", "+N / min", Ride, and Pen only with the pens on.
function R.tooltip(e: any, rarityNames: any, pensOn: boolean): any
    local word = if typeof(rarityNames) == "table" then rarityNames[e.rank] else nil
    return {rarity = if typeof(word) == "string" then word else "Common", rank = e.rank, name = e.name, earn = if pensOn then R.EarnLine else nil,
        income = if pensOn then R.incomeText(e.income) else nil, ride = R.RideWord, pen = if pensOn then R.PenWord else nil}
end
-- Which entry is the dino you ride now: the one whose request matches the equipped species / variant / size word.
function R.equippedKey(entries: {any}, equipped: any): string?
    if typeof(equipped) ~= "table" then return nil end
    local fallback: string? = nil
    for _, e in entries do
        local q = e.request
        if q.speciesId == equipped.speciesId then
            if q.variantKey ~= nil and q.variantKey == equipped.variantKey and q.sizeTag == equipped.sizeTag then return e.key end
            if fallback == nil and (equipped.sizeTag == nil or q.sizeTag == equipped.sizeTag) and e.stage == "base" then fallback = e.key end
        end
    end
    return fallback
end
-- The card that holds copy `instanceId` (MyDinos.equippedId finds the ridden copy the same way the Index does).
function R.keyOfCopy(entries: {any}, instanceId: any): string?
    if typeof(instanceId) ~= "string" then return nil end
    for _, e in entries do if e.ids[instanceId] then return e.key end end
    return nil
end
-- The hub hotbar: the dino you ride first, then favourites, then the best earners (rarity order); at most #R.Keys.
-- BD-1532 (CardsV2Enabled): `pins` = the cards you tapped into the hotbar (keys, oldest first; the client keeps them for the session only);
-- they take the first slots in that order, the rest follow the automatic order. nil / {} = exactly as before.
function R.hotbarPicks(entries: {any}, equippedKey: any, pins: any?): {any}
    local list = R.sort(entries, "rarity")
    table.sort(list, function(a, b)
        local ea, eb = a.key == equippedKey, b.key == equippedKey
        if ea ~= eb then return ea end
        if a.favorited ~= b.favorited then return a.favorited end
        if a.income ~= b.income then return a.income > b.income end
        if a.rank ~= b.rank then return a.rank > b.rank end
        return tie(a, b)
    end)
    local out = {}
    local used = {}
    if typeof(pins) == "table" then
        for _, key in pins do
            if #out >= #R.Keys then break end
            for _, e in list do
                if e.key == key and not used[key] then
                    used[key] = true
                    table.insert(out, e)
                    break
                end
            end
        end
    end
    for _, e in list do
        if #out >= #R.Keys then break end
        if not used[e.key] then table.insert(out, e) end
    end
    return out
end
-- Tap-to-assign: a pinned key leaves the hotbar, a new one joins at the end; when the hotbar is full the OLDEST pin goes. A new list.
function R.togglePin(pins: any, key: any, max: number?): {string}
    local out: {string} = {}
    if typeof(key) ~= "string" then return if typeof(pins) == "table" then table.clone(pins) else out end
    local had = false
    for _, k in (if typeof(pins) == "table" then pins else {}) do
        if k == key then had = true else table.insert(out, k) end
    end
    if had then return out end
    table.insert(out, key)
    local cap = max or #R.Keys
    while #out > cap do table.remove(out, 1) end
    return out
end
R.EggSlots = 2 -- BD-1532: the two egg slots after the five dino slots (CardsV2Enabled); a tap opens the Eggs screen
R.PinWord, R.UnpinWord = "Hotbar", "Unpin"
-- The short slot name ("Pachyc."), cut by characters; maxChars counts the dot.
function R.shortName(name: any, maxChars: any): string
    local text = if typeof(name) == "string" then name else ""
    local m = if typeof(maxChars) == "number" then math.max(2, math.floor(maxChars)) else 7
    if #text <= m then return text end
    return string.sub(text, 1, m - 1) .. "."
end

-- The Dinos panel (Steal an Egg's pets panel / Ride a Dino's Dinosaurs list, docs/267 s3-s5): W x H canvas, touch. The side tabs sit
-- outside the panel's right edge; panel + tabs are centred together.
-- room (BD-1486, R.panelRoom): the panel and its tabs stay inside it, so the HUD around it stays in sight; nil = the whole canvas (as before).
-- sell (BD-1528, Config.SellDinosEnabled): out.sell is the red Sell button's rect (panel coordinates), never nil with sell on (QA 2026-12-14:
-- a 297 px phone had no room and dropped it): in the header beside a shorter search box, else under the Size button, else (a short
-- phone) the "Sort" word goes and the cycling sort button, Size and Sell stand in three rows.
function R.panel(W: number, H: number, touch: boolean, room: any?, sell: boolean?): any
    local T = Tok
    local floor = if touch then L.PhoneFloor else L.MinText
    -- desktop: about 40 % of the screen wide and 55 % high (Ride a Dino 01, LEAD review of #813), small side tabs
    local tabsW = if touch then math.max(math.floor(math.min(W, H * 1.8) * 0.09 + 0.5), L.MinTarget + 12)
        else math.max(math.floor(math.min(W, H * 1.8) * 0.055 + 0.5), 60)
    local tabGap = 6
    local pw = if touch then math.min(W - 16 - tabsW - tabGap, 720) else math.min(math.floor(W * 0.40 + 0.5), 640)
    local ph = if touch then H - 12 else math.max(math.min(math.floor(H * 0.55 + 0.5), 440), 280)
    local box = if typeof(room) == "table" then room else {x = 0, y = 0, w = W, h = H}
    if typeof(room) == "table" then
        pw = math.min(pw, room.w - tabsW - tabGap)
        ph = math.min(ph, room.h)
    end
    pw = math.max(pw, if touch then 330 else 360) -- BD-1486: a phone panel between the left column and the timers (two card columns of 80+ px)
    local px = box.x + math.floor((box.w - (pw + tabGap + tabsW)) / 2 + 0.5)
    local py = box.y + math.floor((box.h - ph) / 2 + 0.5)
    local out: any = {panel = rect(px, py, pw, ph), touch = touch}
    local hh = math.max(math.floor(ph * T.Header.share + 0.5), if touch then L.MinTarget else 36)
    out.header = rect(0, 0, pw, hh)
    local pad = math.max(6, math.floor(pw * T.PanelPad + 0.5))
    local iconS = math.floor(hh * 0.78 + 0.5)
    out.icon = rect(math.floor(pw * 0.03 + 0.5), math.floor((hh - iconS) / 2), iconS, iconS)
    out.text = {title = math.max(floor, math.floor(hh * T.Header.titleShare + 0.5)), count = math.max(floor, math.floor(hh * 0.34 + 0.5)),
        body = math.max(floor, 16), small = floor, rarity = math.max(floor, 30), name = math.max(floor, 18), income = math.max(floor, 20), button = math.max(floor, 18)} -- the tooltip's rarity word big (RaD "Mythic")
    out.title = rect(out.icon.x + iconS + math.floor(iconS / 2), 0, math.ceil(5 * 0.62 * out.text.title), hh)
    local closeS = math.max(math.floor(hh * T.Header.closeShare + 0.5), if touch then L.MinTarget else 0)
    closeS = math.min(closeS, hh)
    out.close = rect(pw - closeS - math.floor((hh - closeS) / 2) - 2, math.floor((hh - closeS) / 2), closeS, closeS)
    local countW = math.ceil(9 * 0.5 * out.text.count) -- "Dinos: 12" (FredokaOne digits ~0.5 em)
    out.count = rect(out.title.x + out.title.w + 8, 0, countW, hh)
    if out.close.x - 8 - (out.count.x + countW + 8) < 72 then -- BD-1486 a narrow phone panel: "Dinos: 12" alone (the title word would repeat it)
        out.title.w = 0
        out.count.x = out.title.x
    end
    local searchH = math.max(math.floor(hh * 0.62 + 0.5), if touch then L.MinTarget - 6 else 28)
    local searchW = math.max(math.min(math.floor(pw * 0.3 + 0.5), out.close.x - 8 - (out.count.x + countW + 8)), 72) -- BD-1486: a phone panel in its HUD room is narrower
    out.search = rect(out.close.x - 8 - searchW, math.floor((hh - searchH) / 2), searchW, searchH)
    -- the body: the sort column at the left, the card grid
    local by = hh + pad
    local bodyH = ph - by - pad
    local bodyW = pw - 2 * pad
    local sortW = math.max(math.floor(bodyW * T.SortShare + 0.5), 96)
    local sbH = math.max(math.floor(bodyH * T.SortButton + 0.5), if touch then L.MinTarget else 32)
    local sbGap = math.max(3, math.floor(sbH * T.SortGap + 0.5))
    out.sortLabel = rect(pad, by, sortW, lineH(out.text.body))
    out.sort = {}
    local y = by + out.sortLabel.h + sbGap
    for i = 1, #R.SortKeys do
        out.sort[i] = rect(pad, y, sortW, sbH)
        y += sbH + sbGap
    end
    out.sizeButton = rect(pad, y + sbGap, sortW, sbH)
    if out.sizeButton.y + sbH > ph - pad then -- a short phone: ONE sort button that cycles Rarity / Size / Newest, then the Size filter
        out.sortCycle = true
        sbGap = math.max(3, math.min(sbGap, math.floor((ph - pad - by - out.sortLabel.h - 2 * sbH) / 3))) -- BD-1486: a panel under the chips
        out.sort = {rect(pad, by + out.sortLabel.h + sbGap, sortW, sbH)}
        out.sizeButton = rect(pad, out.sort[1].y + sbH + 2 * sbGap, sortW, sbH)
    end
    if sell then
        local sellW = math.max(60, math.ceil(out.text.button * 3.2))
        local roomLeft = out.search.w - sellW - 6
        local under = rect(pad, out.sizeButton.y + out.sizeButton.h + 6, sortW, sbH)
        if roomLeft >= 56 then
            out.sell = rect(out.search.x + roomLeft + 6, out.search.y, sellW, out.search.h)
            out.sellInHeader = true
            out.search = rect(out.search.x, out.search.y, roomLeft, out.search.h)
        elseif under.y + under.h <= ph - 6 then
            out.sell = under
        else
            local minH = if touch then L.MinTarget else 32
            local rowH = math.max(minH, math.min(sbH, math.floor((bodyH - 6) / 3)))
            local g = math.max(3, math.min(sbGap, math.floor((bodyH - 3 * rowH) / 2)))
            out.sortCycle, out.sortLabelHidden = true, true
            out.sortLabel = rect(pad, by, sortW, 0)
            out.sort = {rect(pad, by, sortW, rowH)}
            out.sizeButton = rect(pad, by + rowH + g, sortW, rowH)
            out.sell = rect(pad, by + 2 * (rowH + g), sortW, rowH)
        end
    end
    local gx = pad + sortW + pad
    out.grid = rect(gx, by, pw - gx - pad, bodyH)
    local minCard = if touch then 104 else 112
    local cols = math.max(2, math.min(if touch then 4 else 5, math.floor((out.grid.w + 8) / (minCard + 8))))
    if not touch then cols = math.max(cols, math.min(4, math.floor((out.grid.w + 8) / (96 + 8)))) end
    local cg = 0
    local cw = 0
    for _ = 1, 3 do -- gap = 6 % of a card (docs/267 s5)
        cw = math.floor((out.grid.w - 10 - (cols - 1) * cg) / cols)
        cg = math.max(4, math.floor(cw * T.GridGap + 0.5))
    end
    cw = math.floor((out.grid.w - 10 - (cols - 1) * cg) / cols) -- 10 px for the scroll bar
    out.cols, out.cardGap, out.card = cols, cg, {w = cw, h = math.floor(cw * T.Card.ratio + 0.5)}
    out.tabs = {}
    local tabH = math.max(math.floor(ph * (if touch then 0.24 else 0.2) + 0.5), L.MinTarget)
    for i = 1, 2 do out.tabs[i] = rect(px + pw + tabGap, py + hh + (i - 1) * (tabH + tabGap), tabsW, tabH) end
    -- the tooltip card (Ride a Dino 01): about two cards wide
    out.tip = {w = math.max(math.floor(cw * 1.6 + 0.5), 170), h = 0}
    out.tip.h = math.ceil(lineH(out.text.rarity) + lineH(out.text.name) + lineH(out.text.small) + lineH(out.text.income) + (if touch then L.MinTarget else 36) + 34)
    return out
end
-- Where the tooltip goes for a card at `card` (panel coordinates): right of the card, else left of it, kept inside the panel.
function R.tooltipAt(card: any, tipW: number, tipH: number, panelW: number, panelH: number): any
    local x = card.x + card.w + 6
    if x + tipW > panelW - 4 then x = card.x - 6 - tipW end
    x = math.clamp(x, 4, math.max(4, panelW - 4 - tipW))
    local y = math.clamp(card.y, 4, math.max(4, panelH - 4 - tipH))
    return rect(x, y, tipW, tipH)
end
-- Problems of a panel layout (empty = fine): off the canvas, header pieces touching, targets under 44 px on touch, text under the floor.
function R.panelProblems(p: any, W: number, H: number): {string}
    local out = {}
    local floor = if p.touch then L.PhoneFloor else L.MinText
    local pr = p.panel
    if pr.x < 0 or pr.y < 0 or pr.x + pr.w > W or pr.y + pr.h > H then table.insert(out, "the panel is off the canvas") end
    for i, r in p.tabs do if r.x + r.w > W or r.y + r.h > pr.y + pr.h then table.insert(out, "tab " .. i .. " is off the canvas / panel") end end
    local head = {{"icon", p.icon}, {"title", p.title}, {"count", p.count}, {"search", p.search}, {"close", p.close}}
    for i, a in head do
        if a[2].x + a[2].w > pr.w then table.insert(out, a[1] .. " leaves the header") end
        for j = i + 1, #head do if L.overlaps(a[2], head[j][2]) then table.insert(out, a[1] .. " overlaps " .. head[j][1]) end end
    end
    if p.sizeButton.y + p.sizeButton.h > pr.h then table.insert(out, "the sort column leaves the panel") end
    if p.sell then -- BD-1528 / QA 2026-12-14: the Sell button inside the panel, on nothing, a full tap target on a phone
        local s = p.sell
        if s.x < 0 or s.y < 0 or s.x + s.w > pr.w or s.y + s.h > pr.h then table.insert(out, "the Sell button leaves the panel") end
        for _, o in {{"search", p.search}, {"close", p.close}, {"count", p.count}, {"size", p.sizeButton}, {"sort", p.sort[1]}} do
            if L.overlaps(s, o[2]) then table.insert(out, "the Sell button overlaps " .. o[1]) end
        end
        if p.touch and (s.h < L.MinTarget - 6 or s.w < L.MinTarget) then table.insert(out, "the Sell button is under 44 px") end
    end
    if p.card.w < 80 then table.insert(out, "cards under 80 px") end
    if p.touch then
        for _, r in {p.close, p.sizeButton, p.tabs[1], p.tabs[2], table.unpack(p.sort)} do
            if r.h < L.MinTarget or r.w < L.MinTarget then table.insert(out, "a panel button is under 44 px") end
        end
    end
    for name, size in p.text do if size < floor then table.insert(out, "text " .. name .. " under the floor") end end
    return out
end

return R
