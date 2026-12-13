--!strict
-- BD-1479 / docs/268 step 0: the ONE component module for the new UI (HudV3InventoryEnabled screens: client/HudV3, client/DinosInventory).
-- Every colour, outline, corner, font and text stroke comes from Shared/UiTokens (docs/267, measured from the two top games' frames); the
-- screens only call these functions and never use a colour literal, a UIStroke / UICorner / UIGradient or a font of their own
-- (tools/verify_ui_kit.py). Components: Text, Button (primary, neutral, close, egg, paw, purple, blue, dark), CloseButton, Panel, Header,
-- StatPlate, HotbarSlot, Card, Tab, Toggle, Badge, Timer, Banner, Icon, Field.
-- Surfaces: plain Frames with the token outline and a 2-tone UIGradient on the SURFACE only (never on text, never Theme.decorate: its
-- white-to-grey sheen muddies the bottoms and tints the text). OWNER 2026-12-11 (docs/115, docs/72): these native kit surfaces are FINAL
-- art for buttons and panels; icons and pictures stay Blender / owner art (a native shape stack used as a picture is still not allowed).
-- Instances only, no services, nothing stored or sent.
local T = require(script.Parent.UiTokens)
local Theme = require(script.Parent.UITheme)

local K = {}
K.Tokens = T

local function c3(h: string): Color3 return Color3.fromHex(h) end
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local FONT_I = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold, Enum.FontStyle.Italic)
K.White = c3(T.White)

-- ---------------------------------------------------------------- text
-- kinds: "title", "body", "number" (italic HUD number), "timer" (italic), "rarity" (colour = rank), "income" (green), "hint" (grey)
local function stroke(parent: Instance, colour: string, px: number, mode: Enum.ApplyStrokeMode): UIStroke
    local s = Instance.new("UIStroke")
    s.Color, s.Thickness, s.LineJoinMode, s.ApplyStrokeMode = c3(colour), px, Enum.LineJoinMode.Round, mode
    s.Parent = parent
    return s
end
-- BD-1516 (docs/271 s3): with Config.KitTextEnabled (off by default, on in the playtest profile) the kit's text takes the one text style of
-- Shared/UiText: LuckiestGuy for numbers, timers and titles, FredokaOne for the rest (the stroke was already UiText's: dark, Contextual,
-- round joins, ~10 % of the size). Lazy, pcall-guarded, so offline bundles of this file need neither module.
local kitText: boolean? = nil
local function textOn(): boolean
    if kitText == nil then
        local ok, on = pcall(function() return (require(script.Parent:WaitForChild("Config")) :: any).KitTextEnabled == true end)
        kitText = ok and on == true
    end
    return kitText == true
end
function K.textFace(kind: string?): Font
    if textOn() then
        local ok, face = pcall(function()
            local U = require(script.Parent:WaitForChild("UiText")) :: any
            local style = if kind == "number" or kind == "timer" then "number" elseif kind == "title" then "title" else "body"
            return Font.new(U.face(style), Enum.FontWeight.Bold, Enum.FontStyle.Normal)
        end)
        if ok and face then return face end
    end
    return if kind == "number" or kind == "timer" then FONT_I else FONT
end
function K.Text(parent: Instance, name: string, text: string, size: number, kind: string?, z: number?): TextLabel
    local t = Instance.new("TextLabel")
    t.Name, t.BackgroundTransparency, t.Text, t.TextWrapped, t.TextScaled = name, 1, text, false, false
    t.FontFace = K.textFace(kind)
    t.TextColor3 = if kind == "income" then c3(T.Income.text) elseif kind == "hint" then c3(T.Roles.neutral.top)
        elseif kind == "shiny" then c3(T.Shiny) else K.White
    t.ZIndex = z or (if parent:IsA("GuiObject") then parent.ZIndex + 1 else 1)
    stroke(t, T.Outline.text, T.textStroke(size), Enum.ApplyStrokeMode.Contextual)
    t.TextSize = size
    t.Parent = parent
    return t
end
-- A new size keeps the stroke at ~10 % of it.
function K.size(t: TextLabel | TextButton | TextBox, size: number)
    t.TextSize = size
    local s = t:FindFirstChildOfClass("UIStroke")
    if s then s.Thickness = T.textStroke(size) end
