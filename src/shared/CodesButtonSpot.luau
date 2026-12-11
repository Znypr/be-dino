--!strict
-- BD-1241 (emulator pass 2026-11-17, docs/240 R8): where the HUD "Codes" button goes. GiftsPanel used a fixed spot (right edge, y 162) that sat on
-- the weather chip whenever the timers column (LEAP, weather, potions) moves up on a short canvas (1274 x 481: Codes 162-206 over the chip 157-202).
-- Pure rule, no instances: the default spot stays when it is clear; otherwise the first clear spot of: left of the piece it hit (same height),
-- just above that piece, just below it. Blockers are the HUD rectangles Bootstrap / HudV2 publish on the BeDinoUI canvas (TimersRect, WalletBlockRect, ...).
-- Used only while Config.MenusCohesionEnabled is on (GiftsPanel asks for it); checked offline by tools/verify_codes_button_spot.py.
local Spot = {}

export type Rect = {x: number, y: number, w: number, h: number}

Spot.Gap = 8
Spot.Margin = 8

local function overlaps(a: Rect, b: Rect): boolean
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function inside(r: Rect, width: number, height: number): boolean
    return r.x >= Spot.Margin and r.y >= 0 and r.x + r.w <= width - Spot.Margin + 1e-6 and r.y + r.h <= height
end

local function clear(r: Rect, blockers: {Rect}, width: number, height: number): boolean
    if not inside(r, width, height) then return false end
    for _, b in blockers do
        if overlaps(r, b) then return false end
    end
    return true
end

-- default: the old spot; blockers: HUD rectangles (canvas px); width / height: the canvas. Returns the spot and whether it is clear of every blocker.
-- BD-1461: hard = the blockers without the soft ones (Spot.isSoftBlockerName); core = only the pieces the phone HUD really draws
-- (Spot.isCoreBlockerName). When no spot is clear of every blocker, the first spot clear of the hard ones, then of the core ones, is used
-- before the default (which sat on the right tiles).
local search: (Rect, {Rect}, number, number) -> Rect?
function Spot.place(default: Rect, blockers: {Rect}, width: number, height: number, hard: {Rect}?, core: {Rect}?): (Rect, boolean)
    if clear(default, blockers, width, height) then return default, true end
    local found = search(default, blockers, width, height)
    if found then return found, true end
    for _, tier in {hard, core} do
        if clear(default, tier, width, height) then return default, false end
        local next = search(default, tier, width, height)
        if next then return next, false end
    end
    return default, false
end

-- BD-1461 (848 x 423): the old HUD's TimersRect (448-658 x 76-218) is still published while the phone HUD draws its own timers
-- (PhoneHud_timers), and it blocked the spot left of the tiles. Core = the phone HUD pieces and the two hub pills it draws.
function Spot.isCoreBlockerName(name: any): boolean
    if typeof(name) ~= "string" then return false end
    if name == "GoalsFoldedRect" or name == "ObjectivesRect" then return true end
    return string.sub(name, 1, 9) == "PhoneHud_" and name ~= "PhoneHud_codes"
end

-- BD-1461 (Studio QA 2026-12-11, 667 x 375 and 848 x 423 once the Tasks pill shows): the open Tasks list (ObjectivesOpenRect, 278-559 x 72-261
-- at 667) is published all the time but drawn only while the list is tapped open; it blocked every spot left of the tiles, so Codes fell back
-- to its default ON the Potions / Fusion tile (a tile tap opened Codes). A soft blocker is avoided when possible, never at a tile's cost.
Spot.SoftBlockers = {ObjectivesOpenRect = true}
function Spot.isSoftBlockerName(name: any): boolean
    return typeof(name) == "string" and Spot.SoftBlockers[name] == true
end

search = function(default: Rect, blockers: {Rect}, width: number, height: number): Rect?
    local gap = Spot.Gap
    for _, b in blockers do
        if overlaps(default, b) then
            local candidates: {Rect} = {
                {x = b.x - gap - default.w, y = default.y, w = default.w, h = default.h},
                {x = default.x, y = b.y - gap - default.h, w = default.w, h = default.h},
                {x = default.x, y = b.y + b.h + gap, w = default.w, h = default.h},
            }
            for _, c in candidates do
                if clear(c, blockers, width, height) then return c end
            end
        end
    end
    return nil
end

-- A Roblox Rect attribute (Min / Max) -> Rect, or nil.
function Spot.fromAttribute(value: any): Rect?
    if typeof(value) ~= "Rect" then return nil end
    local w, h = value.Max.X - value.Min.X, value.Max.Y - value.Min.Y
    if w <= 0 or h <= 0 then return nil end
    return {x = value.Min.X, y = value.Min.Y, w = w, h = h}
end

-- BD-1454 Studio QA 2026-12-11 (848 x 423, 844 x 390, 667 x 375): the phone HUD publishes its right tiles, SHOP / DINOS and the other pieces
-- as "PhoneHud_<name>" Rects (no "Rect" suffix), so they were not blockers and Codes sat on the Fusion / Potions tiles and covered the gear
-- (a gear tap opened Codes). Which BeDinoUI attributes are HUD pieces to keep clear of: every "...Rect" and every "PhoneHud_<piece>" except
-- Codes' own chip spot.
function Spot.isBlockerName(name: any): boolean
    if typeof(name) ~= "string" then return false end
    if string.sub(name, -4) == "Rect" then return true end
    return string.sub(name, 1, 9) == "PhoneHud_" and name ~= "PhoneHud_codes"
end

return Spot
