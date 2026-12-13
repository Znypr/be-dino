--!strict
-- BD-1479 (docs/267 HUD and menu style sheet, measured pixel by pixel from the two top games' frames; layout and look reference only, none of
-- their art): the ONE token table every HudV3InventoryEnabled piece is built from (docs/268 step 0). Shared/UiKit turns these into
-- Instances (Panel, Header, CloseButton, Button, StatPlate, HotbarSlot, Card, Tab, Toggle, Badge, Timer, Banner, Text); the screens never pick
-- a colour, outline, font or padding themselves, so a later change (UI Styling, greyscale 9-slice kit art) swaps UiKit's internals without
-- touching a screen. Pure data and maths: tools/verify_hud_v3.py and tools/verify_ui_kit.py check it against doc 267.
local T = {}

T.Font = "FredokaOne" -- doc 267 s4: one heavy rounded face for everything

-- doc 267 s2: dark outlines on every button, panel, header and icon (the main "cheap" tell when missing)
T.Outline = {
    panel = "#191622", panelPx = 3, -- the whole window, ~0.7 % of its height
    header = "#2b1f25", headerPx = 2, -- the header's own line, inside the panel outline
    button = "#1f1a01", buttonPx = 2.5, -- every button (2-3 px), then a 1 px inner ring of its own darker colour
    card = "#5e5e5e", cardPx = 1, -- the only light edge: cards sit in the dark panel
    text = "#070706", -- UIStroke on white text, Thickness ~10 % of the text height
    icon = "#10100B",
}
T.TextStrokeShare = 0.10 -- of the TextSize (doc 267: 9-12 % of the text height)
T.TextStrokeMin = 2

-- doc 267 s3: colours. Buttons are a vertical 2-tone gradient (top lighter, bottom darker).
T.Panel = {body = "#2d2d36", bodyLow = "#25263a", grid = "#3f4054", footer = "#353736", footerEdge = "#8c8e8d"}
T.Header = {top = "#8cf42d", mid = "#7ffa11", bottom = "#5fd40c", stripe = "#bbed4c", stripes = 3, share = 0.13, titleShare = 0.55, closeShare = 0.75}
T.Roles = {
    close = {top = "#f86770", bottom = "#d41b1d"},
    primary = {top = "#6cf520", bottom = "#34d333", ring = "#0a5e13"},
    neutral = {top = "#a29697", bottom = "#7c777d"},
    egg = {top = "#fc525b", bottom = "#db272a"},
    paw = {top = "#f4b77c", bottom = "#e1782a"},
    purple = {top = "#bf95e5", bottom = "#a578e0"},
    -- the left HUD pair: Shop = primary green (Steal an Egg), Index = blue (both games): blue is not measured in 267, the same 2-tone recipe
    blue = {top = "#6fc8ff", bottom = "#2a8be0"},
    dark = {top = "#3a3a46", bottom = "#2a2a33"}, -- the sort column's idle buttons inside the dark panel
}
T.Income = {text = "#58cd47", low = "#34bc2e", pill = "#122b11", top = "#7be35c"} -- top: the lit top of the HUD money number (BD-1486)
T.White = "#ffffff" -- every word (doc 267 s4: white text with a dark stroke)
T.Shiny = "#ffe14d" -- the "Shiny" word on a card (the gold of the HUD v2 crystal number)
T.Card = {body = "#1f1f27", pictureShare = 0.65, ratio = 1.05}

-- doc 267 s5 / s7: spacing and shapes as shares of the element
T.CornerShare = 0.08 -- of the short side (small radius: never pills)
T.PanelCorner = 4 -- px
T.PanelPad = 0.035 -- of the panel width, all sides
T.SortShare = 0.22 -- the left sort column, of the body width
T.SortButton = 0.09 -- of the body height
T.SortGap = 0.25 -- of a sort button height
T.GridGap = 0.06 -- of a card width
T.ColumnGap = 1 / 3 -- right button column: gap = a third of a button
T.Highlight = 0.2 -- the 1 px top shine, + value

-- the see-through things (HUD v2 plates and empty slots) and nothing else: panels, buttons and cards are opaque
T.PlateTransparency = 0.25
T.Plate = "#0a0a0c" -- the HUD v2 plate colour (RunHudRules.Plate rgb 10, 10, 12)

local function hex(h: string): (number, number, number)
    local s = string.gsub(h, "#", "")
    return tonumber(string.sub(s, 1, 2), 16) or 0, tonumber(string.sub(s, 3, 4), 16) or 0, tonumber(string.sub(s, 5, 6), 16) or 0
end
T.hex = hex

-- The stroke of a text of TextSize `size` (px).
function T.textStroke(size: number): number
    return math.max(T.TextStrokeMin, math.floor(size * T.TextStrokeShare + 0.5))
end
-- The corner radius of a box w x h (px).
function T.corner(w: number, h: number): number
    return math.max(2, math.floor(math.min(w, h) * T.CornerShare + 0.5))
end
-- A role's gradient is lighter on top: the top's value (max channel) beats the bottom's.
function T.lighterTop(role: string): boolean
    local r = T.Roles[role]
    if not r then return false end
    local a1, a2, a3 = hex(r.top)
    local b1, b2, b3 = hex(r.bottom)
    return math.max(a1, a2, a3) >= math.max(b1, b2, b3) and (a1 + a2 + a3) > (b1 + b2 + b3)
end

return T
