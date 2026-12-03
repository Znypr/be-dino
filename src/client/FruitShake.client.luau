--!strict
-- BD-1345 (docs/253 Jungle, rank 3): the look of the jungle fruit shake. ONLY while Config.BiomeFruitShakeEnabled is on (flag off: this script
-- returns on its first lines and nothing changes). The server (FruitShakeService) decides the bump and moves the fruits; it then fires
-- BeDinoRemotes.FruitShake with the trunk foot of the tree. This script finds that tree in WorldKit (a Model named like a big canopy tree within
-- 3 studs of that point) and rocks it a few degrees about its foot for about half a second. Reduce Motion = no shake. Client look only: no new
-- parts, no sound, no text, nothing saved; the tree's own pose is restored exactly at the end.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
if (Config :: any).BiomeFruitShakeEnabled ~= true then return end

local Shake = require(Shared:WaitForChild("FruitShakeRules"))
local Theme = require(Shared:WaitForChild("UITheme"))

local player = Players.LocalPlayer
local DURATION = .6 -- seconds
local TILT = math.rad(4) -- the biggest tilt
local NEAR = 220 -- studs: a tree farther than this from the dino is not worth the work
local active: {[Model]: boolean} = {}

local function motion(): boolean
    return Theme.MotionEnabled ~= false and GuiService.ReducedMotionEnabled ~= true and player:GetAttribute("ReduceMotion") ~= true
end

local function findTree(pos: Vector3): Model?
    local arena = workspace:FindFirstChild("BeDinoArena")
    local kit = arena and arena:FindFirstChild("WorldKit")
    if not kit then return nil end
    for _, m in kit:GetChildren() do
        if m:IsA("Model") and Shake.isShakeTree(m.Name) and (m:GetPivot().Position - pos).Magnitude < 3 then return m end
    end
    return nil
end

local function rock(tree: Model)
    active[tree] = true
    local base = tree:GetPivot()
    local t0 = os.clock()
    local conn: RBXScriptConnection
    conn = RunService.Heartbeat:Connect(function()
        local t = (os.clock() - t0) / DURATION
        if t >= 1 or not tree.Parent then
            conn:Disconnect()
            active[tree] = nil
            if tree.Parent then tree:PivotTo(base) end
            return
        end
        local a = math.sin(t * math.pi * 6) * TILT * (1 - t) -- three swings that die away
        tree:PivotTo(base * CFrame.Angles(a, 0, a * .6))
    end)
end

task.spawn(function()
    local remotes = ReplicatedStorage:WaitForChild("BeDinoRemotes", 120)
    local remote = if remotes then remotes:WaitForChild("FruitShake", 120) else nil
    if not remote or not remote:IsA("RemoteEvent") then return end
    remote.OnClientEvent:Connect(function(x: any, y: any, z: any)
        if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" or not motion() then return end
        local c = player.Character
        local root = if c then c:FindFirstChild("HumanoidRootPart") else nil
        local pos = Vector3.new(x, y, z)
        if root and root:IsA("BasePart") and ((root :: BasePart).Position - pos).Magnitude > NEAR then return end
        local tree = findTree(pos)
        if tree and not active[tree] then rock(tree) end
    end)
end)
