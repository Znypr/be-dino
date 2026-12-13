--!strict
-- BD-1473 run HUD v2 (Config.RunHudV3Enabled; OWNER 2026-12-11 rejected the BD-1467 card HUD: "really ugly and bad hud, just learn from ride a
-- dino or steal an egg, and see exactly what they do, copy that here"). Their LAYOUT and BEHAVIOUR with our art (layout reference only).
-- Required ONLY by client/PhoneHud while the flag is on (flag off: never loaded, the HUD is exactly as before). PhoneHud places every piece from
-- Shared/PhoneHudLayout (p.runHud, in a run) and hands the layout over in RunHud.layout; PhoneHud itself draws the stat stack plates. This file
-- draws, in a run only:
--   * the size number's value (Shared/RunHudRules.number = WildCatchRules.playerNumber, BD-1452) and a "+N" pop beside its plate;
--   * the catch hotbar bottom-centre: one dark see-through square per carried catch slot (WildCatchRules CarryMax); a catch fills the next
--     slot with the live 3D portrait (Shared/DinosaurPreview, the Index method), a short name and a border in the species rarity colour, with a
--     small pop. It IS the catch progress: WildTagClient hides its DINOS n/5 plate while this flag is on;
--   * the biome strip at the top middle when a run starts and when the island biome changes (BiomeRotation), then it fades;
--   * the big angled banner for big moments: a new growth step ("BIG!") and a Rare-or-better catch ("EPIC!"), pops and fades;
--   * tips as plain outlined words under the strip: rare spawn news (the BD-1421 RareHatch "spawn" payload); weather news stays the
--     WeatherVisuals title card, and in a run the strip replaces its "<biome> time" card (WeatherVisuals skips it with the flag on);
--   * the first-run world cue "Catch dinos smaller than you!" (a BillboardGui over the nearest smaller wild dino; starter run only).
-- Everything lives under PhoneHud's layer, so MenuManager's HUD veil hides it while a menu is open; the cue also hides while a menu is open.
-- Code only places uploaded pictures, flat see-through plates and outlined words (docs/72): no drawn art. Client presentation only: nothing
-- is stored, sent or decided.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("RunHudRules"))
local L = require(Shared:WaitForChild("PhoneHudLayout"))
local Wild = require(Shared:WaitForChild("WildCatchRules"))
local HubScale = require(Shared:WaitForChild("HubScaleRules"))
local Slots = require(Shared:WaitForChild("AssetSlots"))
local Icons = require(Shared:WaitForChild("UIIconAssets"))
local RarityWord = require(Shared:WaitForChild("RarityWord"))
local Theme = require(Shared:WaitForChild("UITheme"))
local Kit = require(Shared:WaitForChild("ToyboxKit"))
local Preview = require(Shared:WaitForChild("DinosaurPreview"))
local Biome = require(Shared:WaitForChild("BiomeRotation"))
local PrivateState = require(script.Parent:WaitForChild("PrivateState"))

local M = {}
M.slots = Rules.Slots
M.eggsShown = Rules.eggsShown
M.oldBannerShown = Rules.oldBannerShown
M.Plate, M.NumberRGB = Rules.Plate, Rules.NumberRGB
local player = Players.LocalPlayer
local IMG = Slots.Images :: any
local INK = Color3.fromRGB(Kit.Outline[1], Kit.Outline[2], Kit.Outline[3])
local PLATE = Color3.fromRGB(Rules.Plate.rgb[1], Rules.Plate.rgb[2], Rules.Plate.rgb[3]) -- near-black (LEAD review of #806)
local EDGE = Color3.fromRGB(Rules.Plate.edge[1], Rules.Plate.edge[2], Rules.Plate.edge[3])
local UPRIGHT = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local ITALIC = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold, Enum.FontStyle.Italic)
-- BD-1516 (Config.KitTextEnabled, docs/271 s3): the italic label is the big run banner, a title: the kit title face (LuckiestGuy)
if (Config :: any).KitTextEnabled == true then ITALIC = require(Shared:WaitForChild("UiKit")).textFace("title") end
local GOLD = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromHex("#FFF36A")), ColorSequenceKeypoint.new(0.45, Color3.fromHex("#FFD522")),
    ColorSequenceKeypoint.new(1, Color3.fromHex("#FF9D00"))})
