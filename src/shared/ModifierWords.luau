--!strict
-- BD-1532 (Config.CardsV2Enabled; OWNER 2026-12-13/14, the shop test v2 mock): the pure rules of the dino CARD (client/DinoCard draws it).
-- No Instances and no Color3 here (plain {r, g, b} triples), so tools/verify_dino_cards.py runs the real rules in the Luau runner:
--   * the CAPS modifier words of a card (stage, SHINY, mutation, size word; the same list and order as the wild tag, WildCatchRules.tagMods)
--     and their two-tone colours (the wild tag's MOD_STOPS, mutations = MutationLook's badge colour);
--   * ONE text size for every word of one set of cards (the smallest any of them needs: "sometimes the fonts are different size");
--   * the card background: a mutation gradient, else the rarity gradient (Theme.RarityGradients, picked by the client);
--   * the picture's black outline = 4 copies of the dino, each with its CAMERA moved by whole pixels (never the frame: the frames stay
--     exactly on the card so every one gets the card's own round corner; a CanvasGroup does NOT clip 3D, A/B-tested).
local Wild = require(script.Parent.WildCatchRules)
local Look = require(script.Parent.MutationLook)

local M = {}

M.Corner = 10 -- px, every card (plain, stage, selected, hotbar, egg slot)
M.Border = 4 -- px, every card: the border COLOUR tells the stage / the selection
M.HotbarDinos = 5
M.HotbarEggs = 2
M.MaxWords = 3 -- more words than this show as "+N" (a small card: M.MaxWordsSmall)
M.MaxWordsSmall = 2

-- the wild tag's colours (client/WildTagClient MOD_STOPS; tools/verify_dino_cards.py checks they never drift): bright top -> deep bottom
M.Stops = {
    gold = {{255, 232, 26}, {255, 154, 0}}, emerald = {{120, 255, 170}, {20, 190, 90}},
    diamond = {{127, 232, 255}, {24, 168, 255}}, shiny = {{255, 255, 255}, {255, 227, 107}},
    size = {{255, 255, 255}, {225, 225, 225}},
}

local function lerp3(a: {number}, b: {number}, t: number): {number}
    return {math.floor(a[1] + (b[1] - a[1]) * t + 0.5), math.floor(a[2] + (b[2] - a[2]) * t + 0.5), math.floor(a[3] + (b[3] - a[3]) * t + 0.5)}
end

-- {top, bottom} of one modifier key (a stage, "shiny", "size" or a mutation id); an unknown key is white.
function M.stops(key: any): {{number}}
    local fixed = if typeof(key) == "string" then (M.Stops :: any)[key] else nil
    if fixed then return fixed end
    local m = Look.get(key)
    if m then
        local c = m.badge
        return {lerp3(c, {255, 255, 255}, 0.35), {c[1], c[2], c[3]}}
    end
    return {{255, 255, 255}, {255, 255, 255}}
end

-- Every modifier word of a card entry (HudV3Rules.entries row: stage, shiny, mutationId, word), rarest first, in CAPS. "Normal" is never a word.
-- Each: {key, text, top, bottom}.
function M.words(e: any): {any}
    local out = {}
    if typeof(e) ~= "table" then return out end
    for _, m in Wild.tagMods(e.stage, e.shiny, e.mutationId, e.word) do
        local s = M.stops(m.key)
        table.insert(out, {key = m.key, text = m.text, top = s[1], bottom = s[2]})
    end
    return out
end

-- The words a card shows and how many are left over ("+2"): the card keeps at most `max` rows including the "+N" row.
function M.visible(words: {any}, max: number): ({any}, number)
    local m = math.max(1, math.floor(max))
    if #words <= m then return words, 0 end
    local out = {}
    for i = 1, m - 1 do out[i] = words[i] end
    return out, #words - (m - 1)
end

-- ONE size for all words of a set of cards = the smallest any of them needs (each word is measured on its own, free). nil = nothing to size.
function M.evenSize(sizes: {number}): number?
    local best: number? = nil
    for _, s in sizes do
        if typeof(s) == "number" and s == s and s >= 1 then best = math.min(best or math.huge, math.floor(s)) end
    end
    return best
end

-- The card background. A mutation takes its own gradient (the colour of the mutation), everything else the rarity gradient (the client reads
-- Theme.RarityGradients[rarity word]). {kind = "mutation" | "rarity", top, bottom}.
M.MutationBackground = {
    ember = {{212, 82, 31}, {74, 22, 12}}, frost = {{60, 143, 208}, {21, 41, 79}}, charged = {{122, 91, 201}, {36, 26, 77}},
    aurora = {{62, 127, 156}, {27, 35, 80}}, dewdrop = {{47, 183, 168}, {15, 58, 63}}, seismic = {{154, 113, 72}, {58, 38, 20}},
    bloodmoon = {{176, 24, 46}, {58, 7, 16}},
}
function M.background(e: any): any
    local id = if typeof(e) == "table" then e.mutationId else nil
    local mb = if typeof(id) == "string" then (M.MutationBackground :: any)[id] else nil
    if mb then return {kind = "mutation", top = mb[1], bottom = mb[2]} end
    return {kind = "rarity"}
end

-- The border colour: the stage (gold / emerald / diamond), else the plain tan; the selected / ridden dino is white.
M.BorderColours = {gold = {255, 201, 40}, emerald = {46, 224, 122}, diamond = {191, 243, 255}, plain = {233, 207, 154}, selected = {255, 255, 255}}
function M.borderColour(e: any, selected: boolean): {number}
    if selected then return M.BorderColours.selected end
    local stage = if typeof(e) == "table" then e.stage else nil
    return (if typeof(stage) == "string" then (M.BorderColours :: any)[stage] else nil) or M.BorderColours.plain
end

-- The picture's black outline: the 4 copies, each moved by 2 whole pixels (x, y), as CAMERA moves.
M.OutlineShifts = {{-2, 0}, {2, 0}, {0, -2}, {0, 2}}
-- studs per screen pixel at the model's depth: perPx = 2 * depth * tan(fov / 2) / heightPx
function M.perPx(depth: number, fovDegrees: number, heightPx: number): number
    if heightPx <= 0 then return 0 end
    return 2 * depth * math.tan(math.rad(fovDegrees) / 2) / heightPx
end
-- The camera offset (right, up) that moves the picture by (pxX, pxY) screen pixels (+x right, +y down): the camera goes the other way in x.
function M.cameraShift(pxX: number, pxY: number, depth: number, fovDegrees: number, heightPx: number): (number, number)
    local per = M.perPx(depth, fovDegrees, heightPx)
    return -pxX * per, pxY * per
end

return M
