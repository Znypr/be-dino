--!strict
-- BD-1395 (docs/261 slice 1, owner 2026-12-10 catch loop): what the player sees of the wild dinos. Client presentation only; the server
-- (WildCatchService) decides every catch. Behind Config.WildCatchEnabled: flag off = this script returns at once and creates nothing.
--  * a size tag over each wild dino: word + number ("Small 74"), green = you can catch it, white = same size, red = bigger than you,
--    shown only within 60 studs or when it is green (gap 12); your number = species base x Normal (Big with the BIG trait) x growth;
--  * a finder arrow at the screen edge to the nearest green dino, and a soft pickup_lo cue when one first comes within 40 studs (gap 1);
--    with a full bag the arrow points HOME (gap 4);
--  * the DINOS n/5 count and the toasts the server's notes ask for ("Caught a Small Raptor!" + pickup_hi, "Bag full! Go HOME",
--    "Too big! Grow first" + ui_click).
-- PLACEHOLDER look (docs/72, no code-drawn final art): tag words in the Theme colours and font, the arrow is the same "▲" glyph the hub
-- guide uses (BD-396), the count is a plain Theme plate. Final tag/plate art is a reviewed art task (docs/261 slice 6).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
if (Config :: any).WildCatchEnabled ~= true then return end

local Rules = require(Shared:WaitForChild("WildCatchRules"))
local HubScale = require(Shared:WaitForChild("HubScaleRules"))
local Guide = require(Shared:WaitForChild("HubGuideRules"))
local Layout = require(Shared:WaitForChild("IslandLayout"))
local SpawnGeometry = require(Shared:WaitForChild("SpawnGeometry"))
local Sfx = require(Shared:WaitForChild("Sfx"))
local Theme = require(Shared:WaitForChild("UITheme"))
local W = Rules.Config
local C = Theme.Colors
local COLOURS = {green = C.accent, white = C.text, red = C.red}
local TAG_PX = 24 -- tag words (handbook text floor is 14 px)
-- BD-1473 (Config.RunHudV3Enabled): the run HUD's catch hotbar shows the carried catches, so the DINOS n/5 plate stays hidden; off = as before
local hotbarOn = (Config :: any).RunHudV3Enabled == true and (Config :: any).PhoneHudZonesEnabled == true
-- BD-1473 (LEAD review of #806): with the run HUD the catch toast is short, "Caught a Compy!" (no size word), and never cut off with "...":
-- a name that would not fit the toast lane gives "Caught a dino!" (RunHudRules.catchTip; measured with TextService, room for "  x9").
local RunHudRules: any = if hotbarOn then require(Shared:WaitForChild("RunHudRules")) else nil
local function laneFits(): ((string) -> boolean)?
    local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
    local hud = if pg then pg:FindFirstChild("BeDinoUI") else nil
    local lane = if hud then hud:GetAttribute("ToastLaneRect") else nil
    local size = if hud then hud:GetAttribute("ToastLaneText") else nil
    local fits = nil
    if typeof(lane) == "Rect" and typeof(size) == "number" then
        local room = lane.Width - math.floor(lane.Height / 2 * 0.9) - 8 -- the lane row: icon (90 % of a line) + a small gap
        fits = function(text: string): boolean
            local w = game:GetService("TextService"):GetTextSize(text .. "  x9", size, Enum.Font.FredokaOne, Vector2.new(10000, 10000)).X
            return w + 6 <= room -- + the text outline
        end
    end
    return fits
end
local function catchTip(speciesName: string): string
    return RunHudRules.catchTip(speciesName, laneFits())
end
local ARROW_MARGIN = 56

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- BD-1421 (docs/261 slice 2, Config.WildRareSpawnsEnabled): a rarity line under the size words in the rarity colour (Common shows none),
-- a soft vertical beam in the rarity colour over an announced dino (everyone, from anywhere) and over an Epic (within 120 studs), plus
-- a rare edge arrow to the announced dino. PLACEHOLDER look: a plain Roblox Beam in the Theme rarity colour and the same arrow glyph;
-- static (no flashing, nothing moves, so Reduce Motion needs nothing else). The catcher's beam pause (5 min) is the server's
-- WildBeamPauseUntil player attribute. Off = none of this is created.
local rareOn = (Config :: any).WildRareSpawnsEnabled == true
local RareRules: any = if rareOn then require(Shared:WaitForChild("WildRareRules")) else nil
local function rarityColour(rarity: any): Color3
    local rank = if rareOn and typeof(rarity) == "string" then RareRules.ColourRank[rarity] else nil
    return (if rank then Theme.RarityColors[rank] else nil) or C.text
end

-- BD-1465 (docs/261 slice 5a, Config.WildCatchTraitsEnabled): the trait line under the tag (an existing uploaded icon + ONE word, highest
-- first: Diamond > Emerald > Gold > Shiny > mutation, from the server's WildTrait attribute) and the wild body look through the existing
-- systems: genes + LowPolyTier stage + baked MutationLook tint (LowPoly.tint, the same path as hatched dinos) and the shiny sparkle
-- (CosmeticEffects). A wild Gold uses the Gold tier look; BD-1424 wires its baked gold textures into that tier path behind
-- Config.GoldBakedTexturesEnabled, so this file needs no branch of its own (nil / off = today's gold look). Off = none of this exists.
local traitsOn = (Config :: any).WildCatchTraitsEnabled == true
local LowPoly: any = if traitsOn then require(Shared:WaitForChild("LowPolyDinos")) else nil
local Effects: any = if traitsOn then require(Shared:WaitForChild("CosmeticEffects")) else nil
local TierLook: any = if traitsOn then require(Shared:WaitForChild("LowPolyTier")) else nil
local MutLook: any = if traitsOn then require(Shared:WaitForChild("MutationLook")) else nil
local TRAIT_PX = 18 -- trait word (>= 14 px)
local function traitColour(id: any): Color3
    if id == "shiny" then return C.gold end
    local tier = TierLook.get(id)
    if tier then return Color3.fromRGB(tier.tint[1], tier.tint[2], tier.tint[3]) end
    local m = MutLook.get(id)
    return if m then MutLook.color(m.badge) else C.text
end

local function toasts(): any?
    local module = script.Parent:FindFirstChild("Toasts")
    if not module then return nil end
    local ok, t = pcall(require, module)
    return if ok and type(t) == "table" and t.layer ~= nil then t else nil -- only after Bootstrap attached the toast stack
end

local function notify(text: string, colour: Color3, key: string, icon: string?)
    local t = toasts()
    if t then pcall(t.notify, text, colour, {key = key, icon = icon}) end
end

-- ---------------------------------------------------------------- HUD: arrow + DINOS count
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder = "WildCatchHud", false, true, 30
local arrow = Instance.new("TextLabel") -- PLACEHOLDER arrow glyph (same as the BD-396 hub guide) until a drawn arrow icon exists
arrow.Name, arrow.Text, arrow.TextSize, arrow.Font = "FinderArrow", "▲", 38, Enum.Font.GothamBold
arrow.TextColor3, arrow.TextStrokeColor3, arrow.TextStrokeTransparency = C.accent, C.outline, 0.2
arrow.BackgroundTransparency, arrow.Size, arrow.AnchorPoint, arrow.Visible = 1, UDim2.fromOffset(48, 48), Vector2.new(.5, .5), false
arrow.Parent = gui
local homeWord = Instance.new("TextLabel")
homeWord.Name, homeWord.Text, homeWord.TextSize, homeWord.Font = "FinderHome", "HOME", 18, Enum.Font.FredokaOne
homeWord.TextColor3, homeWord.TextStrokeColor3, homeWord.TextStrokeTransparency = C.gold, C.outline, 0
homeWord.BackgroundTransparency, homeWord.Size, homeWord.AnchorPoint, homeWord.Visible = 1, UDim2.fromOffset(70, 22), Vector2.new(.5, .5), false
homeWord.Parent = gui
local plate = Instance.new("Frame") -- PLACEHOLDER plate (Theme.decorate) until the slice-6 art
plate.Name, plate.AnchorPoint, plate.Position, plate.Size = "DinosCount", Vector2.new(0, .5), UDim2.new(0, 12, .5, -90), UDim2.fromOffset(150, 44)
plate.BackgroundColor3, plate.Visible = C.panel, false
Theme.decorate(plate, 12)
local plateScale = Instance.new("UIScale")
plateScale.Parent = plate
local count = Instance.new("TextLabel")
count.Name, count.Text, count.TextSize, count.Font = "Count", Rules.countText(0), 22, Enum.Font.FredokaOne
count.TextColor3, count.TextStrokeColor3, count.TextStrokeTransparency = C.text, C.outline, 0
count.BackgroundTransparency, count.Size = 1, UDim2.fromScale(1, 1)
count.Parent = plate
plate.Parent = gui
local rareArrow: TextLabel? = nil -- BD-1421: the rare edge arrow (rarity colour), only with the flag on
if rareOn then
    local a = Instance.new("TextLabel")
    a.Name, a.Text, a.TextSize, a.Font = "RareArrow", "▲", 44, Enum.Font.GothamBold
    a.TextStrokeColor3, a.TextStrokeTransparency = C.outline, 0.1
    a.BackgroundTransparency, a.Size, a.AnchorPoint, a.Visible = 1, UDim2.fromOffset(52, 52), Vector2.new(.5, .5), false
    a.Parent = gui
    rareArrow = a
end
gui.Parent = playerGui

-- BD-1421: one beam = an anchored, invisible local part with two attachments 300 studs apart (client only, never replicated).
type BeamRig = {part: Part, beam: Beam}
local function newBeam(name: string): BeamRig
    local part = Instance.new("Part")
    part.Name, part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = name, true, false, false, false
    part.Transparency, part.Size = 1, Vector3.new(0.2, 0.2, 0.2)
    local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
    a1.Position = Vector3.new(0, 300, 0)
    a0.Parent, a1.Parent = part, part
    local beam = Instance.new("Beam")
    beam.Attachment0, beam.Attachment1 = a0, a1
    beam.FaceCamera, beam.Segments, beam.LightEmission, beam.LightInfluence = true, 1, 0.6, 0
    beam.Width0, beam.Width1 = 2.5, 1.5
    beam.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1)}) -- soft, fades upward
    beam.Enabled = false
    beam.Parent = part
    part.Parent = workspace.CurrentCamera or workspace
    return {part = part, beam = beam}
