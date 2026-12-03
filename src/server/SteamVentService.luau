--!strict
-- BD-1344 (docs/253 Volcano card): the steam vents, server side. While the volcano is the biome (BiomeRotation) six vent mounds stand on open ground
-- (Shared/SteamVentRules.Spots). Each cycles every 40-60 s: the CLIENTS draw the 2 s glow warning and the steam puff and give the soft hop (client/SteamVent);
-- THIS service owns what everyone must agree on: the mounds (6 parts, no collision) and the treats, 3-5 per puff, MOVED from the zone food map
-- (FoodService.lendFood: no food is added, egg pace docs/119). All timing is server time (SteamVentRules.state), so nothing is sent between them.
-- Vents appear and disappear inside the storm with the biome, like the landmarks. No-op unless SteamVentRules.enabled(Config).
-- Mesh: the Model asset BiomeArt.VentModelAsset is loaded ONCE with InsertService:LoadAsset and its MeshPart cloned; when BiomeArt.VentMeshId is filled in
-- (read from that MeshPart in Studio) the vent is a plain MeshPart made with CreateMeshPartAsync instead. Either route failing = no vents, logged once.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local InsertService = game:GetService("InsertService")
local TweenService = game:GetService("TweenService")
local Config = require(ReplicatedStorage.Shared.Config)
local Rotation = require(ReplicatedStorage.Shared.BiomeRotation)
local Rules = require(ReplicatedStorage.Shared.SteamVentRules)

local SteamVentService = {}

type Vent = {part: BasePart, top: Vector3, cycle: number?}

-- BiomeArt arrives in its own PR (BD-1347); until it is here the ids fall back to the ones in SteamVentRules, and the plain-MeshPart route stays off.
local function artIds(): (number, number?, number?)
    local shared = ReplicatedStorage:FindFirstChild("Shared")
    local module = if shared then shared:FindFirstChild("BiomeArt") else nil
    if module and module:IsA("ModuleScript") then
        local ok, art = pcall(require, module)
        if ok and type(art) == "table" then
            return art.VentModelAsset or Rules.ModelAsset, art.VentMeshId, art.VentTextureId
        end
    end
    return Rules.ModelAsset, nil, nil
end

local template: BasePart? = nil
local templateTried = false
local function ventTemplate(): BasePart?
    if templateTried then return template end
    templateTried = true
    local modelAsset, meshId, textureId = artIds()
    if meshId ~= nil then -- the plain MeshPart route (ids read from the loaded Model once in Studio)
        local ok, made = pcall(function()
            return InsertService:CreateMeshPartAsync("rbxassetid://" .. tostring(meshId), Enum.CollisionFidelity.Box, Enum.RenderFidelity.Automatic)
        end)
        if ok and made then
            if textureId ~= nil then made.TextureID = "rbxassetid://" .. tostring(textureId) end
            template = made
        end
    end
    if template == nil then
        local ok, loaded = pcall(function() return InsertService:LoadAsset(modelAsset) end)
        if ok and loaded then
            local mesh = loaded:FindFirstChildWhichIsA("MeshPart", true)
            if mesh then template = mesh:Clone() end
            loaded:Destroy()
        end
    end
    if template == nil then
        warn("[Be Dino] steam vents: the vent mesh did not load (model " .. tostring(modelAsset) .. "), so there are no vents this session")
        return nil
    end
    local t = template :: BasePart
    t.Name = "SteamVent"
    t.Anchored, t.CanCollide, t.CanQuery, t.CanTouch, t.Massless = true, false, false, false, true -- a mound you walk through: nobody can get stuck on it
    t.CastShadow = true
    return t
end

-- The ground under (x, z): the terrain top, never water, never steep, and nothing from the arena (a rock or a trunk that still collides) inside the footprint.
local function groundAt(x: number, z: number, groundParams: RaycastParams, blockParams: OverlapParams): Vector3?
    local hit = workspace:Raycast(Vector3.new(x, Config.TerrainTop + 20, z), Vector3.new(0, -Config.TerrainTop - 60, 0), groundParams)
    if not hit or hit.Material == Enum.Material.Water or hit.Normal.Y < .94 then return nil end
    local half = Rules.MeshSize[1] * .5 + 1
    if #workspace:GetPartBoundsInRadius(hit.Position + Vector3.new(0, 3, 0), half, blockParams) > 0 then return nil end
    return hit.Position
end

