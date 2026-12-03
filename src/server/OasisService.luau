--!strict
-- BD-1346 part 1 (docs/253 s3, owner 2026-12-03): the desert oasis drink, on the server. While the desert is the biome, a dino that walks into
-- the oasis (the lagoon disc BiomeService shrinks) gets +15 % run speed for 30 s, then rests 60 s (numbers and rules: Shared/BiomeRules.Oasis).
-- No-op unless BiomeRules.ruleLive("desert", Config): WorldV3 + BiomeRotation + BiomeIdentityEnabled + BiomeOasisDrinkEnabled.
--
-- How the speed stacks: this module never writes Humanoid.WalkSpeed. It only sets the character attribute OasisSpeedX (1.15 while boosting,
-- else nil). ProgressionService already recomputes WalkSpeed every second from class x gene boost x (weather, potion, mutation) speed and now
-- multiplies this attribute in too, so the drink stacks with those and lets go cleanly (the attribute is cleared when the boost ends, the
-- biome changes or the dino dies or respawns). MovementGuard follows WalkSpeed, so a boosted dino is never flagged.
-- OasisBoost (bool) on the character is the cue the client turns into the "Cool!" toast (client/OasisCue.client.luau).
-- Cheap: one pass four times a second, a distance test per player, no per-frame work. Nothing is lost, saved or paid; the dino can always move.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.BiomeRules)

local STEP = .25

local OasisService = {}

local function lagoon(): BasePart?
    local arena = workspace:FindFirstChild("BeDinoArena")
    if not arena then return nil end
    for _, d in arena:GetChildren() do
        if d:IsA("BasePart") and d:GetAttribute("Lagoon") == true then return d end
    end
    return nil
end

-- In terrain water: the Humanoid is swimming, or the 4-stud voxel at (or just under) the root holds water.
local function wetAt(c: Model?, p: Vector3): boolean
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if hum and hum:GetState() == Enum.HumanoidStateType.Swimming then return true end
    local ok, mats = pcall(function()
        local r = Region3.new(p - Vector3.new(2, 4, 2), p + Vector3.new(2, 0, 2)):ExpandToGrid(4)
        return (workspace.Terrain:ReadVoxels(r, 4))
    end)
    if not ok or not mats then return false end
    -- index loops: the voxel table also carries a Size field (a Vector3), which a generic for would walk into
    local size = mats.Size
    for i = 1, size.X do
        for j = 1, size.Y do
            for k = 1, size.Z do
                if mats[i][j][k] == Enum.Material.Water then return true end
            end
        end
    end
    return false
end

function OasisService.start()
    if not Rules.ruleLive(Rules.OasisBiome, Config) then return end
    local states: {[Player]: Rules.OasisState} = {}
    local boosted: {[Player]: Model} = {}

    local function clear(player: Player)
        local c = boosted[player]
        boosted[player] = nil
        if c and c.Parent then
            c:SetAttribute("OasisSpeedX", nil)
            c:SetAttribute("OasisBoost", nil)
        end
    end

    Players.PlayerRemoving:Connect(function(player)
        clear(player)
        states[player] = nil
    end)

    task.spawn(function()
        local disc: BasePart? = nil
        while true do
            task.wait(STEP)
            local now = os.clock()
            local biome = workspace:GetAttribute("CurrentBiome")
            if typeof(biome) ~= "string" then biome = "" end
            if not disc or not disc.Parent then disc = lagoon() end
            for _, player in Players:GetPlayers() do
                local s = states[player]
                if not s then s = Rules.oasisNew() states[player] = s end
                local c = player.Character
                local root = if c then c:FindFirstChild("HumanoidRootPart") else nil
                local h = if c then c:FindFirstChildOfClass("Humanoid") else nil
                local alive = c ~= nil and root ~= nil and root:IsA("BasePart") and h ~= nil and h.Health > 0 and c:GetAttribute("RunState") == "Active"
                if not alive then
                    -- dead, in the hub or between characters: a running boost stops, the rest keeps counting
                    if boosted[player] or Rules.oasisBoosting(s, now) then
                        Rules.oasisCancel(s, now)
                        clear(player)
                    end
                    continue
                end
                if boosted[player] and boosted[player] ~= c then
                    -- a new character (respawn): the old boost is gone with the old body
                    Rules.oasisCancel(s, now)
                    boosted[player] = nil
                end
                local inWater = false
                if disc and root then
                    local p = (root :: BasePart).Position
                    -- lead Studio pass 2026-12-03: the disc is on sand under the arch; the lagoon players see is terrain water beside it.
                    -- A dino drinks when it is IN terrain water near the lagoon (swimming, or water voxels at its feet).
                    inWater = Rules.nearOasis(disc.Position.X, disc.Position.Z, p.X, p.Z, wetAt(c, p))
                end
                local event = Rules.oasisStep(s, biome, inWater, now)
                if event == "start" and c then
                    boosted[player] = c
                    c:SetAttribute("OasisSpeedX", Rules.oasisSpeedX(s, now))
                    c:SetAttribute("OasisBoost", true)
                elseif event == "end" then
                    clear(player)
                end
            end
        end
    end)
end

return OasisService
