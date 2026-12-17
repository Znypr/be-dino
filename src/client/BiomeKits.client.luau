--!strict
-- BD-1315 (docs/250 S2): the biome-kit swap. The whole World V3 island is one biome at a time (S1, BD-1314, workspace attribute CurrentBiome).
-- When the biome changes (inside the storm, which hides the island), every placed plant and rock slot is re-skinned on THIS client with its
-- biome kit mesh (Shared/VegetationV2 kitVisual), or shows nothing where the kit is sparser (kitHidden, collider-free slots only), or goes back
-- to its own mesh (meadow / no kit piece). Look only: placements, colliders, food and every server object stay exactly as they are; the
-- original mesh is hidden with LocalTransparencyModifier and the kit mesh is a local child of the same model, so WorldCulling (which
-- re-parents whole models) keeps working. Props without the server's Kit attributes (Arena) are never touched. BD-1383: fallen logs
-- (a burnt tree on its side) show the biome's tree lying down outside the volcano.
-- Off unless VegetationV2 (WorldV3 + ToonWorld + VegetationV2Enabled) and BiomeRotation (BiomeRotationEnabled) are both on.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Veg = require(Shared:WaitForChild("VegetationV2"))
local Rotation = require(Shared:WaitForChild("BiomeRotation"))
local Kit = require(Shared:WaitForChild("WorldKitData"))
-- Owner 2026-12-14/16 (biome palettes): each leafy kit mesh shows one of a few recoloured copies of its own texture, picked per plant by
-- position (Shared/VegPalette, ids in Shared/VegPaletteTextures). A key or biome without ids keeps the mesh's own texture.
local Palette = require(Shared:WaitForChild("VegPalette"))
local PaletteTextures = require(Shared:WaitForChild("VegPaletteTextures"))
if not Veg.enabled(Config) or not Rotation.enabled(Config) then return end