local biomeOn = Biome.enabled(Config)

local ctx: any = nil
local lay: any = nil

local function textW(text: string, size: number): number
    local ok, b = pcall(function() return TextService:GetTextSize(text, size, Enum.Font.FredokaOne, Vector2.new(4000, 400)) end)
    return if ok then b.X else #text * size * 0.55
end
local function running(): boolean
    local c = player.Character
    return c ~= nil and c:GetAttribute("RunState") == "Active"
end
local function menuOpen(): boolean
    local gui = ctx and ctx.gui
    local scrim = gui and gui:FindFirstChild("ModalScrim")
    return scrim ~= nil and scrim:IsA("GuiObject") and scrim.Visible
end
local function motion(): boolean
    return Theme.MotionEnabled ~= false and player:GetAttribute("ReduceMotion") ~= true
end
local function place(o: GuiObject, r: any)
    o.Position, o.Size = UDim2.fromOffset(math.floor(r.x + 0.5), math.floor(r.y + 0.5)), UDim2.fromOffset(math.floor(r.w + 0.5), math.floor(r.h + 0.5))
end
-- one HUD word: FredokaOne, white, a dark outline (the kit text style, Kit.stroke)
local function label(parent: Instance, name: string, z: number, italic: boolean?): TextLabel
    local t = Instance.new("TextLabel")
    t.Name, t.BackgroundTransparency, t.FontFace, t.TextColor3, t.ZIndex = name, 1, if italic then ITALIC else UPRIGHT, Color3.new(1, 1, 1), z
    t.TextWrapped, t.Text = false, ""
    local s = Instance.new("UIStroke")
    s.Color, s.Thickness, s.LineJoinMode, s.ApplyStrokeMode = INK, 3, Enum.LineJoinMode.Round, Enum.ApplyStrokeMode.Contextual
    s.Parent = t
    t.Parent = parent
    return t
end
local function sizeText(t: TextLabel, size: number)
    t.TextSize = size
    local s = t:FindFirstChildOfClass("UIStroke")
    if s then s.Thickness = math.max(3, Kit.stroke(size)) end
end
local function plate(parent: Instance, name: string, z: number, transparency: number): Frame
    local f = Instance.new("Frame")
    f.Name, f.BackgroundColor3, f.BackgroundTransparency, f.BorderSizePixel, f.ZIndex = name, PLATE, transparency, 0, z
    f.Parent = parent
    return f
end

-- ================================================================ the catch hotbar
type Slot = {frame: Frame, scale: UIScale, rim: UIStroke, holder: Frame, name: TextLabel, key: string}
local slotUi: {Slot} = {}
local filled: {{species: string?, word: string?}} = {}

local function buildSlots()
    for i = 1, Rules.Slots do
        local f = plate(ctx.root, "HotbarSlot" .. i, 5, Rules.Plate.transparency)
        f.Visible = false
        local corner = Instance.new("UICorner") corner.CornerRadius = UDim.new(0, 6) corner.Parent = f
        local rim = Instance.new("UIStroke") rim.Color, rim.Transparency, rim.Thickness, rim.ApplyStrokeMode = EDGE, Rules.Plate.edgeTransparency, Rules.Plate.edgePx, Enum.ApplyStrokeMode.Border
        rim.Parent = f
        local scale = Instance.new("UIScale") scale.Parent = f
        local holder = Instance.new("Frame")
        holder.Name, holder.BackgroundTransparency, holder.ClipsDescendants, holder.ZIndex = "Portrait", 1, true, 6
        holder.Position, holder.Size = UDim2.fromOffset(2, 2), UDim2.new(1, -4, 1, -4)
        holder.Parent = f
        local name = label(f, "Name", 8)
        name.AnchorPoint, name.Position, name.TextXAlignment = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, 1), Enum.TextXAlignment.Center
        table.insert(slotUi, {frame = f, scale = scale, rim = rim, holder = holder, name = name, key = ""})
    end