end
local rareBeam: BeamRig? = if rareOn then newBeam("WildRareBeam") else nil
local epicBeams: {[Model]: BeamRig} = {}

-- ---------------------------------------------------------------- tags
type Tag = {board: BillboardGui, label: TextLabel, rarity: TextLabel?}
local tags: {[Model]: Tag} = {}

-- BD-1413 wild tag v2 (Config.WildTagsV2Enabled, docs/264, OWNER 2026-12-13 "similar to what ride a dino does"): a stack of text rows,
-- bottom up: "Required: 27" (number in the catch colour), the species name (white), the rarity word (big, two-tone Theme.RarityGradients;
-- Secret = black word, white outline; only with WildRareSpawnsEnabled), every modifier word in CAPS in its own colour (WildCatchRules.tagMods).
-- Fixed-pixel BillboardGui (text never under 14 px), black outlines, no panel. Off = today's tag, untouched.
local v2On = (Config :: any).WildTagsV2Enabled == true
local AssetSlots: any = if v2On then require(Shared:WaitForChild("AssetSlots")) else nil
local HEAVY = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local HEAVY_ITALIC = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold, Enum.FontStyle.Italic)
local MOD_STOPS: {[string]: {Color3}} = { -- bright top -> deep bottom; mutations take MutationLook's badge colour (below)
    gold = {Color3.fromRGB(255, 232, 26), Color3.fromRGB(255, 154, 0)}, emerald = {Color3.fromRGB(120, 255, 170), Color3.fromRGB(20, 190, 90)},
    diamond = {Color3.fromRGB(127, 232, 255), Color3.fromRGB(24, 168, 255)}, shiny = {Color3.new(1, 1, 1), Color3.fromRGB(255, 227, 107)},
    size = {Color3.new(1, 1, 1), Color3.fromRGB(225, 225, 225)},
}
local function modStops(key: string): {Color3}
    local stops = MOD_STOPS[key]
    if stops then return stops end
    local m = if MutLook then MutLook.get(key) else nil
    local c = if m then MutLook.color(m.badge) else Color3.new(1, 1, 1)
    return {c:Lerp(Color3.new(1, 1, 1), 0.35), c}