end
function K.rarity(t: TextLabel, rank: number)
    t.TextColor3 = Theme.RarityColors[math.clamp(math.floor(rank), 1, #Theme.RarityColors)] or K.White
end
function K.rarityColour(rank: number): Color3
    return Theme.RarityColors[math.clamp(math.floor(rank), 1, #Theme.RarityColors)] or K.White
end

-- ---------------------------------------------------------------- surfaces (final: OWNER 2026-12-11)
local function corner(o: GuiObject, fixed: number?)
    local c = Instance.new("UICorner")
    c.Parent = o
    local function fit()
        c.CornerRadius = UDim.new(0, fixed or T.corner(o.AbsoluteSize.X, o.AbsoluteSize.Y))
    end
    fit()
    if not fixed then o:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) end
end
local function gradient(o: GuiObject, top: string, bottom: string)
    o.BackgroundColor3 = K.White -- a UIGradient multiplies the colour: the colour lives in the gradient only
    local g = Instance.new("UIGradient")
    g.Color, g.Rotation = ColorSequence.new(c3(top), c3(bottom)), 90
    g.Parent = o
end
-- the 1 px top shine (docs/267 s6, "toy plastic"): a thin white line at 80 % transparency
local function shine(o: GuiObject)
    local f = Instance.new("Frame")
    f.Name, f.BorderSizePixel, f.BackgroundColor3, f.BackgroundTransparency = "Shine", 0, K.White, 1 - T.Highlight
    f.Position, f.Size, f.ZIndex = UDim2.new(0.06, 0, 0, 2), UDim2.new(0.88, 0, 0, 1), o.ZIndex
    f.Active = false
    f.Parent = o
end
function K.surface(o: GuiObject, role: string)
    local r = T.Roles[role] or T.Roles.neutral
    o.BorderSizePixel, o.BackgroundTransparency = 0, 0
    gradient(o, r.top, r.bottom)
    stroke(o, T.Outline.button, T.Outline.buttonPx, Enum.ApplyStrokeMode.Border)
    corner(o)
    shine(o)
    local target: Instance = o -- a UI piece, never a player
    target:SetAttribute("UiKit", role)
end
-- An existing face (a Bootstrap button PhoneHud adopted) gets the kit surface: its old gradient, outline and corner go.
function K.reskin(o: GuiObject, role: string)
    for _, child in o:GetChildren() do
        if child:IsA("UIGradient") or child:IsA("UIStroke") or child:IsA("UICorner") or child.Name == "Shine" then child:Destroy() end
    end
    K.surface(o, role)
end
-- An older text button (Tell us!, Codes) as a kit chip: its own text and stroke hidden, the kit surface, the word as kit text.
function K.chip(b: TextButton, words: string, size: number, role: string?)
    b.TextTransparency, b.TextStrokeTransparency, b.AutoButtonColor = 1, 1, false
    K.reskin(b, role or "neutral")
    local w = b:FindFirstChild("Word") :: TextLabel? or K.Text(b, "Word", words, size, "body", b.ZIndex + 2)
    w.Text, w.Size = words, UDim2.fromScale(1, 1)
    K.size(w, size)
end
-- A role change (a sort button picked / not picked) keeps the outline and the corner.
function K.recolour(o: GuiObject, role: string)
    local r = T.Roles[role] or T.Roles.neutral
    local g = o:FindFirstChildOfClass("UIGradient")
    if g then g.Color = ColorSequence.new(c3(r.top), c3(r.bottom)) end
    local target: Instance = o
    target:SetAttribute("UiKit", role)
end

-- ---------------------------------------------------------------- buttons
-- BD-1517: kit buttons press to 0.92 and spring back, with the kit click (Shared/KitMotion), behind Config.MotionPresetsEnabled (off by
-- default, on in the playtest profile). Required lazily so offline bundles of this file need neither module.
function K.motion(b: GuiButton)
    pcall(function()
        local Config = require(script.Parent:WaitForChild("Config")) :: any
        if Config.MotionPresetsEnabled == true then require(script.Parent:WaitForChild("KitMotion")).bind(b) end
    end)
end
-- A panel that is shown by setting Visible (not through Bootstrap's window, which has its own open motion) pops 0.8 to 1 with the kit
-- open sound each time it appears; same flag.
function K.popOnShow(panel: GuiObject)
    pcall(function()
        local Config = require(script.Parent:WaitForChild("Config")) :: any
        if Config.MotionPresetsEnabled ~= true then return end
        local Motion = require(script.Parent:WaitForChild("KitMotion"))
        panel:GetPropertyChangedSignal("Visible"):Connect(function() if panel.Visible then Motion.pop(panel) end end)
    end)
end
-- A button with an optional word (child "Word") and icon (child "Icon"). The tap target is the button itself.
function K.Button(parent: Instance, name: string, role: string, text: string?, size: number?): TextButton
    local b = Instance.new("TextButton")
    b.Name, b.Text, b.AutoButtonColor, b.Selectable = name, "", false, true
    b.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 5
    K.surface(b, role)
    if text then
        local w = K.Text(b, "Word", text, size or 18, "body", b.ZIndex + 2)
        w.Size, w.TextXAlignment = UDim2.fromScale(1, 1), Enum.TextXAlignment.Center
    end
    K.motion(b)
    b.Parent = parent
    return b
end
-- A tap area bigger than its drawing (a phone's 44 px "+" around a smaller square): a see-through button with the kit face "Face" centred
-- in it; K.face(b, side) sizes the drawn square.
function K.HitButton(parent: Instance, name: string, role: string, text: string?, size: number?): TextButton
    local b = Instance.new("TextButton")
    b.Name, b.Text, b.AutoButtonColor, b.BackgroundTransparency, b.BorderSizePixel = name, "", false, 1, 0
    b.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 5
    local face = Instance.new("Frame")
    face.Name, face.AnchorPoint, face.Position, face.Size, face.ZIndex = "Face", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1), b.ZIndex
    face.Active = false
    K.surface(face, role)
    if text then
        local w = K.Text(face, "Word", text, size or 18, "body", face.ZIndex + 2)
        w.Size, w.TextXAlignment = UDim2.fromScale(1, 1), Enum.TextXAlignment.Center
    end
    face.Parent = b
    K.motion(b)
    b.Parent = parent
    return b
end
function K.face(b: GuiObject, side: number)
    local face = b:FindFirstChild("Face") :: Frame?
    if face then face.AnchorPoint, face.Position, face.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(side, side) end
end
-- BD-1486: the drawn square at (x, y) inside its tap area (the hub's "+" badge on the counter icon's corner, Steal an Egg)
function K.faceAt(b: GuiObject, x: number, y: number, side: number)
    local face = b:FindFirstChild("Face") :: Frame?
    if face then face.AnchorPoint, face.Position, face.Size = Vector2.new(0, 0), UDim2.fromOffset(x, y), UDim2.fromOffset(side, side) end
end
-- BD-1486 (OWNER 2026-12-13, Steal an Egg's counters): an older HUD number (PhoneHud's counter rows) in the kit's counter look: white words
-- with the dark stroke; the money number green (its top-light gradient from the income tokens), the others plain white.
function K.counterLook(t: TextLabel, money: boolean)
    t.TextColor3 = K.White -- a UIGradient multiplies the text colour: the colour lives in the gradient
    local g = t:FindFirstChildOfClass("UIGradient")
    if g then
        g.Color = if money then ColorSequence.new(c3(T.Income.top), c3(T.Income.low)) else ColorSequence.new(K.White, K.White)
        g.Rotation, g.Enabled = 90, true
    end
    local s = t:FindFirstChildOfClass("UIStroke")
    if s then s.Color, s.LineJoinMode = c3(T.Outline.text), Enum.LineJoinMode.Round end
end
function K.CloseButton(parent: Instance, size: number?): TextButton
    local b = K.Button(parent, "Close", "close", "X", size or 22)
    return b
end
-- An icon picture (uploaded art only; nil id = nothing drawn).
function K.Icon(parent: Instance, name: string, id: any, z: number?): ImageLabel?
    if not (typeof(id) == "string" and string.match(id, "^rbxassetid://%d+$")) then return nil end
    local i = Instance.new("ImageLabel")
    i.Name, i.BackgroundTransparency, i.Image, i.ScaleType = name, 1, id, Enum.ScaleType.Fit
    i.ZIndex = z or (if parent:IsA("GuiObject") then parent.ZIndex + 2 else 3)
    i.Parent = parent
    return i
end
function K.Tab(parent: Instance, name: string, text: string, selected: boolean, size: number?): TextButton
    return K.Button(parent, name, if selected then "primary" else "neutral", text, size)
end
function K.select(b: GuiObject, selected: boolean, idle: string?)
    K.recolour(b, if selected then "primary" else (idle or "neutral"))
end

-- the red "!" (new things), top-right of its parent
function K.Badge(parent: GuiObject, size: number): Frame
    local f = Instance.new("Frame")
    f.Name, f.AnchorPoint, f.Position, f.Size, f.ZIndex = "NewBadge", Vector2.new(0.5, 0.5), UDim2.new(1, -4, 0, 4), UDim2.fromOffset(size, size), parent.ZIndex + 6
    f.BorderSizePixel = 0
    gradient(f, T.Roles.close.top, T.Roles.close.bottom)
    stroke(f, T.Outline.button, 2, Enum.ApplyStrokeMode.Border)
    corner(f, math.max(3, math.floor(size * 0.2))) -- a small square badge (docs/267: square pieces, small radius)
    local t = K.Text(f, "Mark", "!", math.max(14, math.floor(size * 0.8)), "title", f.ZIndex + 1)
    t.Size = UDim2.fromScale(1, 1)
    f.Parent = parent
    return f
end

-- the on/off switch (Steal an Egg's small switch): a track + a knob; the whole row is the tap target (the caller's button)
function K.Toggle(parent: GuiObject, w: number, h: number): Frame
    local track = Instance.new("Frame")
    track.Name, track.Size, track.BorderSizePixel, track.ZIndex = "Switch", UDim2.fromOffset(w, h), 0, parent.ZIndex + 1
    gradient(track, T.Roles.neutral.top, T.Roles.neutral.bottom)
    stroke(track, T.Outline.button, 2, Enum.ApplyStrokeMode.Border)
    corner(track, math.floor(h * 0.3))
    local knob = Instance.new("Frame")
    knob.Name, knob.BorderSizePixel, knob.ZIndex = "Knob", 0, track.ZIndex + 1
    knob.Size, knob.AnchorPoint = UDim2.fromOffset(h - 6, h - 6), Vector2.new(0, 0.5)
    knob.BackgroundColor3 = K.White
    stroke(knob, T.Outline.button, 2, Enum.ApplyStrokeMode.Border)
    corner(knob, math.floor((h - 6) * 0.3))
    knob.Parent = track
    track.Parent = parent
    return track
end
function K.setToggle(track: Frame, on: boolean)
    local r = if on then T.Roles.primary else T.Roles.neutral
    local g = track:FindFirstChildOfClass("UIGradient")
    if g then g.Color = ColorSequence.new(c3(r.top), c3(r.bottom)) end
    local knob = track:FindFirstChild("Knob") :: Frame?
    if knob then knob.Position = if on then UDim2.new(1, -(knob.Size.X.Offset + 3), 0.5, 0) else UDim2.new(0, 3, 0.5, 0) end
end

-- ---------------------------------------------------------------- panels
-- The window body: opaque slate, a 3 px near-black outline, a 4 px corner (docs/267 s2, s3, s7). The grid texture is art (not bound yet).
function K.Panel(parent: Instance, name: string): Frame
    local f = Instance.new("Frame")
    f.Name, f.BorderSizePixel, f.BackgroundTransparency, f.Active = name, 0, 0, true
    gradient(f, T.Panel.body, T.Panel.bodyLow)
    stroke(f, T.Outline.panel, T.Outline.panelPx, Enum.ApplyStrokeMode.Border)
    corner(f, T.PanelCorner)
    f.Parent = parent
    return f
end
-- The header bar: lime gradient with three faint diagonal stripes, its own 2 px dark line.
function K.Header(panel: GuiObject, h: number): Frame
    local f = Instance.new("Frame")
    f.Name, f.BorderSizePixel, f.Size, f.ZIndex = "Header", 0, UDim2.new(1, 0, 0, h), panel.ZIndex + 1
    gradient(f, T.Header.top, T.Header.bottom)
    stroke(f, T.Outline.header, T.Outline.headerPx, Enum.ApplyStrokeMode.Border)
    corner(f, T.PanelCorner)
    f.ClipsDescendants = true
    local stripes = Instance.new("Frame")
    stripes.Name, stripes.BorderSizePixel, stripes.Size, stripes.ZIndex = "Stripes", 0, UDim2.fromScale(1, 1), f.ZIndex
    stripes.BackgroundColor3, stripes.BackgroundTransparency = c3(T.Header.stripe), 0.35
    local band = Instance.new("UIGradient")
    local keys = {NumberSequenceKeypoint.new(0, 1)}
    for i = 1, T.Header.stripes do
        local at = (i - 0.5) / T.Header.stripes
        table.insert(keys, NumberSequenceKeypoint.new(at - 0.06, 1))
        table.insert(keys, NumberSequenceKeypoint.new(at - 0.03, 0))
        table.insert(keys, NumberSequenceKeypoint.new(at + 0.03, 0))
        table.insert(keys, NumberSequenceKeypoint.new(at + 0.06, 1))
    end
    table.insert(keys, NumberSequenceKeypoint.new(1, 1))
    band.Transparency, band.Rotation = NumberSequence.new(keys), 25
    band.Parent = stripes
    stripes.Parent = f
    f.Parent = panel
    return f
end
-- A dark card in the panel with a rarity-coloured frame (the inventory card).
function K.Card(parent: Instance, name: string, rank: number): TextButton
    local b = Instance.new("TextButton")
    b.Name, b.Text, b.AutoButtonColor, b.BorderSizePixel = name, "", false, 0
    b.BackgroundColor3, b.BackgroundTransparency = c3(T.Card.body), 0
    b.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 5
    stroke(b, T.Outline.button, T.Outline.buttonPx, Enum.ApplyStrokeMode.Border)
    corner(b)
    local rim = Instance.new("Frame") -- the rarity frame just inside the dark outline
    rim.Name, rim.BackgroundTransparency, rim.Size, rim.Position, rim.ZIndex = "Rarity", 1, UDim2.new(1, -4, 1, -4), UDim2.fromOffset(2, 2), b.ZIndex
    local rs = stroke(rim, T.Outline.card, 2, Enum.ApplyStrokeMode.Border)
    rs.Color = K.rarityColour(rank)
    corner(rim)
    rim.Parent = b
    b.Parent = parent
    return b
end
-- The income pill under a card (green words on dark green).
function K.Pill(parent: Instance, name: string, text: string, size: number): Frame
    local f = Instance.new("Frame")
    f.Name, f.BorderSizePixel, f.BackgroundColor3 = name, 0, c3(T.Income.pill)
    f.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 5
    corner(f)
    local t = K.Text(f, "Words", text, size, "income", f.ZIndex + 1)
    t.Size = UDim2.fromScale(1, 1)
    f.Parent = parent
    return f
end
-- A text field (search) on a dark card.
function K.Field(parent: Instance, name: string, hint: string, size: number): TextBox
    local b = Instance.new("TextBox")
    b.Name, b.Text, b.PlaceholderText, b.ClearTextOnFocus, b.BorderSizePixel = name, "", hint, false, 0
    b.BackgroundColor3, b.TextColor3, b.PlaceholderColor3 = c3(T.Card.body), K.White, c3(T.Roles.neutral.top)
    b.FontFace, b.TextSize, b.TextXAlignment = FONT, size, Enum.TextXAlignment.Left
    b.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 5
    stroke(b, T.Outline.button, 2, Enum.ApplyStrokeMode.Border)
    corner(b)
    local pad = Instance.new("UIPadding") pad.PaddingLeft = UDim.new(0, 8) pad.Parent = b
    b.Parent = parent
    return b
end

-- ---------------------------------------------------------------- HUD pieces
-- The HUD v2 dark see-through plate (stats, hotbar slots): near-black at 0.25, a thin light edge.
function K.StatPlate(parent: Instance, name: string): Frame
    local f = Instance.new("Frame")
    f.Name, f.BorderSizePixel, f.BackgroundTransparency, f.BackgroundColor3 = name, 0, T.PlateTransparency, c3(T.Plate)
    f.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 5
    local s = stroke(f, T.Outline.card, 1.5, Enum.ApplyStrokeMode.Border)
    s.Color, s.Transparency = K.White, 0.55
    corner(f)
    f.Parent = parent
    return f
end
-- A hotbar slot: the plate as a button; ring "empty" (thin light), "rarity" (rank colour), "equipped" (thick white, Ride a Dino).
function K.HotbarSlot(parent: Instance, name: string): TextButton
    local b = Instance.new("TextButton")
    b.Name, b.Text, b.AutoButtonColor, b.BorderSizePixel = name, "", false, 0
    b.BackgroundTransparency, b.BackgroundColor3 = T.PlateTransparency, c3(T.Plate)
    b.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 5
    local s = stroke(b, T.Outline.card, 1.5, Enum.ApplyStrokeMode.Border)
    s.Color, s.Transparency = K.White, 0.55
    corner(b)
    b.Parent = parent
    return b
end
function K.ring(slot: GuiObject, mode: string, rank: number?)
    local s = slot:FindFirstChildOfClass("UIStroke")
    if not s then return end
    if mode == "equipped" then s.Color, s.Transparency, s.Thickness = K.White, 0, 3
    elseif mode == "rarity" then s.Color, s.Transparency, s.Thickness = K.rarityColour(rank or 1), 0, 2.5
    else s.Color, s.Transparency, s.Thickness = K.White, 0.55, 1.5 end
end
-- A key hint chip ("1", "Q"): a tiny dark square with the key.
function K.KeyHint(parent: GuiObject, key: string, size: number): Frame
    local f = Instance.new("Frame")
    f.Name, f.BorderSizePixel, f.BackgroundColor3, f.ZIndex = "KeyHint", 0, c3(T.Card.body), parent.ZIndex + 4
    f.Size, f.AnchorPoint, f.Position = UDim2.fromOffset(size + 6, size + 6), Vector2.new(0, 0), UDim2.fromOffset(3, 3) -- on the button's own corner (RaD's Q)
    stroke(f, T.Outline.button, 2, Enum.ApplyStrokeMode.Border)
    corner(f)
    local t = K.Text(f, "Key", key, size, "title", f.ZIndex + 1)
    t.Size = UDim2.fromScale(1, 1)
    f.Parent = parent
    return f
end
-- A timer (docs/267 s8): an icon + white bold italic outlined words, no plate.
function K.Timer(parent: Instance, name: string, iconId: any, size: number): (Frame, TextLabel)
    local f = Instance.new("Frame")
    f.Name, f.BackgroundTransparency = name, 1
    f.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 5
    K.Icon(f, "Icon", iconId, f.ZIndex + 1)
    local t = K.Text(f, "Time", "", size, "timer", f.ZIndex + 2)
    t.TextXAlignment = Enum.TextXAlignment.Left
    f.Parent = parent
    return f, t
end
-- A banner line (big outlined words, no plate).
function K.Banner(parent: Instance, name: string, text: string, size: number): TextLabel
    local t = K.Text(parent, name, text, size, "title")
    t.TextXAlignment = Enum.TextXAlignment.Center
    return t
end

-- The dark backdrop under a panel (BD-1019 close-path review: it is ZIndex 0 in the panel's own ScreenGui, UNDER the panel, its X and its
-- tabs; a tap on it closes the panel; it shows only while the panel is open). No blur, no glow (docs/267 s6).
-- clear (BD-1486): no dim, the world and the HUD around the panel stay as they are (Ride a Dino 01); the caller sizes it to the panel's room.
function K.Cover(parent: Instance, name: string, clear: boolean?): TextButton
    local c = Instance.new("TextButton")
    c.Name, c.Text, c.AutoButtonColor, c.BorderSizePixel = name, "", false, 0
    c.Size, c.BackgroundColor3, c.BackgroundTransparency, c.ZIndex = UDim2.fromScale(1, 1), c3(T.Plate), if clear then 1 else 0.55, 0
    c.Parent = parent
    return c
end

-- BD-1486 (d): an older label (the goals pill) in the kit's text look: FredokaOne, white, the dark ~10 % stroke; its old engine stroke off.
function K.restyle(t: TextLabel | TextButton, size: number, kind: string?)
    t.FontFace = K.textFace(kind)
    t.TextColor3 = if kind == "income" then c3(T.Income.text) elseif kind == "shiny" then c3(T.Shiny) else K.White
    t.TextStrokeTransparency = 1
    local s = t:FindFirstChildOfClass("UIStroke") or stroke(t, T.Outline.text, T.textStroke(size), Enum.ApplyStrokeMode.Contextual)
    s.Color, s.Thickness, s.Enabled = c3(T.Outline.text), T.textStroke(size), true
    t.TextSize = size
end

-- the plus glyph and the X are words on a button (no drawn art)
K.PlusWord = "+"

return K