end

local function drawSlot(i: number, pop: boolean)
    local ui = slotUi[i]
    if not ui then return end
    local s = filled[i]
    local r = lay and lay.hotbar and lay.hotbar[i]
    local key = if s then tostring(s.species) .. "|" .. tostring(s.word) else ""
    if r then key ..= "|" .. r.w .. "|" .. lay.text.slotName end
    if key == ui.key then return end
    ui.key = key
    for _, child in ui.holder:GetChildren() do child:Destroy() end
    if s == nil then -- empty: the dark see-through square
        ui.rim.Color, ui.rim.Transparency, ui.rim.Thickness = EDGE, Rules.Plate.edgeTransparency, Rules.Plate.edgePx -- the thin light line
        ui.name.Text = ""
        return
    end
    local rank = Rules.slotRank(if s.species then (Config.SpeciesRarities :: any)[s.species] else nil)
    ui.rim.Color, ui.rim.Transparency, ui.rim.Thickness = Theme.RarityColors[rank] or Color3.new(1, 1, 1), 0, 3
    if s.species then
        local view = Preview.add(ui.holder, s.species, "base")
        view.Name, view.Position, view.Size, view.ZIndex = "View", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), 7
    end
    local size = lay and lay.text.slotName or L.MinText
    local full = if s.species then Wild.speciesName(s.species, Config.SpeciesDisplayNames) else "" -- the note names it a moment later
    local room = (if r then r.w else 56) - 4
    local chars = #full
    while chars > 2 and textW(Rules.slotName(full, chars), size) > room do chars -= 1 end
    ui.name.Text = Rules.slotName(full, chars)
    sizeText(ui.name, size)
    ui.name.Size = UDim2.fromOffset(room + 4, math.ceil(size * 1.15))
    if pop and motion() then
        ui.scale.Scale = 1.25
        Theme.animate(ui.scale, 0.22, {Scale = 1})
    end
end

local function placeSlots()
    for i, ui in slotUi do
        local r = lay and lay.hotbar and lay.hotbar[i]
        if r then place(ui.frame, r) end
        drawSlot(i, false)
    end
end

-- ================================================================ the big banner
local big: Frame? = nil
local bigText: TextLabel? = nil
local bigSeq = 0
local function buildBig()
    local f = Instance.new("Frame")
    f.Name, f.BackgroundTransparency, f.ZIndex, f.Visible = "BigBanner", 1, 9, false
    local band = plate(f, "Band", 9, 0.2) -- Ride a Dino 07: a black band behind the words, leaning with them
    band.AnchorPoint, band.Position, band.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 0.62)
    local t = label(f, "Words", 10, true)
    t.AnchorPoint, t.Position, t.Size, t.TextXAlignment = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1), Enum.TextXAlignment.Center
    t.TextScaled = false
    local g = Instance.new("UIGradient") -- a UIGradient multiplies the text colour: the colour lives in the gradient
    g.Color, g.Rotation, g.Parent = GOLD, 90, t
    local scale = Instance.new("UIScale") scale.Parent = f
    f.Rotation = Rules.BigTilt
    f.Parent = ctx.root
    big, bigText = f, t
end
function M.big(text: string)
    local f, t = big, bigText
    if not (f and t and lay and lay.big) or menuOpen() or not running() then return end
    bigSeq += 1
    local seq = bigSeq
    place(f, lay.big)
    t.Text = text
    local size = L.fitText(lay, lay.text.big, textW(text, lay.text.big), lay.big.w * 0.9)
    sizeText(t, size)
    local band = f:FindFirstChild("Band") :: Frame
    band.Size = UDim2.new(0, math.ceil(math.min(lay.big.w, textW(text, size) + size * 1.6)), 0.62, 0)
    band.BackgroundTransparency = 0.2
    t.TextTransparency = 0
    local stroke = t:FindFirstChildOfClass("UIStroke")
    if stroke then stroke.Transparency = 0 end
    f.Visible = true
    local scale = f:FindFirstChildOfClass("UIScale") :: UIScale
    if motion() then
        scale.Scale = 1.5
        Theme.animate(scale, 0.18, {Scale = 1})
    else
        scale.Scale = 1
    end
    task.delay(Rules.BigSeconds, function()
        if seq ~= bigSeq then return end
        Theme.animate(t, 0.3, {TextTransparency = 1})
        Theme.animate(band, 0.3, {BackgroundTransparency = 1})
        if stroke then Theme.animate(stroke, 0.3, {Transparency = 1}) end
        task.delay(0.32, function() if seq == bigSeq then f.Visible = false end end)
    end)