-- the palette texture for kit mesh `key` in `biome` at `pos` (local only; the server's part keeps its own TextureID)
local function paint(part: MeshPart, key: string, biome: string, pos: Vector3)
    local tex = Palette.textureFor(PaletteTextures, key, biome, pos.X, pos.Z)
    if tex then part.TextureID = tex end
end

local BATCH = 120 -- slots re-skinned per frame (about 1,500 slots: the swap finishes in well under a second, inside the storm)
local MESH = "BiomeKitMesh"

-- BD-1381: `only` = the slot belongs to the jungle-only extra layer (server attribute KitJungle): shown in the jungle, hidden in every other biome,
-- the meadow included, so it is applied even before the first biome change (Veg.kitHidden jungleOnly). Its trunk colliders follow in BiomeService.
-- BD-1383: `zone` = the World V3 zone of the slot (server attribute KitZone). Zone-locked pieces (burnt trees, lava boulders, logs) also swap in the meadow.
type Slot = {model: Model, id: string, roll: number, layer: string, scale: number, applied: string, pos: Vector3, only: boolean, zone: string?}
local slots: {Slot} = {}
local seen: {[Instance]: boolean} = {}
local current = "meadow"

local fitted: {[string]: Vector3} = {} -- key|kit id -> mesh size at kit scale 1
local function meshSize(key: string, id: string, template: MeshPart): Vector3
    local cacheKey = key .. "|" .. id
    if not fitted[cacheKey] then
        local s = template.Size
        fitted[cacheKey] = s * Veg.fit(Kit[id].kind, Kit[id].extent, {s.X, s.Y, s.Z})
    end
    return fitted[cacheKey]
end

-- BD-1390: a slot whose own look is hidden (kit piece shown, or a hidden tree) also hides parts that arrive later (the server's generated
-- mesh can land after the swap: Studio 2026-12-11 showed 1 meadow flower tree of 1095 hidden slots in the volcano).
local originalHidden: {[Model]: boolean} = setmetatable({}, {__mode = "k"}) :: any
local watched: {[Model]: boolean} = setmetatable({}, {__mode = "k"}) :: any
local function setOriginal(model: Model, visible: boolean)
    originalHidden[model] = not visible
    model:SetAttribute("BiomeOriginalHidden", not visible) -- client-local; CameraOcclusion keeps the slot hidden after its fade
    for _, d in model:GetDescendants() do
        if d:IsA("BasePart") and d.Name ~= MESH then d.LocalTransparencyModifier = if visible then 0 else 1 end
    end
    if not watched[model] then
        watched[model] = true
        model.DescendantAdded:Connect(function(d)
            if originalHidden[model] and d:IsA("BasePart") and d.Name ~= MESH then d.LocalTransparencyModifier = 1 end
        end)
    end
end

local function apply(slot: Slot, biome: string)
    if slot.applied == biome then return end
    slot.applied = biome
    local model = slot.model
    local old = model:FindFirstChild(MESH)
    if old then old:Destroy() end
    if Veg.kitHidden(biome, slot.id, slot.roll, slot.layer, slot.only) then
        setOriginal(model, false)
        return
    end
    local key = Veg.kitVisual(biome, slot.id, slot.roll, slot.layer, slot.zone)
    local folder = ReplicatedStorage:FindFirstChild("GeneratedWorld")
    local template = if key and Veg.ready(key) and folder then folder:FindFirstChild(key) else nil
    if not key or not template or not template:IsA("MeshPart") then
        setOriginal(model, true) -- meadow, no kit piece for this slot, or the mesh did not load: the slot keeps its own look
        return
    end
    local mesh = template:Clone()
    mesh.Name = MESH
    mesh.Size = meshSize(key, slot.id, template) * slot.scale
    mesh.Anchored, mesh.CanCollide, mesh.CanTouch, mesh.CanQuery, mesh.Massless = true, false, false, false, true
    mesh.Color = Color3.new(1, 1, 1)
    paint(mesh, key, biome, slot.pos)
    -- BD-1390: sink = the share of the height set into the ground (a piece whose base is a rock plate grows out of the ground instead)
    local sink = (Veg.Assets[key] :: any).sink or 0
    mesh.CFrame = model:GetPivot() * CFrame.new(0, mesh.Size.Y * (.5 - sink), 0)
    setOriginal(model, false)
    mesh.Parent = model
end

-- BD-1390: the WorldFill ground detail (edge stones, flower patches, logs; server attribute GeneratedMesh) follows the biome through
-- Veg.fillVisual: the kit mesh is fitted uniformly inside the piece's own mesh box and stands on the same ground; false = hidden; nil = own look.
type FillSlot = {model: Model, key: string, applied: string}
local fills: {FillSlot} = {}

local function applyFill(slot: FillSlot, biome: string)
    if slot.applied == biome then return end
    slot.applied = biome
    local model = slot.model
    local base = model.PrimaryPart
    local old = model:FindFirstChild(MESH)
    if old then old:Destroy() end
    local want = Veg.fillVisual(biome, slot.key)
    if want == false then setOriginal(model, false) return end
    local folder = ReplicatedStorage:FindFirstChild("GeneratedWorld")
    local template = if type(want) == "string" and Veg.ready(want) and folder then folder:FindFirstChild(want) else nil
    if not base or not template or not template:IsA("MeshPart") then setOriginal(model, true) return end
    local mesh = template:Clone()
    mesh.Name = MESH
    local box, s = base.Size, template.Size
    mesh.Size = s * math.min(math.max(box.X, box.Z) / math.max(s.X, s.Z), box.Y / s.Y)
    mesh.Anchored, mesh.CanCollide, mesh.CanTouch, mesh.CanQuery, mesh.Massless = true, false, false, false, true
    mesh.Color = Color3.new(1, 1, 1)
    mesh.CFrame = base.CFrame * CFrame.new(0, (mesh.Size.Y - box.Y) / 2, 0)
    setOriginal(model, false)
    mesh.Parent = model
end

local function trackFill(item: Model): boolean
    local key = item:GetAttribute("GeneratedMesh")
    if type(key) ~= "string" or string.sub(key, 1, 5) ~= "fill_" then return false end
    seen[item] = true
    local slot: FillSlot = {model = item, key = key, applied = "meadow"}
    table.insert(fills, slot)
    if current ~= "meadow" then applyFill(slot, current) end
    return true
end

local function track(item: Instance)
    if seen[item] or not item:IsA("Model") then return end
    if trackFill(item) then return end
    local scale, layer, roll = item:GetAttribute("KitScale"), item:GetAttribute("KitLayer"), item:GetAttribute("KitRoll")
    if type(scale) ~= "number" or type(layer) ~= "string" or type(roll) ~= "number" or not Kit[item.Name] then return end
    seen[item] = true
    local only = item:GetAttribute("KitJungle") == true
    local zone = item:GetAttribute("KitZone")
    local zoneName = if type(zone) == "string" then zone else nil
    -- BD-1383: a slot whose own meadow look is zone-locked (burnt tree, lava boulder, log) is re-skinned in the meadow too
    local meadowSwap = Veg.kitVisual("meadow", item.Name, roll, layer, zoneName) ~= nil
    local slot: Slot = {model = item, id = item.Name, roll = roll, layer = layer, scale = scale, applied = if only or meadowSwap then "" else "meadow", pos = item:GetPivot().Position, only = only, zone = zoneName}
    table.insert(slots, slot)
    -- the slot's own (meadow) look: the server's veg2 mesh, tagged GeneratedMesh = its kit key, gets its meadow palette copy (hidden elsewhere)
    local own = item:GetAttribute("GeneratedMesh")
    local part = item:FindFirstChildWhichIsA("MeshPart")
    if type(own) == "string" and part then paint(part, own, "meadow", slot.pos) end
    if current ~= "meadow" or only or meadowSwap then apply(slot, current) end
end

-- BD-1321 slice 3, part 1: fruit that lay under a tree this biome hides gets the biome fruit colour (Veg.FruitLook), local only. The server's
-- food (position, points, pickup range) is never touched; a drumstick keeps its own look. Back in a biome without a look every fruit is restored.
local fruitHosts: {any} = {}
local fruitColors: {[BasePart]: Color3} = setmetatable({}, {__mode = "k"})
local paintToken = 0

local function paintFruit(item: Instance, biome: string)
    if item.Name ~= "fruit" or not item:IsA("BasePart") then return end
    local look = Veg.FruitLook[biome]
    if look and item:GetAttribute("Drumstick") ~= true and Veg.fruitOrphaned(biome, item.Position.X, item.Position.Z, fruitHosts) then
        if not fruitColors[item] then fruitColors[item] = item.Color end
        item.Color = Color3.fromRGB(look[1], look[2], look[3])
    elseif fruitColors[item] then
        item.Color = fruitColors[item]
        fruitColors[item] = nil
    end
end

local function paintFruits(biome: string)
    paintToken += 1
    local token = paintToken
    table.clear(fruitHosts)
    for _, slot in slots do
        if (slot.layer == "tree" or slot.layer == "colossal") and Veg.isFruitHost(slot.id) and not slot.only then -- BD-1381: the jungle-only trees never host fruit
            table.insert(fruitHosts, {x = slot.pos.X, z = slot.pos.Z, reach = Veg.fruitReach(Kit[slot.id].extent, slot.scale),
                shown = not Veg.kitHidden(biome, slot.id, slot.roll, slot.layer)})
        end
    end
    local folder = workspace:FindFirstChild("Food")
    if not folder then return end
    for i, item in folder:GetChildren() do
        paintFruit(item, biome)
        if i % BATCH == 0 then
            task.wait()
            if token ~= paintToken then return end
        end
    end
end

-- BD-1321 slice 3, part 2: the giant-tree landmark shows the biome's own kit tree (Veg.LandmarkKit) at the landmark's height and footprint,
-- resting on the same ground; the generated meadow mesh is hidden locally. Its small trunk collider stays as the server built it.
local LANDMARK = "landmark_v3_giant_tree"
local landmark: MeshPart? = nil

local function applyLandmark(biome: string)
    local base = landmark
    if not base then return end
    local old = base:FindFirstChild(MESH)
    if old then old:Destroy() end
    local key = Veg.LandmarkKit[biome]
    local folder = ReplicatedStorage:FindFirstChild("GeneratedWorld")
    local template = if key and Veg.ready(key) and folder then folder:FindFirstChild(key) else nil
    if not key or not template or not template:IsA("MeshPart") then
        base.LocalTransparencyModifier = 0 -- meadow, or the kit mesh did not load: the generated landmark stays
        return
    end
    local mesh = template:Clone()
    mesh.Name = MESH
    local size = base.Size
    mesh.Size = template.Size * Veg.fit("tree", {size.X, size.Y, size.Z}, {template.Size.X, template.Size.Y, template.Size.Z})
    mesh.Anchored, mesh.CanCollide, mesh.CanTouch, mesh.CanQuery, mesh.Massless = true, false, false, false, true
    mesh.Color = Color3.new(1, 1, 1)
    mesh.CFrame = base.CFrame * CFrame.new(0, (mesh.Size.Y - size.Y) / 2, 0)
    base.LocalTransparencyModifier = 1
    mesh.Parent = base
end

local function trackLandmark(item: Instance)
    if item.Name ~= LANDMARK or not item:IsA("MeshPart") then return end
    landmark = item
    applyLandmark(current)
end

local function swapAll(biome: string)
    current = biome
    for i, slot in slots do
        apply(slot, biome)
        if i % BATCH == 0 then task.wait() end
    end
    for i, slot in fills do
        applyFill(slot, biome)
        if i % BATCH == 0 then task.wait() end
    end
    applyLandmark(biome)
    paintFruits(biome)
end

local function biomeNow(): string
    local b = workspace:GetAttribute("CurrentBiome")
    return if type(b) == "string" and Rotation.Looks[b] then b else "meadow"
end

task.spawn(function()
    local arena = workspace:WaitForChild("BeDinoArena", 120)
    local landmarks = if arena then arena:WaitForChild("Landmarks", 60) else nil
    if landmarks then
        for _, child in landmarks:GetChildren() do trackLandmark(child) end
        landmarks.ChildAdded:Connect(trackLandmark) -- the landmark mesh is placed once its asset has loaded
    end
end)

task.spawn(function()
    local food = workspace:WaitForChild("Food", 120)
    if food then
        food.ChildAdded:Connect(function(item) paintFruit(item, current) end) -- food that spawns or respawns later gets the same look
    end
end)

task.spawn(function()
    local arena = workspace:WaitForChild("BeDinoArena", 120)
    local kitFolder = if arena then arena:WaitForChild("WorldKit", 60) else nil
    if not kitFolder then return end
    for _, child in kitFolder:GetChildren() do track(child) end
    kitFolder.ChildAdded:Connect(track) -- props arrive over several frames; WorldCulling re-parents culled ones (seen keeps them once)
    swapAll(biomeNow())
    workspace:GetAttributeChangedSignal("CurrentBiome"):Connect(function()
        local b = biomeNow()
        if b ~= current then swapAll(b) end
    end)
end)