end
local function v2Word(parent: Instance, text: string, px: number, order: number, stops: {Color3}?, font: Font?): TextLabel
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency, l.FontFace, l.TextSize, l.Text, l.LayoutOrder = 1, font or HEAVY, px, text, order
    l.TextColor3, l.AutomaticSize, l.Size = Color3.new(1, 1, 1), Enum.AutomaticSize.XY, UDim2.new()
    local s = Instance.new("UIStroke")
    s.Thickness, s.Color, s.LineJoinMode = if px >= 24 then 3 else 2, Color3.new(0, 0, 0), Enum.LineJoinMode.Round
    s.Parent = l
    if stops then
        local g = Instance.new("UIGradient")
        g.Color, g.Rotation = ColorSequence.new(stops[1], stops[2]), 90
        g.Parent = l
    end
    l.Parent = parent
    return l
end
local function v2Row(parent: Instance, order: number, h: number): Frame
    local r = Instance.new("Frame")
    r.Name, r.BackgroundTransparency, r.Size, r.LayoutOrder = "Row" .. order, 1, UDim2.new(1, 0, 0, h), order
    local l = Instance.new("UIListLayout")
    l.FillDirection, l.HorizontalAlignment, l.VerticalAlignment = Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center
    l.SortOrder, l.Padding, l.Parent = Enum.SortOrder.LayoutOrder, UDim.new(0, 6), r
    r.Parent = parent
    return r
