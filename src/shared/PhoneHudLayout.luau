--!strict
-- BD-1258 / BD-1259 / BD-1260 / BD-1268 / BD-1269 / BD-1271 (docs/244 s2.14, owner phone test 2026-11-17, approved mock
-- docs/evidence/2026-11-17-ui-hud/mock-01-hud.png): the phone HUD zones. One job per corner and the middle box stays empty.
--   top-centre    the event banner (weather icon, one line, a short timer line, a faint strip), then the SIZE plate (health inside it)
--   left          exactly two word buttons, SHOP and DINOS (17 % h, word 8 % h, icon 13 % h)
--   right         one column of square tiles 13.5 % h, 1.5 % h apart (Home, Eggs, Fusion, Potions, gear); a second column only when one
--                 does not fit above the jump button
--   bottom-left   counters without plates: crystals, then eggs (icon 9.5 % h, number 6 % h)
--   bottom-right  the potion timers (icon 6 % h, "3 min left" 3.2 % h) left of the jump button, and the jump button itself (Roblox's)
--   bottom-centre LEAP and CHOMP as dark see-through squares; the one toast lane sits just above them
-- The middle box (x 33-67 %, y 31-76 %) holds no persistent HUD piece. Two lanes are transient and may cross it: the toast lane (a toast lasts
-- 3 s, BD-1260 puts it above the ability buttons) and the first-run goal hint under the SIZE plate. Neither may touch a persistent piece.
-- Sizes are a share of the canvas height ("% h") on the phone canvas; a tall desktop canvas keeps phone proportions (the unit is capped at
-- DesignH). Text sizes come from cap heights (cap = 0.7 x TextSize, measured on the owner's phone, docs/244 method), never under the phone
-- floor of TextSize 19 on a touch screen (BD-1259) and never under 14 anywhere (docs/72).
-- Pure numbers, no Roblox services: src/client/PhoneHud.client.luau draws it, tools/verify_phone_hud.py runs it on three phone canvases.
local L = {}

L.DesignH = 560 -- the unit is min(H, DesignH) / 100: a desktop canvas does not blow the HUD up
L.CapRatio = 0.7 -- cap height / TextSize of FredokaOne
L.PhoneFloor, L.MinText = 19, 14 -- BD-1259: TextSize >= 19 on a touch screen; docs/72: >= 14 everywhere
L.MinTarget = 44 -- docs/72 tap target, design px

-- docs/244 s2.14, in % h (the unit).
-- Owner 2026-11-21 on the first build: "more padding around, closer look to reference". Every size below was re-measured on the
-- approved mock (mock-01-hud.png, % of its height): side margin 5, bottom margin 3, SHOP/DINOS 15 tall, tiles 14, counters 9.5 / 6,
-- LEAP/CHOMP 19 with a 4.3 word, tiles 13.5 (mock 14), SIZE plate 50 x 7. The middle box ends at 76 % like the mock's dino (the squares start at 77 %).
-- v3 (owner 2026-11-21 "still looks way off, looks flat, black outline is off, spacing is off"): measured with tools/ref_compare.py
-- (mock vs Studio, % of the SCREEN height; the canvas is the screen minus the top bar, so canvas values are a little larger):
-- edge padding 5.6, SHOP top 27.9, tiles 13.8 tall 1.5 apart, crystals number 8.6 tall, button outline 0.7 % h, gloss 50-85 luma.
-- v5 (owner 2026-11-21 "use ChatGPT as a critic"): the ChatGPT art-director audit of v4 (5/10) gave a full spec in % of the
-- gameplay height; these are its numbers: SHOP/DINOS 42.5 x 16 at left 5.7, top 28, gap 2.4; tiles 15.3 x 13.7 at right 6.4, top 12,
-- gap 1.9; LEAP/CHOMP 22.4 x 20.5, 2.5 from the bottom, 3 apart; banner capsule 93 x 11 at top 1.5 (title 5.8, timer 3.7, icon 7.5);
-- SIZE bar 50.5 x 7.5; outlines 6 px at 720 p (0.85 % h); counters icon 10.5, upright.
L.Spec = {
    margin = 5.7, marginR = 6.4, marginY = 2.5, -- v8 (ChatGPT round 3, 7.5/10): rail 46 px from the right at 720 p
    banner = {icon = 7.5, line = 5.3, timer = 3.5, pad = 0.5, top = 1.5, w = 93, h = 11, maxShare = 0.6},
    sizePlate = {h = 7.5, w = 50.5, gap = 1, word = 3.0},
    -- BD-1283 (Config.GrowthStarEnabled, docs/245 #2: "SIZE bar 40-48 % of the width"): the bigger plate, the size word now left and the
    -- next one right (word = cap % h, maxShare = share of the canvas width)
    sizePlateStar = {h = 9.5, w = 64, gap = 1, word = 3.4, maxShare = 0.46},
    hint = {cap = 3.0, gap = 0.5, w = 90},
    left = {w = 40.3, h = 14.1, word = 7.1, icon = 11, gap = 1.7, top = 0.281, pad = 2.2, minH = 46}, -- v9 (ChatGPT v8 8.2/10): 4 % narrower, 9 % lower -- pad/icon tightened so the word gets the mock's ~58 % of the width
    tile = {side = 13.1, gap = 0.7, top = 0.125, aspect = 1}, -- v7/v8 ChatGPT: four 94 px squares, 8 px apart, 90 px from the top
    counter = {icon = 10.2, cap = 5.6, gap = 1.8, chars = 6.5}, -- v8 ChatGPT: egg 68 px tall, EGGS 54 px, rows 13 px apart; crystals +15 % in the client
    timer = {icon = 6.5, cap = 3.4, gap = 0.6, chars = 11, rows = 3, clear = 2.5, bottom = 3.3}, -- v9 (owner: "check the screenshots we made", sae-phone-02): no plate, icon + bold italic outlined words like the counters -- v8: 48 px capsules, 8 px apart, 18 px clear of the rail, 24 px up
    square = {side = 20.5, w = 22.4, gap = 3, word = 4.8, minSide = 50},
    toast = {cap = 3.2, lines = 2, gap = 1, w = 100, share = 0.5},
    middle = {x0 = 0.33, x1 = 0.67, y0 = 0.31, y1 = 0.76}, -- v5: the mock's SIZE bar ends at 30.8 %, its squares start at 77 %
    -- BD-1473 run HUD v2 (Config.RunHudV3Enabled, in a run only; OWNER 2026-12-11 "learn from ride a dino or steal an egg ... copy that here"):
    -- measured on the Ride a Dino frames (1033 x 581, % of the screen height; layout reference only): stat plates 6.4 % tall, 1 % apart, number
    -- cap 2.4 % (ours a bit bigger: kid text); hotbar slots 9 % square, 1 % apart, bottom 2.8 %; right buttons 8.3 %; biome strip at 18.6 %, 7 %
    -- tall, 65 % wide; the angled banner about 40 % wide. row/rowGap/cap/icon: the stat stack (icon = share of the row, chars = number width);
    -- slot/slotTouch: hotbar squares (a phone keeps them smaller), slotWord: the name cap, actionGap: the gap before LEAP / CHOMP; tile: the
    -- right column squares; strip/big/tip: the top-centre messages; chip: the Studio test chip; thumbPad: the clear ring kept around the touch
    -- thumbstick (BD-1447).
    -- LEAD review of #806: plates wider, icon and number fill the plate height (fill = number size as a share of the row, Ride a Dino's
    -- "100K"); the right column = small icon buttons (tileMax px on a desktop, like Ride a Dino's paw button); the phone test chip smaller
    -- (chipTouch) and clear of the stack.
    run = {row = 8.5, rowGap = 1.2, cap = 3.4, fill = 0.72, icon = 0.92, chars = 6.5, pad = 1.2, slot = 11.5, slotTouch = 14, slotGap = 1.1, actionGap = 2.5,
        slotWord = 2.2, bottom = 3, tile = 11, tileMax = 56, strip = {top = 0.186, h = 7.5, share = 0.65, cap = 3.4, icon = 5.5},
        big = {y = 0.2, h = 16, share = 0.46, w = 110, cap = 8.5}, tip = {cap = 3.2}, chip = {w = 160, h = 26}, chipTouch = {w = 112, h = 18, text = 11}, thumbPad = 2},
}
L.Stroke = {word = 3.5, counter = 4, button = 0.85} -- word/counter: design px; button: % h (min 3 px), black (Kit.Outline)
L.CharW, L.CharWLower = 0.62, 0.44 -- FredokaOne width / TextSize of a capital and of a mixed-case word (estimates for box widths)

export type Rect = {x: number, y: number, w: number, h: number}

function L.unit(H: number): number
    return math.min(H, L.DesignH) / 100
end

-- TextSize for a cap height in % h.
function L.textSize(capPct: number, H: number, touch: boolean): number
    local size = math.floor(capPct * L.unit(H) / L.CapRatio + 0.5)
    return math.max(size, if touch then L.PhoneFloor else L.MinText)
end

local function lineH(textSize: number): number
    return math.ceil(textSize * 1.15)
end

function L.overlaps(a: Rect, b: Rect): boolean
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- Roblox's jump button when it has not been measured yet (TouchJumpController: 70 px on a screen whose short side is <= 500, else 120).
function L.jumpGuess(W: number, H: number): Rect
    local small = H <= 500
    local size = if small then 70 else 120
    local y = if small then H - size - 20 else H - size * 1.75
    return {x = W - (size * 1.5 - 10), y = y, w = size, h = size}
end

-- BD-1447: Roblox's touch thumbstick resting ring (DynamicThumbstick "ThumbstickStart") when it has not been measured yet. Measured in Studio
-- 2026-12-11 on a 667 x 297 canvas: 74 px at (29, H - 93); a screen whose short side is over 500 px gets a bigger one (scaled like the jump button).
function L.thumbGuess(W: number, H: number): Rect
    local small = H <= 500
    local size = if small then 74 else 127
    return {x = if small then 29 else 50, y = H - (if small then 93 else 160), w = size, h = size}
end

-- Short counter numbers: 1,250 / 12.4K / 3.4M / 1.2B (whole numbers below 10,000 are grouped).
function L.counterText(value: any): string
    local n = if typeof(value) == "number" and value == value then math.max(0, math.floor(value + 0.5)) else 0
    local function short(v: number, suffix: string): string
        local text = string.format("%.1f", math.floor(v * 10) / 10)
        text = string.gsub(text, "%.0$", "")
        return text .. suffix
    end
    if n >= 1e9 then return short(n / 1e9, "B") end
    if n >= 1e6 then return short(n / 1e6, "M") end
    if n >= 1e4 then return short(n / 1e3, "K") end
    local digits = tostring(n)
    local out = string.reverse((string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")))
    if string.sub(out, 1, 1) == "," then out = string.sub(out, 2) end
    return out
end

-- Kid timer words (docs/72): "3 min left", "40 s left", never "2:59". Minutes round UP (2 min 59 s reads "3 min", like the mock).
function L.duration(seconds: number): string
    local total = math.max(0, math.ceil(seconds))
    if total < 60 then return total .. " s" end
    if total < 3600 then return math.ceil(total / 60) .. " min" end
    return math.ceil(total / 3600) .. " h"
end
function L.timeLeft(seconds: number): string return L.duration(seconds) .. " left" end

-- The banner words. id = workspace WeatherId ("clear" between events), name = WeatherName, secondsLeft to the end (event) or to the next one (clear).
function L.bannerWords(id: any, name: any, secondsLeft: number): (string, string)
    if id == nil or id == "clear" or id == "" then
        return "Sunny!", "Weather in " .. L.duration(secondsLeft)
    end
    local what = if type(name) == "string" and name ~= "" then name else tostring(id)
    return what .. " is here!", L.timeLeft(secondsLeft)
end

-- The Home tile shows one short word only when it is not a home picture: "GO" at home (start a run), the home picture in a run.
function L.homeWord(runState: any): string?
    if runState == "Active" then return nil end
    if runState == "Sanctuary" then return "GO" end
    return "..."
end

-- p = {W, H (canvas design px), touch, jump: Rect? (measured), tiles: number of visible right tiles, chomp: CHOMP shown, timers: potion rows (0-3)}
-- p.inset: Roblox's top bar height above the canvas (GuiService:GetGuiInset). v6 (ChatGPT round 2: "everything near the top is
-- 8-12 % h too low"): sizes and top positions are % of the WHOLE screen (canvas + top bar), like the reference mock; a top piece may
-- reach up into the top bar (negative canvas y), the bottom pieces keep their canvas-bottom anchor.
-- p.star: BD-1283 growth-star plate (Config.GrowthStarEnabled): Spec.sizePlateStar instead of Spec.sizePlate.
-- p.calm: BD-1385 (Config.HudCalmEnabled): the banner stays on the screen and the right tile column is centred vertically.
-- p.minTile: BD-1394 (Config.MenuManagerEnabled) the smallest right tile side in px (MenuManagerRules.readableTile); the column still shrinks to fit.
-- p.runHud: BD-1473 (Config.RunHudV3Enabled AND in a run) the run HUD v2: the stat stack (sizeCounter, crystals, eggs on dark plates; bottom-left
-- on a desktop, top-left under Roblox's buttons on touch), the catch hotbar (p.slots squares, default 5) with LEAP / CHOMP at its right end,
-- one column of small right squares, the top-centre strip / big banner / tip boxes, the test chip top-left. p.thumb: the measured thumbstick
-- ring (nil = L.thumbGuess); on touch the hotbar sits between it and the jump button.
function L.compute(p: {W: number, H: number, touch: boolean, jump: Rect?, tiles: number, chomp: boolean, timers: number?, inset: number?, star: boolean?, calm: boolean?, minTile: number?, runHud: boolean?, thumb: Rect?, slots: number?}): any
    local W, H, touch = p.W, p.H, p.touch
    local inset = p.inset or 0
    local Hs = H + inset -- the whole screen
    local u = L.unit(Hs)
    local S = L.Spec
    local m = S.margin * u -- left
    local mr = S.marginR * u -- right
    local my = S.marginY * u -- bottom
    local out: any = {W = W, H = H, unit = u, touch = touch, text = {}, inset = inset}
    local t = out.text
    t.bannerLine, t.bannerTimer = L.textSize(S.banner.line, H, touch), L.textSize(S.banner.timer, H, touch)
    local SP = if p.star then S.sizePlateStar else S.sizePlate
    t.sizeWord, t.hint = L.textSize(SP.word, H, touch), L.textSize(S.hint.cap, H, touch)
    t.leftWord, t.counter = L.textSize(S.left.word, H, touch), L.textSize(S.counter.cap, H, touch)
    t.timer, t.squareWord = L.textSize(S.timer.cap, H, touch), L.textSize(S.square.word, H, touch)
    t.toast, t.homeWord = L.textSize(S.toast.cap, H, touch), L.textSize(S.square.word, H, touch)

    -- top-centre: banner, SIZE plate, hint
    -- top-left corner (empty in the mock): one row of small chips (the playtest "Tell us!" button, then the owner's Admin button), 44 px tall
    local chipH, chipGap = L.MinTarget, 1.5 * u
    local chipY = S.marginY * u
    out.chips = {
        tellUs = {x = m, y = chipY, w = 100, h = chipH},
        admin = {x = m + 100 + chipGap, y = chipY, w = 88, h = chipH},
    }
    local bannerIcon = S.banner.icon * u
    local bannerH = math.max(S.banner.h * u, math.ceil((t.bannerLine + t.bannerTimer) * 0.9) + 2 * S.banner.pad * u) -- tight lines (0.9 x size)
    local chipsRight = out.chips.admin.x + out.chips.admin.w
    local bannerW = math.min(S.banner.w * u, W * S.banner.maxShare, W - 2 * (chipsRight + u))
    out.banner = {x = (W - bannerW) / 2, y = S.banner.top * u - inset, w = bannerW, h = bannerH, icon = bannerIcon}
    -- BD-1385 (calm HUD): on a desktop screen the banner never starts above the canvas top (the readout showed y -48 / -10 under the top bar); it keeps
    -- the bottom margin's gap from the top, as far as the SIZE plate under it can follow without entering the middle box (a small desktop canvas
    -- moves less). A touch canvas keeps the spec's spot: moving it down would push the SIZE plate into the middle box.
    local plateH = math.max(SP.h * u, lineH(t.sizeWord) + 4)
    if p.calm and not touch then
        local room = (S.middle.y0 * Hs - inset) - (out.banner.y + bannerH + SP.gap * u + plateH) - 1
        out.banner.y += math.max(0, math.min(S.marginY * u - out.banner.y, room))
    end
    local plateW = math.min(SP.w * u, W * (SP.maxShare or 0.4))
    if p.star then plateW = math.min(plateW, W - 2 * (chipsRight + u)) end -- the wider plate keeps clear of the Tell us / Admin chips
    out.sizePlate = {x = (W - plateW) / 2, y = out.banner.y + bannerH + SP.gap * u, w = plateW, h = plateH}
    -- left: SHOP and DINOS
    local leftH = math.max(S.left.h * u, S.left.minH)
    local leftIcon = math.min(S.left.icon * u, leftH - 6)
    local leftW = math.ceil(S.left.w * u)
    -- the word fits the fixed width: "DINOS" (5 capitals) between the icon and the right padding, never under the text floor
    local roomForWord = leftW - S.left.pad * u - leftIcon - u - S.left.pad * u
    -- 0.5 x TextSize per capital: measured on the mock ("DINOS" is 2.44 x its TextSize wide); L.CharW (0.62) is a safe box estimate only
    t.leftWord = math.max(math.min(t.leftWord, math.floor(roomForWord / (5 * 0.5))), if touch then L.PhoneFloor else L.MinText) -- the client refits it with TextService
    local leftGap = S.left.gap * u + 2 * math.max(3, math.floor(L.Stroke.button * u + 0.5)) -- clear gap + both outlines
    local leftY = S.left.top * Hs - inset
    out.left = {
        {x = m, y = leftY, w = leftW, h = leftH, icon = leftIcon},
        {x = m, y = leftY + leftH + leftGap, w = leftW, h = leftH, icon = leftIcon},
    }

    -- the first-run hint under the SIZE plate: never wider than the room between the word buttons (v3: SHOP sits higher now)
    local hintW = math.min(S.hint.w * u, W * 0.6, W - 2 * (m + leftW + u), W - 2 * (chipsRight + u)) -- v6: clear of the chip row too
    out.hint = {x = (W - hintW) / 2, y = out.sizePlate.y + plateH + S.hint.gap * u, w = hintW, h = lineH(t.hint)}
    if p.star then -- BD-1283: the GROWN! call-out (two lines: GROWN!, then the size word) sits UNDER the hint line, never on it
        t.grown, t.grownSize = math.floor(t.sizeWord * 1.8 + 0.5), math.floor(t.sizeWord * 1.15 + 0.5)
        local grownH = lineH(t.grown) + lineH(t.grownSize)
        out.grown = {x = (W - plateW) / 2, y = out.hint.y + out.hint.h + S.hint.gap * u, w = plateW, h = grownH}
    end

    -- Owner 2026-11-21 ("closer look to reference"): the Codes button (GiftsPanel) joins this row when it fits left of the banner;
    -- otherwise it is nil and GiftsPanel keeps its own clear-spot rule (CodesButtonSpot).
    local codes = {x = out.chips.admin.x + out.chips.admin.w + chipGap, y = chipY, w = 96, h = chipH}
    if codes.x + codes.w <= out.banner.x - u then out.chips.codes = codes end

    -- bottom-left: crystals over eggs
    local counterIcon = S.counter.icon * u
    local counterRow = math.max(counterIcon, lineH(t.counter))
    local counterW = math.ceil(counterIcon + 1.4 * u + S.counter.chars * L.CharW * t.counter)
    out.eggs = {x = m, y = H - my - counterRow, w = counterW, h = counterRow, icon = counterIcon}
    out.crystals = {x = m, y = out.eggs.y - S.counter.gap * u - counterRow, w = counterW, h = counterRow, icon = counterIcon}

    -- BD-1473 run HUD v2 (p.runHud): the stat stack. Each row is a dark see-through plate (icon + big outlined number), the rows tight
    -- together. Desktop: bottom-left, size over crystals (EGGS above them while you carry eggs). Touch: top-left under Roblox's buttons (under
    -- the Studio test chip), size, crystals, EGGS, so nothing sits under the thumbstick (BD-1447).
    local run2 = p.runHud == true
    local R2 = S.run
    if run2 then
        out.run2 = true
        t.counter = math.max(L.textSize(R2.cap, H, touch), math.floor(R2.row * u * R2.fill + 0.5)) -- the number fills the plate height
        t.slotName, t.strip, t.big, t.tip = L.textSize(R2.slotWord, H, touch), L.textSize(R2.strip.cap, H, touch), L.textSize(R2.big.cap, H, touch), L.textSize(R2.tip.cap, H, touch)
        t.squareWord = math.min(t.squareWord, L.textSize(R2.slotWord, H, touch))
        local chip = if touch then R2.chipTouch else R2.chip
        -- text: the Studio-only test words (never in a live game) are smaller on a phone; nil = the chip's own size
        out.testChip = {x = m, y = if touch then u else my, w = chip.w, h = chip.h, text = if touch then R2.chipTouch.text else nil} :: any
        local row = math.floor(math.max(R2.row * u, lineH(t.counter) + 4) + 0.5)
        local icon = math.floor(row * R2.icon + 0.5)
        local pad = math.floor(R2.pad * u + 0.5)
        local plateW = math.ceil(pad + icon + pad + R2.chars * L.CharW * t.counter + pad)
        local gapR = math.max(2, math.floor(R2.rowGap * u + 0.5))
        local function at(y: number): Rect return {x = m, y = y, w = plateW, h = row, icon = icon, pad = pad} :: any end
        if touch then
            local y0 = out.testChip.y + out.testChip.h + math.max(4, 1.5 * u) -- a clear gap under the chip
            out.sizeCounter, out.crystals, out.eggs = at(y0), at(y0 + row + gapR), at(y0 + 2 * (row + gapR))
        else
            local yb = H - R2.bottom * u - row
            out.crystals, out.sizeCounter, out.eggs = at(yb), at(yb - row - gapR), at(yb - 2 * (row + gapR))
        end
        if touch then
            local th = p.thumb or L.thumbGuess(W, H)
            local tp = R2.thumbPad * u
            out.thumbZone = {x = th.x - tp, y = th.y - tp, w = th.w + 2 * tp, h = th.h + 2 * tp}
        end
    end

    -- bottom-right: Roblox's jump button, the potion timers left of it
    local jump = p.jump or L.jumpGuess(W, H)
    -- BD-1385 (calm HUD): a desktop screen has no jump button, so the column is not pushed up by a guessed one (a zero-size spot in the corner)
    if p.calm and p.jump == nil and not touch then jump = {x = W, y = H, w = 0, h = 0} end
    out.jump = jump
    local timerIcon = S.timer.icon * u
    local timerRow = math.max(timerIcon, lineH(t.timer))
    local timerW = math.ceil(timerIcon + u + S.timer.chars * L.CharWLower * t.timer)
    local rows = math.clamp(p.timers or S.timer.rows, 0, S.timer.rows)
    local timersH = rows * timerRow + math.max(rows - 1, 0) * S.timer.gap * u
    -- BD-1394 (p.minTile, Config.MenuManagerEnabled): on a desktop canvas the right tiles are at least this side (an icon readable at 64 px; the
    -- unit is capped at DesignH, so the spec tile stays 73 px on a big screen). A touch canvas keeps the spec tile: five 85 px tiles do not fit a
    -- phone column and a second column would run into the banner. nil = the spec side.
    local specTile = math.max(S.tile.side * u, if touch then 0 else (p.minTile or 0))
    if run2 then -- BD-1473: one column of small icon buttons (Ride a Dino's paw button; LEAD: about 56 px on a desktop)
        specTile = math.max(S.run.tile * u, L.MinTarget)
        if not touch then specTile = math.min(specTile, S.run.tileMax) end
    end
    local timerRight = math.min(jump.x - u, W - mr - math.floor(specTile + 0.5) - S.timer.clear * u)
    out.timers = {x = timerRight - timerW, y = H - S.timer.bottom * u - timersH, w = timerW, h = timersH, row = timerRow, icon = timerIcon, gap = S.timer.gap * u}

    -- bottom-centre: LEAP and CHOMP squares, the toast lane above them
    local side = math.max(S.square.side * u, S.square.minSide)
    local squareW = math.max(S.square.w * u, math.ceil(5 * 0.66 * t.squareWord + 10)) -- "CHOMP" fits on one line at the text floor
    local gap = S.square.gap * u
    local count = if p.chomp then 2 else 1
    local rowW = count * squareW + (count - 1) * gap
    out.squares = {}
    for i = 1, count do
        table.insert(out.squares, {x = (W - rowW) / 2 + (i - 1) * (squareW + gap), y = H - my - side, w = squareW, h = side})
    end
    out.action = {x = (W - rowW) / 2, y = H - my - side, w = rowW, h = side}
    if run2 then
        -- BD-1473: the catch hotbar bottom-centre (Ride a Dino's hotbar): p.slots dark squares, then LEAP / CHOMP after a wider gap, one row.
        -- Desktop: centred on the screen. Touch: centred in the room between the thumbstick and the jump button, never under either.
        local n = p.slots or 5
        local slot = math.floor((if touch then R2.slotTouch else R2.slot) * u + 0.5)
        local sg = math.max(3, math.floor(R2.slotGap * u + 0.5))
        local ag = sg -- BD-1486 (BD-1489 gate R4: one row, equal gaps): LEAP / CHOMP follow the slots at the slot gap (was R2.actionGap)
        local wordW = math.ceil(5 * L.CharW * t.squareWord + 8) -- "CHOMP" fits on one line
        local aw = math.max(slot, wordW)
        local total = n * slot + (n - 1) * sg + ag + count * aw + (count - 1) * sg
        local left, right = 0, W
        if touch then
            if out.thumbZone then left = out.thumbZone.x + out.thumbZone.w + u end
            right = jump.x - u
        end
        while total > right - left and slot > L.MinTarget do -- a narrow room: smaller slots first (never under the 44 px tap target)
            slot -= 1
            aw = math.max(slot, wordW)
            total = n * slot + (n - 1) * sg + ag + count * aw + (count - 1) * sg
        end
        local x = math.clamp((W - total) / 2, left, math.max(left, right - total))
        local y = H - R2.bottom * u - slot
        out.hotbar = {}
        for i = 1, n do table.insert(out.hotbar, {x = x + (i - 1) * (slot + sg), y = y, w = slot, h = slot}) end
        out.squares = {}
        local ax = x + n * slot + (n - 1) * sg + ag
        for i = 1, count do table.insert(out.squares, {x = ax + (i - 1) * (aw + sg), y = y, w = aw, h = slot}) end
        out.action = {x = x, y = y, w = total, h = slot}
        -- the potion timers leave the row (a phone's row reaches the jump button): they sit right above it
        if out.timers.h > 0 and L.overlaps(out.timers, {x = 0, y = y, w = W, h = slot}) and L.overlaps(out.timers, {x = x, y = 0, w = total, h = H}) then
            out.timers.y = y - u - out.timers.h
        end
        -- the top-centre messages (transient): the biome strip, the big angled banner under it, the tip line under the strip
        local stackRight = out.crystals.x + out.crystals.w + u
        local sw = math.min(W * R2.strip.share, if touch then W - 2 * stackRight else W)
        local sh = math.floor(math.max(R2.strip.h * u, lineH(t.strip) + 6) + 0.5)
        local stripTop = math.max(u, R2.strip.top * Hs - inset, if touch then out.testChip.y + out.testChip.h + u else 0)
        out.strip = {x = (W - sw) / 2, y = stripTop, w = sw, h = sh, icon = math.floor(math.min(R2.strip.icon * u, sh - 4) + 0.5)}
        out.tip = {x = out.strip.x, y = out.strip.y + sh + u, w = sw, h = lineH(t.tip)}
        local bw = math.min(R2.big.w * u, W * R2.big.share)
        local bh = math.floor(math.max(R2.big.h * u, lineH(t.big) + 8) + 0.5)
        out.big = {x = (W - bw) / 2, y = math.max(out.tip.y + out.tip.h + u, R2.big.y * Hs - inset), w = bw, h = bh}
    end
    -- as wide as the gap between the counters and the timers allows (a toast never covers either)
    local laneHalf = math.min(out.timers.x - u - W / 2, W / 2 - (out.crystals.x + out.crystals.w) - u)
    local laneW = math.min(S.toast.w * u, W * S.toast.share, 2 * laneHalf)
    local laneLine = lineH(t.toast) + math.floor(u)
    local laneH = S.toast.lines * laneLine
    out.lane = {x = (W - laneW) / 2, y = out.action.y - S.toast.gap * u - laneH, w = laneW, h = laneH, line = laneLine}

    -- right: the square tiles, top down; a second column (to the left) only when one does not fit above the jump button
    local tile = math.max(specTile, L.MinTarget)
    local stroke = math.max(3, math.floor(L.Stroke.button * u + 0.5))
    -- v4: the outline is drawn OUTSIDE each frame, so the clear gap between two tiles is gap + 2 outlines (mock: 1.6 % h clear)
    local tileGap = S.tile.gap * u + 2 * stroke
    local colX = W - mr - tile
    local columnHitsJump = colX < jump.x + jump.w and jump.x < colX + tile
    local bottom = if columnHitsJump then jump.y - u else H - my
    -- v6: the potion timers sit left of the jump button; when the (bigger) column would reach them, it stops above them too
    local colW = math.floor(tile * S.tile.aspect + 0.5)
    local colLeft = W - mr - colW
    if out.timers.h > 0 and out.timers.x < colLeft + colW and colLeft < out.timers.x + out.timers.w then
        bottom = math.min(bottom, out.timers.y - u)
    end
    local top = math.max(my - inset, S.tile.top * Hs - inset)
    local need = p.tiles * tile + math.max(p.tiles - 1, 0) * tileGap
    if top + need > bottom then top = my end
    -- v3: shrink the tiles (to 12 % h, never under 44 px) before a second column is ever used
    if p.tiles > 0 and top + need > bottom then
        local fit = math.floor((bottom - top - math.max(p.tiles - 1, 0) * tileGap) / p.tiles)
        if fit >= math.max(9.5 * u, L.MinTarget) then -- v6: 9.5 lets five tiles (GO included) stay in one column above the timers
            tile = fit
            colX = W - mr - tile
        end
    end
    local tileW = math.floor(tile * S.tile.aspect + 0.5) -- the mock's tiles are a little wider than tall (15.3 x 13.7 % h)
    colX = W - mr - tileW
    local perColumn = math.max(1, math.floor((bottom - top + tileGap) / (tile + tileGap)))
    -- BD-1385 (calm HUD, owner 2026-12-10 "the right 3 buttons should be centered"): one column = centred on the right edge, but never over the
    -- jump button or the potion timers (bottom) and never above the canvas top
    if p.calm and p.tiles > 0 and p.tiles <= perColumn then
        local used = p.tiles * tile + (p.tiles - 1) * tileGap
        top = math.max(my - inset, math.min((H - used) / 2, bottom - used))
    end
    out.tiles = {}
    for i = 1, p.tiles do
        local column = (i - 1) // perColumn
        local row = (i - 1) % perColumn
        table.insert(out.tiles, {x = colX - column * (tileW + tileGap), y = top + row * (tile + tileGap), w = tileW, h = tile})
    end
    out.tileSide = tile
    out.buttonStroke = math.max(3, math.floor(L.Stroke.button * u + 0.5))

    -- the Studio-only "Test game: not saved" chip (HudCohesion) goes to the empty top-left corner
    -- Studio only: between the counters and LEAP, on the bottom line (no player ever sees it)
    if not run2 then out.testChip = {x = out.crystals.x + out.crystals.w + u, y = H - my - 28, w = 176, h = 28} end -- BD-1473: top-left in a run

    out.middle = {x = S.middle.x0 * W, y = S.middle.y0 * Hs - inset, w = (S.middle.x1 - S.middle.x0) * W, h = (S.middle.y1 - S.middle.y0) * Hs}
    return out
end

-- BD-1473: the words of a top-centre message fit its box: the TextSize that keeps a line of textW (measured at `size`) inside `room`,
-- never under the text floor (the caller then lets the box grow to the words).
function L.fitText(lay: any, size: number, textW: number, room: number): number
    local floor = if lay.touch then L.PhoneFloor else L.MinText
    if textW <= room or textW <= 0 then return size end
    return math.max(floor, math.floor(size * room / textW))
end

-- Every persistent HUD piece with a name (the middle box must stay clear of all of them, and none may touch another).
function L.persistent(layout: any): {{name: string, rect: Rect}}
    local list = {
        {name = "banner", rect = layout.banner}, {name = "sizePlate", rect = layout.sizePlate},
        {name = "shop", rect = layout.left[1]}, {name = "dinos", rect = layout.left[2]},
        {name = "crystals", rect = layout.crystals}, {name = "eggs", rect = layout.eggs},
        {name = "jump", rect = layout.jump},
        {name = "tellUs", rect = layout.chips.tellUs}, {name = "admin", rect = layout.chips.admin},
    }
    if layout.chips.codes then table.insert(list, {name = "codes", rect = layout.chips.codes}) end
    if layout.timers.h > 0 then table.insert(list, {name = "timers", rect = layout.timers}) end
    for i, r in layout.squares do table.insert(list, {name = "square" .. i, rect = r}) end
    for i, r in layout.tiles do table.insert(list, {name = "tile" .. i, rect = r}) end
    return list
end

-- BD-1473: what a run shows with the run HUD v2 (no banner, no SIZE plate, no hint, no card, no DINOS chip; the Tell us chip hides in a run,
-- Admin is off in the playtest). EGGS is listed: its row is reserved even while it is hidden.
function L.runPieces(layout: any): {{name: string, rect: Rect}}
    local list = {
        {name = "sizeCounter", rect = layout.sizeCounter}, {name = "crystals", rect = layout.crystals}, {name = "eggs", rect = layout.eggs},
        {name = "jump", rect = layout.jump}, {name = "testChip", rect = layout.testChip},
    }
    if layout.timers.h > 0 then table.insert(list, {name = "timers", rect = layout.timers}) end
    if layout.thumbZone then table.insert(list, {name = "thumbstick", rect = layout.thumbZone}) end
    for i, r in layout.hotbar or {} do table.insert(list, {name = "slot" .. i, rect = r}) end
    for i, r in layout.squares do table.insert(list, {name = "square" .. i, rect = r}) end
    for i, r in layout.tiles do table.insert(list, {name = "tile" .. i, rect = r}) end
    return list
end

-- Sneak: a separate touch action, preferably over Jump, with an 8 px gap and
-- no overlap with the actual run HUD, reserved middle or the transient messages.
function L.sneakPosition(layout: any): Rect?
    if not layout.touch then return nil end
    local W,H,jump = layout.W,layout.H,layout.jump
    local w,h,gap = 84,48,8
    local blockers = if layout.run2 then L.runPieces(layout) else L.persistent(layout)
    for _, name in {"lane","middle","strip","tip","big","hint"} do
        if layout[name] then table.insert(blockers,{name=name,rect=layout[name]}) end
    end
    local function fit(x:number,y:number): Rect?
        local r = {x=math.floor(x),y=math.floor(y),w=w,h=h}
        if r.x < W*0.67 or r.x+w > W-gap or r.y < gap or r.y+h > H-gap then return nil end
        local padded = {x=r.x-gap,y=r.y-gap,w=w+2*gap,h=h+2*gap}
        for _, piece in blockers do
            if piece.rect and piece.rect.w > 0 and piece.rect.h > 0 and L.overlaps(padded,piece.rect) then return nil end
        end
        return r
    end
    local best = fit(math.clamp(jump.x+(jump.w-w)/2,0,math.max(0,W-w-gap)),jump.y-h-gap)
    if best then return best end
    best = fit(jump.x-w-gap,jump.y+(jump.h-h)/2)
    if best then return best end
    -- Narrow phones: find the nearest free right-side slot instead of covering another action.
    local distance = math.huge
    for y=gap,H-h-gap,4 do
        for x=math.ceil(W*0.67),W-w-gap,4 do
            local r=fit(x,y)
            if r then
                local d=(x+w/2-jump.x-jump.w/2)^2+(y+h/2-jump.y-jump.h/2)^2
                if d<distance then best,distance=r,d end
            end
        end
    end
    return best
end

-- BD-1473: problems of a run HUD v2 layout (empty = fine): two run pieces touch (the thumbstick and the jump button are Roblox's, they may sit
-- anywhere apart from each other), one is off the canvas (y < 0 = under Roblox's top-left buttons), the toast lane covers a piece, a
-- top-centre message covers a stat row or a tile, on touch the hotbar row leaves the room between the thumbstick and the jump button, a
-- right square or a hotbar slot is under 44 px on touch, a text is under the floor.
function L.runProblems(layout: any): {string}
    local out = {}
    if not layout.run2 then return {"no run HUD in this layout"} end
    if layout.card or layout.dinos then table.insert(out, "the BD-1467 card or DINOS chip is back") end
    local items = L.runPieces(layout)
    local W, H = layout.W, layout.H
    local roblox = {jump = true, thumbstick = true}
    for i, a in items do
        local r = a.rect
        if not roblox[a.name] and (r.x < -0.5 or r.y < -0.5 or r.x + r.w > W + 0.5 or r.y + r.h > H + 0.5) then table.insert(out, a.name .. " is off the canvas") end
        for j = i + 1, #items do
            local b = items[j]
            if not (roblox[a.name] and roblox[b.name]) and L.overlaps(r, b.rect) then table.insert(out, a.name .. " overlaps " .. b.name) end
        end
        if not roblox[a.name] and L.overlaps(r, layout.lane) then table.insert(out, "the toast lane covers " .. a.name) end
        if not roblox[a.name] and a.name ~= "testChip" then
            for _, msg in {"strip", "tip", "big"} do
                if L.overlaps(r, layout[msg]) then table.insert(out, "the " .. msg .. " covers " .. a.name) end
            end
        end
    end
    for _, msg in {"strip", "tip", "big"} do
        local r = layout[msg]
        if r.x < -0.5 or r.y < -0.5 or r.x + r.w > W + 0.5 then table.insert(out, "the " .. msg .. " is off the canvas") end
    end
    if layout.touch then
        local row = layout.action
        if layout.thumbZone and row.x < layout.thumbZone.x + layout.thumbZone.w then table.insert(out, "the hotbar reaches the thumbstick") end
        if row.x + row.w > layout.jump.x then table.insert(out, "the hotbar reaches the jump button") end
        for i, r in layout.tiles do if r.w < L.MinTarget then table.insert(out, "tile " .. i .. " is under 44 px") end end
        for i, r in layout.hotbar do if r.w < L.MinTarget then table.insert(out, "slot " .. i .. " is under 44 px") end end
    end
    local floor = if layout.touch then L.PhoneFloor else L.MinText
    for _, name in {"counter", "slotName", "strip", "big", "tip", "squareWord"} do
        local size = layout.text[name]
        if size < floor then table.insert(out, "text " .. name .. " is " .. size .. " (< " .. floor .. ")") end
    end
    return out
end

-- Problems of a layout (empty = fine): two persistent pieces touch, one sits in the middle box or off the canvas, a lane touches a piece,
-- a tap target is under 44 px or a text size is under the floor.
function L.problems(layout: any): {string}
    local out = {}
    local items = L.persistent(layout)
    local W, H = layout.W, layout.H
    for i, a in items do
        local r = a.rect
        if a.name ~= "jump" and (r.x < -0.5 or r.y < -(layout.inset or 0) - 0.5 or r.x + r.w > W + 0.5 or r.y + r.h > H + 0.5) then table.insert(out, a.name .. " is off the canvas") end
        if L.overlaps(r, layout.middle) then table.insert(out, a.name .. " is in the middle box") end
        for j = i + 1, #items do
            if L.overlaps(r, items[j].rect) then table.insert(out, a.name .. " overlaps " .. items[j].name) end
        end
        if L.overlaps(r, layout.lane) then table.insert(out, "the toast lane covers " .. a.name) end
        if a.name ~= "sizePlate" and L.overlaps(r, layout.hint) then table.insert(out, "the goal hint covers " .. a.name) end
        if layout.grown and L.overlaps(r, layout.grown) then table.insert(out, "the GROWN! call-out covers " .. a.name) end
    end
    if layout.grown and (L.overlaps(layout.grown, layout.hint) or L.overlaps(layout.grown, layout.lane)) then table.insert(out, "the GROWN! call-out touches the hint or the toast lane") end
    for _, r in layout.squares do if r.w < L.MinTarget or r.h < L.MinTarget then table.insert(out, "a square is under 44 px") end end
    for _, r in layout.tiles do if r.w < L.MinTarget then table.insert(out, "a tile is under 44 px") end end
    for _, r in layout.left do if r.h < L.MinTarget then table.insert(out, "a word button is under 44 px") end end
    local floor = if layout.touch then L.PhoneFloor else L.MinText
    for name, size in layout.text do if size < floor then table.insert(out, "text " .. name .. " is " .. size .. " (< " .. floor .. ")") end end
    if layout.text.counter < layout.text.timer then table.insert(out, "counters must be bigger than timer words") end
    return out
end

return L
