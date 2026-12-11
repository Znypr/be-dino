--!strict
-- BD-1467 run HUD v3 (Config.RunHudV3Enabled; OWNER 2026-12-11 "Yes, build it" for the mock build/hud-mock; lead answers in docs/115).
-- Required ONLY by client/PhoneHud while the flag is on (flag off: never loaded, the HUD is exactly as before). PhoneHud places every piece from
-- Shared/PhoneHudLayout (p.runHud) and hands the layout over in RunHud.layout; this file draws, in a run only:
--   * the dino card top-left: the uploaded Toybox kit card in the dino's RARITY colour (toybox_card_<rarity>, 9-sliced), a live 3D portrait of
--     the species (Shared/DinosaurPreview, the Index / hatch method), the name, the word chips that apply (size word, Shiny, mutation; kit buttons);
--   * the size number in PhoneHud's SizeCounter row = Shared/RunHudRules.number (WildCatchRules.playerNumber, BD-1452), a "+N" pop when it rises
--     and a "BIG!" pop on a new size step;
--   * the event line at the top middle for RunHudRules.EventSeconds: rare spawn news (the BD-1421 RareHatch "spawn" payload, rebuilt from checked
--     fields by WildRareRules.lineFromPayload) and weather news;
--   * the first-run world cue "Catch dinos smaller than you!" (a BillboardGui over the nearest smaller wild dino; starter run only, nothing stored);
--   * the DINOS n/5 chip (WildTagClient's WildCatchHud) moved under the card where the layout says so (WildTagClient itself is not changed).
-- Everything lives under PhoneHud's layer, so MenuManager's HUD veil hides it while a menu is open; the cue also hides while a menu is open.
-- Code only places, slices and colours uploaded pictures (docs/72): no drawn art. Client presentation only: nothing is stored, sent or decided.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("RunHudRules"))
local L = require(Shared:WaitForChild("PhoneHudLayout"))
local Wild = require(Shared:WaitForChild("WildCatchRules"))
local HubScale = require(Shared:WaitForChild("HubScaleRules"))
local Slots = require(Shared:WaitForChild("AssetSlots"))
local Look = require(Shared:WaitForChild("MutationLook"))
local RarityWord = require(Shared:WaitForChild("RarityWord"))
local Theme = require(Shared:WaitForChild("UITheme"))
local Kit = require(Shared:WaitForChild("ToyboxKit"))
local Preview = require(Shared:WaitForChild("DinosaurPreview"))
local A = require(script.Parent:WaitForChild("KitArt"))
local PrivateState = require(script.Parent:WaitForChild("PrivateState"))

local M = {}
local player = Players.LocalPlayer
local IMG = Slots.Images :: any
local INK = Color3.fromRGB(Kit.Outline[1], Kit.Outline[2], Kit.Outline[3])
local UPRIGHT = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local ITALIC = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold, Enum.FontStyle.Italic)

local ctx: any = nil
local lay: any = nil
local card: Frame? = nil
local cardKey = ""
local cardRight: number? = nil
local eventBox: Frame? = nil
local eventPlain = ""
local eventSeq = 0
local plusLabel: TextLabel? = nil
local bigLabel: TextLabel? = nil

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

-- ================================================================ the dino card
local function cardState(): any
    local c = player.Character
    local species = if c then c:GetAttribute("SpeciesId") else nil
    if typeof(species) ~= "string" or species == "" then species = player:GetAttribute("EquippedSpeciesId") end
    if typeof(species) ~= "string" or species == "" then species = "compy" end
    local mutation = player:GetAttribute("EquippedEventMutation")
    local entry = if typeof(mutation) == "string" then (Look.Entries :: any)[mutation] else nil
    return {
        species = species,
        rank = (Config.SpeciesRarities :: any)[species],
        word = Wild.playerWord(if c then c:GetAttribute("BigDinosaur") else nil, if c then c:GetAttribute("SizeTag") else nil),
        shiny = player:GetAttribute("EquippedShiny") == true,
        mutation = if entry then mutation else "",
        mutationName = if entry then entry.name else "",
    }
end

