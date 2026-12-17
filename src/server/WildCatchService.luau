--!strict
-- BD-1395 (docs/261 slice 1, owner 2026-12-10 catch loop): a calm herd of wild dinos you can catch when you are bigger.
-- ALL decisions live in Shared/WildCatchRules (pure, tools/verify_wild_catch.py); this file only builds the models, feeds real
-- positions in, drives Humanoids, runs the server catch step and keeps the carry bag in server memory per run id.
-- With Config.WildCatchEnabled false, start() returns before creating anything (no folder, no models, no loop) and nothing
-- else in the game calls this file, so the game is exactly as before.
-- Server-authoritative: the client never reports a catch. The bag lives here (never in a client-writable attribute); the
-- character only shows the read-only count WildCatchCount and the last note (WildCatchNote + WildCatchNoteSeq) for the toast.
-- Wild dinos never bite in slice 1; the predator NPCs (NpcPredatorService) are untouched.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local WildCatchService = {}

-- runId -> the dinos carried in that run ({speciesId, sizeTag, n}); server memory only, like RunLifecycle.runStartedAt.
local carried: {[string]: {any}} = {}
local carriedAt: {[string]: number} = {}

-- Called once by RunLifecycle when a run ends (HOME, defeat, disconnect). Hands settlement a clean copy of the bag for the
-- reasons that keep it (HOME, disconnect) and an empty list for a defeat, and forgets the bag either way (exactly once:
-- the settlement snapshot keeps the list for every retry; the run id ledger makes the credit exactly-once).
function WildCatchService.takeForSettlement(runId: any, reason: any): {any}
    local Rules = require(ReplicatedStorage.Shared.WildCatchRules)
    if typeof(runId) ~= "string" then return {} end
    local list = carried[runId]
    carried[runId], carriedAt[runId] = nil, nil
    -- BD-1465 (slice 5a): with Config.WildCatchTraitsEnabled each kept dino also carries its checked traits; off = slice 1 exactly
    local traits = if (Config :: any).WildCatchTraitsEnabled == true then {genesValid = require(ReplicatedStorage.Shared.EggGenetics).valid} else nil
    -- BD-1477 (slice 6): with Config.CatchLoopSlice6Enabled each kept dino also keeps its shown number and rare mark for the boards
    return Rules.settlementList(list, reason, traits, if (Config :: any).CatchLoopSlice6Enabled == true then true else nil)
end

function WildCatchService.carriedCount(runId: any): number
    local list = if typeof(runId) == "string" then carried[runId] else nil
    return if list then #list else 0
end

-- BD-1421 (docs/261 slice 2, gap 8): set by start() only while Config.WildRareSpawnsEnabled is on; nil = the starter herd does nothing.
local starterHook: ((Player) -> number)? = nil

-- Called by StarterRunService right after it started a brand-new save's first run: 2-3 Small tier-1 wild dinos within 25 studs.
-- Returns how many were placed (0 with the flag off or before the wild dinos started).
function WildCatchService.starterHerd(player: Player): number
    if (Config :: any).WildCatchEnabled ~= true or (Config :: any).WildRareSpawnsEnabled ~= true or starterHook == nil then return 0 end
    return (starterHook :: (Player) -> number)(player)
end

