--!strict
-- BD-1344 (docs/253 Volcano card): the steam vents on THIS client. The server builds the mounds (workspace.SteamVents, server/SteamVentService) and moves the
-- treats; here each mound gets its own glow (a PointLight, no painted glow) and one steam emitter, driven by the same server-time cycle the server uses
-- (Shared/SteamVentRules.state): 2 s of rising glow and a few wisps = the warning, then a steam burst and, for a dino standing on it, a soft hop.
-- The hop is straight up only (the dino keeps its own sideways speed), small (Gravity 250: under 2 studs), never damages, cannot be repeated for 6 s
-- and is OFF with the Calm motion setting (steam and treats only). There is no camera effect at all, so Reduce Motion has nothing to switch off.
-- Budget: 1 light and 1 emitter per mound, 6 in the volcano, none anywhere else; the burst is smaller on a phone. Returns at once unless the flag is on.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rotation = require(Shared:WaitForChild("BiomeRotation"))
local Rules = require(Shared:WaitForChild("SteamVentRules"))
local Settings = require(Shared:WaitForChild("SettingsModel"))
if not Rules.enabled(Config) then return end

local player = Players.LocalPlayer
local B = Rules.Budget

type Fx = {part: BasePart, index: number, light: PointLight, emitter: ParticleEmitter, cycle: number?, lastHop: number}
local list: {Fx} = {}

local function onPhone(): boolean
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function attach(part: Instance)
    local index = part:GetAttribute("VentIndex")
    if not part:IsA("BasePart") or type(index) ~= "number" then return end
    local mouth = Instance.new("Attachment")
    mouth.Name = "VentMouth"
    mouth.Position = Vector3.new(0, part.Size.Y * .5, 0)
    mouth.Parent = part
    local emitter = Instance.new("ParticleEmitter")
    emitter.Name = "VentSteam"
    emitter.Enabled = false
    emitter.Texture = "rbxasset://textures/particles/smoke_main.dds" -- the built-in soft smoke (the same one the volcano crater uses)
    emitter.Rate = B.warnRate
    emitter.Lifetime = NumberRange.new(B.lifetime - 1, B.lifetime)
    emitter.Speed = NumberRange.new(9, 15)
    emitter.SpreadAngle = Vector2.new(14, 14)
    emitter.Acceleration = Vector3.new(0, 3, 0)
    emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 9)})
    emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, .3), NumberSequenceKeypoint.new(.6, .6), NumberSequenceKeypoint.new(1, 1)})
    emitter.Color = ColorSequence.new(Color3.fromRGB(236, 228, 220), Color3.fromRGB(205, 196, 190))
    emitter.LightInfluence = 1
    emitter.Parent = mouth
    local light = Instance.new("PointLight")
    light.Name = "VentGlow"
    light.Color = Color3.fromRGB(255, 142, 70) -- warm amber (soft colour, no neon white)
    light.Brightness, light.Range, light.Shadows = 0, 10, false
    light.Parent = mouth
    table.insert(list, {part = part, index = index, light = light, emitter = emitter, cycle = nil, lastHop = -100})
end

local function hop(fx: Fx, now: number)
    local calm = Settings.calm()
    local character = player.Character
    local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
    local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
    if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then return end
    if humanoid.FloorMaterial == Enum.Material.Air then return end -- only a dino that stands on the ground gets the hop
    local base = fx.part:GetAttribute("VentBaseY")
    if type(base) ~= "number" then return end
    local p, v = root.Position, root.AssemblyLinearVelocity
    local at = fx.part.Position
    if not Rules.hops(calm, p.X, p.Y, p.Z, at.X, base, at.Z, math.max(v.Y, 0), now - fx.lastHop) then return end
    fx.lastHop = now
    root.AssemblyLinearVelocity = Vector3.new(v.X, Rules.hopUp(v.Y), v.Z) -- straight up only
end

local function step()
    local now = Rotation.clock(workspace:GetServerTimeNow(), workspace:GetAttribute("BiomeTestOffset"), RunService:IsStudio())
    local cycling = Rules.cycling(now)
    local calm = Settings.calm()
    local phone = onPhone()
    for i = #list, 1, -1 do
        local fx = list[i]
        if fx.part.Parent == nil then
            table.remove(list, i)
            continue
        end
        local s = Rules.state(fx.index, now)
        if not cycling then
            fx.light.Brightness = 0
            fx.emitter.Enabled = false
        elseif s.phase == "warn" then
            fx.light.Brightness = 3 * s.glow
            fx.light.Range = 10 + 8 * s.glow
            fx.emitter.Rate = if calm then B.warnRate * .5 else B.warnRate
            fx.emitter.Enabled = true
        else
            fx.emitter.Enabled = false
            local fade = math.clamp(1 - s.sincePuff / .6, 0, 1) -- the glow dies away after the puff
            fx.light.Brightness = 3 * fade
            fx.light.Range = 10 + 8 * fade
            if fx.cycle ~= nil and s.cycle ~= fx.cycle and s.sincePuff < 1.5 then
                fx.emitter:Emit(Rules.burst(phone, calm))
                hop(fx, os.clock())
            end
        end
        fx.cycle = s.cycle
    end
end

local function watch(f: Instance)
    for _, child in f:GetChildren() do attach(child) end
    f.ChildAdded:Connect(attach)
end
-- the folder is removed and made again each time the volcano comes back
local existing = workspace:FindFirstChild("SteamVents")
if existing then watch(existing) end
workspace.ChildAdded:Connect(function(child) if child.Name == "SteamVents" then watch(child) end end)
task.spawn(function()
    while true do
        if #list > 0 then
            step()
            task.wait(.1)
        else
            task.wait(1)
        end
    end
end)
