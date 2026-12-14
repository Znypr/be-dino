--!strict
-- BD-1531 (owner 2026-12-14, "shop test v2" brought into the game behind Config.ShopV2Enabled): the DATA and the GEOMETRY of the shop v2
-- window, pure (no Instance, no require, no clock), run offline by tools/verify_shop_v2.py. client/ShopV2Window draws it with the shop menu
-- kit (KitWindow / KitArt / KitButton). BD-1535 (amplifiers: the real server bonuses) READS Bundles and perkFor from here later; keep this
-- module data plus pure functions.
--
-- PAID RULE (owner): every Robux item shows its price and says "Soon!" when tapped. Nothing here, and nothing in client/ShopV2*, can buy
-- anything or open a purchase prompt (the paid line stays off: Config.CrystalPacksEnabled / PaidRandomItemsEnabled false). The Fire and
-- Electric perk numbers are PROVISIONAL (owner 2026-12-13 shop test v2: +10 growth, +15 speed, +20 food); BD-1535 tunes and enforces them.
local M = {}

M.SoonWord = "Soon!" -- the answer to every tap on a Robux price, a gift or "Try it"
M.GiftWord = "Gift"
M.TryWord = "Try it!"
M.MinText = 14 -- docs/114 s4.4: never under 14 px (the part names and perks sit on small tiles)

-- the section titles in the mock's colours (r, g, b)
M.Sections = {"featured", "bundles", "crystals", "growth"}
M.SectionWords = {featured = "Featured", bundles = "Bundles", crystals = "Crystals", growth = "Growth"}
M.SectionColours = {featured = {255, 210, 60}, bundles = {255, 138, 61}, crystals = {43, 212, 255}, growth = {141, 237, 25}}
M.PerkColour = {182, 255, 74} -- the green perk line on a part tile
M.PerkWords = {growth = "Growth", speed = "Speed", food = "Food"}

-- The bundles. art = the fx art key in the slot names v3_fxprev2_<art>_<part> and v3_fxprev2_<art>_hero; bg = the background slot behind
-- the card; card = the kit rarity card colour under it. perk = {kind, percent} PROVISIONAL.
M.Bundles = {
    {id = "fire", name = "Fire Pack", line = "Glow and grow!", art = "fire", bg = "v3_bgs_bg_red", card = "Mythic", robux = 399, parts = {
        {id = "effect", word = "Effect", perk = {kind = "growth", percent = 10}},
        {id = "trail", word = "Trail", perk = {kind = "speed", percent = 15}},
        {id = "steps", word = "Footsteps", perk = {kind = "food", percent = 20}},
        {id = "finisher", word = "Finisher"},
        {id = "teleport", word = "Teleport"},
    }},
    {id = "electric", name = "Electric Pack", line = "Glow and grow!", art = "elec", bg = "v3_bgs_bg_cyan", card = "Rare", robux = 399, parts = {
        {id = "effect", word = "Effect", perk = {kind = "growth", percent = 10}},
        {id = "trail", word = "Trail", perk = {kind = "speed", percent = 15}},
        {id = "steps", word = "Footsteps", perk = {kind = "food", percent = 20}},
        {id = "finisher", word = "Finisher"},
        {id = "teleport", word = "Teleport"},
    }},
}

-- The crystal packs (Robux price, shown only) and the growth packs. slot = the picture; bg = the tile background; card = the kit card colour.
M.CrystalPacks = {
    {id = "crystals1", amount = 500, robux = 49, slot = "v3_crys_pack1"},
    {id = "crystals2", amount = 2000, robux = 179, slot = "v3_crys_pack2"},
    {id = "crystals3", amount = 6000, robux = 499, slot = "v3_crys_pack3"},
    {id = "crystals4", amount = 15000, robux = 1199, slot = "v3_crys_pack4"},
}
M.CrystalBg, M.CrystalCard = "v3_bgs_bg_cyan_sq", "Rare"
M.GrowthPacks = {
    {id = "growth1", amount = 1000000, robux = 49, slot = "v3_grow_gpack1"},
    {id = "growth2", amount = 5000000, robux = 179, slot = "v3_grow_gpack2"},
    {id = "growth3", amount = 25000000, robux = 499, slot = "v3_grow_gpack3"},
    {id = "growth4", amount = 100000000, robux = 1199, slot = "v3_grow_gpack4"},
}
M.GrowthBg, M.GrowthCard = "v3_bgs_bg_green_sq", "Uncommon"

M.GiftSlot = "v3_hd2_gift"
M.EggWord, M.EggLine = "Random Egg", "A surprise dino!"

-- BD-1535 reads this: the perks of a bundle, {kind, percent} per part that has one.
function M.perkFor(bundleId: string): {{part: string, kind: string, percent: number}}
    local out = {}
    for _, b in M.Bundles do
        if b.id == bundleId then
            for _, p in b.parts do
                if p.perk then table.insert(out, {part = p.id, kind = p.perk.kind, percent = p.perk.percent}) end
            end
        end
    end
    return out
end

