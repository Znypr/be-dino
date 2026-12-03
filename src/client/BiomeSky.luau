--!strict
-- BD-1355 (docs/255 proposal 1, owner 2026-12-03): one Sky in Lighting that shows the current biome's Blender skybox (Shared/BiomeSkies).
-- Started by WeatherVisuals (one line, before it looks up the Sky, so its sun/moon and star logic keeps working on this Sky).
-- The faces change at the storm's midpoint (BiomeSkies.swapTo), so the storm hides the swap. Clouds and Atmosphere stay with WeatherVisuals.
-- Off (Config.BiomeSkyEnabled false, rotation off, or image ids not filled in yet): start() returns nil and creates nothing.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Rotation = require(Shared.BiomeRotation)
local Skies = require(Shared.BiomeSkies)

local BiomeSky = {}

function BiomeSky.start(): Sky?
    if not Skies.enabled(require(Shared.Config)) or not Skies.ready() then return nil end
    local sky = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
    local shown: string? = nil
    local function apply()
        local t = Rotation.clock(workspace:GetServerTimeNow(), workspace:GetAttribute("BiomeTestOffset"), RunService:IsStudio())
        local to = Skies.swapTo(shown, t)
        if not to then return end
        local ids = Skies.ids(to)
        if not ids then return end
        for face, id in ids do (sky :: any)["Skybox" .. face] = id end
        shown = to
    end
    apply() -- the faces are set before the Sky is parented, so the default sky never flashes
    if not sky.Parent then sky.Name = "BiomeSky" sky.Parent = Lighting end
    RunService.Heartbeat:Connect(apply)
    return sky
end

return BiomeSky