end
local function tagV2(model: Model, root: BasePart, height: number): Tag
    local board = Instance.new("BillboardGui")
    board.Name, board.Adornee, board.AlwaysOnTop, board.LightInfluence = "WildTag", root, true, 0
    board.Size, board.StudsOffsetWorldSpace, board.MaxDistance = UDim2.fromOffset(300, 120), Vector3.new(0, height + 1.2, 0), W.FinderRange
    board.ResetOnSpawn, board.Enabled = false, false
    local stack = Instance.new("Frame")
    stack.Name, stack.BackgroundTransparency, stack.Size = "Stack", 1, UDim2.fromScale(1, 1)
    local list = Instance.new("UIListLayout")
    list.VerticalAlignment, list.HorizontalAlignment, list.SortOrder = Enum.VerticalAlignment.Bottom, Enum.HorizontalAlignment.Center, Enum.SortOrder.LayoutOrder
    list.Parent = stack
    stack.Parent = board
    -- traits off: the server sets no stage / shiny / mutation attributes, so only the size word shows
    local mods = Rules.tagMods(model:GetAttribute("WildStage"), model:GetAttribute("WildShiny"), model:GetAttribute("WildMutation"), model:GetAttribute("WildWord"))
    if #mods > 0 then
        local row = v2Row(stack, 1, 22)
        for i, m in mods do v2Word(row, m.text, 17, i, modStops(m.key)) end
    end
    local rarityLabel: TextLabel? = nil
    local rarity = if rareOn then model:GetAttribute("WildRarity") else nil
    local word = if typeof(rarity) == "string" then RareRules.Names[rarity] else nil
    if typeof(word) == "string" then
        local row = v2Row(stack, 2, 34)
        local secret = rarity == "secret"
        local stops = if secret then nil else Theme.RarityGradients[word]
        local l = v2Word(row, word, 30, 1, if stops then {stops[1], stops[2]} else nil)
        if secret then
            l.TextColor3 = Color3.fromRGB(17, 17, 17)
            local s = l:FindFirstChildOfClass("UIStroke") :: UIStroke
            s.Color, s.Thickness = Color3.new(1, 1, 1), 2.5
        end
        rarityLabel = l
    end
    v2Word(v2Row(stack, 3, 26), Rules.speciesName(model:GetAttribute("WildSpecies"), Config.SpeciesDisplayNames), 21, 1)
    local req = v2Row(stack, 4, 26)
    local reqList = req:FindFirstChildOfClass("UIListLayout")
    if reqList then reqList.Padding = UDim.new(0, 5) end
    v2Word(req, Rules.RequiredWord, 16, 1, nil, HEAVY_ITALIC)
    local growthIcon = (AssetSlots.Images :: any).hud_growth -- the green growth arrows (owner 2026-12-13 "missing the growth icon")
    if typeof(growthIcon) == "string" and string.match(growthIcon, "^rbxassetid://%d+$") then
        local icon = Instance.new("ImageLabel")
        icon.Name, icon.BackgroundTransparency, icon.Size, icon.Image = "GrowthIcon", 1, UDim2.fromOffset(24, 24), growthIcon
        icon.ScaleType, icon.LayoutOrder, icon.Parent = Enum.ScaleType.Fit, 2, req
    end
    local number = v2Word(req, "", 21, 3)
    number.Name = "Number"
    board.Parent = gui
    return {board = board, label = number, rarity = rarityLabel}