end

-- ================================================================ the biome strip and the tips
local strip: Frame? = nil
local stripSeq = 0
local function buildStrip()
    local f = plate(ctx.root, "BiomeStrip", 6, 0.5)
    f.Visible = false
    local fade = Instance.new("UIGradient") -- soft ends, like Ride a Dino's zone strip
    fade.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.12, 0), NumberSequenceKeypoint.new(0.88, 0), NumberSequenceKeypoint.new(1, 1)})
    fade.Parent = f
    local icon = Instance.new("ImageLabel")
    icon.Name, icon.BackgroundTransparency, icon.ScaleType, icon.AnchorPoint, icon.ZIndex = "Icon", 1, Enum.ScaleType.Fit, Vector2.new(0, 0.5), 7
    icon.Parent = f
    local words = label(f, "Words", 8)
    words.AnchorPoint, words.TextXAlignment = Vector2.new(0, 0.5), Enum.TextXAlignment.Left
    strip = f
end
function M.strip(name: string, iconKey: string?)
    local f = strip
    if not (f and lay and lay.strip) then return end
    stripSeq += 1
    local seq = stripSeq
    local r = lay.strip
    place(f, r)
    local words = f:FindFirstChild("Words") :: TextLabel
    local icon = f:FindFirstChild("Icon") :: ImageLabel
    local id = if iconKey then (Icons :: any)[iconKey] else nil
    local hasIcon = typeof(id) == "string" and string.match(id, "^rbxassetid://%d+$") ~= nil
    icon.Visible = hasIcon
    if hasIcon then icon.Image = id end
    local gap = math.floor(lay.unit + 0.5)
    local size = L.fitText(lay, lay.text.strip, textW(name, lay.text.strip), r.w * 0.7 - r.icon - gap)
    sizeText(words, size)
    words.Text = name
    local tw = math.ceil(textW(name, size))
    local groupW = (if hasIcon then r.icon + gap else 0) + tw
    local x0 = math.floor((r.w - groupW) / 2)
    icon.Position, icon.Size = UDim2.new(0, x0, 0.5, 0), UDim2.fromOffset(r.icon, r.icon)
    words.Position, words.Size = UDim2.new(0, x0 + (if hasIcon then r.icon + gap else 0), 0.5, 0), UDim2.fromOffset(tw + 8, r.h)
    f.BackgroundTransparency, words.TextTransparency, icon.ImageTransparency = 0.5, 0, 0
    local stroke = words:FindFirstChildOfClass("UIStroke")
    if stroke then stroke.Transparency = 0 end
    f.Visible = running()
    task.delay(Rules.StripSeconds, function()
        if seq ~= stripSeq then return end
        Theme.animate(f, 0.5, {BackgroundTransparency = 1})
        Theme.animate(words, 0.5, {TextTransparency = 1})
        Theme.animate(icon, 0.5, {ImageTransparency = 1})
        if stroke then Theme.animate(stroke, 0.5, {Transparency = 1}) end
        task.delay(0.55, function() if seq == stripSeq then f.Visible = false end end)
    end)
end

