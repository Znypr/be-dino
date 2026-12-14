--!strict
-- BD-1443 (docs/266 s4, LEAD 2026-12-10 room mock: "T-Rex / Stegosaurus / Ankylosaurus overlapping"): ONLY while Config.CrystalPensEnabled
-- (flag off: returns on its first lines). One label over each pen dino, docs/264 style: the rarity word in its colour, the big white outlined
-- name, the green "+N / min". Labels never stack across pens: only the pen nearest the camera shows its labels at full size; the others
-- are smaller and fade with distance, and are gone past FadeEnd. Presentation only: it reads the PenDino attributes the server sets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
if (Config :: any).CrystalPensEnabled ~= true or (Config :: any).CaveHub ~= true then return end

local R = require(Shared:WaitForChild("PenRules"))
local RarityWord = require(Shared:WaitForChild("RarityWord"))
local Theme = require(Shared:WaitForChild("UITheme"))

local player = Players.LocalPlayer
local INK, GREEN = Theme.Colors.outline, Color3.fromRGB(116, 236, 84)
-- studs; the board is world-sized (a scale Size), so a far label is small by itself
local L = {width = 12, height = 5.6, farScale = 0.7, fadeStart = 30, fadeEnd = 75, every = 0.2}

type Label = {board: BillboardGui, texts: {TextLabel}, strokes: {UIStroke}, model: Model}
local labels: {[Model]: Label} = {}

local function line(parent: Instance, y: number, h: number, color: Color3, stroke: number): (TextLabel, UIStroke)
    local t = Instance.new("TextLabel")
    t.BackgroundTransparency, t.Size, t.Position = 1, UDim2.fromScale(1, h), UDim2.fromScale(0, y)
    t.Font, t.TextScaled, t.TextColor3 = Enum.Font.FredokaOne, true, color
    local s = Instance.new("UIStroke")
    s.Thickness, s.Color = stroke, INK
    s.Parent = t
    t.Parent = parent
    return t, s
end

local function make(model: Model): Label?
    local root = model.PrimaryPart
    if not root then return nil end
    local board = Instance.new("BillboardGui")
    board.Name, board.Adornee, board.AlwaysOnTop, board.LightInfluence, board.MaxDistance = "PenDinoLabel", root, false, 0, L.fadeEnd + 10
    board.Size = UDim2.fromScale(L.width, L.height)
    local word, colour = RarityWord.get(model:GetAttribute("Rarity"))
    local a, sa = line(board, 0, 0.26, colour, 1.5)
    a.Text = word
    local b, sb = line(board, 0.26, 0.42, Color3.new(1, 1, 1), 2)
    b.Text = tostring(model:GetAttribute("SpeciesName") or "")
    local c, sc = line(board, 0.7, 0.3, GREEN, 1.5)
    c.Text = R.rateText(tonumber(model:GetAttribute("Income")) or 0)
    model:GetAttributeChangedSignal("Income"):Connect(function() c.Text = R.rateText(tonumber(model:GetAttribute("Income")) or 0) end)
    board.Parent = player:WaitForChild("PlayerGui")
    return {board = board, texts = {a, b, c}, strokes = {sa, sb, sc}, model = model}
end

local function heightOf(model: Model): number
    return (tonumber(model:GetAttribute("Height")) or 6) + 2.5 -- the root is at the feet: just over the head
end

-- BD-1548 (OWNER 2026-12-14 via PO, Ride a Dino shot 14): the red "!" over your own pen sign while you can buy more room. The server builds it
-- switched off and sets the plot's "CanBuy"; only the owner's copy shows, bobbing (a local tween, nothing replicated).
local TweenService = game:GetService("TweenService")
local bobbing: {[BillboardGui]: boolean} = {}
local function canBuyCue(plot: Instance)
    local cue = plot:FindFirstChild("PenCanBuy", true)
    if not cue or not cue:IsA("BillboardGui") then return end
    local mine = plot:GetAttribute("OwnerUserId") == player.UserId
    cue.Enabled = mine and plot:GetAttribute("CanBuy") == true
    if cue.Enabled and not bobbing[cue] then
        bobbing[cue] = true
        local up = cue.StudsOffsetWorldSpace + Vector3.new(0, 0.6, 0)
        TweenService:Create(cue, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {StudsOffsetWorldSpace = up}):Play()
    end
end

task.spawn(function()
    while true do
        task.wait(L.every)
        local pens = workspace:FindFirstChild("BeDinoPens")
        if pens then for _, plot in pens:GetChildren() do canBuyCue(plot) end end
        local folder = workspace:FindFirstChild("BeDinoPens")
        local camera = workspace.CurrentCamera
        if not folder or not camera then continue end
        local eye = camera.CFrame.Position
        -- the nearest pen to the camera
        local nearest, best = nil, math.huge
        for _, plot in folder:GetChildren() do
            local center = plot:GetAttribute("PenCenter")
            if typeof(center) == "CFrame" then
                local d = (center.Position - eye).Magnitude
                if d < best then nearest, best = plot, d end
            end
        end
        local seen: {[Model]: boolean} = {}
        for _, plot in folder:GetChildren() do
            for _, pen in plot:GetChildren() do
                for _, model in pen:GetChildren() do
                    if model.Name == "PenDino" and model:IsA("Model") then
                        seen[model] = true
                        local lab = labels[model] or make(model)
                        if not lab then continue end
                        labels[model] = lab
                        local root = model.PrimaryPart
                        local d = if root then (root.Position - eye).Magnitude else math.huge
                        local near = plot == nearest
                        local fade = if near then 0 else math.clamp((d - L.fadeStart) / (L.fadeEnd - L.fadeStart), 0, 1)
                        local k = if near then 1 else L.farScale
                        lab.board.Size = UDim2.fromScale(L.width * k, L.height * k)
                        lab.board.StudsOffsetWorldSpace = Vector3.new(0, heightOf(model), 0)
                        lab.board.Enabled = fade < 1
                        for i, t in lab.texts do
                            t.TextTransparency = fade
                            lab.strokes[i].Transparency = fade
                        end
                    end
                end
            end
        end
        for model, lab in labels do
            if not seen[model] or not model.Parent then lab.board:Destroy() labels[model] = nil end
        end
    end
end)