end

local function tagFor(model: Model): Tag?
    local existing = tags[model]
    if existing then return existing end
    local root = model:FindFirstChild("HumanoidRootPart")
    if not root or not root:IsA("BasePart") then return nil end
    local height = 3
    local ok, size = pcall(function() return model:GetExtentsSize() end)
    if ok and typeof(size) == "Vector3" then height = math.max(2.5, size.Y - 1.5) end
    if v2On then
        local tag = tagV2(model, root, height)
        tags[model] = tag
        model.Destroying:Once(function()
            tags[model] = nil
            tag.board:Destroy()
            local rig = epicBeams[model]
            if rig then epicBeams[model] = nil rig.part:Destroy() end
        end)
        return tag
    end
    local board = Instance.new("BillboardGui")
    board.Name, board.Adornee, board.AlwaysOnTop, board.LightInfluence = "WildTag", root, true, 0
    board.Size, board.StudsOffsetWorldSpace, board.MaxDistance = UDim2.fromOffset(150, 40), Vector3.new(0, height, 0), W.FinderRange
    board.ResetOnSpawn, board.Enabled = false, false
    local label = Instance.new("TextLabel")
    label.Name, label.BackgroundTransparency, label.Size, label.Font, label.TextSize = "Words", 1, UDim2.fromScale(1, 1), Enum.Font.FredokaOne, TAG_PX
    label.TextStrokeColor3, label.TextStrokeTransparency = C.outline, 0
    label.Parent = board
    local rarityLabel: TextLabel? = nil
    local line = if rareOn then RareRules.tagLine(model:GetAttribute("WildRarity")) else ""
    if line ~= "" then -- BD-1421: the rarity word under the size words, in the rarity colour
        board.Size = UDim2.fromOffset(150, 62)
        label.Size = UDim2.new(1, 0, 0, 40)
        local r = Instance.new("TextLabel")
        r.Name, r.BackgroundTransparency, r.Position, r.Size = "Rarity", 1, UDim2.fromOffset(0, 40), UDim2.new(1, 0, 0, 22)
        r.Font, r.TextSize, r.Text, r.TextColor3 = Enum.Font.FredokaOne, 18, line, rarityColour(model:GetAttribute("WildRarity"))
        r.TextStrokeColor3, r.TextStrokeTransparency = C.outline, 0
        r.Parent = board
        rarityLabel = r
    end
    local trait = if traitsOn then model:GetAttribute("WildTrait") else nil
    if typeof(trait) == "string" and Rules.TraitNames[trait] then -- BD-1465: icon + one word, in the trait's own colour
        local top = if rarityLabel then 62 else 40
        board.Size = UDim2.fromOffset(150, top + 24)
        label.Size = UDim2.new(1, 0, 0, 40)
        local row = Instance.new("Frame")
        row.Name, row.BackgroundTransparency, row.Position, row.Size = "Trait", 1, UDim2.fromOffset(0, top), UDim2.new(1, 0, 0, 24)
        local layout = Instance.new("UIListLayout")
        layout.FillDirection, layout.HorizontalAlignment, layout.VerticalAlignment = Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center
        layout.SortOrder, layout.Padding, layout.Parent = Enum.SortOrder.LayoutOrder, UDim.new(0, 4), row
        local iconId = Theme.ImageIds[Rules.TraitIcons[trait]]
        if typeof(iconId) == "string" and iconId ~= "" then
            local icon = Instance.new("ImageLabel")
            icon.Name, icon.BackgroundTransparency, icon.Size, icon.Image = "Icon", 1, UDim2.fromOffset(22, 22), iconId
            icon.ScaleType, icon.LayoutOrder, icon.Parent = Enum.ScaleType.Fit, 1, row
        end
        local word = Instance.new("TextLabel")
        word.Name, word.BackgroundTransparency, word.AutomaticSize, word.Size = "Word", 1, Enum.AutomaticSize.X, UDim2.fromOffset(0, 22)
        word.Font, word.TextSize, word.Text, word.TextColor3 = Enum.Font.FredokaOne, TRAIT_PX, Rules.TraitNames[trait], traitColour(trait)
        word.TextStrokeColor3, word.TextStrokeTransparency, word.LayoutOrder, word.Parent = C.outline, 0, 2, row
        row.Parent = board
    end
    board.Parent = gui
    local tag = {board = board, label = label, rarity = rarityLabel}
    tags[model] = tag
    model.Destroying:Once(function()
        tags[model] = nil
        board:Destroy()
        local rig = epicBeams[model]
        if rig then epicBeams[model] = nil rig.part:Destroy() end
    end)
    return tag