local tip: TextLabel? = nil
local tipSeq = 0
function M.tip(plain: string)
    local t = tip
    if not (t and lay and lay.tip) or plain == "" then return end
    tipSeq += 1
    local seq = tipSeq
    place(t, lay.tip)
    sizeText(t, L.fitText(lay, lay.text.tip, textW(plain, lay.text.tip), lay.tip.w))
    RarityWord.set(t, plain) -- the rarity word in its colour (rare spawn news)
    t.TextTransparency = 0
    local stroke = t:FindFirstChildOfClass("UIStroke")
    if stroke then stroke.Transparency = 0 end
    t.Visible = running()
    task.delay(Rules.TipSeconds, function()
        if seq ~= tipSeq then return end
        Theme.animate(t, 0.3, {TextTransparency = 1})
        if stroke then Theme.animate(stroke, 0.3, {Transparency = 1}) end
        task.delay(0.32, function() if seq == tipSeq then t.Visible = false end end)
    end)
end

local function hookNews()
    if (Config :: any).WildRareSpawnsEnabled ~= true then return end
    local folder = ReplicatedStorage:WaitForChild("BeDinoRemotes", 60)
    local remote = if folder then folder:WaitForChild("RareHatch", 60) else nil
    if not (remote and remote:IsA("RemoteEvent")) then return end
    local Rare = require(Shared:WaitForChild("WildRareRules"))
    remote.OnClientEvent:Connect(function(data)
        if typeof(data) ~= "table" or data.k ~= "spawn" or not running() then return end
        local line = Rare.lineFromPayload(data)
        if line then M.tip(line) end
    end)
end

-- ================================================================ the size number and its "+N"
local plusLabel: TextLabel? = nil
local plusSeq = 0
local function showPlus(text: string)
    local p = plusLabel
    local row = ctx and ctx.sizeRow :: Frame?
    if not (p and row and lay) or menuOpen() then return end
    plusSeq += 1
    local seq = plusSeq
    local origin = ctx.root.AbsolutePosition
    local size = lay.text.counter
    p.Text = text
    sizeText(p, size)
    p.Position = UDim2.fromOffset(row.AbsolutePosition.X - origin.X + row.AbsoluteSize.X + math.floor(lay.unit + 0.5),
        row.AbsolutePosition.Y - origin.Y + math.floor((row.AbsoluteSize.Y - size * 1.15) / 2))
    p.Size = UDim2.fromOffset(math.ceil(textW(text, size)) + 12, math.ceil(size * 1.15))
    p.TextTransparency = 0
    local stroke = p:FindFirstChildOfClass("UIStroke")
    if stroke then stroke.Transparency = 0 end
    p.Visible = true
    local scale = p:FindFirstChildOfClass("UIScale")
    if scale and motion() then
        scale.Scale = 1.3
        Theme.animate(scale, 0.2, {Scale = 1})
    end
    task.delay(Rules.PopSeconds, function()
        if seq ~= plusSeq then return end
        Theme.animate(p, 0.3, {TextTransparency = 1})
        if stroke then Theme.animate(stroke, 0.3, {Transparency = 1}) end
        task.delay(0.32, function() if seq == plusSeq then p.Visible = false end end)
    end)
end

local function numberNow(c: Model?): number
    if not c then return 0 end
    return Rules.number(c:GetAttribute("SpeciesId"), c:GetAttribute("BigDinosaur"), c:GetAttribute("SizeTag"), c:GetAttribute("GrowthScore"), Config, HubScale)
end

