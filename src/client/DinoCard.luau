--!strict
-- BD-1532 (Config.CardsV2Enabled; OWNER 2026-12-13/14, the shop test v2 mock): ONE dino card for the hotbar, the inventory and the Sell
-- window. Required only by client/HudV3, client/DinosInventory (and SellWindow) while the flag is on; flag off = never loaded, today's cards.
--   * background: a mutation's own gradient, else the rarity gradient (Theme.RarityGradients); border 4 px (white = selected / ridden,
--     gold / emerald / diamond = the stage), corner 10 px, the same for every card;
--   * CAPS modifier words stacked top-left, each in its own colour (Shared/ModifierWords, the wild tag's colours); every word of one set of
--     cards gets ONE size (DinoCard.equalize);
--   * the name at the bottom on a dark fade (its own round corners), the count top right, the income under the name;
--   * the picture: ViewportFrames that all sit EXACTLY on the card and each get the card's own UICorner (a CanvasGroup does not clip 3D);
--     the black outline = 4 copies of the dino whose CAMERA is moved by whole pixels (ModifierWords.cameraShift), never the frame.
-- Pure rules live in Shared/ModifierWords (tools/verify_dino_cards.py). Instances only: nothing is stored or sent.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local K = require(Shared:WaitForChild("UiKit"))
local Theme = require(Shared:WaitForChild("UITheme"))
local Mod = require(Shared:WaitForChild("ModifierWords"))
local Preview = require(Shared:WaitForChild("DinosaurPreview"))
local RarityWord = require(Shared:WaitForChild("RarityWord"))
local Rules = require(Shared:WaitForChild("HudV3Rules"))

local M = {}
M.MinWordPx = 14 -- docs/72: no text under 14 px
local HEAVY = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local BLACK = Color3.new(0, 0, 0)

local function rgb(c: {number}): Color3 return Color3.fromRGB(c[1], c[2], c[3]) end
local function corner(o: Instance)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, Mod.Corner)
    c.Parent = o
end
local function lineH(size: number): number return math.ceil(size * 1.15) end

-- ================================================================ the outline: camera moved by whole pixels
local function hookShift(view: ViewportFrame, px: number, py: number)
    local applying = false
    local hooked: Camera? = nil
    local conn: RBXScriptConnection? = nil
    local function shift(cam: Camera)
        local model = (view:FindFirstChildOfClass("WorldModel") :: WorldModel?)
        local m = if model then model:FindFirstChildWhichIsA("Model") else nil
        local h = view.AbsoluteSize.Y
        if not (m and h > 0) then return end
        local base = cam.CFrame
        local centre = m:GetBoundingBox().Position
        local depth = (centre - base.Position):Dot(base.LookVector)
        local dx, dy = Mod.cameraShift(px, py, depth, cam.FieldOfView, h)
        applying = true
        cam.CFrame = base * CFrame.new(dx, dy, 0)
        applying = false
    end
    local function attach()
        local cam = view.CurrentCamera
        if not cam or cam == hooked then return end
        hooked = cam
        if conn then conn:Disconnect() end
        -- PreviewCamera writes the camera again on a resize and on its idle sway: every write is moved by the same whole pixels
        conn = cam:GetPropertyChangedSignal("CFrame"):Connect(function()
            if not applying then shift(cam) end
        end)
        shift(cam)
    end
    view:GetPropertyChangedSignal("CurrentCamera"):Connect(attach)
    view.ChildAdded:Connect(function() task.defer(attach) end)
    task.spawn(function() -- the model lands a moment after the frame exists (DinosaurPreview loads it)
        for _ = 1, 40 do
            if not view.Parent then return end
            attach()
            if hooked then return end
            task.wait(0.25)
        end
    end)
end

local function picture(face: GuiObject, e: any)
    local function layer(name: string, z: number): ViewportFrame
        local v = Preview.add(face, e.speciesId, e.stage)
        v.Name, v.Position, v.Size, v.ZIndex = name, UDim2.new(), UDim2.fromScale(1, 1), z
        corner(v)
        return v
    end
    for _, s in Mod.OutlineShifts do
        local v = layer("Outline", face.ZIndex + 1)
        v.ImageColor3 = BLACK
        hookShift(v, s[1], s[2])
    end
    layer("Model", face.ZIndex + 2)
