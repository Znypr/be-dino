--!strict
-- BD-1515 (docs/271 s2): the UI kit v2 skin layer. Every kit piece is a painted 9-slice region of a sprite sheet (Shared/UiSkinManifest):
-- an ImageButton (tappable pieces) or ImageLabel with ScaleType.Slice, ImageRectOffset / ImageRectSize = the piece's rect, SliceCenter =
-- its centre in region pixels (Studio test 2026-12-14, docs/271 s6), SliceScale = the drawn short side / the painted short side.
-- Words and icons are children on top (Shared/UiText); no piece paints a word. A piece whose sheet has no id yet falls back to today's
-- UiKit surface for its role, so nothing changes in game before Art's upload. Tappable pieces bind Shared/KitMotion (press / release).
-- The pure helpers (resolve, sliceProps, sliceScale, order, check) make no Roblox call: tools/verify_ui_skin.py runs them offline.
local Manifest = require(script.Parent.UiSkinManifest)
local Text = require(script.Parent.UiText)
local Motion = require(script.Parent.KitMotion)

local S = {}
S.Manifest = Manifest
S.Colours = {"green", "blue", "red", "orange", "purple", "grey"}
S.CardColours = {"common", "rare", "epic", "legendary"}
-- variants: the allowed variant names (nil = none); tap: an ImageButton; role: the UiKit fallback role (by variant when a table)
S.Parts = {
    Button = {variants = S.Colours, tap = true, role = {green = "primary", blue = "blue", red = "egg", orange = "paw", purple = "purple", grey = "neutral"}},
    Tile = {variants = {"red", "orange"}, tap = true, role = {red = "egg", orange = "paw"}},
    CounterPlate = {tap = false, role = "dark"},
    PlusButton = {tap = true, role = "primary"},
    TimerPill = {tap = false, role = "dark"},
    Slot = {variants = {"normal", "selected"}, tap = true, role = {normal = "dark", selected = "neutral"}},
    Panel = {tap = false, role = "dark"},
    TitleStrip = {tap = false, role = "primary"},
    CloseButton = {tap = true, role = "close"},
    Card = {variants = S.CardColours, tap = true, role = {common = "neutral", rare = "blue", epic = "purple", legendary = "paw"}},
    Toggle = {variants = {"on", "off"}, tap = true, role = {on = "primary", off = "neutral"}},
    SettingsRow = {tap = true, role = "dark"},
}
S.MinSliceScale, S.MaxSliceScale = 0.1, 2

type Entry = {id: string, sheet: string, rect: {number}, center: {number}}

function S.key(part: string, variant: string?): string
    return if variant then part .. "_" .. variant else part
end

local function uploaded(id: string?): boolean
    return id ~= nil and id ~= "" and id ~= "rbxassetid://0"
end

-- The manifest entry of a piece with its sheet's id, or nil while it is not uploaded (or unknown).
function S.resolve(manifest: any, part: string, variant: string?): Entry?
    local e = manifest.pieces[S.key(part, variant)]
    if not e then return nil end
    local sheet = manifest.sheets[e.sheet]
    if not sheet or not uploaded(sheet.id) then return nil end
    return {id = sheet.id, sheet = e.sheet, rect = e.rect, center = e.center}
end

