--!strict
-- BD-1314 (docs/250 S1): the biome clock on the server. Publishes CurrentBiome / NextBiome / BiomeChangeAt / BiomePhase on workspace (the
-- contract other systems read, docs/250 s4) and blends the island's terrain colours into the next biome inside the storm (Shared/BiomeRotation).
-- Light, fog, grade and the storm are client-side (WeatherVisuals). No-op unless Config.WorldV3Enabled and Config.BiomeRotationEnabled.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Biome = require(ReplicatedStorage.Shared.BiomeRotation)
local Toon = require(ReplicatedStorage.Shared.WorldToon)
local Veg = require(ReplicatedStorage.Shared.VegetationV2)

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
            local hidden = Veg.kitHidden(biome, slot, roll, nil)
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
            task.wait(if from ~= to then .25 else 1)
        end
    end)
end

return BiomeService
