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
local ARROW_MARGIN = 56

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function toasts(): any?
    local module = script.Parent:FindFirstChild("Toasts")
    if not module then return nil end
    local ok, t = pcall(require, module)
    return if ok and type(t) == "table" and t.layer ~= nil then t else nil -- only after Bootstrap attached the toast stack
end

local function notify(text: string, colour: Color3, key: string)
    local t = toasts()
    if t then pcall(t.notify, text, colour, {key = key}) end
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
gui.Parent = playerGui

-- ---------------------------------------------------------------- tags
type Tag = {board: BillboardGui, label: TextLabel}
local tags: {[Model]: Tag} = {}

local function tagFor(model: Model): Tag?
    local existing = tags[model]
    if existing then return existing end
    local root = model:FindFirstChild("HumanoidRootPart")
    if not root or not root:IsA("BasePart") then return nil end
    local height = 3
    local ok, size = pcall(function() return model:GetExtentsSize() end)
    if ok and typeof(size) == "Vector3" then height = math.max(2.5, size.Y - 1.5) end
    local board = Instance.new("BillboardGui")
    board.Name, board.Adornee, board.AlwaysOnTop, board.LightInfluence = "WildTag", root, true, 0
    board.Size, board.StudsOffsetWorldSpace, board.MaxDistance = UDim2.fromOffset(150, 40), Vector3.new(0, height, 0), W.FinderRange
    board.ResetOnSpawn, board.Enabled = false, false
    local label = Instance.new("TextLabel")
    label.Name, label.BackgroundTransparency, label.Size, label.Font, label.TextSize = "Words", 1, UDim2.fromScale(1, 1), Enum.Font.FredokaOne, TAG_PX
    label.TextStrokeColor3, label.TextStrokeTransparency = C.outline, 0
    label.Parent = board
    board.Parent = gui
    local tag = {board = board, label = label}
    tags[model] = tag
    model.Destroying:Once(function()
        tags[model] = nil
        board:Destroy()
    end)
    return tag
end

local function hideAll()
    for _, tag in tags do tag.board.Enabled = false end
    arrow.Visible, homeWord.Visible, plate.Visible = false, false, false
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
    local kind, word, species = string.match(text, "^(%a+)|(%a+)|([%w_]+)$")
    if kind == "caught" then
        notify(Rules.caughtText(word, Rules.speciesName(species, Config.SpeciesDisplayNames)), C.gold, "wild_catch")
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
    plate.Visible = true
    if n ~= lastCount then
        count.Text = Rules.countText(n)
        if n > lastCount and Theme.MotionEnabled then
            plateScale.Scale = 1.15
            Theme.animate(plateScale, .25, {Scale = 1})
        end
        lastCount = n
    end
    local mine = Rules.display(Rules.sizeNumber(Rules.baseNumber(character:GetAttribute("SpeciesId"), Config.SpeciesRarities),
        Rules.playerWord(character:GetAttribute("BigDinosaur")), HubScale.drawnGrowthScale(character:GetAttribute("GrowthScore"),
            (Config :: any).SmallSpawnEnabled == true, (Config :: any).SmallSpawnScale))) -- BD-1419: same function as the drawn body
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
            local tag = tagFor(model)
            if tag then
                local show = Rules.tagVisible(d, colour)
                tag.board.Enabled = show
                if show then
                    tag.label.Text = Rules.tagText(model:GetAttribute("WildWord"), theirs)
                    tag.label.TextColor3 = COLOURS[colour] or C.text
                end
            end
            if colour == "green" then table.insert(greens, {x = p.X, z = p.Z, y = p.Y, id = model}) end
        end
    end
    local target = Rules.finderTarget(n, me.X, me.Z, greens, {x = home.X, z = home.Z})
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
