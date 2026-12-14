--!strict
-- BD-1534 (owner 2026-12-14, shop test v2 "scrollable instead of buttons"): the pure numbers behind the Dino Index as ONE scroll through every
-- biome (client/DinoIndexZones, Config.IndexScrollEnabled on top of Config.IndexZonesEnabled). No requires, no Instances, no services: the
-- screen passes the zones' card counts and the scroll frame's size; this module places the sections (a biome header + its 4-column grid),
-- sorts a biome's dinos by rarity, finds the biome in view (the side panels follow it) and works out where a zone button scrolls to.
-- Rewards stay the server's: they come from Shared/IndexZones (half 100, all 250 crystals, the IndexZoneAction claim); nothing is invented here.
-- Exercised by tools/verify_index_scroll.py.
local M = {}

M.Cols = 4 -- cards per row in the scroll (the one-zone grid is 4 x 2)
M.LineShare = 0.33 -- the biome whose section crosses this share of the view from its top is the one "in view"
M.EndSlack = 2 -- px: this close to the end of the scroll the LAST biome is in view (its section may be shorter than the view)

export type Geo = {width: number, cols: number, gap: number, cardH: number, headH: number, sectionGap: number, pad: number}
export type Section = {index: number, top: number, headH: number, gridTop: number, rows: number, height: number, count: number}

-- The geometry for a scroll of this width. cardH comes from the window layout (the card the one-zone grid draws); the card width follows the
-- width so the columns fill it exactly (floor: never one px past the right edge).
function M.geo(width: number, cardH: number, gap: number, headH: number): Geo
    return {width = math.max(1, width), cols = M.Cols, gap = math.max(0, gap), cardH = math.max(1, cardH), headH = math.max(1, headH),
        sectionGap = math.max(4, gap * 2), pad = math.max(4, gap)}
end

function M.cardW(geo: Geo): number
    return math.max(1, math.floor((geo.width - (geo.cols - 1) * geo.gap) / geo.cols))
end

-- counts: how many cards each biome shows, in the zones' order. Returns the sections (tops in canvas px) and the canvas height.
function M.sections(counts: {number}, geo: Geo): ({Section}, number)
    local list: {Section} = {}
    local y = 0
    for i, count in counts do
        local rows = math.max(1, math.ceil(math.max(0, count) / geo.cols))
        local gridTop = y + geo.headH + geo.gap
        local height = geo.headH + geo.gap + rows * geo.cardH + (rows - 1) * geo.gap
        table.insert(list, {index = i, top = y, headH = geo.headH, gridTop = gridTop, rows = rows, height = height, count = count})
        y += height + geo.sectionGap
    end
    return list, math.max(0, y - geo.sectionGap) + geo.pad
end

-- The nth card (1-based) of a section: its rect inside the scroll's canvas.
function M.cardRect(section: Section, geo: Geo, n: number): {x: number, y: number, w: number, h: number}
    local w = M.cardW(geo)
    local col, row = (n - 1) % geo.cols, math.floor((n - 1) / geo.cols)
    return {x = col * (w + geo.gap), y = section.gridTop + row * (geo.cardH + geo.gap), w = w, h = geo.cardH}
end

-- A biome's dinos sorted by rarity (Common first), then by name; the rest of the order is kept (a stable result for equal pairs).
function M.order(ids: {string}, tier: (string) -> number, name: (string) -> string): {string}
    local list = table.clone(ids)
    local rank: {[string]: number} = {}
    for i, id in list do rank[id] = i end
    table.sort(list, function(a: string, b: string): boolean
        local ta, tb = tier(a), tier(b)
        if ta ~= tb then return ta < tb end
        local na, nb = name(a), name(b)
        if na ~= nb then return na < nb end
        return rank[a] < rank[b]
    end)
    return list
end

-- The biome in view: the last section whose top has passed the line at LineShare of the view; at the very end of the scroll the last one.
function M.inView(sections: {Section}, canvasY: number, viewH: number, canvasH: number): number
    if #sections == 0 then return 1 end
    if canvasH <= viewH then return 1 end
    if canvasY >= canvasH - viewH - M.EndSlack then return #sections end
    local line = canvasY + viewH * M.LineShare
    local pick = 1
    for i, s in sections do
        if s.top <= line then pick = i end
    end
    return pick
end

-- Where a zone button scrolls to: the section's top, never past the end of the canvas.
function M.scrollTarget(section: Section, canvasH: number, viewH: number): number
    return math.clamp(section.top, 0, math.max(0, canvasH - viewH))
end

-- The scroll rect inside the one-zone layout: the 4 x 2 grid's box (lay.cards: eight rects, row by row).
function M.scrollRect(cards: {{x: number, y: number, w: number, h: number}}): {x: number, y: number, w: number, h: number}?
    local first, last = cards[1], cards[#cards]
    if first == nil or last == nil or #cards < M.Cols then return nil end
    local right = cards[M.Cols]
    return {x = first.x, y = first.y, w = right.x + right.w - first.x, h = last.y + last.h - first.y}
end

-- The words on a section's header: "Meadow  4/6".
function M.headWords(name: string, found: number, total: number): string
    return name .. "  " .. tostring(found) .. "/" .. tostring(total)
end

return M
