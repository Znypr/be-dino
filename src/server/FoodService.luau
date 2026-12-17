--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local MovementEnvelope = require(ReplicatedStorage.Shared.MovementEnvelope)
local MovementWindow = require(ReplicatedStorage.Shared.MovementWindow)
local Layout = require(ReplicatedStorage.Shared.IslandLayout)
local FoodCatchRules = require(ReplicatedStorage.Shared.FoodCatchRules)
local PointGrid = require(ReplicatedStorage.Shared.PointGrid) -- BD-361: pickups are found per player through a grid, not by scanning every food
local SpecialFoods = require(ReplicatedStorage.Shared.SpecialFoods) -- BD-207 (flag off by default)
local FruitShakeRules = require(ReplicatedStorage.Shared.FruitShakeRules) -- BD-1345 (flag BiomeFruitShakeEnabled): pure pick of the fruits that drop
local FoodRespawn = require(ReplicatedStorage.Shared.FoodRespawn) -- BD-1081: respawn time by food kind (flag off = the one old time)
local MouthReach = require(ReplicatedStorage.Shared.MouthReach) -- BD-515: eating happens at the mouth (the same pure function a client preview can use)
-- BD-381 rule: the LowPolyDinos flag is read only through LowPoly.enabled (verify_lowpoly_views); a test harness without it falls back to the root rule
local lowPolyModule: any = false
-- BD-1208: half the standing height of a pickup (a V3 food mesh turned upright stores it; everything else is Size.Y / 2 as before)
local function halfHeight(part: BasePart): number
    local h = part:GetAttribute("HalfHeight")
    return if type(h) == "number" then h else part.Size.Y / 2
end
-- BD-1547 (owner 2026-12-14: food sits ON the ground, never floats): a pickup's centre is half its standing height above the ground hit,
-- less GROUND_SINK so the bottom still touches on a gentle slope (it used to be + 0.35 studs: every food hovered above the grass).
local GROUND_SINK = 0.08
local function restOffset(part: BasePart): Vector3
    return Vector3.new(0, halfHeight(part) - GROUND_SINK, 0)
end
local function lowPolyOn(): boolean
    if lowPolyModule == false then
        local ok, lp = pcall(function() local shared: any = ReplicatedStorage.Shared return require(shared.LowPolyDinos) end)
        lowPolyModule = if ok and type(lp) == "table" and type(lp.enabled) == "function" then lp else nil
    end
    return lowPolyModule ~= nil and lowPolyModule.enabled() == true
end
local ScaleLadder = require(ReplicatedStorage.Shared.ScaleLadder) -- BD-407: food sizes in studs live in the one scale ladder
local RunEggTags = require(ReplicatedStorage.Shared.RunEggTags) -- BD-236: pure catch-time tag glue (tested)
local AdminMutationScale = require(ReplicatedStorage.Shared.AdminMutationScale) -- BD-237: per-player admin Mutation chance (docs/115)
local RunLifecycle = require(script.Parent.RunLifecycle) -- BD-479
-- BD-074 (docs/66 s18): food eaten feeds the objectives, batched per player per tick and only while Config.ObjectivesEnabled. The module is
-- required lazily and every use is behind the flag, so with the flag off the tick pays one boolean test and nothing else.
local objectiveService: any = nil
local function objectives(): any
    if objectiveService == nil then objectiveService = require(script.Parent.ObjectiveService) end
    return objectiveService
end
-- BD-575 (docs/119, docs/122): real raw food eaten per run for the playtest telemetry, batched per player per tick and only while
-- Config.RunTelemetryEnabled. Same pattern as the objectives: lazy require, read-once flag, one call per player per tick, memory only.
local telemetryService: any = nil
local function telemetry(): any
    if telemetryService == nil then telemetryService = require(script.Parent.TelemetryService) end
    return telemetryService
