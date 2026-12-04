--!strict
-- BD-1380 (Config.WeatherPackFxEnabled): the mutation strike. When a weather egg mutates mid-run (a new RunEggEvents tag with a mutationId on
-- the OWN dino; FoodService / RunEggTags write it), a short themed sequence from Shared/WeatherPackFx.Strike plays on the dino: the rune
-- circle draws itself, the event strikes down (bolt, ice burst, dust, flame, aurora column, crimson strike, rain), a ground shock ring
-- and motes in the mutation's own MutationLook colours, a soft light flash and, for the stormy ones, a small camera shake.
-- The toast that names the mutation stays in HudV2. Settings Effects Off = nothing, Lite = half the motes; Reduce Motion = nothing.
-- Client presentation only; never touches the server outcome. Flag off: this script returns at once.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local P = require(Shared.WeatherPackFx)
if not P.enabled(Config) then return end
local Look = require(Shared.MutationLook)
local Theme = require(Shared.UITheme)
local Settings = require(Shared.SettingsModel)
local Kit = require(script.Parent.PackFxKit)

local player = Players.LocalPlayer
local folder = Instance.new("Folder")
folder.Name = "LocalMutationStrike"
folder.Parent = workspace
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local shake = 0
RunService:BindToRenderStep("MutationStrikeShake", Enum.RenderPriority.Camera.Value + 2, function(dt)
    if shake <= 0.01 then return end
    shake = math.max(0, shake - dt * 1.6)
    local camera = workspace.CurrentCamera
    if not camera or not Theme.MotionEnabled then return end
    local n = os.clock() * 40
    camera.CFrame *= CFrame.new(math.sin(n * 1.3) * shake * 0.4, math.cos(n * 1.7) * shake * 0.35, 0)
end)

local function groundUnder(root: BasePart, character: Model): Vector3
    rayParams.FilterDescendantsInstances = {character, folder}
    local hit = workspace:Raycast(root.Position, Vector3.new(0, -40, 0), rayParams)
    return if hit then hit.Position else root.Position - Vector3.new(0, 3, 0)
end

local lastStrike = -math.huge
local function play(mutationId: string, character: Model)
    local strike = P.Strike[mutationId]
    local entry = Look.get(mutationId)
    local root = character:FindFirstChild("HumanoidRootPart")
    if not strike or not entry or not root or not root:IsA("BasePart") then return end
    local factor = Settings.factor(Settings.effects())
    if factor <= 0 or not Theme.MotionEnabled then return end
    local now = os.clock()
    if now - lastStrike < P.Budget.strikeCooldown then return end
    lastStrike = now
    local function resolve(slot: string): {number}
        if slot == "white" then return {255, 255, 255} end
        return (entry :: any)[slot] or {255, 255, 255}
    end
    local holder = Kit.holder(folder)
    holder.Position = groundUnder(root, character)
    local light = Instance.new("PointLight")
    light.Color = Look.color(entry.rim)
    light.Range, light.Brightness, light.Shadows = strike.light[2], 0, false
    light.Parent = holder
    for _, h in strike.steps do
        local a = Instance.new("Attachment")
        a.Position = Vector3.new(0, h.lift or 0, 0)
        a.Parent = holder
        local e = Kit.hitEmitter(a, h, resolve)
        e.LockedToPart = h.flat == true or h.count <= 1 -- circle, rings and the strike stay with the dino while it runs
        task.delay(h.delay or 0, function()
            if e.Parent then e:Emit(Kit.count(h, factor)) end
        end)
    end
    if strike.shake > 0 then shake = math.max(shake, strike.shake) end
    local started = os.clock()
    local conn: RBXScriptConnection? = nil
    conn = RunService.Heartbeat:Connect(function()
        local age = os.clock() - started
        if age > strike.seconds + 1.5 or not holder.Parent then
            if conn then conn:Disconnect() end
            holder:Destroy()
            return
        end
        if root.Parent then holder.Position = groundUnder(root, character) end
        -- light: up fast at the strike (0.35 s), then down over light[3] seconds
        local peak, fade = strike.light[1], strike.light[3]
        light.Brightness = if age < 0.35 then peak * age / 0.35 else math.max(0, peak * (1 - (age - 0.35) / fade))
    end)
end

-- watch the own character's RunEggEvents; only tags added while this script watches count (no replay of older tags)
local seen = 0
local watching: RBXScriptConnection? = nil
local function decode(character: Model): {any}
    local ok, tags = pcall(function() return Http:JSONDecode(character:GetAttribute("RunEggEvents") or "[]") end)
    return if ok and typeof(tags) == "table" then tags else {}
end
local function watch(character: Model)
    if watching then watching:Disconnect() end
    seen = #decode(character)
    watching = character:GetAttributeChangedSignal("RunEggEvents"):Connect(function()
        local tags = decode(character)
        if #tags < seen then seen = #tags return end -- a new run starts with an empty list
        local newest: string? = nil
        for i = seen + 1, #tags do
            local id = (tags[i] :: any).mutationId
            if type(id) == "string" and id ~= "" then newest = id end
        end
        seen = #tags
        if newest then play(newest, character) end
    end)
end
player.CharacterAdded:Connect(watch)
if player.Character then watch(player.Character) end