local function buildCard()
    if not (ctx and lay and lay.card) then return end
    local s = cardState()
    local r = lay.card
    local key = table.concat({s.species, tostring(s.rank), s.word, tostring(s.shiny), s.mutation, r.x, r.y, r.w, r.tile, lay.text.cardName, lay.text.cardChip}, "|")
    if key == cardKey and card and card.Parent then return end
    cardKey = key
    if card then card:Destroy() end
    local f = Instance.new("Frame")
    f.Name, f.BackgroundTransparency, f.BorderSizePixel, f.ZIndex = "DinoCard", 1, 0, 5
    f.Position, f.Size, f.Visible = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.tile), running()
    -- the tile: the kit card in the rarity colour, the live 3D portrait on it
    A.kit(f, "Tile", Rules.cardSlot(s.rank), 0, 0, r.tile, r.tile, 5)
    local holder = A.box(f, "PortraitHolder", 4, 4, r.tile - 8, r.tile - 8, 6)
    holder.ClipsDescendants = true
    local view = Preview.add(holder, s.species, "base")
    view.Name, view.Position, view.Size, view.ZIndex = "Portrait", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), 7
    -- the name: shrinks to fit the card (never under the text floor)
    local x = r.textX
    local room = math.max(20, r.w - x)
    local nameText = Rules.name(s.species, Config.SpeciesDisplayNames)
    local floor = if lay.touch then L.PhoneFloor else L.MinText
    local size = lay.text.cardName
    while size > floor and textW(nameText, size) > room do size -= 1 end
    local name = A.words(f, "Name", nameText, x, 0, room, r.nameH, size, 7)
    name.TextXAlignment = Enum.TextXAlignment.Left
    local right = x + math.min(room, textW(nameText, size))
    -- the chips that apply
    local cx = x
    local chipSize, chipH = lay.text.cardChip, r.chipH
    for _, ch in Rules.chips(s) do
        local w = math.floor(textW(ch.text, chipSize) + chipH * 0.9)
        A.kit(f, "Chip_" .. ch.text, "toybox_button_" .. ch.colour, cx, r.chipsY, w, chipH, 7)
        local t = A.words(f, "ChipText_" .. ch.text, ch.text, cx, r.chipsY - 2, w, chipH - 2, chipSize, 8)
        t.TextXAlignment = Enum.TextXAlignment.Center
        cx += w + math.floor(lay.unit + 0.5)
        right = math.max(right, cx)
    end
    cardRight = r.x + right
    f.Parent = ctx.root
    card = f
end