-- SliceScale for a piece drawn w x h px: the drawn short side over the painted short side (so the corners keep the painting's share).
function S.sliceScale(rect: {number}, w: number, h: number): number
    local painted = math.min(rect[3], rect[4])
    if painted <= 0 then return 1 end
    return math.clamp(math.min(w, h) / painted, S.MinSliceScale, S.MaxSliceScale)
end

-- Every property a skinned piece gets, as plain numbers (offset / size / centre as {x, y} / {x0, y0, x1, y1}).
function S.sliceProps(e: Entry, w: number, h: number): {image: string, offset: {number}, size: {number}, center: {number}, sliceScale: number}
    local c = e.center
    return {image = e.id, offset = {e.rect[1], e.rect[2]}, size = {e.rect[3], e.rect[4]},
        center = {c[1], c[2], c[1] + c[3], c[2] + c[4]}, sliceScale = S.sliceScale(e.rect, w, h)}
end

-- A build list ({part, variant} items) sorted so pieces of one sheet come one after another (draw-call batching); stable, unknown last.
function S.order(manifest: any, list: {{part: string, variant: string?}}): {{part: string, variant: string?}}
    local keyed = {}
    for i, it in list do
        local e = manifest.pieces[S.key(it.part, it.variant)]
        table.insert(keyed, {it = it, sheet = if e then e.sheet else "~", i = i})
    end
    table.sort(keyed, function(a, b) if a.sheet ~= b.sheet then return a.sheet < b.sheet end return a.i < b.i end)
    local out = {}
    for _, k in keyed do table.insert(out, k.it) end
    return out
end

-- Problems in a manifest: unknown pieces or variants, rects off their sheet, centres off their rect or with no stretch.
function S.check(manifest: any): {string}
    local out = {}
    for key, e in manifest.pieces do
        local part, variant = string.match(key, "^(%w+)_(%w+)$")
        part = part or key
        local spec = S.Parts[part]
        if not spec then table.insert(out, key .. ": unknown piece") continue end
        if spec.variants and not table.find(spec.variants, variant) then table.insert(out, key .. ": unknown variant") end
        if not spec.variants and variant then table.insert(out, key .. ": this piece has no variants") end
        local sheet = manifest.sheets[e.sheet]
        local r, c = e.rect, e.center
        if not sheet then table.insert(out, key .. ": no sheet " .. tostring(e.sheet)) continue end
        if r[1] < 0 or r[2] < 0 or r[1] + r[3] > sheet.w or r[2] + r[4] > sheet.h then table.insert(out, key .. ": rect off its sheet") end
        if c[1] <= 0 or c[2] <= 0 or c[1] + c[3] >= r[3] or c[2] + c[4] >= r[4] then table.insert(out, key .. ": centre must leave a border on every side") end
        if c[3] < 1 or c[4] < 1 then table.insert(out, key .. ": centre has no stretch") end
        if math.max(r[3], r[4]) > manifest.paintedSide then table.insert(out, key .. ": bigger than the painted side") end
    end
    return out
end

-- ------------------------------------------------------------------------------------------------ building (Roblox)
local function roleOf(part: string, variant: string?): string
    local role = S.Parts[part].role
    if type(role) == "table" then return (role :: any)[variant or ""] or "neutral" end
    return role :: string
end

-- A kit piece under `parent`. Skinned when its sheet is uploaded, else the UiKit surface for its role. Tappable pieces bind KitMotion.
function S.make(parent: Instance, name: string, part: string, variant: string?): GuiObject
    local spec = S.Parts[part]
    assert(spec, "UiSkin: unknown piece " .. part)
    assert(spec.variants == nil or table.find(spec.variants, variant), "UiSkin: " .. part .. " needs a variant")
    local e = S.resolve(Manifest, part, variant)
    local piece: GuiObject
    if e then
        local img: any = Instance.new(if spec.tap then "ImageButton" else "ImageLabel")
        img.BackgroundTransparency, img.BorderSizePixel = 1, 0
        img.ScaleType = Enum.ScaleType.Slice
        local p = S.sliceProps(e, 100, 100)
        img.Image = p.image
        img.ImageRectOffset, img.ImageRectSize = Vector2.new(p.offset[1], p.offset[2]), Vector2.new(p.size[1], p.size[2])
        img.SliceCenter = Rect.new(p.center[1], p.center[2], p.center[3], p.center[4])
        if spec.tap then img.AutoButtonColor = false end
        local function fit()
            local a = img.AbsoluteSize
            if a.X > 0 and a.Y > 0 then img.SliceScale = S.sliceScale(e.rect, a.X, a.Y) end
        end
        img:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
        fit()
        piece = img
    else
        local Kit = require(script.Parent.UiKit) :: any -- (lazy: only a fallback needs today's kit)
        local box: any = Instance.new(if spec.tap then "TextButton" else "Frame")
        if spec.tap then box.Text, box.AutoButtonColor = "", false end
        Kit.surface(box, roleOf(part, variant))
        piece = box
    end
    piece.Name = name
    piece:SetAttribute("UiSkinPart", S.key(part, variant))
    piece:SetAttribute("UiSkinned", e ~= nil)
    if spec.tap then Motion.bind(piece :: any) end
    piece.Parent = parent
    return piece
end

-- A word on a piece (centred, the kit text style).
function S.word(piece: GuiObject, text: string, style: string, size: number): TextLabel
    local t = piece:FindFirstChild("Word") :: TextLabel? or Instance.new("TextLabel")
    t.Name, t.BackgroundTransparency, t.Text = "Word", 1, text
    t.Size, t.ZIndex = UDim2.fromScale(1, 1), piece.ZIndex + 2
    Text.apply(t, style, size)
    t.Parent = piece
    return t
end

-- The named components (docs/271 s2).
function S.Button(parent: Instance, name: string, colour: string): GuiObject return S.make(parent, name, "Button", colour) end
function S.Tile(parent: Instance, name: string, colour: string): GuiObject return S.make(parent, name, "Tile", colour) end
function S.CounterPlate(parent: Instance, name: string): GuiObject return S.make(parent, name, "CounterPlate") end
function S.PlusButton(parent: Instance, name: string): GuiObject return S.make(parent, name, "PlusButton") end
function S.TimerPill(parent: Instance, name: string): GuiObject return S.make(parent, name, "TimerPill") end
function S.Slot(parent: Instance, name: string, selected: boolean): GuiObject return S.make(parent, name, "Slot", if selected then "selected" else "normal") end
function S.Panel(parent: Instance, name: string): GuiObject return S.make(parent, name, "Panel") end
function S.TitleStrip(parent: Instance, name: string): GuiObject return S.make(parent, name, "TitleStrip") end
function S.CloseButton(parent: Instance, name: string): GuiObject return S.make(parent, name, "CloseButton") end
function S.Card(parent: Instance, name: string, colour: string): GuiObject return S.make(parent, name, "Card", colour) end
function S.Toggle(parent: Instance, name: string, on: boolean): GuiObject return S.make(parent, name, "Toggle", if on then "on" else "off") end
function S.SettingsRow(parent: Instance, name: string): GuiObject return S.make(parent, name, "SettingsRow") end

return S
