--!strict
-- BD-1345 (docs/253 Jungle, rank 3): the jungle fruit shake, on the server. While the jungle is the biome, a dino that bumps a big canopy tree
-- (world_tree_canopy_m / _l, the trees the biome kit shows) makes 3 fruits drop on a ring round the trunk, then that tree rests about 30 s.
-- The fruits are MOVED from the food zone round the tree (FoodService.shakeDown), never added: egg pace (docs/119) stays the same.
-- No-op unless BiomeRules.ruleLive("jungle", Config): WorldV3 + BiomeRotation + BiomeIdentityEnabled + BiomeFruitShakeEnabled.
--
-- Cheap: the tree list (a handful of positions out of WorldKit, built once when the jungle is first the biome) lives in a PointGrid; one pass
-- four times a second does one grid query per player, and only while the biome is the jungle. No Touched events, nothing per leaf.
-- A bump fires the RemoteEvent BeDinoRemotes.FruitShake (x, y, z of the trunk foot) so every client can shake that tree a few degrees
-- (client/FruitShake.client.luau); the shake is a look only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.BiomeRules)
local Shake = require(ReplicatedStorage.Shared.FruitShakeRules)
local Veg = require(ReplicatedStorage.Shared.VegetationV2)
local PointGrid = require(ReplicatedStorage.Shared.PointGrid)
local FoodService = require(script.Parent.FoodService)

local STEP = .25

local FruitShakeService = {}

type Entry = {id: string, roll: number, x: number, y: number, z: number, state: Shake.Tree}

-- The tree list: Models in WorldKit that Arena tagged as standing trees (KitLayer "tree") whose kit id is a big canopy tree.
-- nil while WorldKit is not built yet (try again on the next pass).
local function buildGrid(): any?
    local arena = workspace:FindFirstChild("BeDinoArena")
    local kit = arena and arena:FindFirstChild("WorldKit")
    if not kit then return nil end
    local grid = PointGrid.new(16)
    for _, m in kit:GetChildren() do
        local roll = m:GetAttribute("KitRoll")
        if m:IsA("Model") and m:GetAttribute("KitLayer") == "tree" and type(roll) == "number" and Shake.isShakeTree(m.Name) and m:GetAttribute("KitJungle") ~= true then -- BD-1381: the jungle-only layer is scenery, never a shake tree
            local p = m:GetPivot().Position
            local entry: Entry = {id = m.Name, roll = roll, x = p.X, y = p.Y, z = p.Z, state = Shake.newTree()}
            PointGrid.insert(grid, entry, p.X, p.Z)
        end
    end
    return grid
end

function FruitShakeService.start()
    if not Rules.ruleLive(Rules.FruitShake.biome, Config) then return end
    local F = Rules.FruitShake
    local folder = ReplicatedStorage:FindFirstChild("BeDinoRemotes") :: Folder?
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "BeDinoRemotes"
        folder.Parent = ReplicatedStorage
    end
    local remote = Instance.new("RemoteEvent")
    remote.Name = "FruitShake"
    remote.Parent = folder

    task.spawn(function()
        local grid: any? = nil
        local reach = Shake.maxReach()
        while true do
            task.wait(STEP)
            local biome = workspace:GetAttribute("CurrentBiome")
            if biome ~= F.biome then continue end
            if not grid then grid = buildGrid() end
            if not grid then continue end
            local now = os.clock()
            for _, player in Players:GetPlayers() do
                local c = player.Character
                local root = if c then c:FindFirstChild("HumanoidRootPart") else nil
                local h = if c then c:FindFirstChildOfClass("Humanoid") else nil
                if c and root and root:IsA("BasePart") and h and h.Health > 0 and c:GetAttribute("RunState") == "Active" then
                    local p = (root :: BasePart).Position
                    local scale = c:GetAttribute("VisualScale")
                    local s = if type(scale) == "number" then scale else 1
                    PointGrid.query(grid, p.X, p.Z, reach + s * .5, function(item)
                        local e = item :: Entry
                        local near = Shake.inBump(e.x, e.y, e.z, p.X, p.Y, p.Z, s)
                        if not near then return end
                        local hidden = Veg.kitHidden(F.biome, e.id, e.roll, "tree")
                        if Shake.bump(e.state, F.biome, near, hidden, now) then
                            FoodService.shakeDown(e.x, e.z, F.fruits, F.zone, F.drop, F.back)
                            remote:FireAllClients(e.x, e.y, e.z)
                        end
                    end)
                end
            end
        end
    end)
end

return FruitShakeService
