--!strict
-- BD-1317 landmark variants, slice 1 (docs/253, docs/255 finding 1): the lagoon arch and the giant tree take each biome's colours and material
-- on THIS client. The data is Shared/BiomeRules.Landmarks (soft colours, a row per biome and landmark); the glide inside the storm is
-- BiomeRules.landmarkAt, on the same biome clock the light, fog and terrain colours use (BiomeRotation.clock). Look only: existing meshes, no new
-- parts, no collider or server object is touched. A part is first remembered as built (colour, material, texture id, SurfaceAppearance) and
-- put back exactly when the look is "original" (the meadow, or the flag off: the script then returns before it touches anything).
-- The giant tree's visible mesh can be the biome-kit tree BiomeKits adds as a local child (BiomeKitMesh): every MeshPart under the landmark is painted.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rotation = require(Shared:WaitForChild("BiomeRotation"))
local Rules = require(Shared:WaitForChild("BiomeRules"))
if not Rules.landmarksEnabled(Config) then return end

type Saved = {color: Color3, material: Enum.Material, textureId: string, surfaces: {SurfaceAppearance}, surfaceColors: {Color3}}
local saved: {[MeshPart]: Saved} = {}
local landmarkKeys: {[Instance]: string} = {} -- the landmark MeshPart -> its key
local lastLook: {[string]: Rules.LandmarkBlend} = {}

local function remember(part: MeshPart): Saved
    local known = saved[part]
    if known then return known end
    local surfaces, colors = {}, {}
    for _, child in part:GetChildren() do
        if child:IsA("SurfaceAppearance") then
            table.insert(surfaces, child)
            table.insert(colors, child.Color)
        end
    end
    local made: Saved = {color = part.Color, material = part.Material, textureId = part.TextureID, surfaces = surfaces, surfaceColors = colors}
    saved[part] = made
    return made
end

local function paint(part: MeshPart, look: Rules.LandmarkBlend)
    local s = remember(part)
    if look.original then
        part.Color, part.Material, part.TextureID = s.color, s.material, s.textureId
        for i, sa in s.surfaces do
            sa.Color = s.surfaceColors[i]
            sa.Parent = part
        end
        return
    end
    local c = Color3.fromRGB(look.color[1], look.color[2], look.color[3])
    part.Material = if look.material ~= "" then (Enum.Material :: any)[look.material] else s.material
    if look.flat then
        part.TextureID = ""
        for _, sa in s.surfaces do sa.Parent = nil end
        part.Color = c
    else
        part.TextureID = look.texture or s.textureId -- BD-1390: a biome variant texture baked on the same mesh and UVs
        for _, sa in s.surfaces do
            sa.Parent = part
            sa.Color = c
        end
        part.Color = c
    end
end

local function paintTree(root: MeshPart, key: string)
    local look = lastLook[key]
    if not look then return end
    paint(root, look)
    for _, d in root:GetDescendants() do
        if d:IsA("MeshPart") then paint(d, look) end
    end
end

local function track(item: Instance)
    for _, key in Rules.LandmarkKeys do
        if item.Name == key and item:IsA("MeshPart") then
            landmarkKeys[item] = key
            paintTree(item, key)
            item.DescendantAdded:Connect(function(d) -- the biome-kit tree mesh arrives later
                if d:IsA("MeshPart") and lastLook[key] then paint(d, lastLook[key]) end
            end)
        end
    end
end

local lastKey = ""
task.spawn(function()
    local arena = workspace:WaitForChild("BeDinoArena", 120)
    local folder = if arena then arena:WaitForChild("Landmarks", 60) else nil
    if not folder then return end
    for _, child in folder:GetChildren() do track(child) end
    folder.ChildAdded:Connect(track) -- a landmark is placed once its asset has loaded
    while true do
        local now = Rotation.clock(workspace:GetServerTimeNow(), workspace:GetAttribute("BiomeTestOffset"), RunService:IsStudio())
        local from, to, mix = Rotation.mix(now)
        -- written only when the blend moved (inside the storm, 4 times a second) or on the first pass
        local key = from .. ">" .. to .. ":" .. math.floor(mix * 40)
        if key ~= lastKey then
            lastKey = key
            for _, k in Rules.LandmarkKeys do lastLook[k] = Rules.landmarkBlend(from, to, mix, k) end
            for part, k in landmarkKeys do
                if part.Parent then paintTree(part :: MeshPart, k) end
            end
        end
        task.wait(if from ~= to then .25 else 1)
    end
end)