end

-- ================================================================ the card
-- e = a HudV3Rules.entries row. opts: {name, interactive (a tap target), selected (white border), small (a hotbar slot), nameSize, wordMax,
-- count (the "x3" text), income (the "+N / min" text)}. Returns the card (a TextButton when interactive, else a Frame): the size and
-- place come from the caller; the visible face sits inside it so the 4 px border stays inside the rect.
function M.build(parent: Instance, e: any, opts: any): GuiObject
    local o = if typeof(opts) == "table" then opts else {}
    local root: GuiObject
    if o.interactive == true then
        local b = Instance.new("TextButton")
        b.Text, b.AutoButtonColor = "", false
        root = b
    else
        root = Instance.new("Frame")
    end
    root.Name, root.BackgroundTransparency, root.BorderSizePixel = o.name or "DinoCard", 1, 0
    root.ZIndex = if parent:IsA("GuiObject") then parent.ZIndex + 1 else 5
    root:SetAttribute("CardV2", true)
    root.Parent = parent

    local B = Mod.Border
    local face = Instance.new("Frame")
    face.Name, face.BorderSizePixel, face.BackgroundColor3, face.ZIndex = "Face", 0, Color3.new(1, 1, 1), root.ZIndex
    face.Position, face.Size = UDim2.fromOffset(B, B), UDim2.new(1, -2 * B, 1, -2 * B)
    face.Active = false
    corner(face)
    local bg = Mod.background(e)
    local g = Instance.new("UIGradient")
    g.Rotation = 90
    if bg.kind == "mutation" then
        g.Color = ColorSequence.new(rgb(bg.top), rgb(bg.bottom))
    else
        local stops = (Theme.RarityGradients :: any)[RarityWord.Names[e.rank] or "Common"] or Theme.RarityGradients.Common
        g.Color = ColorSequence.new(stops[1], stops[2])
    end
    g.Parent = face
    local edge = Instance.new("UIStroke")
    edge.Name, edge.Thickness, edge.ApplyStrokeMode, edge.LineJoinMode = "Border", B, Enum.ApplyStrokeMode.Border, Enum.LineJoinMode.Round
    edge.Color = rgb(Mod.borderColour(e, o.selected == true))
    edge.Parent = face
    face.Parent = root

    picture(face, e)

    -- the dark fade at the card's foot (its own round corners: no hard edge past the card's)
    local small = o.small == true
    local nameSize = if typeof(o.nameSize) == "number" then o.nameSize else 14
    local rows = if typeof(o.income) == "string" then 2 else 1
    local fade = Instance.new("Frame")
    fade.Name, fade.BorderSizePixel, fade.BackgroundColor3, fade.ZIndex = "NameFade", 0, BLACK, face.ZIndex + 3
    fade.AnchorPoint, fade.Position = Vector2.new(0, 1), UDim2.fromScale(0, 1)
    fade.Size = UDim2.new(1, 0, 0, lineH(nameSize) * rows + 10)
    fade.Active = false
    corner(fade)
    local fg = Instance.new("UIGradient")
    fg.Rotation, fg.Transparency = 90, NumberSequence.new(1, 0.2)
    fg.Parent = fade
    fade.Parent = face
    local name = K.Text(face, "Name", Rules.shortName(e.name, if small then 7 else 11), nameSize, "body", face.ZIndex + 4)
    name.AnchorPoint, name.Position, name.Size = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -(2 + (rows - 1) * lineH(nameSize))), UDim2.new(1, -4, 0, lineH(nameSize))
    if typeof(o.income) == "string" then
        local inc = K.Text(face, "Income", o.income, nameSize, "income", face.ZIndex + 4)
        inc.AnchorPoint, inc.Position, inc.Size = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -2), UDim2.new(1, -4, 0, lineH(nameSize))
    end
    if typeof(o.count) == "string" then
        local c = K.Text(face, "Count", o.count, nameSize, "title", face.ZIndex + 4)
        c.AnchorPoint, c.Position, c.Size, c.TextXAlignment = Vector2.new(1, 0), UDim2.new(1, -4, 0, 3), UDim2.fromOffset(44, lineH(nameSize)), Enum.TextXAlignment.Right
    end

    -- the CAPS modifier words, top left, one under the other, each in its own colour
    local shown, extra = Mod.visible(Mod.words(e), if typeof(o.wordMax) == "number" then o.wordMax else (if small then Mod.MaxWordsSmall else Mod.MaxWords))
    if #shown > 0 or extra > 0 then
        local stack = Instance.new("Frame")
        stack.Name, stack.BackgroundTransparency, stack.ZIndex, stack.Active = "Words", 1, face.ZIndex + 4, false
        stack.Position, stack.Size = UDim2.fromOffset(5, 4), UDim2.new(1, -10, 0, 0)
        stack.AutomaticSize = Enum.AutomaticSize.Y
        local list = Instance.new("UIListLayout")
        list.SortOrder, list.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 1)
        list.Parent = stack
        local h = if small then M.MinWordPx else 16
        for i, w in shown do
            local l = Instance.new("TextLabel")
            l.Name, l.LayoutOrder, l.BackgroundTransparency, l.Text = "Word", i, 1, w.text
            l.FontFace, l.TextScaled, l.TextColor3, l.TextXAlignment = HEAVY, true, Color3.new(1, 1, 1), Enum.TextXAlignment.Left
            l.Size, l.ZIndex = UDim2.new(1, 0, 0, h), stack.ZIndex
            l:SetAttribute("ModWord", true)
            local s = Instance.new("UIStroke")
            s.Thickness, s.Color, s.LineJoinMode = 2.5, BLACK, Enum.LineJoinMode.Round
            s.Parent = l
            local wg = Instance.new("UIGradient")
            wg.Rotation, wg.Color = 90, ColorSequence.new(rgb(w.top), rgb(w.bottom))
            wg.Parent = l
            l.Parent = stack
        end
        if extra > 0 then
            local more = K.Text(stack, "More", "+" .. tostring(extra), math.max(14, h), "hint", stack.ZIndex)
            more.LayoutOrder, more.Size, more.TextXAlignment = #shown + 1, UDim2.new(1, 0, 0, h), Enum.TextXAlignment.Left
        end
        stack.Parent = face
    end
    return root