end

-- BD-1465: the wild body look, once per model (retried each step until the low-poly visual has streamed in). Client-local changes only.
local looked: {[Model]: boolean} = setmetatable({}, {__mode = "k"}) :: any
local function applyLook(model: Model)
    if not traitsOn or looked[model] then return end
    local root = model:FindFirstChild("HumanoidRootPart")
    local visual = model:FindFirstChild("WildVisual")
    if not root or not root:IsA("BasePart") or (model:GetAttribute("NpcLowPoly") == true and not visual) then return end
    looked[model] = true
    local stage = model:GetAttribute("WildStage")
    local tier = TierLook.get(stage)
    if visual and visual:GetAttribute("LowPoly") == true then
        local raw = model:GetAttribute("WildGenes")
        local okGenes, genes = pcall(function() return game:GetService("HttpService"):JSONDecode(if typeof(raw) == "string" then raw else "") end)
        if tier then visual:SetAttribute("LPTier", tier.id) end
        local mutation = model:GetAttribute("WildMutation")
        if not tier and MutLook.get(mutation) then visual:SetAttribute("LPMutation", mutation) end -- baked into the genes bake (BD-518)
        if okGenes and typeof(genes) == "table" then LowPoly.tint(visual, genes) elseif tier then LowPoly.applyTier(visual, tier.id) end
    end
    if model:GetAttribute("WildShiny") == true and Theme.MotionEnabled ~= false then Effects.create(root, nil, nil, nil, true) end -- the shiny sparkle
end

local function hideAll()
    for _, tag in tags do tag.board.Enabled = false end
    arrow.Visible, homeWord.Visible, plate.Visible = false, false, false
    if rareArrow then rareArrow.Visible = false end
    if rareBeam then rareBeam.beam.Enabled = false end
    for _, rig in epicBeams do rig.beam.Enabled = false end
end