end
local Http = game:GetService("HttpService")
local eventRandom = Random.new()
local FoodService = {}
-- BD-120 owner admin panel: runtime-only food worth multiplier (AdminService validates and clamps it).
local adminFoodMultiplier = 1
function FoodService.setAdminFoodMultiplier(value: number) adminFoodMultiplier = value end
-- BD-237: playtest-only admin multiplier on the per-egg weather mutation chance. It is PER PLAYER (LEAD decision, docs/115):
-- only the admin who set it rolls at that scale, everyone else is x1, so friends in a playtest never get boosted tags saved to
-- their profiles. Server memory only (never saved), weak-keyed so a left Player is dropped, cleared when the player leaves
-- and on admin reset / server start; AdminService (which authorizes the caller) is the only writer.
local adminMutationScales = AdminMutationScale.new()
function FoodService.setAdminMutationMultiplier(player: Player, value: number) AdminMutationScale.set(adminMutationScales, player, value) end
function FoodService.clearAdminMutationMultiplier(player: Player) AdminMutationScale.clear(adminMutationScales, player) end
function FoodService.clearAllAdminMutationMultipliers() AdminMutationScale.clearAll(adminMutationScales) end
function FoodService.adminMutationScale(player: Player): number return AdminMutationScale.get(adminMutationScales, player) end
local TYPES = {
    {id = "berry", weight = 70, points = 1, size = ScaleLadder.Food.berry.size, color = Color3.fromRGB(224, 99, 118)},
    {id = "fruit", weight = 20, points = 4, size = ScaleLadder.Food.fruit.size, color = Color3.fromRGB(244, 186, 83)},
    {id = "egg", weight = 7, points = 15, size = ScaleLadder.Food.egg.size, color = Color3.fromRGB(245, 230, 187)},
    {id = "amber", weight = 3, points = 50, size = ScaleLadder.Food.amber.size, color = Color3.fromRGB(255, 219, 139)},
}
-- BD-1175 (docs/225 section 7): owner-only food (the starter run's food trail). start() fills `owned`; before that every call says no.
-- Only the owner can eat it (checked in the server tick), it never respawns, and it is removed when the owner's run ends or the owner leaves.
local owned: any = nil
FoodService.OwnedMaxPerPlayer = 8 -- a hard ceiling, far above the trail's 3
function FoodService.kindPoints(kindId: string): number?
    for _, kind in TYPES do if kind.id == kindId then return kind.points end end
    return nil
end
function FoodService.groundOk(x: number, z: number): boolean return owned ~= nil and owned.ground(x, z) end
function FoodService.addOwned(player: Player, kindId: string, x: number, z: number): boolean return owned ~= nil and owned.add(player, kindId, x, z) end
function FoodService.clearOwned(player: Player) if owned ~= nil then owned.clear(player) end end
function FoodService.ownedCount(player: Player): number return if owned ~= nil then owned.count(player) else 0 end
-- BD-1344 (docs/253 steam vents): treats are MOVED from the zone food map, never added. lendFood takes up to #targets visible foods from within `reach` studs of
-- `origin` (nearest first), lifts them to the targets (x, z pairs) in a short arc and remembers where each came from; a lent food goes back home when it is eaten
-- (so it respawns where the map put it), after `lifetime` seconds, or at returnLent(). Food count, kinds and respawn times are untouched (docs/119 egg pace).
-- Returns how many were moved. Before FoodService.start has run (or with no vents) it moves nothing.
local lender: any = nil
function FoodService.lendFood(origin: Vector3, reach: number, targets: {{number}}, lifetime: number, arc: number): number
    return if lender ~= nil then lender.lend(origin, reach, targets, lifetime, arc) else 0
end
function FoodService.returnLent() if lender ~= nil then lender.returnAll() end end
-- BD-1345 (jungle fruit shake): MOVES up to `count` visible fruits (then berries) from the zone round (x, z) to a ring round it; never adds food.
-- Nil until start() has built the map. Returns how many moved. Moved food goes home when eaten or after `back` seconds (see the tick).
local shakeFn: any = nil
function FoodService.shakeDown(x: number, z: number, count: number, zone: number, ring: number, back: number): number
    return if shakeFn ~= nil then shakeFn(x, z, count, zone, ring, back) else 0
end
function FoodService.start(dinosaur,repository)
    owned = nil
    shakeFn = nil
    workspace:SetAttribute("FoodSpawnStatus", "Building")
    workspace:SetAttribute("FoodCount", 0)
    workspace:SetAttribute("FoodStartupError", "")
    local folder = Instance.new("Folder")
    folder.Name = "Food"
    folder.Parent = workspace
    local foods = {}
    local random = Random.new(Config.FoodSeed)
    local groundParams = RaycastParams.new()
    groundParams.FilterType = Enum.RaycastFilterType.Include
    groundParams.FilterDescendantsInstances = {workspace.Terrain}
    local pickupParams = RaycastParams.new()
    pickupParams.FilterType = Enum.RaycastFilterType.Include
    pickupParams.FilterDescendantsInstances = {workspace.BeDinoArena, workspace.Terrain}
    local fallbackCount = 0
    local ballFallbacks = 0 -- BD-1547: pickups drawn as a plain ball because their V3 mesh did not load
    local generated = game:GetService("ReplicatedStorage"):FindFirstChild("GeneratedWorld") -- the V3 food meshes (ImportedResources.loadFood)
    local obstacleParams = RaycastParams.new()
    obstacleParams.FilterType = Enum.RaycastFilterType.Include
    obstacleParams.FilterDescendantsInstances = {workspace.BeDinoArena}
    local extent = Config.ArenaHalfWidth - 8
    local sectorWidth = 2 * extent / Config.FoodSectorCount
    local function groundAt(x: number, z: number): Vector3?
        -- Safe spawn remains clear. Ground's top is y=0.
        if (Vector2.new(x, z) - Vector2.new(0, 30)).Magnitude < 11 then return nil end
        if Layout.inPool(x, z, 1.5) then return nil end -- marsh pools and the spring are decorative water
        local hit = workspace:Raycast(Vector3.new(x, Config.TerrainTop + 20, z), Vector3.new(0, -Config.TerrainTop - 60, 0), groundParams)
        local ground: Vector3
        if hit then
            if hit.Material == Enum.Material.Water or hit.Normal.Y < 0.62 then return nil end
            ground = hit.Position
        else
            -- Same authored heightfield that produced the terrain; never silently empty the map.
            fallbackCount += 1
            ground = Vector3.new(x, Layout.height(x,z) + Config.TerrainResolution*.5, z)
        end
        -- A second horizontal check keeps pickups away from solid rock/trunk edges.
        for _, direction in {Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis} do
            if workspace:Raycast(ground + Vector3.new(0, 1, 0), direction * 1.25, obstacleParams) then
                return nil
            end
        end
        return ground
    end
    local function relocate(food): boolean
        if food.fixed then return true end -- BD-1047: a food from the designed map respawns where the map put it (random moves would undo the spread)
        for _ = 1, 24 do
            local angle = random:NextNumber(0, 2 * math.pi)
            local radius = math.sqrt(random:NextNumber()) * Config.FoodClusterRadius
            local x = math.clamp(food.center.X + math.cos(angle) * radius, food.minX + 1, food.maxX - 1)
            local z = math.clamp(food.center.Y + math.sin(angle) * radius, food.minZ + 1, food.maxZ - 1)
            local ground = groundAt(x, z)
            if ground then
                food.part.Position = ground + restOffset(food.part)
                return true
            end
        end
        return false
    end
    -- BD-1047 (docs/187 B): with Config.FoodLayerEnabled the pickups come from the designed food map (FoodLayerData via FoodLayer.plan),
    -- not from the sector/jitter dice. The ground, water and obstacle checks above stay as the safety net: an item that fails is moved to
    -- the nearest valid spot of a fixed small spiral, or dropped (both counted in workspace attributes). A broken map falls back to the old code.
    local layerPlan: any = nil
    local foodLayer: any = nil
    local layerRelocated, layerDropped, layerPlanned = 0, 0, 0
    if Config.FoodLayerEnabled == true then
        foodLayer = require(ReplicatedStorage.Shared.FoodLayer)
        local plan, planOrReason = foodLayer.plan(Config.FoodSectorCount, extent)
        if plan then
            layerPlan, layerPlanned = plan, planOrReason
        else
            warn("[Be Dino] Food map unusable, using the old food placement: " .. tostring(planOrReason))
        end
    end
    local function placeFromMap(food, planned): boolean
        local ground = groundAt(planned.x, planned.z)
        if not ground then
            for _, offset in foodLayer.FallbackOffsets do
                ground = groundAt(planned.x + offset[1], planned.z + offset[2])
                if ground then break end
            end
            if not ground then layerDropped += 1 return false end
            layerRelocated += 1
        end
        food.fixed = true
        food.part.Position = ground + restOffset(food.part)
        return true
    end
    local function show(food, visible: boolean)
        local hint = food.part:FindFirstChild("FoodHint")
        if hint and hint:IsA("BillboardGui") then hint.Enabled = visible end
        if food.visual then
            for _, item in food.visual:GetDescendants() do
                if item:IsA("BasePart") then item.Transparency = if visible then 0 else 1 end
            end
        else
            food.part.Transparency = if visible then 0 else 1
        end
    end
    local function addGlow(pickup: BasePart, color: Color3)
        local glow = Instance.new("Highlight") -- tinted glow from a stock instance, not drawn art
        glow.FillTransparency = 0.7
        glow.FillColor, glow.OutlineColor = color, color
        glow.DepthMode = Enum.HighlightDepthMode.Occluded -- BD-1382: never through trees and hills; client FoodGlow shows it only near (or as the hungry hint)
        glow.Parent = pickup
    end
    -- BD-1175: ONE place builds a pickup. It is not placed or parented here. `rng` is the seeded food stream for the map and a different
    -- stream for owner-only food, so extra food never moves the map (tools/verify_starter_trail.py).
    -- BD-1547 (owner 2026-12-14: "we still use the old food assets ... update the food with the new food we had"): every pickup is its V3 food
    -- mesh (WorldGeneratedMeshes.Food, BD-1208: food_v3_<kind>_<a|b>, loaded by ImportedResources.loadFood in every profile), scaled so its
    -- largest side is the kind size (same readability, points, attributes and validation). The retired BD-050 kit food, the drumstick on every
    -- second fruit and the OBJ food models are never used again. The golden drumstick (special food, its own named item) keeps its mesh.
    -- A mesh that did not load gives a plain ball in the kind's colour. The size and yaw dice are ALWAYS drawn, so placement never depends on a load.
    local function makePickup(kind: any, special: boolean, starter: boolean, sx: number, sz: number, itemIndex: number, rng: Random): (BasePart, any)
        local variety = rng:NextNumber(ScaleLadder.Food.variety[1], ScaleLadder.Food.variety[2]) -- natural size variety
        local yawAngle = rng:NextNumber(0, math.pi * 2)
        local artId = if special then "food_drumstick" else string.format("food_v3_%s_%s", kind.id, if (sx + sz + itemIndex) % 2 == 0 then "a" else "b")
        local template = if generated then generated:FindFirstChild(artId) else nil
        local meshPickup = template ~= nil and template:IsA("BasePart")
        local pickup: BasePart
        if meshPickup then
            local mesh = (template :: BasePart):Clone()
            mesh.Parent = nil
            mesh.Size *= kind.size * (if special then ScaleLadder.Food.drumstickScale else 1) * variety / math.max(mesh.Size.X, mesh.Size.Y, mesh.Size.Z)
            local meshSize = mesh:GetAttribute("MeshSize") -- BD-1208 tinted V3 food (a Part + SpecialMesh): the mesh scales with the part
            if typeof(meshSize) == "Vector3" then
                local specialMesh = mesh:FindFirstChildOfClass("SpecialMesh")
                if specialMesh then specialMesh.Scale = mesh.Size / meshSize end
            end
            local rotX = math.rad(tonumber(mesh:GetAttribute("RotX")) or 0)
            local yaw = CFrame.Angles(0, yawAngle, 0)
            mesh.CFrame = if rotX ~= 0 then yaw * CFrame.Angles(rotX, 0, 0) else yaw
            -- BD-1208: half the upright height (a mesh turned 90 degrees about X stands on its local Z side); FoodService rests it on the ground with it
            mesh:SetAttribute("HalfHeight", (if rotX ~= 0 then math.abs(math.cos(rotX)) * mesh.Size.Y + math.abs(math.sin(rotX)) * mesh.Size.Z else mesh.Size.Y) / 2)
            mesh.Name = kind.id
            mesh.Color = Color3.new(1, 1, 1)
            if special then mesh:SetAttribute("Drumstick", true) else mesh.Material = Enum.Material.SmoothPlastic end
            pickup = mesh
        else
            local ball = Instance.new("Part")
            ball.Name = kind.id
            ball.Shape = Enum.PartType.Ball
            ball.Size = Vector3.one * kind.size
            ball.Color = kind.color
            ball.Material = Enum.Material.SmoothPlastic
            pickup = ball
            ballFallbacks += 1
        end
        pickup.Anchored = true
        pickup.CanCollide = false
        pickup.CanTouch = false
        pickup.CanQuery = false
        pickup:SetAttribute("Points", kind.points)
        if special then
            pickup:SetAttribute("SpecialFood", true)
            addGlow(pickup, kind.color)
        end
        pickup:SetAttribute("StarterFood", starter)
        pickup:SetAttribute("Sector", string.format("%d:%d", sx, sz))
        pickup:SetAttribute("ArtId", artId)
        pickup:SetAttribute("FoodMesh", meshPickup) -- false = the plain-ball fallback (its V3 mesh did not load)
        return pickup, nil -- BD-1547: the pickup part is the whole visual; no second model any more (the old native egg/amber models are retired)
    end
    local function showPlaced(pickup: BasePart, visual: any)
        pickup.Parent = folder
        if visual then
            pickup.Transparency = 1 -- only while the kit model is the visible pickup; show() mirrors it
            for _, item in visual:GetDescendants() do
                if item:IsA("BasePart") then item.Anchored = true end
            end
            visual.Parent = pickup
        end
    end
    for sx = 0, Config.FoodSectorCount - 1 do
        for sz = 0, Config.FoodSectorCount - 1 do
            local minX, minZ = -extent + sx * sectorWidth, -extent + sz * sectorWidth
            local center = Vector2.new(minX + sectorWidth / 2, minZ + sectorWidth / 2)
            local plannedItems = if layerPlan then layerPlan[sx * Config.FoodSectorCount + sz] else nil -- BD-1047: this sector's items from the food map
            local sectorStarter = false
            if not layerPlan then
                -- Jitter cluster centers, including edge sectors; no one central food island.
                for _ = 1, 20 do
                    local proposed = Vector2.new(random:NextNumber(minX + 3, minX + sectorWidth - 3), random:NextNumber(minZ + 3, minZ + sectorWidth - 3))
                    if groundAt(proposed.X, proposed.Y) then center = proposed break end
                end
                local half = Config.FoodSectorCount // 2
                sectorStarter = (sx == half - 1 or sx == half) and sz == half
                if sectorStarter then center = Vector2.new(if sx == 7 then -15 else 15, 24) end
            end
            local itemCount = if layerPlan then (if plannedItems then #plannedItems else 0) else Config.FoodClusterItems
            for itemIndex = 1, itemCount do
                local planned = if plannedItems then plannedItems[itemIndex] else nil
                local starter = if planned then planned.starter else sectorStarter
                local kind = TYPES[1]
                if planned then
                    kind = TYPES[planned.kind]
                else
                    local roll = random:NextInteger(1, 100)
                    -- BD-207: better mix (owner "food still low quality"): berry 70 / fruit 20 / egg 7 / amber 3 (was 78/15/5/2); points per kind unchanged
                    if roll > 97 then kind = TYPES[4] elseif roll > 90 then kind = TYPES[3] elseif roll > 70 then kind = TYPES[2] end
                    if starter then kind = if itemIndex % 3 == 0 then TYPES[2] else TYPES[1] end
                end
                -- BD-207: rare special food. The random stream is only consumed while the flag is on, so off keeps placement identical.
                local special = false
                if not starter and SpecialFoods.enabled() and SpecialFoods.rolls(random:NextNumber()) then
                    special = true
                    kind = {id = "golden_drumstick", points = SpecialFoods.points(), size = SpecialFoods.GOLDEN_DRUMSTICK.size, color = Color3.fromRGB(table.unpack(SpecialFoods.GOLDEN_DRUMSTICK.rgb))}
                end
                local pickup, visual = makePickup(kind, special, starter, sx, sz, itemIndex, random)
                local food = {part = pickup, visual = visual, readyAt = 0, hidden = false, kind = kind,
                    center = center, minX = minX, maxX = minX + sectorWidth, minZ = minZ, maxZ = minZ + sectorWidth}
                if (if planned then placeFromMap(food, planned) else relocate(food)) then
                    showPlaced(pickup, visual)
                    table.insert(foods, food)
                    workspace:SetAttribute("FoodCount", #foods)
                    -- Owner 2026-10-15: no floating point numbers over food (they cluttered the world).
                else
                    pickup:Destroy()
                    if visual then visual:Destroy() end
                end
            end
        end
        task.wait() -- avoid one long startup frame while instancing pickup art
    end
    workspace:SetAttribute("FoodPlacementFallbacks", fallbackCount)
    workspace:SetAttribute("FoodBallFallbacks", ballFallbacks) -- BD-1547: 0 when every V3 food mesh loaded
    if layerPlan then -- BD-1047: how the map fared against the ground checks (planned = items in the map)
        workspace:SetAttribute("FoodLayerPlanned", layerPlanned)
        workspace:SetAttribute("FoodLayerRelocated", layerRelocated)
        workspace:SetAttribute("FoodLayerDropped", layerDropped)
    end
    workspace:SetAttribute("FoodCount", #foods)
    local previous = {}
    local windows = {} -- BD-611: per-player sliding displacement window (sustained speed); the per-tick check below only sees one step
    local grid = PointGrid.new(8)
    local hiddenFoods = {} -- foods waiting to respawn (small set), so the tick never walks all 2,400 just to look at readyAt
    for _, food in foods do local p = food.part.Position PointGrid.insert(grid, food, p.X, p.Z) end
    -- Density pass: grow existing food patches without changing authored map coordinates or food value.
    if (Config :: any).ProgressionCurveV2Enabled == true then
        local authored = #foods
        local densityRandom = Random.new(Config.FoodSeed + 173)
        local goal = math.min(authored * 2, 7200) -- bounded first mobile performance trial
        for i = 1, authored do
            if #foods >= goal then break end
            local anchor = foods[i]
            local p = anchor.part.Position
            for _ = 1, 8 do
                local angle = densityRandom:NextNumber(0, 2 * math.pi)
                local distance = densityRandom:NextNumber(3, 7)
                local x, z = p.X + math.cos(angle) * distance, p.Z + math.sin(angle) * distance
                if math.abs(x) > extent or math.abs(z) > extent then continue end
                local crowded = false
                PointGrid.query(grid, x, z, 2.8, function(other)
                    local q = other.part.Position
                    if (q.X-x)^2 + (q.Z-z)^2 < 2.8^2 then crowded = true end
                end)
                if crowded then continue end
                local hit = workspace:Raycast(Vector3.new(x, Config.TerrainTop + 20, z), Vector3.new(0, -Config.TerrainTop - 60, 0), groundParams)
                if not hit or hit.Material == Enum.Material.Water then continue end
                local ground = groundAt(x, z)
                if not ground then continue end
                local sx = math.clamp(math.floor((x + extent) / sectorWidth), 0, Config.FoodSectorCount - 1)
                local sz = math.clamp(math.floor((z + extent) / sectorWidth), 0, Config.FoodSectorCount - 1)
                local kind = if densityRandom:NextNumber() < .75 then TYPES[1] else TYPES[2]
                local pickup, visual = makePickup(kind, false, false, sx, sz, #foods + 1, densityRandom)
                pickup.Position = ground + restOffset(pickup)
                local food = {part = pickup, visual = visual, readyAt = 0, hidden = false, kind = kind, fixed = true}
                showPlaced(pickup, visual)
                table.insert(foods, food)
                PointGrid.insert(grid, food, x, z)
                break
            end
            if i % 64 == 0 then task.wait() end
        end
        workspace:SetAttribute("FoodCount", #foods)
        workspace:SetAttribute("FoodDensityExtra", #foods - authored)
        workspace:SetAttribute("FoodBallFallbacks", ballFallbacks)
    end
    workspace:SetAttribute("FoodSpawnStatus", if #foods > 0 then "Ready" else "No valid ground")
    if #foods == 0 then warn("[Be Dino] Food placement failed: no valid terrain hits") end
    -- BD-1175: owner-only food. Empty unless StarterRunService asked for a trail (Config.StarterRunEnabled), so the default build never enters these loops.
    local ownedFoods = {}
    local function removeOwned(food)
        ownedFoods[food] = nil
        PointGrid.remove(grid, food)
        food.part:Destroy() -- a kit model is a child of the part
    end
    local function ownedCount(player: Player): number
        local n = 0
        for food in ownedFoods do if food.owner == player then n += 1 end end
        return n
    end
    local function ownedGround(x: number, z: number): Vector3?
        if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z or math.abs(x) > extent or math.abs(z) > extent then return nil end
        return groundAt(x, z) -- the SAME ground, water, slope, clear-spawn and obstacle rule as every other food
    end
    owned = {
        ground = function(x: number, z: number): boolean return ownedGround(x, z) ~= nil end,
        count = ownedCount,
        clear = function(player: Player)
            for food in ownedFoods do if food.owner == player then removeOwned(food) end end
        end,
        add = function(player: Player, kindId: string, x: number, z: number): boolean
            local character = player.Character
            if not character or character:GetAttribute("RunState") ~= "Active" then return false end -- only inside a run: the run's end removes it
            local kind = nil
            for _, known in TYPES do if known.id == kindId then kind = known end end
            if not kind then return false end
            local count = ownedCount(player)
            if count >= FoodService.OwnedMaxPerPlayer then return false end
            local ground = ownedGround(x, z)
            if not ground then return false end
            local sx = math.clamp(math.floor((x + extent) / sectorWidth), 0, Config.FoodSectorCount - 1)
            local sz = math.clamp(math.floor((z + extent) / sectorWidth), 0, Config.FoodSectorCount - 1)
            local pickup, visual = makePickup(kind, false, false, sx, sz, count + 1, eventRandom) -- never the seeded map stream
            pickup:SetAttribute("OwnerUserId", player.UserId) -- other clients hide it (StarterRunClient); the server check in the tick is what counts
            addGlow(pickup, kind.color)
            pickup.Position = ground + restOffset(pickup)
            showPlaced(pickup, visual)
            local food = {part = pickup, visual = visual, readyAt = 0, hidden = false, kind = kind, fixed = true, owner = player, character = character}
            ownedFoods[food] = true
            PointGrid.insert(grid, food, pickup.Position.X, pickup.Position.Z)
            return true
        end,
    }
    -- BD-1344 lend begin (the steam vents move existing foods; nothing here creates a pickup)
    local lentHome: {[any]: {part: Vector3, visual: CFrame?, expires: number}} = {}
    local function lentRestore(food)
        local home = lentHome[food]
        if not home then return end
        lentHome[food] = nil
        food.part.Position = home.part
        if food.visual and home.visual then food.visual:PivotTo(home.visual) end
        PointGrid.move(grid, food, home.part.X, home.part.Z)
    end
    lender = {
        lend = function(origin: Vector3, reach: number, targets: {{number}}, lifetime: number, arc: number): number
            local near = {}
            PointGrid.query(grid, origin.X, origin.Z, reach, function(food)
                if food.hidden or food.owner ~= nil or lentHome[food] or food.part:GetAttribute("StarterFood") == true then return end
                local p = food.part.Position
                local d = (p.X - origin.X) ^ 2 + (p.Z - origin.Z) ^ 2
                if d <= reach * reach then table.insert(near, {food = food, d = d}) end
            end)
            table.sort(near, function(a, b) return a.d < b.d end)
            local moved = 0
            for _, target in targets do
                local entry = near[moved + 1]
                if not entry then break end
                local ground = groundAt(target[1], target[2]) -- the SAME ground, water, slope and obstacle rule as every other food
                if ground then
                    moved += 1
                    local food = entry.food
                    lentHome[food] = {part = food.part.Position, visual = if food.visual then food.visual:GetPivot() else nil, expires = os.clock() + lifetime}
                    local rest = ground + restOffset(food.part)
                    PointGrid.move(grid, food, rest.X, rest.Z)
                    task.spawn(function()
                        for step = 1, 6 do
                            if lentHome[food] == nil then return end -- eaten or sent home on the way
                            local a = step / 6
                            local at = origin:Lerp(rest, a) + Vector3.new(0, math.sin(a * math.pi) * arc, 0)
                            food.part.Position = at
                            if food.visual then food.visual:PivotTo(CFrame.new(at - Vector3.new(0, halfHeight(food.part), 0))) end
                            task.wait(.05)
                        end
                    end)
                end
            end
            return moved
        end,
        returnAll = function()
            for food in lentHome do lentRestore(food) end
        end,
    }
    -- BD-1344 lend end
    -- BD-1345: foods moved by the jungle fruit shake -> {home = the ground point they came from, returnAt}. Empty unless the shake runs.
    local shaken = {}
    local function setAt(food, ground: Vector3)
        food.part.Position = ground + restOffset(food.part)
        local p = food.part.Position
        PointGrid.move(grid, food, p.X, p.Z)
    end
    shakeFn = function(x: number, z: number, count: number, zone: number, ring: number, back: number): number
        local cands = {}
        PointGrid.query(grid, x, z, zone, function(food)
            if food.hidden or food.owner ~= nil or shaken[food] then return end
            if lentHome[food] then return end -- never a treat a steam vent has lent out (BD-1344)
            local p = food.part.Position
            local dx, dz = p.X - x, p.Z - z
            if dx * dx + dz * dz <= zone * zone then table.insert(cands, {kind = food.kind.id, d = math.sqrt(dx * dx + dz * dz), ref = food}) end
        end)
        local picked = FruitShakeRules.pick(cands, count)
        local spots = FruitShakeRules.ringSpots(x, z, #picked, ring, eventRandom:NextNumber(0, math.pi * 2))
        local moved = 0
        for i, c in picked do
            local ground = nil
            for _, k in {1, 1.4, .75} do -- the same ground, water, slope and obstacle rule as every food; a blocked spot tries a wider, then a closer ring
                ground = groundAt(x + (spots[i].x - x) * k, z + (spots[i].z - z) * k)
                if ground then break end
            end
            if ground then
                local food = c.ref
                local p = food.part.Position
                shaken[food] = {home = p - restOffset(food.part), returnAt = os.clock() + back}
                setAt(food, ground)
                moved += 1
            end
        end
        return moved
    end
    Players.PlayerRemoving:Connect(function(player) previous[player] = nil AdminMutationScale.clear(adminMutationScales, player) windows[player] = nil owned.clear(player) end)
    task.spawn(function()
        while true do
            task.wait(Config.FoodTickSeconds)
            local now = os.clock()
            local trackObjectives = Config.ObjectivesEnabled == true -- BD-074: read once per tick
            local trackTelemetry = Config.RunTelemetryEnabled == true -- BD-575: read once per tick, false = zero further cost
            local respawnTiers = Config.FoodRespawnTiersEnabled == true -- BD-1081: read once per tick
            local candidates = {}
            for _, player in Players:GetPlayers() do
                local character = player.Character
                local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
                local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
                if character and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0
                    and character:GetAttribute("DinoAttached") and character:GetAttribute("RunState") == "Active" then
                    local last, position = previous[player], root.Position
                    local limit = character:GetAttribute("MovementSpeedLimit") or humanoid.WalkSpeed
                    local plausible = last and last.character == character
                        and MovementEnvelope.plausible(position - last.position, now - last.time, 2, 2, root.AssemblyLinearVelocity.Y, limit)
                    local window = windows[player]
                    if not window or not plausible then window = MovementWindow.new() windows[player] = window end -- a teleport or a new character starts a new window
                    if not MovementWindow.push(window, now, position, limit) then plausible = false end -- BD-611: too fast over the last seconds, no pickup
                    previous[player] = {character = character, position = position, time = now}
                    if plausible then
                        -- BD-354: per-candidate values hoisted out of the food loop (was 2,400 foods x players GetAttribute calls per tick).
                        local scale = character:GetAttribute("VisualScale") or 1
                        -- BD-515 (docs/115 MR1): the pickup point is the HEAD point (root + forward x head offset of the species), the radius follows the
                        -- head size. Only for the low-poly dinos (the sizes in ScaleLadder are theirs); the legacy visual keeps the root and 2.25 + 0.75 per scale.
                        local speciesId = if Config.FoodPickupAtMouth == true and lowPolyOn() then character:GetAttribute("SpeciesId") else nil
                        local look = root.CFrame.LookVector
                        local headX, headZ = MouthReach.point(position.X, position.Z, look.X, look.Z, speciesId, scale)
                        local radius = MouthReach.radius(speciesId, scale)
                        table.insert(candidates, {player = player, character = character, root = root, gained = 0, items = 0, position = position, headX = headX, headZ = headZ, radius = radius, radiusSq = radius * radius})
                    end
                else previous[player] = nil windows[player] = nil end
            end
            for food in hiddenFoods do
                if now >= food.readyAt then
                    relocate(food) -- original valid location remains if no replacement succeeds
                    local p = food.part.Position
                    PointGrid.move(grid, food, p.X, p.Z)
                    show(food, true)
                    food.hidden = false
                    hiddenFoods[food] = nil
                end
            end
            for food, home in lentHome do if now >= home.expires then lentRestore(food) end end -- BD-1344: an uneaten treat goes back to its place on the map
            for food, info in shaken do -- BD-1345: a dropped fruit goes home once eaten (it is hidden then) or when nobody ate it for a while
                if food.hidden or now >= info.returnAt then
                    shaken[food] = nil
                    setAt(food, info.home)
                end
            end
            for food in ownedFoods do -- BD-1175: owner-only food goes when its owner left, got a new character or ended the run
                local owner = food.owner
                local character = owner.Character
                if owner.Parent == nil or character ~= food.character or character:GetAttribute("RunState") ~= "Active" then removeOwned(food) end
            end
            -- BD-361: each player looks only at foods in nearby grid cells (about 4 cells of 8 studs), then picks the nearest claimant per food.
            local claims = {}
            for _, candidate in candidates do
                local position = candidate.position
                local headX, headZ = candidate.headX, candidate.headZ
                local headPoint = Vector3.new(headX, position.Y, headZ) -- BD-515: reach and line of sight are measured from the mouth
                PointGrid.query(grid, headX, headZ, candidate.radius, function(food)
                    if food.hidden or (food.owner ~= nil and food.owner ~= candidate.player) then return end -- BD-1175: owner-only food is nobody else's
                    local foodPosition = food.part.Position
                    local dx, dz = foodPosition.X - headX, foodPosition.Z - headZ
                    if dx * dx + dz * dz <= candidate.radiusSq and math.abs(foodPosition.Y - position.Y) < MouthReach.VerticalLimit then
                        local horizontal = math.sqrt(dx * dx + dz * dz)
                        local blocked = workspace:Raycast(headPoint, foodPosition - headPoint, pickupParams)
                        local held = claims[food]
                        if not blocked and (not held or horizontal < held.distance or (horizontal == held.distance and candidate.player.UserId < held.candidate.player.UserId)) then
                            claims[food] = {distance = horizontal, candidate = candidate}
                        end
                    end
                end)
            end
            for food, claim in claims do
                if food.owner ~= nil then
                    removeOwned(food) -- BD-1175: eaten once, never comes back
                else
                    food.readyAt = now + FoodRespawn.seconds(food.kind.id, respawnTiers, Config.FoodRespawnByKind, Config.FoodRespawnSeconds) -- BD-1081: one table lookup per eaten food, the hiddenFoods tick below is unchanged
                    food.hidden = true
                    hiddenFoods[food] = true
                    lentRestore(food) -- BD-1344: an eaten treat respawns where the map put it
                    show(food, false)
                end
                claim.candidate.gained += food.kind.points * adminFoodMultiplier
                if trackTelemetry then claim.candidate.raw = (claim.candidate.raw or 0) + food.kind.points end -- BD-575: pickup value BEFORE the admin multiplier
                if trackObjectives then claim.candidate.items += 1 end -- BD-074: pickups per player this tick (summed, not reported one by one)
                if SpecialFoods.byId(food.kind.id) ~= nil then claim.candidate.special = food.kind.id claim.candidate.specials = (claim.candidate.specials or 0) + 1 end -- BD-1002
            end
            for _, candidate in candidates do
                if candidate.gained > 0 then
                    local c = candidate.character
                    local whole, carry = FoodCatchRules.award(candidate.gained, c:GetAttribute("FoodCatchCarry") or 0, c:GetAttribute("WeatherLootMultiplier") or 1)
                    c:SetAttribute("FoodCatchCarry", carry)
                    local before=c:GetAttribute("CatchScore") or 0
                    local after=RunEggTags.nextScore(before,whole,Config.MaxCatchScore,Config.RunEggMaxPerRun)
                    c:SetAttribute("CatchScore",after)
                    if after>before then RunLifecycle.noteNestWeather(c) end -- BD-479: a nest newly earned by this catch is stamped with the weather NOW (clear too)
                    if candidate.special ~= nil then -- BD-1002: tells this player's HUD to name the special food (a counter, so two in a row both show)
                        c:SetAttribute("SpecialFoodId", candidate.special)
                        c:SetAttribute("SpecialFoodSeq", (c:GetAttribute("SpecialFoodSeq") or 0) + (candidate.specials or 1))
                    end
                    -- BD-044: every catch is one run egg. Only eggs caught during weather carry a
                    -- compact catch-time tag {eventId, mutationId, n=catch ordinal}; clear-weather
                    -- eggs need none. Genes/traits are committed once at settlement.
                    local weatherId=workspace:GetAttribute("WeatherId") or "clear"
                    if after>before and weatherId~="clear" then
                        local ok,events=pcall(function() return Http:JSONDecode(c:GetAttribute("RunEggEvents") or "[]") end)
                        if not ok or typeof(events)~="table" then events={} end
                        RunEggTags.apply(events,weatherId,before,after,function() return eventRandom:NextNumber() end,FoodService.adminMutationScale(candidate.player))
                        c:SetAttribute("RunEggEvents",Http:JSONEncode(events))
                    end
                    if trackTelemetry then pcall(function() telemetry().noteFood(candidate.player, c:GetAttribute("RunId"), candidate.raw or 0, candidate.gained) end) end -- BD-575: ONE call per player per tick; BD-1096: pcall, telemetry can never skip the growth below
                    dinosaur.addGrowth(c, candidate.gained * Config.GrowthPerFood)
                    if trackObjectives then objectives().record(candidate.player, "food_eaten", candidate.items) end -- BD-074: after the pickups were claimed and the catch score was committed; ONE call per player per tick
                end
            end
        end
    end)
end
return FoodService