end

-- The selected / ridden border follows the dino you ride (the border stays 4 px; only its colour changes).
function M.setSelected(card: Instance, e: any, selected: boolean)
    local edge = card:FindFirstChild("Border", true)
    if edge and edge:IsA("UIStroke") then edge.Color = rgb(Mod.borderColour(e, selected)) end
end

-- ONE size for all words of these cards (owner 2026-12-13): each word is measured free, the smallest wins (Mod.evenSize).
local busy: {[Instance]: boolean} = {}
function M.equalize(roots: {Instance})
    local labels: {TextLabel} = {}
    for _, r in roots do
        for _, d in r:GetDescendants() do
            if d:IsA("TextLabel") and d:GetAttribute("ModWord") == true then table.insert(labels, d) end
        end
    end
    if #labels == 0 then return end
    local key = roots[1]
    if busy[key] then return end
    busy[key] = true
    for _, l in labels do
        local c = l:FindFirstChild("ModWordSize")
        if c then c:Destroy() end
    end
    task.defer(function()
        local sizes = {}
        for _, l in labels do
            if l.Parent then table.insert(sizes, l.TextBounds.Y) end
        end
        local size = Mod.evenSize(sizes)
        if size then
            for _, l in labels do
                if l.Parent then
                    local c = Instance.new("UITextSizeConstraint")
                    c.Name, c.MaxTextSize, c.MinTextSize = "ModWordSize", math.max(size, M.MinWordPx), M.MinWordPx -- never under 14 px (docs/72)
                    c.Parent = l
                end
            end
        end
        busy[key] = nil
    end)
end

return M