-- ---------------------------------------------------------------- notes from the server (toasts + sounds)
local seenSeq, seenCharacter = 0, nil :: Model?
local lastCount = 0
local function readNotes(character: Model)
    if character ~= seenCharacter then
        seenCharacter, seenSeq, lastCount = character, (character:GetAttribute("WildCatchNoteSeq") :: number?) or 0, 0
        count.Text = Rules.countText(0) -- a new run starts with an empty bag
    end
    local seq = character:GetAttribute("WildCatchNoteSeq")
    if typeof(seq) ~= "number" or seq <= seenSeq then return end
    seenSeq = seq
    local text = character:GetAttribute("WildCatchNote")
    if typeof(text) ~= "string" then return end
    -- BD-1471: an optional 4th field = the special trait (Diamond / Emerald / Gold / Shiny, sent only with WildCatchTraitsEnabled)
    local kind, word, species, trait = string.match(text, "^(%a+)|(%a+)|([%w_]+)|?(%a*)$")
    if kind == "caught" then
        local name = Rules.speciesName(species, Config.SpeciesDisplayNames)
        -- BD-1471: a Gold+ / Shiny catch gets ONE special toast INSTEAD of the plain one ("Caught a Gold Raptor!", the trait's own icon);
        -- in the run HUD's lane a line that would not fit says "Caught a Gold dino!" (never two lines for one catch, never cut off)
        local special = if traitsOn then Rules.traitCaughtText(trait, name) else nil
        if special then
            local fits = if hotbarOn then laneFits() else nil
            if fits and not fits(special) then special = Rules.traitCaughtText(trait, "dino") end
            notify(special :: string, C.gold, (if hotbarOn then "wild_catch_" .. species else "wild_catch") .. "_" .. trait, Rules.TraitIcons[trait])
        else
            notify(if hotbarOn then catchTip(name) else Rules.caughtText(word, name), C.gold, if hotbarOn then "wild_catch_" .. species else "wild_catch") -- BD-1473: "x2" only for the same species
        end
        Sfx.play("pickup_hi")
        local n = character:GetAttribute("WildCatchCount")
        if Rules.bagFull(n) then notify(Rules.Notes.full, C.gold, "wild_full") end
    elseif Rules.Notes[text] then
        notify(Rules.Notes[text], if text == "too_big" then C.red else C.gold, "wild_" .. text)
        if text == "too_big" then Sfx.play("ui_click") end
    end
end

-- ---------------------------------------------------------------- the loop
local home = SpawnGeometry.islandPoint(Layout)
local cueInside, lastCue = false, 0
local folder: Instance? = nil

local function step()
    local character = player.Character
    local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
    if not character or not root or not root:IsA("BasePart") or character:GetAttribute("RunState") ~= "Active" then
        hideAll()
        return
    end
    readNotes(character)
    local carriedNow = character:GetAttribute("WildCatchCount")
    local n = if typeof(carriedNow) == "number" then carriedNow else 0
    plate.Visible = not hotbarOn -- BD-1473: with the run HUD v2 the catch hotbar (client/RunHud) is the count
    if n ~= lastCount then
        count.Text = Rules.countText(n)
        if n > lastCount and Theme.MotionEnabled then
            plateScale.Scale = 1.15
            Theme.animate(plateScale, .25, {Scale = 1})
        end
        lastCount = n
    end
    local mine = Rules.playerNumber(character:GetAttribute("SpeciesId"), Rules.playerWord(character:GetAttribute("BigDinosaur"),
        character:GetAttribute("SizeTag")), character:GetAttribute("GrowthScore"), Config, HubScale, character:GetAttribute("CatchRarity")) -- BD-1452: the one shared helper (BD-1419: drawn growth)
    local me = root.Position
    folder = folder or workspace:FindFirstChild(Rules.FolderName)
    local greens = {}
    for _, model in (if folder then folder:GetChildren() else {}) do
        local theirs = model:GetAttribute("WildNumber")
        local wildRoot = model:FindFirstChild("HumanoidRootPart")
        if model:IsA("Model") and typeof(theirs) == "number" and wildRoot and wildRoot:IsA("BasePart") then
            local p = wildRoot.Position
            local d = Rules.planar(me.X, me.Z, p.X, p.Z)
            local colour = Rules.tagColour(mine, theirs)
            applyLook(model) -- BD-1465 (flag off: returns at once)
            local tag = tagFor(model)
            if tag then
                local show = Rules.tagVisible(d, colour)
                tag.board.Enabled = show
                if show then
                    -- BD-1413 v2: the bottom line holds only the number (the size word sits in the CAPS row)
                    tag.label.Text = if v2On then Rules.requiredNumber(theirs) else Rules.tagText(model:GetAttribute("WildWord"), theirs)
                    tag.label.TextColor3 = COLOURS[colour] or C.text
                end
            end
            if colour == "green" then table.insert(greens, {x = p.X, z = p.Z, y = p.Y, id = model}) end
            if rareOn and model:GetAttribute("WildRarity") == "epic" then -- BD-1421: Epic = a local beam within 120 studs only
                local rig = epicBeams[model]
                local show = RareRules.beamVisible("epic", d, nil, nil)
                if show and not rig then
                    rig = newBeam("WildEpicBeam")
                    rig.beam.Color = ColorSequence.new(rarityColour("epic"))
                    epicBeams[model] = rig
                end
                if rig then
                    rig.beam.Enabled = show
                    if show then rig.part.CFrame = CFrame.new(p) end
                end
            end
        end
    end
    local target = Rules.finderTarget(n, me.X, me.Z, greens, {x = home.X, z = home.Z})
    if rareOn and RareRules.starterGoHome(character:GetAttribute("WildStarter"), n) then -- BD-1421 gap 8: first catch, then HOME
        target = {kind = "home", x = home.X, z = home.Z}
    end
    if rareOn and rareBeam and rareArrow then -- BD-1421: the announced dino's beam and edge arrow, from the folder attributes
        local spot = if folder then folder:GetAttribute("WildRareSpot") else nil
        local rarity = if folder then folder:GetAttribute("WildRareRarity") else nil
        local now = workspace:GetServerTimeNow()
        local pause = player:GetAttribute("WildBeamPauseUntil")
        local show = typeof(spot) == "Vector3" and RareRules.isAnnounced(rarity) and RareRules.beamVisible(rarity, nil, now, pause)
        rareBeam.beam.Enabled = show
        rareArrow.Visible = false
        local cam = workspace.CurrentCamera
        if show and cam then
            local colour = rarityColour(rarity)
            rareBeam.beam.Color = ColorSequence.new(colour)
            rareBeam.part.CFrame = CFrame.new(spot)
            local view = cam:WorldToViewportPoint(spot + Vector3.new(0, 3, 0))
            local size = cam.ViewportSize
            local a = Guide.edgeArrow(view.X, view.Y, view.Z, size.X, size.Y, ARROW_MARGIN + 40)
            if a.visible then
                rareArrow.Visible, rareArrow.TextColor3 = true, colour
                rareArrow.Position, rareArrow.Rotation = UDim2.fromOffset(a.x, a.y), a.angle
            end
        end
    end
    local due, inside = Rules.cueDue(if target and target.kind == "dino" then target.distance else nil, cueInside)
    cueInside = inside
    if due and os.clock() - lastCue >= W.CueGapSeconds then
        lastCue = os.clock()
        Sfx.play("pickup_lo")
    end
    local camera = workspace.CurrentCamera
    if target and camera then
        local y = if target.kind == "home" then home.Y + 3 else me.Y
        local view = camera:WorldToViewportPoint(Vector3.new(target.x, y, target.z))
        local size = camera.ViewportSize
        local a = Guide.edgeArrow(view.X, view.Y, view.Z, size.X, size.Y, ARROW_MARGIN)
        arrow.Visible = a.visible
        arrow.TextColor3 = if target.kind == "home" then C.gold else C.accent
        homeWord.Visible = a.visible and target.kind == "home"
        if a.visible then
            arrow.Position, arrow.Rotation = UDim2.fromOffset(a.x, a.y), a.angle
            homeWord.Position = UDim2.fromOffset(a.x, a.y + 30)
        end
    else
        arrow.Visible, homeWord.Visible = false, false
    end
end

while gui.Parent do
    local ok, err = pcall(step)
    if not ok then warn("[Be Dino] wild tags: " .. tostring(err)) end
    task.wait(0.15)
end
