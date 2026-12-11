--!strict
-- BD-1442 (docs/266 s4, OWNER 2026-12-10 "income comes in by itself", Steal-an-Egg reference): ONLY while Config.CrystalPensEnabled (flag off: this
-- script returns on its first lines). Presentation only, nothing is sent or decided:
--   * when a pen plot is paid (the server bumps its "CreditTick", once a minute), every dino in it shows a green "+N" (N = that dino's income
--     per minute, its "Income" attribute) that rises softly and fades. Everyone in the room sees every pen pop (the reference's busy, rich feel);
--     the crystal counter pop is JuicePass's own (crystals rose);
--   * on arrival, when the time away paid something (private PenWelcomeCrystals), one calm line "Your dinos earned N crystals!" at the top.
-- Calm (docs/87): no shake, no flash; Reduce Motion = the number fades in place.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
if (Config :: any).CrystalPensEnabled ~= true or (Config :: any).CaveHub ~= true then return end

local R = require(Shared:WaitForChild("PenRules"))
local Theme = require(Shared:WaitForChild("UITheme"))
local PrivateState = require(script.Parent:WaitForChild("PrivateState"))

local player = Players.LocalPlayer
local GREEN, INK = Color3.fromRGB(116, 236, 84), Theme.Colors.outline
local Pop = {rise = 5, seconds = 1.6, maxDistance = 140, stagger = 0.12, width = 6, height = 3} -- width, height in studs

local function motion(): boolean
    return Theme.MotionEnabled ~= false and GuiService.ReducedMotionEnabled ~= true and player:GetAttribute("ReduceMotion") ~= true
end

local function popAt(dino: Model, amount: number)
    local part = dino.PrimaryPart or dino:FindFirstChildWhichIsA("BasePart", true)
    if not part then return end
    local box, size = dino:GetBoundingBox()
    local board = Instance.new("BillboardGui")
    -- sized in studs (Studio 2026-12-11: 110 x 44 px read tiny from the walkway), centred over the dino's box (not its root part)
    board.Name, board.Size, board.MaxDistance, board.AlwaysOnTop, board.LightInfluence = "PenIncomePop", UDim2.fromScale(Pop.width, Pop.height), Pop.maxDistance, false, 0
    board.StudsOffsetWorldSpace = (box.Position - part.Position) + Vector3.new(0, size.Y * 0.5 + 1.5, 0)
    board.Adornee = part
    local t = Instance.new("TextLabel")
    t.Size, t.BackgroundTransparency, t.Font, t.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true
    t.Text, t.TextColor3 = R.popText(amount), GREEN
    local stroke = Instance.new("UIStroke")
    stroke.Thickness, stroke.Color = 2, INK
    stroke.Parent = t
    t.Parent = board
    board.Parent = player:WaitForChild("PlayerGui")
    local info = TweenInfo.new(Pop.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    if motion() then
        TweenService:Create(board, info, {StudsOffsetWorldSpace = board.StudsOffsetWorldSpace + Vector3.new(0, Pop.rise, 0)}):Play()
    end
    local fade = TweenInfo.new(Pop.seconds * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, Pop.seconds * 0.5) -- full green for the first half
    TweenService:Create(t, fade, {TextTransparency = 1}):Play()
    TweenService:Create(stroke, fade, {Transparency = 1}):Play()
    task.delay(Pop.seconds + 0.1, function() board:Destroy() end)
end

local function popPlot(plot: Instance)
    local n = 0
    for _, d in plot:GetDescendants() do
        if d.Name == "PenDino" and d:IsA("Model") then
            local income = d:GetAttribute("Income")
            if type(income) == "number" and income > 0 then
                task.delay(n * Pop.stagger, popAt, d, income)
                n += 1
            end
        end
    end
end

local function watch(plot: Instance)
    if not plot:IsA("Model") or not string.find(plot.Name, "^HomePlot") then return end
    plot:GetAttributeChangedSignal("CreditTick"):Connect(function() popPlot(plot) end)
    -- slice 3 (docs/266 s6.1 B): the "More room" prompt at a gate is only for that pen's owner; hide it here for everyone else (the server
    -- also refuses anyone but the owner)
    task.spawn(function()
        local mark = plot:WaitForChild("HomeMark", 30)
        local prompt = mark and mark:WaitForChild("BuyPenSpot", 30)
        if not prompt or not prompt:IsA("ProximityPrompt") then return end
        local function mine()
            if prompt.Enabled and plot:GetAttribute("OwnerUserId") ~= player.UserId then prompt.Enabled = false end
        end
        prompt:GetPropertyChangedSignal("Enabled"):Connect(mine)
        plot:GetAttributeChangedSignal("OwnerUserId"):Connect(mine)
        mine()
    end)
end

task.spawn(function()
    local folder = workspace:WaitForChild("BeDinoPens", 120)
    if not folder then return end
    for _, plot in folder:GetChildren() do watch(plot) end
    folder.ChildAdded:Connect(watch)
end)

-- BD-1475 (Studio 2026-12-11): the line drew on top of the "Run Complete!" title. It now waits until no game menu is open (MenuWatch: the
-- BeDinoUI ModalScrim or the Fusion menu), and stays shut for a short settle time so a panel opening just after arrival is caught too.
local MenuWatch = require(script.Parent:WaitForChild("MenuWatch"))
local menuWatch = MenuWatch.watch(player:WaitForChild("PlayerGui"), function() end)
local SETTLE = 0.6
local function waitForNoMenu()
    local quiet = 0
    while quiet < SETTLE do
        if menuWatch.anyOpen() then quiet = 0 else quiet += 0.2 end
        task.wait(0.2)
    end
end

-- the welcome line: one calm banner at the top, once per join
local function show(amount: number, text: string?)
    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "PenWelcome", false, 20
    local t = Instance.new("TextLabel")
    t.AnchorPoint, t.Position, t.Size = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.16), UDim2.fromScale(0.6, 0.07)
    t.BackgroundTransparency, t.Font, t.TextScaled, t.TextColor3 = 1, Enum.Font.FredokaOne, true, GREEN
    t.Text = text or R.welcomeText(amount)
    local stroke = Instance.new("UIStroke")
    stroke.Thickness, stroke.Color = 3, INK
    stroke.Parent = t
    t.Parent = gui
    gui.Parent = player:WaitForChild("PlayerGui")
    task.delay(4, function()
        local info = TweenInfo.new(0.8)
        TweenService:Create(t, info, {TextTransparency = 1}):Play()
        TweenService:Create(stroke, info, {Transparency = 1}):Play()
        task.delay(0.9, function() gui:Destroy() end)
    end)