function WildCatchService.start()
    if (Config :: any).WildCatchEnabled ~= true then return end
    local ROOT_SIZE = Vector3.new(2.4, 2, 3.2)
    local HIP_HEIGHT = 2
    local GROUND_HEIGHT = ROOT_SIZE.Y / 2 + HIP_HEIGHT
    -- services looked up only when the wild dinos start, so RunLifecycle can require this module for the bag alone
    local RunService = game:GetService("RunService")
    local PhysicsService = game:GetService("PhysicsService")
    local HttpService = game:GetService("HttpService")
    local Rules = require(ReplicatedStorage.Shared.WildCatchRules)
    local Npc = require(ReplicatedStorage.Shared.NpcPredatorRules)
    local Layout = require(ReplicatedStorage.Shared.IslandLayout)
    local Placement = require(ReplicatedStorage.Shared.BiomePlacement)
    local HubScale = require(ReplicatedStorage.Shared.HubScaleRules)
    local Visual = require(ReplicatedStorage.Shared.DinosaurVisual)
    local LowPoly = require(ReplicatedStorage.Shared.LowPolyDinos)
    local NpcLowPoly = require(ReplicatedStorage.Shared.NpcLowPoly)
    local HitRadius = require(script.Parent.HitRadius)
    local PrivateState = require(script.Parent.PrivateState)
    local curveV2 = (Config :: any).ProgressionCurveV2Enabled == true
    local W = if curveV2 then Rules.DenseConfig else Rules.Config
    -- BD-1421 (docs/261 slice 2): rarity, announced rare spawns, the race and the starter herd, only while this second flag is on.
    -- Off = every branch below that reads `rareOn` is skipped and the herd is exactly slice 1.
    local rareOn = (Config :: any).WildRareSpawnsEnabled == true
    local Rare = if rareOn then require(ReplicatedStorage.Shared.WildRareRules) else nil :: any
    local function requirement(species: string, word: string, rarity: string?, scale: number): number
        if curveV2 then return Rules.requirementV2(species, word, Config.SpeciesRarities, rarity) end
        return Rules.display(Rules.sizeNumber(Rules.baseNumber(species, Config.SpeciesRarities), word, scale))
    end
    local secretReady: {string} = {}
    if rareOn and Config.SecretSpeciesEnabled == true then
        local ok, ids = pcall(function() return require(ReplicatedStorage.Shared.SecretSpeciesConfig).readyIds() end)
        if ok and typeof(ids) == "table" then secretReady = ids end
    end
    local function displayName(species: string): string
        local name = (Config.SpeciesDisplayNames :: any)[species]
        if typeof(name) == "string" then return name end
        local ok, secretName = pcall(function() return require(ReplicatedStorage.Shared.SecretSpeciesConfig).name(species) end)
        return if ok and typeof(secretName) == "string" then secretName else "Dino"
    end
    local function news(kind: string, w: any, catcher: Player?)
        pcall(function()
            require(script.Parent.RareHatchService).spawnNews({k = "spawn", kind = kind, rarity = w.rarity, species = displayName(w.species),
                colour = w.colour, name = if catcher then require(ReplicatedStorage.Shared.RareHatch).cleanName(catcher.DisplayName) else nil})
        end)
    end
    -- BD-1420 (OWNER 2026-12-10 "Shrink them too"): with Config.SmallSpawnEnabled a wild dino is drawn AND numbered at
    -- SmallSpawnScale (0.6) of today's size, the same factor as a fresh player dino, so a wild Normal Compy matches a fresh Compy.
    local function wildSpawnScale(): number
        if (Config :: any).SmallSpawnEnabled ~= true then return 1 end
        local s = (Config :: any).SmallSpawnScale
        return if typeof(s) == "number" and s > 0 and s <= 1 then s else 1
    end
    -- BD-1439: a wild dino drawn below scale 1 (Tiny / Small words, the small-spawn shrink) gets the hit radius of the body it
    -- shows. HitSize floors the scale at 1, so it used the full-size radius: a Tiny raptor (drawn 0.3) touched a player 5.8 studs
    -- away. The low-poly radius is linear in scale, so radius(1) x scale is the drawn body. Flag off: the model is measured as drawn.
    local function wildRadius(model: Model, species: string, scale: number): number
        if scale < 1 and HitRadius.lowPolyOn() then
            return HitRadius.of(model, species, 1) * scale
        end
        return HitRadius.of(model, species, scale)
    end

    local terrain = Npc.newTerrain({half = Config.ArenaHalfWidth, seed = Config.WorldArtSeed})
    local rng = Random.new()
    -- BD-1465 (docs/261 slice 5a, Config.WildCatchTraitsEnabled): traits per spawn, featured species x2 inside their tier, the rotation
    -- biome's word row, the weather boost. Off = every branch that reads `traitsOn` is skipped: the same draws as slice 3.
    local traitsOn = (Config :: any).WildCatchTraitsEnabled == true
    local slice6On = (Config :: any).CatchLoopSlice6Enabled == true -- BD-1477 (docs/261 slice 6): board marks + the "Catch a dino" goal
    local Genetics = if traitsOn then require(ReplicatedStorage.Shared.EggGenetics) else nil :: any
    local weatherRows = if traitsOn then require(ReplicatedStorage.Shared.ProgressionConfig).Weather else nil
    local Rotation = if traitsOn then require(ReplicatedStorage.Shared.BiomeRotation) else nil :: any
    local rotationOn = traitsOn and Rotation.enabled(Config)
    local featuredOn = traitsOn and require(ReplicatedStorage.Shared.BiomeFeatured).enabled(Config)
    local function rotationBiome(): string?
        local v = workspace:GetAttribute("CurrentBiome") -- set by BiomeService (the same attribute RewardMath.featuredWeights reads)
        return if typeof(v) == "string" then v else nil
    end
    local function boosted(weights: {number}): {number}? -- the weather boost (s3.3): nil = the unchanged slice weights
        if not traitsOn then return nil end
        return Rules.boostWeights(weights, Rules.weatherActive(workspace:GetAttribute("WeatherId")))
    end
    local function pickFrom(pool: {string}): string
        if not traitsOn then return pool[rng:NextInteger(1, #pool)] end
        local biome = if featuredOn then rotationBiome() else nil
        return Rules.pickSpecies(pool, if biome then Rotation.Featured[biome] else nil, rng:NextNumber()) :: string
    end
    local byTier = if curveV2 then Rules.speciesByTierV2(Config.SpeciesOrder, Config.SpeciesRarities) else Rules.speciesByTier(Config.SpeciesOrder, Config.SpeciesRarities)
    local folder = Instance.new("Folder")
    folder.Name = Rules.FolderName
    folder.Parent = workspace
    local groundParams = RaycastParams.new()
    groundParams.FilterType = Enum.RaycastFilterType.Include
    groundParams.FilterDescendantsInstances = {workspace.Terrain, workspace:FindFirstChild("BeDinoArena") or workspace.Terrain}
    local collisionGroupReady = PhysicsService:IsCollisionGroupRegistered("DinoControllers")

    type Wild = {id: number, model: Model, humanoid: Humanoid, root: BasePart, species: string, word: string, number: number,
        radius: number, x: number, y: number, z: number, homeX: number, homeZ: number, farSince: number?, flee: any,
        goal: Vector3?, goalAt: number, idleUntil: number, caught: boolean,
        rarity: string?, colour: string?, announced: boolean, spawnedAt: number, claimedBy: number?, -- BD-1421 (slice 2 only)
        traits: any?} -- BD-1465 (slice 5a only): {stage, shiny, mutationId, genes}
    local wilds: {[number]: Wild} = {}
    local serial = 0
    local lastNote: {[Player]: number} = setmetatable({}, {__mode = "k"}) :: any

    local function pointOk(x: number, z: number): boolean
        local limit = terrain.half - Npc.Config.SpawnEdgeMargin
        if math.abs(x) > limit or math.abs(z) > limit then return false end
        if Layout.inPool(x, z, Npc.Config.PoolMargin) then return false end
        if Placement.keepOutClearance(x, z, true) < Npc.Config.SpawnKeepOutClearance then return false end
        if Placement.slope(Layout.height, x, z) > Npc.Config.SpawnMaxSlopeDeg then return false end
        return true
    end

    local function walkOk(x: number, z: number): boolean
        local limit = terrain.half - Npc.Config.PatrolEdgeMargin
        return math.abs(x) <= limit and math.abs(z) <= limit and not Layout.inPool(x, z, 4)
    end

    local function biomeAt(x: number, z: number): string
        if Npc.inSafeZone(x, z) then return "meadow" end -- the start meadow: Tiny / Small / Normal only (docs/261 s2.4)
        if traitsOn then -- BD-1465: with rotation on, the island's rotation biome picks the row (WildCatchRules.RotationRow)
            return Rules.wordBiome(Npc.biomeAt(terrain, x, z), if rotationOn then rotationBiome() else nil, false)
        end
        return Npc.biomeAt(terrain, x, z)
    end

    local function remove(id: number)
        local w = wilds[id]
        wilds[id] = nil
        if w then w.model:Destroy() end
    end

    local function build(species: string, word: string, number: number, x: number, z: number, rarity: string?, colour: string?): boolean
        local hit = workspace:Raycast(Vector3.new(x, Config.TerrainTop + 200, z), Vector3.new(0, -(Config.TerrainTop + 400), 0), groundParams)
        if not hit then return false end
        local scale = (Rules.Multiplier[word] or 1) * wildSpawnScale() -- BD-1420: wild dinos shrink with the small spawn
        serial += 1
        local model = Instance.new("Model")
        model.Name = "WildDino" .. serial
        local root = Instance.new("Part")
        root.Name = "HumanoidRootPart"
        root.Size = ROOT_SIZE
        root.Transparency = 1
        root.CanTouch = false
        root.CanQuery = false
        root.CFrame = CFrame.new(x, hit.Position.Y + GROUND_HEIGHT + 1, z)
        if collisionGroupReady then root.CollisionGroup = "DinoControllers" end -- passes through players, like players pass each other
        root.Parent = model
        local humanoid = Instance.new("Humanoid")
        humanoid.HipHeight = HIP_HEIGHT
        humanoid.RequiresNeck = false
        humanoid.BreakJointsOnDeath = false
        humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
        humanoid.UseJumpPower = true
        humanoid.JumpPower = 0
        humanoid.AutoJumpEnabled = false
        humanoid.MaxSlopeAngle = Config.MaxSlopeAngle
        humanoid.WalkSpeed = W.PatrolSpeed
        humanoid.Parent = model
        model.PrimaryPart = root
        -- Public, read-only facts the client draws the tag from (the client never decides a catch).
        model:SetAttribute("WildDino", true)
        model:SetAttribute("WildSpecies", species)
        model:SetAttribute("WildWord", word)
        model:SetAttribute("WildNumber", number)
        local announced = rareOn and Rare.isAnnounced(rarity)
        if rareOn and rarity then -- BD-1421: the rarity line, the beam and the rare arrow read these (public facts, read-only)
            model:SetAttribute("WildRarity", rarity)
            if announced then model:SetAttribute("WildAnnounced", true) end
        end
        -- BD-1465 (slice 5a): this spawn's traits (s3.3), rolled here so every spawn path (herd, announced, starter) gets them. Public,
        -- read-only facts for the tag's trait line and the client body look (WildTagClient); the catch copies them from `traits` below.
        local traits: any = nil
        if traitsOn then
            local row = biomeAt(x, z)
            local mutation, chance = Rules.weatherMutation(workspace:GetAttribute("WeatherId"), weatherRows)
            traits = Rules.rollTraits({stage = rng:NextNumber(), shiny = rng:NextNumber(), weather = rng:NextNumber(), biome = rng:NextNumber()},
                {row = row, weatherMutation = mutation, weatherChance = chance})
            traits.genes = Genetics.roll(0, rng, true) -- colour and pattern rolled exactly like an egg's (safe: never Cracked)
            if traits.stage then model:SetAttribute("WildStage", traits.stage) end
            if traits.shiny then model:SetAttribute("WildShiny", true) end
            if traits.mutationId then model:SetAttribute("WildMutation", traits.mutationId) end
            model:SetAttribute("WildTrait", Rules.tagTrait(traits)) -- the one tag word (nil = a plain dino)
            local okJson, json = pcall(function() return HttpService:JSONEncode(traits.genes) end)
            if okJson then model:SetAttribute("WildGenes", json) end
        end
        model.Parent = folder
        pcall(function() root:SetNetworkOwner(nil) end) -- the server owns the physics: no client can steer it
        -- Same look path as the predator NPCs (low-poly clone with Config.LowPolyDinos, else the legacy visual), no wild tint:
        -- these are friendly dinos you collect. Any failure keeps the legacy visual.
        local lowPoly: Model? = nil
        local models = ReplicatedStorage:FindFirstChild(LowPoly.FolderName)
        local mode = NpcLowPoly.pick(LowPoly.enabled(), LowPoly.has(species), models ~= nil and models:FindFirstChild(species) ~= nil)
        if mode == "lowpoly" then
            local ok, result = pcall(function(): Model?
                local clone = LowPoly.clone(species, nil)
                if not clone then return nil end
                clone.Name = "WildVisual"
                clone:ScaleTo(scale)
                clone:PivotTo(root.CFrame * CFrame.new(0, -GROUND_HEIGHT, 0))
                for _, part in clone:GetDescendants() do
                    if part:IsA("BasePart") then
                        part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, false, true
                        local weld = Instance.new("Weld")
                        weld.Name = "ResourceWeld"
                        weld.C0 = root.CFrame:ToObjectSpace(part.CFrame)
                        weld.Part0, weld.Part1, weld.Parent = root, part, part
                    end
                end
                clone.Parent = model
                return clone
            end)
            if ok and result then lowPoly = result else warn("[Be Dino] wild dino low-poly visual failed for " .. species .. " (" .. tostring(result) .. "); legacy visual") end
        end
        if lowPoly then
            model:SetAttribute("NpcLowPoly", true)
        else
            Visual.render(model, scale, species, if traits and traits.stage then traits.stage else "base") -- BD-1465: the legacy stage look
            for _, item in model:GetDescendants() do
                if item:IsA("BasePart") and item ~= root then
                    item.CanCollide, item.CanTouch, item.CanQuery, item.Massless = false, false, false, true
                end
            end
            if traits and traits.mutationId then require(ReplicatedStorage.Shared.MutationLook).apply(model, traits.mutationId) end -- BD-1465
        end
        local now = workspace:GetServerTimeNow()
        wilds[serial] = {id = serial, model = model, humanoid = humanoid, root = root, species = species, word = word, number = number,
            radius = math.clamp(wildRadius(model, species, scale), 0.8, 14), x = x, y = root.Position.Y, z = z, homeX = x, homeZ = z,
            farSince = nil, flee = Rules.newFlee(), goal = nil, goalAt = 0, idleUntil = now + rng:NextNumber(W.IdleMin, W.IdleMax), caught = false,
            rarity = rarity, colour = colour, announced = announced == true, spawnedAt = now, claimedBy = nil, traits = traits}
        if announced then news("spawn", wilds[serial]) end -- BD-1421: "Legendary T-Rex has spawned!" for everyone
        return true
    end

    -- Every player with a body; `active` = in a run (only active players catch, are fled from or get spawns).
    local function snapshot(): {any}
        local list = {}
        for _, player in Players:GetPlayers() do
            local character = player.Character
            local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
            local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
            if character and root and root:IsA("BasePart") and humanoid then
                local runId = character:GetAttribute("RunId")
                local active = character:GetAttribute("RunState") == "Active" and humanoid.Health > 0 and typeof(runId) == "string"
                local number = Rules.playerNumber(character:GetAttribute("SpeciesId"), Rules.playerWord(character:GetAttribute("BigDinosaur"),
                    character:GetAttribute("SizeTag")), character:GetAttribute("GrowthScore"), Config, HubScale, character:GetAttribute("CatchRarity")) -- BD-1452: the one shared helper (BD-1419: drawn growth)
                table.insert(list, {player = player, character = character, runId = runId, active = active, number = number,
                    x = root.Position.X, y = root.Position.Y, z = root.Position.Z, speed = humanoid.WalkSpeed,
                    radius = math.clamp(HitRadius.of(character), 0, 14)})
            end
        end
        return list
    end

    local function storedOf(player: Player): number
        local ok, collection = pcall(function() return HttpService:JSONDecode(PrivateState.get(player, "CollectionJson") or "{}") end)
        return if ok then Rules.storedCount(collection) else 0
    end

    -- One toast note for the owner's client (rate-limited except for a catch).
    local function note(p: any, text: string, force: boolean?)
        local now = os.clock()
        if not force and lastNote[p.player] and now - (lastNote[p.player] :: number) < W.NoteGapSeconds then return end
        lastNote[p.player] = now
        local character = p.character :: Model
        character:SetAttribute("WildCatchNote", text)
        character:SetAttribute("WildCatchNoteSeq", ((character:GetAttribute("WildCatchNoteSeq") :: number?) or 0) + 1)
    end

    -- The server catch step: first touch the step sees wins (single-threaded), exactly once per wild dino.
    local function catchStep(players: {any})
        for _, p in players do
            if p.active then
                for id, w in wilds do
                    if not w.caught and Rules.planar(p.x, p.z, w.x, w.z) <= p.radius + w.radius and math.abs(p.y - w.y) <= W.VerticalLimit then
                        local list = carried[p.runId] or {}
                        local verdict = Rules.bump(p.number, w.number, #list, 0)
                        if verdict == "caught" and Rules.homeFull(storedOf(p.player), #list) then verdict = "home_full" end
                        -- BD-1421: first catch wins. claimedBy is set ONCE here, inside this single-threaded step; any later claim is refused.
                        if verdict == "caught" and rareOn and not Rare.claim(w, p.player.UserId) then
                            note(p, "too_slow")
                            continue
                        end
                        if verdict == "caught" then
                            w.caught = true
                            if rareOn and w.announced then
                                news("caught", w, p.player) -- "Mia caught the Legendary T-Rex!"
                                local player = p.player :: Player
                                player:SetAttribute("WildBeamPauseUntil", Rare.cooldownUntil(workspace:GetServerTimeNow())) -- no beam for 5 min
                            end
                            local kept: any = {speciesId = w.species, sizeTag = w.word, n = #list + 1}
                            if curveV2 then kept.rarity = w.rarity end
                            if traitsOn and w.traits then -- BD-1465: the caught copy keeps its traits (checked again at settlement)
                                kept.stage, kept.shiny, kept.mutationId, kept.genes = w.traits.stage, w.traits.shiny, w.traits.mutationId, w.traits.genes
                            end
                            if slice6On then -- BD-1477: the boards' number and rare mark (checked again at settlement)
                                kept.number, kept.rare = w.number, Rules.isRareCatch(w.rarity, (Config.SpeciesRarities :: any)[w.species])
                            end
                            table.insert(list, kept)
                            carried[p.runId], carriedAt[p.runId] = list, os.clock()
                            -- BD-1477: tutorial goal "Catch a dino", after the server catch (w.caught makes it once per wild dino; id-less, so
                            -- it never fills the objective replay ring)
                            if slice6On and Config.ObjectivesEnabled == true then require(script.Parent.ObjectiveService).record(p.player, "wild_caught", 1) end
                            local character = p.character :: Model
                            character:SetAttribute("WildCatchCount", #list)
                            -- BD-1471: a Gold / Emerald / Diamond / Shiny catch adds its trait as a 4th field (the client's special toast);
                            -- flag off or any other catch = the slice 1 note exactly
                            local special = if traitsOn then Rules.catchTrait(w.traits) else nil
                            note(p, "caught|" .. w.word .. "|" .. w.species .. (if special then "|" .. special else ""), true)
                            remove(id)
                        else
                            note(p, verdict)
                        end
                    end
                end
            end
        end
    end

    local function moveStep(players: {any}, now: number)
        for id, w in wilds do
            if not w.model.Parent or not w.root.Parent or w.root.Position.Y < -50 then
                remove(id)
                continue
            end
            local pos = w.root.Position
            w.x, w.y, w.z = pos.X, pos.Y, pos.Z
            local nearest, threat = math.huge, nil
            for _, p in players do
                local d = Rules.planar(w.x, w.z, p.x, p.z)
                if d < nearest then nearest = d end
                if p.active and d <= W.FleeTriggerRange and Rules.canCatch(p.number, w.number) and (threat == nil or d < threat.d) then
                    threat = {p = p, d = d}
                end
            end
            if rareOn and w.announced then
                -- BD-1421: an announced dino ignores the far despawn and runs away when its 3 minutes are up
                if Rare.expired(w.spawnedAt, now) then
                    news("gone", w)
                    remove(id)
                    continue
                end
            else
                local farSince, gone = Rules.farStep(w.farSince, nearest, now)
                w.farSince = farSince
                if gone then
                    remove(id)
                    continue
                end
            end
            if nearest > W.SleepRange then
                w.humanoid:Move(Vector3.zero)
                continue
            end
            local mode = Rules.fleeStep(w.flee, now, threat ~= nil)
            if mode == "flee" and threat then
                local dx, dz = w.x - threat.p.x, w.z - threat.p.z
                local len = math.max(0.01, math.sqrt(dx * dx + dz * dz))
                local gx, gz = w.x + dx / len * W.FleeDistance, w.z + dz / len * W.FleeDistance
                if not walkOk(gx, gz) then gx, gz = w.x - dz / len * W.FleeDistance, w.z + dx / len * W.FleeDistance end -- sideways at a wall or pool
                w.humanoid.WalkSpeed = Rules.fleeSpeed(threat.p.speed)
                w.goal, w.goalAt = Vector3.new(gx, w.y, gz), now
                w.humanoid:MoveTo(w.goal)
            else
                w.humanoid.WalkSpeed = W.PatrolSpeed
                local arrived = w.goal == nil or Rules.planar(w.x, w.z, (w.goal :: Vector3).X, (w.goal :: Vector3).Z) < 2 or now - w.goalAt > 6
                if arrived and now >= w.idleUntil then
                    local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(4, W.PatrolRadius)
                    local gx, gz = w.homeX + math.cos(a) * r, w.homeZ + math.sin(a) * r
                    if walkOk(gx, gz) then
                        w.goal, w.goalAt = Vector3.new(gx, w.y, gz), now
                        w.humanoid:MoveTo(w.goal)
                        w.idleUntil = now + rng:NextNumber(W.IdleMin, W.IdleMax) + 4
                    end
                end
            end
        end
    end

    local function spawnStep(players: {any})
        local wildPts, playerPts, active = {}, {}, {}
        for _, w in wilds do table.insert(wildPts, {x = w.x, z = w.z}) end
        for _, p in players do
            table.insert(playerPts, {x = p.x, z = p.z})
            if p.active then table.insert(active, p) end
        end
        if #wildPts >= W.WildMax or #active == 0 then return end
        if rareOn then -- BD-1421: roll the rarity first; an announced one goes to a fair random spot (s3.2)
            local alive = 0
            for _, w in wilds do if w.announced then alive += 1 end end
            local rolled = Rare.roll(rng:NextNumber(), #secretReady > 0, if curveV2 then Rules.WeightsV2 else boosted(Rare.Weights))
            local rarity = if curveV2 and Rare.isAnnounced(rolled) and alive >= Rare.Config.MaxAnnouncedAlive then "common" else Rare.limitAlive(rolled, alive)
            if Rare.isAnnounced(rarity) then
                local numbers = {}
                for _, a in active do table.insert(numbers, a.number) end
                local scale = wildSpawnScale()
                local species = if rarity == "secret" then secretReady[rng:NextInteger(1, #secretReady)] else nil
                if species == nil then
                    local pool = byTier[if curveV2 then Rules.CatchRankV2[rarity] else Rare.SpeciesTier[rarity]]
                    if not pool or #pool == 0 then return end
                    species = pickFrom(pool) -- BD-1465: featured x2 (flag off = the uniform pick as before)
                end
                local base = Rules.baseNumber(species, Config.SpeciesRarities)
                local word = if curveV2 then "normal" else Rare.bandWord(base * scale, Rare.median(numbers), Rules.Words, Rules.Multiplier)
                local number = requirement(species, word, rarity, scale)
                local colour = if rarity == "mythic" then Rare.mythicColour(rng:NextNumber()) else nil
                local limit = terrain.half - Npc.Config.SpawnEdgeMargin
                for _ = 1, Rare.Config.PlaceTries do
                    local x, z = rng:NextNumber(-limit, limit), rng:NextNumber(-limit, limit)
                    if pointOk(x, z) and not Npc.inSafeZone(x, z) and Rare.farFromAll(x, z, playerPts) and Rules.spawnAllowed(x, z, wildPts, playerPts, curveV2) then
                        build(species :: string, word, number, x, z, rarity, colour)
                        return
                    end
                end
                return -- no fair spot this time: the roll is given up
            end
            local p = active[rng:NextInteger(1, #active)]
            if Rules.countNear(p.x, p.z, wildPts, W.NearRadius) >= W.NearCap then return end
            for _ = 1, 8 do
                local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(W.SpawnRingMin, W.SpawnRingMax)
                local x, z = p.x + math.cos(a) * r, p.z + math.sin(a) * r
                if pointOk(x, z) and Rules.spawnAllowed(x, z, wildPts, playerPts, curveV2) then
                    local tier = if curveV2 then Rules.CatchRankV2[rarity] else Rare.SpeciesTier[rarity]
                    local pool = byTier[tier]
                    if pool and #pool > 0 then
                        local species = pickFrom(pool)
                        local word = Rules.rollWord(biomeAt(x, z), tier, rng:NextNumber())
                        local number = requirement(species, word, rarity, wildSpawnScale())
                        build(species, word, number, x, z, rarity, nil)
                    end
                    return
                end
            end
            return
        end
        local p = active[rng:NextInteger(1, #active)] -- one spawn per step, for one player in a run
        if Rules.countNear(p.x, p.z, wildPts, W.NearRadius) >= W.NearCap then return end
        for _ = 1, 8 do
            local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(W.SpawnRingMin, W.SpawnRingMax)
            local x, z = p.x + math.cos(a) * r, p.z + math.sin(a) * r
            if pointOk(x, z) and Rules.spawnAllowed(x, z, wildPts, playerPts, curveV2) then
                local tier = Rules.rollTier(rng:NextNumber(), boosted(Rules.TierWeights)) -- BD-1465: weather boost (off = nil = as before)
                local pool = byTier[tier]
                if pool and #pool > 0 then
                    local species = pickFrom(pool)
                    local word = Rules.rollWord(biomeAt(x, z), tier, rng:NextNumber())
                    local number = requirement(species, word, nil, wildSpawnScale())
                    build(species, word, number, x, z)
                end
                return
            end
        end
    end

    if rareOn then
        -- BD-1421 (gap 8): the first 30 seconds. 2-3 Small tier-1 wild dinos within 25 studs of a brand-new save's starter run (they are
        -- green for the starter Normal Compy: 65 >= 1.1 x 46 at any spawn scale). They may land closer than SpawnMinPlayerDistance and above
        -- WildMax (at most StarterMax extra; far ones leave as usual). The run character is marked WildStarter so the arrow turns HOME
        -- after the first catch.
        starterHook = function(player: Player): number
            local character = player.Character
            local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
            local pool = byTier[Rare.Config.StarterTier]
            if not character or not root or not root:IsA("BasePart") or not pool or #pool == 0 then return 0 end
            character:SetAttribute("WildStarter", true)
            -- BD-1523 (Config.WildSpawnLessonEnabled): the lesson set Tiny / Small / Big Compy instead of 2-3 Small tier-1 dinos
            local plan = Rare.starterPlan((Config :: any).WildSpawnLessonEnabled == true, Rare.starterCount(rng:NextNumber()))
            local count = #plan
            local radii = {}
            for i = 1, count do radii[i] = rng:NextNumber() end
            local placed = 0
            local scale = wildSpawnScale()
            for i, spot in Rare.starterSpots(root.Position.X, root.Position.Z, count, rng:NextNumber(), radii) do
                if walkOk(spot.x, spot.z) then
                    local species = plan[i].species or pool[rng:NextInteger(1, #pool)]
                    local word = plan[i].word
                    local number = requirement(species, word, "common", scale)
                    if build(species, word, number, spot.x, spot.z, "common", nil) then placed += 1 end
                end
            end
            return placed
        end
    end

    local accumulator, spawnClock = 0, 0
    RunService.Heartbeat:Connect(function(dt)
        accumulator += dt
        if accumulator < W.TickSeconds then return end
        accumulator = 0
        local now = workspace:GetServerTimeNow()
        local players = snapshot()
        catchStep(players)
        moveStep(players, now)
        if rareOn then
            -- BD-1421: the announced dino's spot as folder attributes, so every client can draw the beam and the arrow even where the
            -- model itself is not streamed in (it is at least 90 studs away). One announced dino at a time (MaxAnnouncedAlive).
            local spot: Vector3?, rarity: string? = nil, nil
            for _, w in wilds do
                if w.announced and not w.caught then spot, rarity = Vector3.new(w.x, w.y, w.z), w.rarity break end
            end
            local old = folder:GetAttribute("WildRareSpot")
            if spot == nil or typeof(old) ~= "Vector3" or (old - spot).Magnitude > 1 then folder:SetAttribute("WildRareSpot", spot) end
            if folder:GetAttribute("WildRareRarity") ~= rarity then folder:SetAttribute("WildRareRarity", rarity) end
        end
        spawnClock += W.TickSeconds
        if spawnClock >= W.SpawnEverySeconds then
            spawnClock = 0
            spawnStep(players)
            local clock = os.clock()
            for runId, at in carriedAt do -- a run that never settled cannot pin its bag forever
                if clock - at > 6 * 3600 then carried[runId], carriedAt[runId] = nil, nil end
            end
        end
    end)
end

return WildCatchService