-- The picture slot of a bundle part (the tile) and of its hero (the big picture).
function M.partSlot(bundle: any, partId: string): string return "v3_fxprev2_" .. bundle.art .. "_" .. partId end
function M.heroSlot(bundle: any): string return "v3_fxprev2_" .. bundle.art .. "_hero" end

-- The two perk lines of a tile ("+10%" over "Growth"), or nil for a look-only part.
function M.perkLines(part: any): (string?, string?)
    if not part.perk then return nil, nil end
    return "+" .. tostring(part.perk.percent) .. "%", M.PerkWords[part.perk.kind] or part.perk.kind
end

-- 1000000 -> "1M", 25000000 -> "25M", 500 -> "500"; 2000 -> "2,000" (crystals are whole numbers with commas).
function M.growthWord(n: number): string
    if n >= 1000000 and n % 1000000 == 0 then return tostring(n // 1000000) .. "M" end
    return M.grouped(n)
end
function M.grouped(n: number): string
    local out = tostring(math.max(0, math.floor(n)))
    while true do
        local nxt, k = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
        out = nxt
        if k == 0 then break end
    end
    return out
end
function M.crystalName(pack: any): string return M.grouped(pack.amount) .. " Crystals" end
function M.growthName(pack: any): string return "+" .. M.growthWord(pack.amount) .. " Growth" end
function M.priceWord(robux: number): string return M.grouped(robux) .. " Robux" end

-- What a tap does. Every Robux price, gift and "Try it!" answers Soon (a toast); nothing is bought. Only the featured egg goes on to the
-- game's own crystal purchase screen (the same path the Eggs page uses).
function M.tap(kind: string): string
    if kind == "egg" then return "egg" end
    return "soon"
end

-- Estimated width of a FredokaOne word (0.56 em per character, as SaeFrameRules.textWidth).
function M.textWidth(text: string, size: number): number return math.ceil(#text * 0.56 * size) end
function M.fit(text: string, width: number, max: number, min: number?): number
    local floor = min or M.MinText
    local size = max
    while size > floor and M.textWidth(text, size) > width do size -= 1 end
    return size
end

-- The window of the shop v2: the kit window (SaeFrameRules.layout) made wider so two bundle cards sit side by side (the approved mock is
-- 1.9 x as wide as it is high), never wider than the screen with the tab rail beside it. lay = SaeFrameRules.layout(...); w = the screen width.
-- The ONE scroll area is lay.cards[1] (under the header, inside the body); the window keeps its position and the rail follows its right edge.
M.WideAspect = 1.9
function M.widen(lay: any, w: number): any
    local win = lay.window
    local oldRight = win.x + win.w
    local railRoom = lay.rail.colW + 2 * math.max(6, math.floor(w * 0.0125)) + 4
    local want = math.floor(win.h * M.WideAspect + 0.5)
    local newW = math.max(win.w, math.min(want, w - 16 - railRoom))
    local newX = math.max(8, math.floor((w - newW) / 2))
    if newX + newW + railRoom > w then newX = math.max(8, w - railRoom - newW) end
    local shift = (newX + newW) - oldRight
    win.x, win.w = newX, newW
    lay.rail.x += shift
    for _, s in lay.rail.slots do s.x += shift end
    local c = lay.cards[1]
    local side = c.x
    lay.cards = {{x = side, y = c.y, w = newW - 2 * side, h = c.h}}
    return lay
end

-- ---------------------------------------------------------------------------------------------------------------------------------
-- The scroll content at width w (px of the scroll frame, the bar room already taken off). Everything is a rect {x, y, w, h} in the scroll
-- canvas. Side by side bundles from 900 px; narrower the two cards stack so the five part tiles keep their 14 px names.
M.Pad, M.Gap, M.TitleH, M.SectionGap, M.ButtonH = 12, 14, 36, 18, 48
M.StackBelow = 900 -- "Footsteps" at 14 px is 71 px wide: it needs a 75 px tile, which two cards side by side give from 900

export type Rect = {x: number, y: number, w: number, h: number}
export type Plan = {
    sections: {[string]: number}, canvasH: number,
    titles: {[string]: Rect},
    featured: {card: Rect, art: Rect, name: Rect, line: Rect, button: Rect},
    bundles: {{card: Rect, hero: Rect, name: Rect, line: Rect, tiles: {Rect}, try: Rect, gift: Rect, price: Rect}},
    crystals: {{card: Rect, name: Rect, art: Rect, gift: Rect, price: Rect}},
    growth: {{card: Rect, name: Rect, art: Rect, gift: Rect, price: Rect}},
}

-- The price words of a Robux button that is `width` px wide: "1,199 Robux" when it fits at the 19 px floor, else "R$ 1,199", else "1,199".
function M.priceText(robux: number, width: number): string
    local full = M.priceWord(robux)
    local room = width - 16
    if M.textWidth(full, 19) <= room then return full end
    local short = "R$ " .. M.grouped(robux)
    if M.textWidth(short, 19) <= room then return short end
    return M.grouped(robux)
end

M.FourWide = 900 -- the pack rows are four tiles wide from this scroll width, else two by two
local function packRow(w: number, y: number, count: number): ({{card: Rect, name: Rect, art: Rect, gift: Rect, price: Rect}}, number)
    local gap, pad = M.Gap, M.Pad
    local perRow = if w >= M.FourWide then count else math.ceil(count / 2)
    local tw = math.floor((w - (perRow - 1) * gap) / perRow)
    local th = math.max(200, math.floor(tw * 1.12))
    local out = {}
    for i = 1, count do
        local x = ((i - 1) % perRow) * (tw + gap)
        local ty = y + ((i - 1) // perRow) * (th + gap)
        local btnY = th - pad - M.ButtonH
        local giftW = 56
        table.insert(out, {
            card = {x = x, y = ty, w = tw, h = th},
            name = {x = pad // 2, y = pad, w = tw - pad, h = 30},
            art = {x = pad, y = pad + 32, w = tw - 2 * pad, h = btnY - 6 - (pad + 32)},
            gift = {x = pad, y = btnY, w = giftW, h = M.ButtonH},
            price = {x = pad + giftW + 6, y = btnY, w = tw - 2 * pad - giftW - 6, h = M.ButtonH},
        })
    end
    return out, ((count + perRow - 1) // perRow) * (th + gap) - gap
end

function M.plan(w: number): Plan
    w = math.max(320, math.floor(w))
    local pad, gap, tH, sg = M.Pad, M.Gap, M.TitleH, M.SectionGap
    local y = 0
    local sections: {[string]: number} = {}
    local titles: {[string]: Rect} = {}
    local function title(name: string)
        sections[name] = y
        titles[name] = {x = 0, y = y, w = w, h = tH}
        y += tH + math.floor(gap / 2)
    end
    -- featured egg: one wide card, the egg at the left, the words, the button at the right
    title("featured")
    local fh = 150
    local featured = {
        card = {x = 0, y = y, w = w, h = fh},
        art = {x = pad, y = pad, w = fh - 2 * pad, h = fh - 2 * pad},
        name = {x = fh, y = pad + 4, w = w - fh - pad - 4, h = 44},
        line = {x = fh, y = pad + 52, w = w - fh - pad - 4, h = 26},
        button = {x = fh, y = fh - pad - M.ButtonH, w = math.min(280, w - fh - pad - 4), h = M.ButtonH},
    }
    y += fh + sg
    -- bundles: two cards (side by side, or stacked on a narrow window)
    title("bundles")
    local stacked = w < M.StackBelow
    local cardW = if stacked then w else math.floor((w - gap) / 2)
    local tg = 6
    local tile = math.floor((cardW - 2 * pad - 4 * tg) / 5)
    local tileH = math.floor(tile * 1.3)
    local hero = math.max(96, math.min(170, math.floor(cardW * 0.36)))
    local cardH = pad + hero + 8 + tileH + 10 + M.ButtonH + pad
    local bundles = {}
    for i = 1, #M.Bundles do
        local cx = if stacked then 0 else (i - 1) * (cardW + gap)
        local cy = if stacked then y + (i - 1) * (cardH + gap) else y
        local tiles = {}
        local rowW = 5 * tile + 4 * tg
        local rx = pad + math.floor((cardW - 2 * pad - rowW) / 2)
        for k = 1, 5 do table.insert(tiles, {x = rx + (k - 1) * (tile + tg), y = pad + hero + 8, w = tile, h = tileH}) end
        local btnY = cardH - pad - M.ButtonH
        local giftW = 56
        local priceW = math.floor(cardW * 0.38)
        table.insert(bundles, {
            card = {x = cx, y = cy, w = cardW, h = cardH},
            hero = {x = pad, y = pad, w = hero, h = hero},
            name = {x = pad + hero + 8, y = pad + 14, w = cardW - hero - 2 * pad - 8, h = 44},
            line = {x = pad + hero + 8, y = pad + 62, w = cardW - hero - 2 * pad - 8, h = 26},
            tiles = tiles,
            try = {x = pad, y = btnY, w = cardW - 2 * pad - giftW - priceW - 12, h = M.ButtonH},
            gift = {x = cardW - pad - priceW - 6 - giftW, y = btnY, w = giftW, h = M.ButtonH},
            price = {x = cardW - pad - priceW, y = btnY, w = priceW, h = M.ButtonH},
        })
    end
    y += (if stacked then 2 * cardH + gap else cardH) + sg
    title("crystals")
    local crystals, ch = packRow(w, y, #M.CrystalPacks)
    y += ch + sg
    title("growth")
    local growth, gh = packRow(w, y, #M.GrowthPacks)
    y += gh + sg
    return {sections = sections, canvasH = y, titles = titles, featured = featured, bundles = bundles, crystals = crystals, growth = growth}
end

-- Where the scroll goes when the shop opens on a section (the HUD "+" opens Crystals): a little above the section title, never past the end.
function M.scrollTarget(plan: Plan, section: string?, viewH: number): number
    if not section or plan.sections[section] == nil then return 0 end
    return math.max(0, math.min(plan.sections[section] - 8, plan.canvasH - viewH))
end

return M
