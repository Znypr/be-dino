--!strict
-- BD-1343 (docs/253 rank 1): the frozen lake. While the lagoon water is ice (tundra), ONE invisible anchored slab sits under the lagoon disc's surface and
-- collides, so dinos walk on the lake. Its friction is low (a little slidy); a Calm motion player's character parts out-weigh it (normal grip).
-- The slab is created once, only collides while the lake is ice, and is never visible. Numbers: Shared/FrozenLakeRules.Ice.
-- Nobody is stuck: the slab is flush with the disc top and wider than the disc (its rim is buried in the shore); swimmers under the surface are lifted onto
-- the ice before it turns solid (and every tick after); the walk-off when it melts is a drop into water. No-op unless BiomeRules.ruleLive("tundra").
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Shared.Config)
local Biome = require(ReplicatedStorage.Shared.BiomeRotation)
local Ice = require(ReplicatedStorage.Shared.FrozenLakeRules)
local PrivateState = require(script.Parent.PrivateState)
local FallRecovery = require(script.Parent.FallRecovery)

local FrozenLakeService = {}

local GRIP_MARK = "IceGrip" -- attribute on a character part whose CustomPhysicalProperties this service changed

local function findDisc(): BasePart?
    local arena = workspace:FindFirstChild("BeDinoArena")
    if not arena then return nil end
    for _, d in arena:GetChildren() do
        if d:IsA("BasePart") and d:GetAttribute("Lagoon") == true then return d end
    end
    return nil
end

local function makeSlab(parent: Instance): Part
    local p = Instance.new("Part")
    p.Name = "FrozenLakeFloor"
    p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
    p.Transparency, p.CastShadow = 1, false
    p.Shape = Enum.PartType.Cylinder
    p.Material = Enum.Material.Ice
    local g = Ice.grip(false)
    p.CustomPhysicalProperties = PhysicalProperties.new(Ice.Ice.density, g.friction, 0, g.weight, 1)
    p.Parent = parent
    return p
end

-- A character part: the calm grip on, or its own physics back (the mark says we changed it).
local function setGrip(part: BasePart, calm: boolean)
    if calm then
        if part:GetAttribute(GRIP_MARK) == true then return end
        local cur = part.CurrentPhysicalProperties
        local g = Ice.grip(true)
        part:SetAttribute(GRIP_MARK, true)
        part.CustomPhysicalProperties = PhysicalProperties.new(cur.Density, g.friction, cur.Elasticity, g.weight, cur.ElasticityWeight)
    elseif part:GetAttribute(GRIP_MARK) == true then
        part:SetAttribute(GRIP_MARK, nil)
        part.CustomPhysicalProperties = nil
    end
end

local function playerCalm(player: Player): boolean
    local raw = PrivateState.get(player, "SettingsJson")
    local settings: any = nil
    if type(raw) == "string" then
        local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
        if ok then settings = decoded end
    end
    return Ice.calm(settings, player:GetAttribute("ReduceMotion"))
end

function FrozenLakeService.start(resetGuard: ((Player) -> ())?)
    if not Ice.enabled(Config) then return end
    task.spawn(function()
        local slab: Part? = nil
        local gripKey: {[Player]: {character: Instance, want: boolean}} = {}
        Players.PlayerRemoving:Connect(function(p) gripKey[p] = nil end)
        while true do
            task.wait(Ice.Ice.tickSeconds)
            local now = Biome.clock(workspace:GetServerTimeNow(), workspace:GetAttribute("BiomeTestOffset"), RunService:IsStudio())
            local solid = Ice.solidAt(now)
            local disc = findDisc()
            if not disc then continue end -- the lagoon is not built yet (or the arena is being rebuilt): try again next pass
            if not slab or slab.Parent == nil then slab = makeSlab(disc.Parent :: Instance) end
            local s = slab :: Part
            if solid then
                -- follow the disc (its size glides inside the storm); same cylinder-on-its-side layout as the disc
                local g = Ice.slab({x = disc.Position.X, y = disc.Position.Y, z = disc.Position.Z, thick = disc.Size.X, sy = disc.Size.Y, sz = disc.Size.Z})
                s.Size = Vector3.new(g.height, g.dy, g.dz)
                s.CFrame = CFrame.new(g.x, g.y, g.z) * CFrame.Angles(0, 0, math.pi / 2)
                -- lift swimmers onto the ice BEFORE it collides, and on every pass after (a root that ended up under the top)
                for _, player in Players:GetPlayers() do
                    local character = player.Character
                    local root = character and character:FindFirstChild("HumanoidRootPart")
                    if character and root and root:IsA("BasePart") and Ice.under(g, root.Position.X, root.Position.Y, root.Position.Z) then
                        -- the one server teleport (FallRecovery): takes the network owner for the move; a few studs up, so no streaming wait
                        FallRecovery.teleport(player, character, character:GetPivot() + Vector3.new(0, Ice.liftTo(g) - root.Position.Y, 0), true)
                        if resetGuard then resetGuard(player) end -- a server move: the movement guard forgets its old baseline
                    end
                end
                s.CanCollide, s.CanQuery = true, true
            elseif s.CanCollide then
                s.CanCollide, s.CanQuery = false, false
            end
            workspace:SetAttribute("FrozenLake", solid)
            -- grip: re-applied only when the character, the ice or the calm setting changed
            for _, player in Players:GetPlayers() do
                local character = player.Character
                local want = solid and playerCalm(player)
                local last = gripKey[player]
                if character and (not last or last.character ~= character or last.want ~= want) then
                    gripKey[player] = {character = character, want = want}
                    for _, d in character:GetDescendants() do
                        if d:IsA("BasePart") then setGrip(d, want) end
                    end
                end
            end
        end
    end)
end

return FrozenLakeService