function SteamVentService.start()
    if not Rules.enabled(Config) then return end
    local Food = require(script.Parent.FoodService)
    task.spawn(function()
        local t0 = os.clock()
        while not workspace:GetAttribute("IslandTerrainReady") and os.clock() - t0 < 120 do task.wait(.5) end
        local arena = workspace:WaitForChild("BeDinoArena", 60)
        if not arena then return end
        local groundParams = RaycastParams.new()
        groundParams.FilterType = Enum.RaycastFilterType.Include
        groundParams.FilterDescendantsInstances = {workspace.Terrain}
        local blockParams = OverlapParams.new()
        blockParams.FilterType = Enum.RaycastFilterType.Include
        blockParams.FilterDescendantsInstances = {arena}
        local vents: {[number]: Vent} = {}
        local folder: Folder? = nil
        local present = false
        local skippedLogged = false
        workspace:SetAttribute("SteamVentCount", 0)
        workspace:SetAttribute("SteamVentPuffs", 0)
        workspace:SetAttribute("SteamVentTreats", 0)

        local function build()
            local base = ventTemplate()
            if not base then return end
            local made = Instance.new("Folder")
            made.Name = "SteamVents"
            made.Parent = workspace
            folder = made
            local skipped = 0
            for i, spot in Rules.Spots do
                local ground = groundAt(spot.x, spot.z, groundParams, blockParams)
                if not ground then
                    for _, shift in Rules.Shifts do
                        ground = groundAt(spot.x + shift[1], spot.z + shift[2], groundParams, blockParams)
                        if ground then break end
                    end
                end
                if ground then
                    local part = base:Clone() :: BasePart
                    local size = part.Size
                    local final = CFrame.new(ground.X, ground.Y - Rules.SinkStuds + size.Y / 2, ground.Z) * CFrame.Angles(0, math.rad(i * 61), 0)
                    part:SetAttribute("VentIndex", i)
                    part:SetAttribute("VentBaseY", ground.Y)
                    part.CFrame = final - Vector3.new(0, size.Y + 1, 0) -- starts under the ground and rises
                    part.Parent = made
                    TweenService:Create(part, TweenInfo.new(Rules.RiseSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {CFrame = final}):Play()
                    vents[i] = {part = part, top = Vector3.new(ground.X, ground.Y - Rules.SinkStuds + size.Y, ground.Z), cycle = nil}
                else
                    skipped += 1
                end
            end
            if skipped > 0 and not skippedLogged then
                skippedLogged = true
                warn("[Be Dino] steam vents: " .. skipped .. " of " .. #Rules.Spots .. " spots had no open ground and have no vent")
            end
            workspace:SetAttribute("SteamVentCount", #made:GetChildren())
        end

        local function remove()
            Food.returnLent() -- every treat goes back to its place on the map
            local gone = folder
            folder = nil
            table.clear(vents)
            workspace:SetAttribute("SteamVentCount", 0)
            if gone then
                for _, part in gone:GetChildren() do
                    if part:IsA("BasePart") then
                        TweenService:Create(part, TweenInfo.new(Rules.RiseSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                            {CFrame = part.CFrame - Vector3.new(0, part.Size.Y + 1, 0)}):Play()
                    end
                end
                task.delay(Rules.RiseSeconds + .2, function() gone:Destroy() end)
            end
        end

        local function puff(i: number, vent: Vent, cycle: number)
            local n = Rules.treats(i, cycle)
            local targets = {}
            for k = 1, n do
                local x, z = Rules.ring(i, cycle, k, n)
                table.insert(targets, {x, z})
            end
            local T = Rules.Treat
            local moved = Food.lendFood(vent.top, T.reach, targets, T.lifetime, T.arc)
            workspace:SetAttribute("SteamVentPuffs", (workspace:GetAttribute("SteamVentPuffs") or 0) + 1)
            workspace:SetAttribute("SteamVentTreats", (workspace:GetAttribute("SteamVentTreats") or 0) + moved)
        end

        while true do
            local now = Rotation.clock(workspace:GetServerTimeNow(), workspace:GetAttribute("BiomeTestOffset"), RunService:IsStudio())
            local want = Rules.present(now)
            if want and not present then
                present = true
                build()
            elseif not want and present then
                present = false
                remove()
            end
            if present then
                local cycling = Rules.cycling(now) and #Players:GetPlayers() > 0
                for i, vent in vents do
                    local s = Rules.state(i, now)
                    if vent.cycle ~= nil and s.cycle ~= vent.cycle and cycling and s.sincePuff < 1.5 then puff(i, vent, s.cycle) end
                    vent.cycle = s.cycle
                end
            end
            task.wait(if present then .25 else 1)
        end
    end)
end

return SteamVentService