local function watchCharacter(c: Model)
    local lastNumber = numberNow(c)
    local lastGrowth: any = c:GetAttribute("GrowthScore")
    local lastWord = Wild.playerWord(c:GetAttribute("BigDinosaur"), c:GetAttribute("SizeTag"))
    local pending, scheduled = 0, false
    local function refresh()
        local n = numberNow(c)
        local number = ctx and ctx.sizeText :: TextLabel?
        if number then number.Text = tostring(n) end
        local run = c:GetAttribute("RunState") == "Active"
        local growth = c:GetAttribute("GrowthScore")
        local word = Wild.playerWord(c:GetAttribute("BigDinosaur"), c:GetAttribute("SizeTag"))
        if run and n > lastNumber then
            pending += n - lastNumber
            if not scheduled then
                scheduled = true
                task.delay(Rules.MergeSeconds, function()
                    scheduled = false
                    local text = Rules.plusText(pending)
                    pending = 0
                    if text and c.Parent then showPlus(text) end
                end)
            end
        end
        local word2 = Rules.bigPop(lastGrowth, growth, lastWord, word, run)
        if word2 then task.delay(Rules.MergeSeconds + 0.05, function() M.big(word2) end) end
        lastNumber, lastGrowth, lastWord = n, growth, word
    end
    for _, attr in {"GrowthScore", "SpeciesId", "BigDinosaur", "SizeTag", "RunState"} do c:GetAttributeChangedSignal(attr):Connect(refresh) end
    refresh()
    -- the hotbar: catch notes fill the slots in order, the carried count trims them (HOME banks them, a new character starts empty)
    filled = {}
    local waiting: {any} = {} -- catch notes that came before the count opened their slot
    local lastCount = 0
    local seenSeq = c:GetAttribute("WildCatchNoteSeq")
    local function catches()
        local seq = c:GetAttribute("WildCatchNoteSeq")
        local caught = nil
        if typeof(seq) == "number" and seq ~= seenSeq then
            seenSeq = seq
            caught = Rules.parseCatch(c:GetAttribute("WildCatchNote"))
            if caught and #waiting < Rules.Slots then table.insert(waiting, caught) end
        end
        filled = Rules.fill(filled, c:GetAttribute("WildCatchCount"), nil)
        if #filled < lastCount then table.clear(waiting) end -- HOME banked them: old notes never fill the next bag
        lastCount = #filled
        while waiting[1] and Rules.place(filled, waiting[1]) do table.remove(waiting, 1) end
        for i = 1, Rules.Slots do drawSlot(i, i <= #filled) end -- a slot pops only when what it shows changed
        if caught then
            local banner = Rules.catchBanner((Config.SpeciesRarities :: any)[caught.species])
            if banner then M.big(banner) end
        end
    end
    c:GetAttributeChangedSignal("WildCatchNoteSeq"):Connect(catches)
    c:GetAttributeChangedSignal("WildCatchCount"):Connect(catches)
    catches()
end

-- ================================================================ the first-run world cue
local cue: BillboardGui? = nil
local cueShown, cueDone = 0, false
local function buildCue(): BillboardGui
    local k = if lay then lay.unit / 5.6 else 1
    local w, h = math.floor(300 * k + 0.5), math.floor(96 * k + 0.5)
    local floor = if lay and lay.touch then L.PhoneFloor else L.MinText
    local bb = Instance.new("BillboardGui")
    bb.Name, bb.AlwaysOnTop, bb.LightInfluence, bb.ResetOnSpawn, bb.Enabled = "RunHudCue", true, 0, false, false
    bb.Size = UDim2.fromOffset(w, h)
    local size = math.max(floor, math.floor(22 * k + 0.5))
    local t = label(bb, "CueText", 3)
    t.Text, t.Size, t.TextXAlignment = Rules.CueText, UDim2.fromOffset(w, math.floor(size * 1.5)), Enum.TextXAlignment.Center
    sizeText(t, size)
    if IMG.objective_arrow then -- the uploaded objective arrow, turned to point down at the dino
        local s = math.floor(50 * k + 0.5)
        local arrow = Instance.new("ImageLabel")
        arrow.Name, arrow.BackgroundTransparency, arrow.Image, arrow.ScaleType, arrow.ZIndex = "CueArrow", 1, IMG.objective_arrow, Enum.ScaleType.Fit, 3
        arrow.Position, arrow.Size, arrow.Rotation = UDim2.fromOffset(math.floor((w - s) / 2), math.floor(size * 1.6)), UDim2.fromOffset(s, s), 90
        arrow.Parent = bb
    end
    bb.Parent = player:FindFirstChildOfClass("PlayerGui")
    return bb
end
local function cueStep(dt: number)
    local c = player.Character
    local root = c and c:FindFirstChild("HumanoidRootPart")
    local on = Rules.cueOn({starter = PrivateState.num("StarterRun") == 1, runState = c and c:GetAttribute("RunState"),
        caught = c and c:GetAttribute("WildCatchCount"), shown = cueShown, menuOpen = menuOpen(), done = cueDone})
    local target: BasePart? = nil
    if on and c and root and root:IsA("BasePart") then
        local folder = workspace:FindFirstChild(Wild.FolderName)
        local list, parts = {}, {}
        for _, m in (if folder then folder:GetChildren() else {}) do
            local wr = m:FindFirstChild("HumanoidRootPart")
            local n = m:GetAttribute("WildNumber")
            if m:IsA("Model") and wr and wr:IsA("BasePart") and typeof(n) == "number" then
                table.insert(list, {number = n, distance = Wild.planar(root.Position.X, root.Position.Z, wr.Position.X, wr.Position.Z)})
                table.insert(parts, wr)
            end
        end
        local i = Rules.cueTarget(numberNow(c), list)
        if i then target = parts[i] end
    end
    if target then
        local bb = cue or buildCue()
        cue = bb
        if bb.Adornee ~= target then
            bb.Adornee = target
            local model = target.Parent
            local height = 3
            if model and model:IsA("Model") then
                local ok, size = pcall(function() return model:GetExtentsSize() end)
                if ok then height = size.Y end
            end
            bb.StudsOffsetWorldSpace = Vector3.new(0, height * 0.5 + 4.5, 0)
        end
        bb.Enabled = true
        cueShown += dt
    elseif cue then
        cue.Enabled = false
    end
    -- the run that had the cue ended: it never comes back this session
    if cueShown > 0 and (c == nil or c:GetAttribute("RunState") ~= "Active") then cueDone = true end
end

-- ================================================================ wiring
function M.layout(newLay: any)
    lay = newLay
    if not ctx or not (lay and lay.run2) then return end
    placeSlots()
    if cue then cue:Destroy() cue = nil end -- rebuilt at the new size on the next step
end

function M.start(c: any)
    ctx = c
    buildSlots()
    buildBig()
    buildStrip()
    local t = label(ctx.root, "Tip", 8)
    t.TextXAlignment, t.Visible = Enum.TextXAlignment.Center, false
    tip = t
    local p = label(ctx.root, "PlusPop", 9)
    p.TextXAlignment, p.Visible = Enum.TextXAlignment.Left, false
    if (Config :: any).KitTextEnabled == true then p.FontFace = require(Shared:WaitForChild("UiKit")).textFace("number") end -- BD-1516: "+N" is a number
    local g = Instance.new("UIGradient")
    g.Color, g.Rotation, g.Parent = ColorSequence.new(Color3.fromHex("#C8FF7A"), Color3.fromRGB(93, 237, 31)), 90, p
    local scale = Instance.new("UIScale") scale.Parent = p
    plusLabel = p
    player.CharacterAdded:Connect(watchCharacter)
    if player.Character then task.spawn(watchCharacter, player.Character) end
    task.spawn(hookNews)
    task.spawn(function()
        local wasRunning, lastBiome = false, nil :: string?
        local tick = 0.25
        while ctx.root.Parent do
            local run = running()
            local shown = run and lay ~= nil and lay.run2 == true
            for _, ui in slotUi do ui.frame.Visible = shown end
            if not shown then
                if plusLabel then plusLabel.Visible = false end
                if big then big.Visible = false end
                if strip then strip.Visible = false end
                if tip then tip.Visible = false end
            end
            -- the biome strip: entering a run, and the island biome changing in a run
            if biomeOn then
                local bs = Biome.state(Biome.clock(workspace:GetServerTimeNow(), workspace:GetAttribute("BiomeTestOffset"), RunService:IsStudio()))
                local id = if bs.phase ~= "storm" then bs.id else lastBiome -- announced when the storm has cleared (WeatherVisuals' old card moment)
                local name = Rules.biomeStrip(wasRunning, shown, lastBiome, id, Biome.Names)
                if name and id then M.strip(name, Rules.BiomeIcons[id]) end
                lastBiome = id
            end
            wasRunning = shown
            -- weather news stays WeatherVisuals' title card (one announcement per event, never two)
            local ok, err = pcall(cueStep, tick)
            if not ok then warn("[Be Dino] run HUD cue: " .. tostring(err)) end
            task.wait(tick)
        end
    end)
    if lay then M.layout(lay) end
end

return M
