--!strict
-- BD-1515 (docs/271 s2): the UI kit v2 skin layer. Every kit piece is a painted 9-slice region of a sprite sheet. The manifest is Art's
-- resources/ui/kit-v2/kit-v2.json, turned into Shared/UiSkinManifest by tools/kit_v2_manifest.py (format agreed with Art 2026-12-14).
-- A piece is an ImageButton (tappable) or ImageLabel: ImageRectOffset / ImageRectSize = its offset / size on the sheet, SliceCenter = its
-- sliceCenter in the piece's own pixels (Studio test 2026-12-14, docs/271 s6), SliceScale = its sliceScale (set for a 720 px-tall screen)
-- times the device factor; stretch "none" pieces (toggles: the knob must not stretch) are drawn with ScaleType.Fit instead.
-- Words and icons are children on top (Shared/UiText); no piece paints a word. A piece whose sheet has no assetId yet falls back to
-- today's UiKit surface for its role, so nothing changes in game before the upload. Tappable pieces bind Shared/KitMotion.
-- The pure helpers (resolve, deviceFactor, sliceScale, sliceProps, order, check) make no Roblox call: tools/verify_ui_skin.py runs them.
local Manifest = require(script.Parent.UiSkinManifest)
local Text = require(script.Parent.UiText)
local Motion = require(script.Parent.KitMotion)

local S = {}
S.Manifest = Manifest
-- variants: allowed variant names ("" = the plain piece; nil = no variants); tap: an ImageButton; role: the UiKit fallback role
S.Parts = {
    Button = {variants = {"green", "blue", "red", "orange", "purple", "grey"}, tap = true,
        role = {green = "primary", blue = "blue", red = "egg", orange = "paw", purple = "purple", grey = "neutral"}},
    Tile = {variants = {"red", "orange"}, tap = true, role = {red = "egg", orange = "paw"}},
    CounterPlate = {tap = false, role = "dark"},
    PlusButton = {tap = true, role = "primary"},
    TimerPill = {tap = false, role = "dark"},
    Slot = {variants = {"", "selected"}, tap = true, role = {[""] = "dark", selected = "neutral"}},
    Panel = {tap = false, role = "dark"},
    TitleStrip = {tap = false, role = "primary"},
    CloseButton = {tap = true, role = "close"},
    Card = {variants = {"green", "blue", "purple", "yellow"}, tap = true, role = {green = "primary", blue = "blue", purple = "purple", yellow = "paw"}},
    Toggle = {variants = {"on", "off"}, tap = true, role = {on = "primary", off = "neutral"}},
    SettingsRow = {tap = true, role = "dark"},
    IconCircle = {tap = false, role = "neutral"},
}
S.Stretch = {both = true, x = true, none = true}
S.ReferenceHeight = 720 -- the screen height a piece's sliceScale is set for (Art)
S.MinDevice, S.MaxDevice = 0.75, 1.5
S.MinSliceScale, S.MaxSliceScale = 0.1, 2

export type Entry = {id: string, sheet: string, offset: {number}, size: {number}, sliceCenter: {number}, sliceScale: number, stretch: string}

function S.key(part: string, variant: string?): string
    return if variant and variant ~= "" then part .. "_" .. variant else part
end

-- An uploaded sheet's image id, or nil: assetId may be nil, "", 0, a number or "rbxassetid://N".
function S.imageId(assetId: any): string?
    if type(assetId) == "number" then return if assetId > 0 then "rbxassetid://" .. tostring(math.floor(assetId)) else nil end
    if type(assetId) ~= "string" or assetId == "" or assetId == "rbxassetid://0" then return nil end
    return if string.match(assetId, "^%d+$") then "rbxassetid://" .. assetId else assetId
end

-- The manifest entry of a piece with its sheet's image id, or nil while it is not uploaded (or not in the manifest).
function S.resolve(manifest: any, part: string, variant: string?): Entry?
    local e = manifest.pieces[S.key(part, variant)]
    if not e then return nil end
    local sheet = manifest.sheets[e.sheet]
    local id = if sheet then S.imageId(sheet.assetId) else nil
    if not id then return nil end
    return {id = id, sheet = e.sheet, offset = e.offset, size = e.size, sliceCenter = e.sliceCenter,
        sliceScale = e.sliceScale or 1, stretch = e.stretch or "both"}
end

-- How much bigger than the 720 px reference this screen draws the kit (by its short side), within limits.
function S.deviceFactor(shortSide: number): number
    return math.clamp(shortSide / S.ReferenceHeight, S.MinDevice, S.MaxDevice)
end

function S.sliceScale(e: Entry, shortSide: number): number
    return math.clamp(e.sliceScale * S.deviceFactor(shortSide), S.MinSliceScale, S.MaxSliceScale)
end

-- Every property a skinned piece gets, as plain values.
function S.sliceProps(e: Entry, shortSide: number): {image: string, offset: {number}, size: {number}, center: {number}?, sliceScale: number, scaleType: string}
    local sliced = e.stretch ~= "none"
    return {image = e.id, offset = {e.offset[1], e.offset[2]}, size = {e.size[1], e.size[2]},
        center = if sliced then {e.sliceCenter[1], e.sliceCenter[2], e.sliceCenter[3], e.sliceCenter[4]} else nil,
        sliceScale = S.sliceScale(e, shortSide), scaleType = if sliced then "Slice" else "Fit"}
