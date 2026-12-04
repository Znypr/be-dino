--!strict
-- BD-1314 (docs/250 S1): the biome clock on the server. Publishes CurrentBiome / NextBiome / BiomeChangeAt / BiomePhase on workspace (the
-- contract other systems read, docs/250 s4) and blends the island's terrain colours into the next biome inside the storm (Shared/BiomeRotation).
-- Light, fog, grade and the storm are client-side (WeatherVisuals). No-op unless Config.WorldV3Enabled and Config.BiomeRotationEnabled.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Biome = require(ReplicatedStorage.Shared.BiomeRotation)
local Toon = require(ReplicatedStorage.Shared.WorldToon)
local Veg = require(ReplicatedStorage.Shared.VegetationV2)
local Rules = require(ReplicatedStorage.Shared.BiomeRules)
local V3 = require(ReplicatedStorage.Shared.WorldV3)

-- BD-1342 (docs/253 base slice): the lagoon disc (Arena tags it Lagoon) takes each biome's water: level, size, material and tint, gliding
-- inside the storm (BiomeRules.waterAt). Look only: the disc never collides here (the ice floor is BD-1343) and no food moves or is added.
-- Returns false while the disc is not built yet (try again next pass).
local function setWater(now: number): boolean
    local arena = workspace:FindFirstChild("BeDinoArena")
    if not arena then return false end
    local disc: BasePart? = nil
    for _, d in arena:GetChildren() do
        if d:IsA("BasePart") and d:GetAttribute("Lagoon") == true then disc = d break end
    end
    if not disc then return false end
    local pool = V3.Pools[1]
    local w = Rules.waterAt(now)
    local y, dx, dz = Rules.disc(pool, w)
    disc.Size = Vector3.new(disc.Size.X, dx, dz) -- BD-1359: the same axes as Arena.pools: Size (thickness, rx * 2, rz * 2), then turned on its side (Y = world X)
    disc.CFrame = CFrame.new(pool.x, y, pool.z) * CFrame.Angles(0, 0, math.pi / 2)
    disc.Material = (Enum.Material :: any)[w.material]
    disc.Color = Color3.fromRGB(w.color[1], w.color[2], w.color[3])
    disc.Transparency = w.transparency
    -- terrain water (the sea and the lagoon surface over the disc) glides with the biome too; meadow = IslandTerrain's built water
    local terrain = workspace.Terrain
    terrain.WaterColor = Color3.fromRGB(w.sea[1], w.sea[2], w.sea[3])
    terrain.WaterTransparency = w.seaClear
    workspace:SetAttribute("BiomeWater", w.material)
    return true
end

-- BD-1321 slice 2: the trunk colliders of the trees the current biome kit hides (VegetationV2.kitHidden, the same answer the client swap uses)
-- stop colliding, so a desert or volcano with open ground has no invisible walls. Only boxes Arena tagged (KitSlot / KitRoll) are touched.
local function setColliders(biome: string): number
    local arena = workspace:FindFirstChild("BeDinoArena")
    local kit = arena and arena:FindFirstChild("WorldKit")
    if not kit then return -1 end -- not built yet: try again next pass
    local off = 0
    for _, d in kit:GetDescendants() do
        local slot, roll = d:GetAttribute("KitSlot"), d:GetAttribute("KitRoll")
        if d:IsA("BasePart") and type(slot) == "string" and type(roll) == "number" then
            local hidden = Veg.kitHidden(biome, slot, roll, nil, d:GetAttribute("KitJungle") == true) -- BD-1381: jungle-only trunks collide only in the jungle
            d.CanCollide, d.CanQuery = not hidden, not hidden
            if hidden then off += 1 end
        end
    end
    return off
end

local BiomeService = {}

function BiomeService.start()
    if not Biome.enabled(Config) then return end
    task.spawn(function()
        local t0 = os.clock()
        while not workspace:GetAttribute("IslandTerrainReady") and os.clock() - t0 < 120 do task.wait(.5) end
        local terrain = workspace.Terrain
        -- the base (meadow) colour of each toon material, as the terrain painter left it
        local base: {[string]: {number}} = {}
        for _, name in Toon.materials() do
            local ok, c = pcall(function() return terrain:GetMaterialColor((Enum.Material :: any)[name]) end)
            if ok and typeof(c) == "Color3" then base[name] = {c.R * 255, c.G * 255, c.B * 255} end
        end
        local lastKey, lastBiome = "", ""
        local veg2 = Veg.enabled(Config)
        local identity = Rules.enabled(Config) -- BD-1342: the water rule per biome; off = the lagoon stays exactly as Arena built it
        local lastWater = ""
        while true do
            local now = Biome.clock(workspace:GetServerTimeNow(), workspace:GetAttribute("BiomeTestOffset"), game:GetService("RunService"):IsStudio())
            local s = Biome.state(now)
            workspace:SetAttribute("CurrentBiome", s.id)
            if veg2 and s.id ~= lastBiome then
                local off = setColliders(s.id)
                if off >= 0 then lastBiome = s.id workspace:SetAttribute("BiomeCollidersOff", off) end
            end
            workspace:SetAttribute("NextBiome", s.next)
            workspace:SetAttribute("BiomeChangeAt", s.changeAt)
            workspace:SetAttribute("BiomePhase", s.phase)
            -- terrain colours: written only when the blend moved (inside the storm, 4 times a second) or on the first pass
            local from, to, mix = Biome.mix(now)
            local key = from .. ">" .. to .. ":" .. math.floor(mix * 40)
            if key ~= lastKey then
                lastKey = key
                for name, c in base do
                    local rgb = Biome.terrainColor(name, c, now)
                    terrain:SetMaterialColor((Enum.Material :: any)[name], Color3.fromRGB(rgb[1], rgb[2], rgb[3]))
                end
            end
            -- BD-1342: the lagoon follows the same blend key (written only when it moved, or until the disc exists)
            if identity and key ~= lastWater and setWater(now) then lastWater = key end
            task.wait(if from ~= to then .25 else 1)
        end
    end)
end

return BiomeService