end
local function welcome(amount: number, text: string?)
    if amount <= 0 then return end
    task.spawn(function()
        waitForNoMenu()
        show(amount, text)
    end)
end
local shown = false
PrivateState.onChanged("PenWelcomeCrystals", function()
    if shown then return end
    local amount = PrivateState.num("PenWelcomeCrystals")
    if amount > 0 then
        shown = true
        welcome(amount)
    end
end)

-- docs/266 s6.1 A (LEAD 2026-12-11): the one-time starter gift. Credited by the server at once; the line waits until the player stands near
-- their own pen, so "Your dinos found 50 crystals!" is said where the dinos are (a fresh player gets it on the first visit home).
local NEAR = 70
local function nearOwnPen(): boolean
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
    local folder = workspace:FindFirstChild("BeDinoPens")
    if not root or not folder then return false end
    for _, plot in folder:GetChildren() do
        local center = plot:GetAttribute("PenCenter")
        if plot:GetAttribute("OwnerUserId") == player.UserId and typeof(center) == "CFrame" then
            return (root.Position - center.Position).Magnitude <= NEAR
        end
    end
    return false
end
local giftShown = false
local function giftCheck()
    local amount = PrivateState.num("PenStarterGift")
    if giftShown or amount <= 0 then return end
    giftShown = true
    task.spawn(function()
        while not nearOwnPen() do task.wait(0.5) end
        welcome(amount, R.starterGiftText(amount))
    end)
end
PrivateState.onChanged("PenStarterGift", giftCheck)
task.defer(giftCheck) -- the server pays at join, often before this script listens (Studio 2026-12-11): read the value already there