-- ================================================================ the DINOS n/5 chip (WildTagClient's, moved only)
local DINOS_HOME = UDim2.new(0, 12, 0.5, -90) -- WildTagClient's own spot (AnchorPoint 0, 0.5)
local function placeDinos()
    if not (ctx and lay and lay.dinos) then return end
    local pg = player:FindFirstChildOfClass("PlayerGui")
    local hud = pg and pg:FindFirstChild("WildCatchHud")
    local chip = hud and hud:FindFirstChild("DinosCount")
    if not (hud and hud:IsA("ScreenGui") and chip and chip:IsA("GuiObject")) then return end
    local d, home = lay.dinos, lay.dinosDefault
    if home and d.x == home.x and d.y == home.y then
        if chip.Position ~= DINOS_HOME then chip.Position = DINOS_HOME end
        return
    end
    local off = ctx.gui.AbsolutePosition - hud.AbsolutePosition
    local want = UDim2.fromOffset(math.floor(d.x + off.X + 0.5), math.floor(d.y + off.Y + chip.AbsoluteSize.Y * chip.AnchorPoint.Y + 0.5))
    if chip.Position ~= want then chip.Position = want end
end

-- ================================================================ the event line
local function placeEvent()
    local box = eventBox
    if not (box and lay and lay.card) then return end
    local rect = L.eventLine(lay, textW(eventPlain, lay.text.event), cardRight)
    box.Position, box.Size = UDim2.fromOffset(rect.x, rect.y), UDim2.fromOffset(rect.w, rect.h)
    local icon = box:FindFirstChild("Icon") :: ImageLabel?
    if icon then icon.Position, icon.Size = UDim2.new(0, rect.pad, 0.5, 0), UDim2.fromOffset(rect.icon, rect.icon) end
    local line = box:FindFirstChild("Line") :: TextLabel?
    if line then
        line.TextSize = rect.size
        line.Position, line.Size = UDim2.new(0, rect.pad + rect.icon + math.floor(lay.unit + 0.5), 0.5, 0), UDim2.fromOffset(rect.w - 2 * rect.pad - rect.icon - lay.unit, rect.h)
        local stroke = line:FindFirstChildOfClass("UIStroke")
        if stroke then stroke.Thickness = Kit.stroke(rect.size) end
    end
end

function M.event(plain: string, iconId: string?)
    if not ctx or plain == "" then return end
    if eventBox then eventBox:Destroy() end
    eventSeq += 1
    local seq = eventSeq
    eventPlain = plain
    -- the same see-through cyan capsule as the event banner it replaces (PhoneHud), one line, the rarity word in its colour
    local box = Instance.new("Frame")
    box.Name, box.BackgroundColor3, box.BackgroundTransparency, box.BorderSizePixel, box.ZIndex = "EventLine", Color3.fromHex("#149FC7"), 0.65, 0, 6
    local corner = Instance.new("UICorner") corner.CornerRadius = UDim.new(0.5, 0) corner.Parent = box
    local rim = Instance.new("UIStroke") rim.Color, rim.Transparency, rim.Thickness, rim.ApplyStrokeMode = Color3.fromHex("#C8FFFF"), 0.7, 1, Enum.ApplyStrokeMode.Border
    rim.Parent = box
    if iconId and string.match(iconId, "^rbxassetid://%d+$") then
        local pic = Instance.new("ImageLabel")
        pic.Name, pic.BackgroundTransparency, pic.Image, pic.ScaleType, pic.AnchorPoint, pic.ZIndex = "Icon", 1, iconId, Enum.ScaleType.Fit, Vector2.new(0, 0.5), 7
        pic.Parent = box
    end
    local line = Instance.new("TextLabel")
    line.Name, line.BackgroundTransparency, line.FontFace, line.TextColor3, line.ZIndex = "Line", 1, UPRIGHT, Color3.new(1, 1, 1), 8
    line.AnchorPoint, line.TextXAlignment, line.TextWrapped = Vector2.new(0, 0.5), Enum.TextXAlignment.Left, false
    RarityWord.set(line, plain)
    local stroke = Instance.new("UIStroke")
    stroke.Color, stroke.Thickness, stroke.LineJoinMode, stroke.ApplyStrokeMode = INK, 3, Enum.LineJoinMode.Round, Enum.ApplyStrokeMode.Contextual
    stroke.Parent = line
    line.Parent = box
    box.Visible = running()
    box.Parent = ctx.root
    eventBox = box
    placeEvent()
    task.delay(Rules.EventSeconds, function()
        if seq ~= eventSeq or box.Parent == nil then return end
        Theme.animate(box, 0.3, {BackgroundTransparency = 1})
        Theme.animate(line, 0.3, {TextTransparency = 1})
        task.delay(0.35, function() if seq == eventSeq then box:Destroy() eventBox = nil end end)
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
        if line == nil then return end
        local rarity = if typeof(data.rarity) == "string" then data.rarity else "legendary"
        M.event(line, IMG["rarity_" .. rarity] or IMG.rarity_mythic)
    end)
end

-- ================================================================ the size number and its pops
local function popLabel(name: string, italic: boolean, colours: ColorSequence): TextLabel
    local t = Instance.new("TextLabel")
    t.Name, t.BackgroundTransparency, t.FontFace, t.TextColor3, t.ZIndex, t.Visible = name, 1, if italic then ITALIC else UPRIGHT, Color3.new(1, 1, 1), 9, false
    t.TextXAlignment = Enum.TextXAlignment.Left
    local s = Instance.new("UIStroke")
    s.Color, s.Thickness, s.LineJoinMode, s.ApplyStrokeMode = INK, 4, Enum.LineJoinMode.Round, Enum.ApplyStrokeMode.Contextual
    s.Parent = t
    local g = Instance.new("UIGradient") -- a UIGradient multiplies the text colour: the colour lives in the gradient
    g.Color, g.Rotation, g.Parent = colours, 90, t
    local scale = Instance.new("UIScale") scale.Parent = t
    t.Parent = ctx.root
    return t
end

local popSeq: {[TextLabel]: number} = {}
local function showPop(label: TextLabel?, text: string, sizeShare: number)
    local number = ctx and ctx.sizeText :: TextLabel?
    if not (label and number) or menuOpen() then return end
    popSeq[label] = (popSeq[label] or 0) + 1
    local seq = popSeq[label]
    local origin = ctx.root.AbsolutePosition
    local size = math.max(if lay and lay.touch then L.PhoneFloor else L.MinText, math.floor(number.TextSize * sizeShare + 0.5))
    local x = number.AbsolutePosition.X - origin.X + number.TextBounds.X + math.floor((lay and lay.unit or 5) * 1.5 + 0.5)
    -- "+N" sits right after the number; "BIG!" right after a "+N" that is still up
    if label == bigLabel and plusLabel and plusLabel.Visible then x = plusLabel.AbsolutePosition.X - origin.X + plusLabel.TextBounds.X + math.floor((lay and lay.unit or 5) + 0.5) end
    label.Text, label.TextSize, label.TextTransparency = text, size, 0
    label.Position = UDim2.fromOffset(x, number.AbsolutePosition.Y - origin.Y + math.floor((number.AbsoluteSize.Y - size * 1.15) / 2))
    label.Size = UDim2.fromOffset(math.ceil(textW(text, size)) + 12, math.ceil(size * 1.15))
    local stroke = label:FindFirstChildOfClass("UIStroke")
    if stroke then stroke.Transparency, stroke.Thickness = 0, math.max(3, Kit.stroke(size)) end
    label.Visible = true
    local scale = label:FindFirstChildOfClass("UIScale")
    if scale and motion() then
        scale.Scale = 1.3
        Theme.animate(scale, 0.2, {Scale = 1})
    end
    task.delay(Rules.PopSeconds, function()
        if popSeq[label] ~= seq then return end
        Theme.animate(label, 0.3, {TextTransparency = 1})
        if stroke then Theme.animate(stroke, 0.3, {Transparency = 1}) end
        task.delay(0.32, function() if popSeq[label] == seq then label.Visible = false end end)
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
                    if text and c.Parent then showPop(plusLabel, text, 0.8) end
                end)
            end
        end
        local big = Rules.bigPop(lastGrowth, growth, lastWord, word, run)
        if big then task.delay(Rules.MergeSeconds + 0.05, function() showPop(bigLabel, big, 1.05) end) end
        lastNumber, lastGrowth, lastWord = n, growth, word
        buildCard() -- rebuilt only when what it shows changed (species, word, traits, layout)
    end
    for _, attr in {"GrowthScore", "SpeciesId", "BigDinosaur", "SizeTag", "RunState"} do c:GetAttributeChangedSignal(attr):Connect(refresh) end
    refresh()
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
    local t = A.words(bb, "CueText", Rules.CueText, 0, 0, w, math.floor(size * 1.5), size, 3)
    t.TextXAlignment = Enum.TextXAlignment.Center
    if IMG.objective_arrow then -- the uploaded objective arrow, turned to point down at the dino
        local s = math.floor(50 * k + 0.5)
        local arrow = A.picture(bb, "CueArrow", IMG.objective_arrow, math.floor((w - s) / 2), math.floor(size * 1.6), s, s, 3)
        arrow.Rotation = 90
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
    if not ctx then return end
    buildCard()
    placeDinos()
    placeEvent()
    if cue then cue:Destroy() cue = nil end -- rebuilt at the new size on the next step
end

function M.start(c: any)
    ctx = c
    plusLabel = popLabel("PlusPop", false, ColorSequence.new(Color3.fromHex("#C8FF7A"), Color3.fromRGB(93, 237, 31)))
    bigLabel = popLabel("BigPop", true, ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromHex("#FFF36A")),
        ColorSequenceKeypoint.new(0.45, Color3.fromHex("#FFD522")), ColorSequenceKeypoint.new(1, Color3.fromHex("#FF9D00"))}))
    player.CharacterAdded:Connect(watchCharacter)
    if player.Character then task.spawn(watchCharacter, player.Character) end
    for _, attr in {"EquippedShiny", "EquippedEventMutation", "EquippedSpeciesId"} do player:GetAttributeChangedSignal(attr):Connect(buildCard) end
    task.spawn(hookNews)
    task.spawn(function()
        local lastWeather: any = workspace:GetAttribute("WeatherId")
        local tick = 0.25
        while ctx.root.Parent do
            local run = running()
            if card then card.Visible = run end
            if eventBox then eventBox.Visible = run end
            if not run then
                if plusLabel then plusLabel.Visible = false end
                if bigLabel then bigLabel.Visible = false end
            end
            -- weather news (the banner is gone in a run): one line when an event starts
            local id = workspace:GetAttribute("WeatherId")
            local line = Rules.weatherLine(lastWeather, id, workspace:GetAttribute("WeatherName"))
            lastWeather = id
            if line and run then M.event(line, nil) end
            placeDinos()
            local ok, err = pcall(cueStep, tick)
            if not ok then warn("[Be Dino] run HUD cue: " .. tostring(err)) end
            task.wait(tick)
        end
    end)
    if lay then M.layout(lay) end
end

return M