end

-- A build list ({part, variant} items) sorted so pieces of one sheet come one after another (draw-call batching); stable, unknown last.
function S.order(manifest: any, list: {{part: string, variant: string?}}): {{part: string, variant: string?}}
    local keyed = {}
    for i, it in list do
        local e = manifest.pieces[S.key(it.part, it.variant)]
        table.insert(keyed, {it = it, sheet = if e then tostring(e.sheet) else "~", i = i})
    end
    table.sort(keyed, function(a, b) if a.sheet ~= b.sheet then return a.sheet < b.sheet end return a.i < b.i end)
    local out = {}
    for _, k in keyed do table.insert(out, k.it) end
    return out
end

local function split(key: string): (string, string)
    local part, variant = string.match(key, "^(%w+)_(%w+)$")
    if part then return part, variant :: string end
    return key, ""
end

-- Problems in a manifest: unknown pieces or variants, pieces off their sheet, centres touching an edge or with no stretch, bad values.
function S.check(manifest: any): {string}
    local out = {}
    for key, e in manifest.pieces do
        local part, variant = split(key)
        local spec = S.Parts[part]
        if not spec then table.insert(out, key .. ": unknown piece") continue end
        local allowed = spec.variants or {""}
        if not table.find(allowed, variant) then table.insert(out, key .. ": unknown variant") end
        local sheet = manifest.sheets[e.sheet]
        if not sheet then table.insert(out, key .. ": no sheet " .. tostring(e.sheet)) continue end
        local o, s, c = e.offset, e.size, e.sliceCenter
        local sw, sh = sheet.size[1], sheet.size[2]
        if o[1] < 0 or o[2] < 0 or s[1] < 1 or s[2] < 1 or o[1] + s[1] > sw or o[2] + s[2] > sh then table.insert(out, key .. ": off its sheet") end
        local stretch = e.stretch or "both"
        if not S.Stretch[stretch] then table.insert(out, key .. ": stretch must be both, x or none") end
        if stretch ~= "none" then
            if not c then table.insert(out, key .. ": no sliceCenter") continue end
            if c[1] <= 0 or c[2] <= 0 or c[3] >= s[1] or c[4] >= s[2] then table.insert(out, key .. ": sliceCenter must leave a border on every side") end
            if c[3] <= c[1] or c[4] <= c[2] then table.insert(out, key .. ": sliceCenter has no stretch") end
        end
        if e.sliceScale ~= nil and (type(e.sliceScale) ~= "number" or e.sliceScale <= 0) then table.insert(out, key .. ": sliceScale must be above 0") end
    end
    return out
end

-- ------------------------------------------------------------------------------------------------ building (Roblox)
local function roleOf(part: string, variant: string?): string
    local role = S.Parts[part].role
    if type(role) == "table" then return (role :: any)[variant or ""] or "neutral" end
    return role :: string
end

local function shortSide(): number
    local cam = workspace.CurrentCamera
    local v = if cam then cam.ViewportSize else Vector2.new(1280, 720)
    return math.min(v.X, v.Y)
end

-- A kit piece under `parent`. Skinned when its sheet is uploaded, else the UiKit surface for its role. Tappable pieces bind KitMotion.
function S.make(parent: Instance, name: string, part: string, variant: string?): GuiObject
    local spec = S.Parts[part]
    assert(spec, "UiSkin: unknown piece " .. part)
    assert(table.find(spec.variants or {""}, variant or ""), "UiSkin: " .. part .. " has no variant " .. tostring(variant))
    local e = S.resolve(Manifest, part, variant)
    local piece: GuiObject
    if e then
        local img: any = Instance.new(if spec.tap then "ImageButton" else "ImageLabel")
        img.BackgroundTransparency, img.BorderSizePixel = 1, 0
        local p = S.sliceProps(e, shortSide())
        img.Image = p.image
        img.ImageRectOffset, img.ImageRectSize = Vector2.new(p.offset[1], p.offset[2]), Vector2.new(p.size[1], p.size[2])
        if p.center then
            img.ScaleType = Enum.ScaleType.Slice
            img.SliceCenter = Rect.new(p.center[1], p.center[2], p.center[3], p.center[4])
            img.SliceScale = p.sliceScale
        else
            img.ScaleType = Enum.ScaleType.Fit
        end
        if spec.tap then img.AutoButtonColor = false end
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
function S.Slot(parent: Instance, name: string, selected: boolean): GuiObject return S.make(parent, name, "Slot", if selected then "selected" else nil) end
function S.Panel(parent: Instance, name: string): GuiObject return S.make(parent, name, "Panel") end
function S.TitleStrip(parent: Instance, name: string): GuiObject return S.make(parent, name, "TitleStrip") end
function S.CloseButton(parent: Instance, name: string): GuiObject return S.make(parent, name, "CloseButton") end
function S.Card(parent: Instance, name: string, colour: string): GuiObject return S.make(parent, name, "Card", colour) end
function S.Toggle(parent: Instance, name: string, on: boolean): GuiObject return S.make(parent, name, "Toggle", if on then "on" else "off") end
function S.SettingsRow(parent: Instance, name: string): GuiObject return S.make(parent, name, "SettingsRow") end
function S.IconCircle(parent: Instance, name: string): GuiObject return S.make(parent, name, "IconCircle") end

return S
