--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.IslandLayout)
local SpawnGeometry = require(ReplicatedStorage.Shared.SpawnGeometry)

local RunLifecycle = {}
local PrivateState = require(script.Parent.PrivateState)
local CooldownMemory = require(script.Parent.CooldownMemory)
local RewardMath = require(script.Parent.RewardMath)
local StreamingTeleport = require(script.Parent.StreamingTeleport)
local lastPredator: {[Player]: number} = setmetatable({}, {__mode = "k"}) :: any
local exitMemory = CooldownMemory.new(120) -- BD-618 (f): the Home cooldown is keyed by UserId, so leaving and rejoining does not reset it
local requestEndRun: RemoteEvent? = nil
local settleRun = nil
local streamingStart: {[Player]: boolean} = {} -- BD-498: a player whose spawn area is being streamed in right now (StreamingEnabled only)
-- BD-090: server-side run start times (server clock); never replicated, never client-reported.
local runStartedAt: {[string]: number} = {}
-- BD-479: per-run ledger of the weather active when each bonus nest was FOUND (index = nest ordinal). Server-only like runStartedAt:
-- the nest gate is hidden, so it is never replicated. Filled by noteNestWeather, handed to settlement by the snapshot.
local runNestWeather: {[string]: {string}} = {}

-- Call after anything that changes a run's CatchScore, and at the minimum-run-time mark: those are the only moments a nest can
-- newly qualify, so every nest gets the weather of the moment it was found. No-op once the run has ended.
function RunLifecycle.noteNestWeather(character: Model)
    local runId = character:GetAttribute("RunId")
    if typeof(runId) ~= "string" then return end
    local startedAt = runStartedAt[runId]
    if not startedAt then return end
    local ledger = runNestWeather[runId]
    if not ledger then
        ledger = {}
        runNestWeather[runId] = ledger
    end
    RewardMath.recordNestWeather(ledger :: {string}, character:GetAttribute("CatchScore"), workspace:GetServerTimeNow() - startedAt, workspace:GetAttribute("WeatherId"))
end

function RunLifecycle.prepareSanctuary(player: Player, character: Model)
    character:SetAttribute("RunState", "Sanctuary")
    character:SetAttribute("GrowthScore", 0)
    character:SetAttribute("CatchScore", 0)
    character:SetAttribute("FoodCatchCarry", 0)
    character:SetAttribute("PredationEggs", 0) -- BD-439
    character:SetAttribute("PredationEggCarry", 0)
    character:SetAttribute("WeatherLootCarry",0)
    character:SetAttribute("RunEggEvents","[]")
    player:SetAttribute("Location", "Sanctuary")
    player:SetAttribute("HubStation", nil) -- BD-319: a respawn or run return is no longer "standing at" the last fast-travel station (the attribute is public)
end

local function activeCharacter(player: Player): Model?
    local character = player.Character
    if not character or character:GetAttribute("RunState") ~= "Active" then return nil end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return nil end
    return character
end

-- BD-210 run-start gate: server terrain built, and the client confirmed its local terrain (or the timeout passed).
function RunLifecycle.worldReady(player: Player): boolean
    if workspace:GetAttribute("IslandTerrainReady") ~= true then return false end
    -- BD-498 (docs/150): with StreamingEnabled the client cannot see the island from the cave hub, so its ClientWorldReady would only come
    -- after the 20 s timeout. requestStart streams the spawn area in instead (below). No effect while StreamingEnabled is false.
    if workspace.StreamingEnabled then return true end
    if player:GetAttribute("WorldReady") == true then return true end
    local joinedAt = player:GetAttribute("JoinedAt")
    return typeof(joinedAt) == "number" and os.clock() - joinedAt >= Config.WorldReadyTimeoutSeconds
end

-- BD-618 (e): who ended the player's last run by predation (0 = nobody). Server memory only; nothing is replicated.
function RunLifecycle.lastPredatorUserId(player: Player): number
    return lastPredator[player] or 0
end

function RunLifecycle.configureSettlement(callback)
    settleRun = callback
end

function RunLifecycle.begin(player: Player, character: Model)
    if player:GetAttribute("ProfileState") ~= "Loaded" then return end
    -- BD-044: a run starts only when the egg bank and pending-nest list have room for a
    -- maximum run, so settlement never has to drop or refuse earned eggs/nests.
    local blocked = PrivateState.get(player, "RunStartBlocked")
    if typeof(blocked) == "string" and blocked ~= "" then
        player:SetAttribute("LastRunStartStatus", blocked)
        return
    end
    if character:GetAttribute("RunId") ~= nil then return end
    player:SetAttribute("HubStation", nil) -- BD-319: leaving the hub for a run clears the public station marker
    local newRunId = HttpService:GenerateGUID(false)
    character:SetAttribute("RunId", newRunId)
    local startedNow = workspace:GetServerTimeNow()
    for id, at in runStartedAt do if startedNow - at > 6 * 3600 then runStartedAt[id] = nil runNestWeather[id] = nil end end -- BD-363: a run that never settled cannot pin its entry forever
    runStartedAt[newRunId] = startedNow
    if Config.PlayAgainEnabled == true then pcall(function() require(script.Parent.RunStreakService).onBegin(player, newRunId, startedNow) end) end -- BD-1199 (docs/239): session-only streak, flag off = never loaded; protected: a failing optional streak never blocks a run start or end
    -- BD-479: a run that has catches but is still short of the minimum time finds its first nest at that mark, in that weather.
    task.delay(Config.NestMinRunSeconds + 0.25, function()
        if character:GetAttribute("RunId") == newRunId then RunLifecycle.noteNestWeather(character) end
    end)
    player:SetAttribute("Location", "Island")
    character:SetAttribute("RunState", "Active")
    character:SetAttribute("GrowthScore", 0)
    character:SetAttribute("CatchScore", 0)
    character:SetAttribute("FoodCatchCarry", 0)
    character:SetAttribute("PredationEggs", 0) -- BD-439
    character:SetAttribute("PredationEggCarry", 0)
    character:SetAttribute("WeatherLootCarry",0)
    character:SetAttribute("RunEggEvents","[]")
    character:SetAttribute("SpawnProtectionEndsAt", workspace:GetServerTimeNow() + Config.SpawnProtectionSeconds)

    task.spawn(function()
        local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
        if not humanoid or player.Character ~= character then return end
        humanoid.Died:Connect(function()
            RunLifecycle.tryEnd(player, character, "Death")
        end)
    end)
end

function RunLifecycle.isActive(character: Model): boolean
    return character:GetAttribute("RunState") == "Active"
end

function RunLifecycle.isProtected(character: Model, now: number?): boolean
    local raw = character:GetAttribute("SpawnProtectionEndsAt")
    local endsAt = if typeof(raw) == "number" then raw else 0
    return endsAt > (now or workspace:GetServerTimeNow())
end

-- BD-1096: one call to the settlement callback, never able to throw into the caller. A thrown error (a script timeout, a bug in a hook)
-- used to kill the thread that was about to mark the run Settled, leaving the player in "Ending" for good. Returns (called, ok):
-- called = the callback ran without an error, ok = what it answered. `settling` counts calls that are running right now.
local settling: {[string]: number} = {}
local declined: {[string]: boolean} = {} -- runId -> the callback answered a clean "false" (save failed): the lease renew tick owns the retry, not the watchdog
-- BD-1395 (docs/261 slice 1): the wild dinos carried in this run, taken ONCE from WildCatchService when the run ends and kept on the
-- snapshot, so every settlement retry (watchdog, lease renew tick) credits the same list and the run id makes it exactly-once.
-- HOME and a disconnect keep them, a defeat loses them (WildCatchRules.keepsOnEnd). Flag off = nil, nothing is required or changed;
-- protected: a failing optional catch bag never blocks a run end.
local function wildCatchesFor(runId: string, reason: string): {any}?
    if (Config :: any).WildCatchEnabled ~= true then return nil end
    local ok, list = pcall(function() return require(script.Parent.WildCatchService).takeForSettlement(runId, reason) end)
    if not ok then warn("[Be Dino] wild catch bag failed (run " .. tostring(runId) .. "): " .. tostring(list)) return nil end
    return list
end

local function callSettle(player: Player, snapshot, reason: string): (boolean, boolean)
    if not settleRun then return true, true end
    local runId = snapshot.runId
    settling[runId] = (settling[runId] or 0) + 1
    local called, result = pcall(settleRun, player, runId, snapshot.catchScore, reason, snapshot.eggEvents, snapshot.runSeconds, snapshot.nestWeather, snapshot.wildCatches)
    local left = (settling[runId] or 1) - 1
    settling[runId] = if left > 0 then left else nil
    if not called then warn("[Be Dino] settlement callback failed (run " .. tostring(runId) .. "): " .. tostring(result)) end
    if called and result ~= true then declined[runId] = true end
    return called, called and result == true
end

-- Marks the run Settled and brings the dinosaur back. Both the normal path and the watchdog end here; only the first one finds
-- the run still "Ending", so the respawn happens once.
local function finishSettlement(player: Player, character: Model)
    if character:GetAttribute("RunState") ~= "Ending" then return end
    character:SetAttribute("RunState", "Settled")
    if not player.Parent then return end
    task.wait(Config.RespawnDelaySeconds)
    if player.Parent and player:GetAttribute("ProfileState") == "Loaded" then
        local loaded, err = pcall(function()
            player:LoadCharacterAsync()
        end)
        if not loaded then
            warn("[Be Dino] respawn failed: " .. tostring(err))
        end
    end
end

-- BD-1096 watchdog: a run still "Ending" after Config.EndingWatchdogSeconds gets ONE forced settlement, with the same snapshot and
-- the same run id (the ledger answers "duplicate" if the first call already paid, so the rewards are never doubled). A settle call
-- that is still running is waited for, up to Config.EndingWatchdogMaxSeconds. A callback that answered a clean "false" (the store
-- failed its whole retry window, ProfileState SaveFailed) is NOT re-run: BD-359's lease renew tick retries that one. Armed once per run
-- by tryEnd, so it cannot loop.
local function armEndingWatchdog(player: Player, character: Model, snapshot, reason: string)
    local armedAt = os.clock()
    local hardLimit = Config.EndingWatchdogMaxSeconds or 60
    local function check()
        if not player.Parent then return end
        if character:GetAttribute("RunState") ~= "Ending" or character:GetAttribute("RunId") ~= snapshot.runId then return end
        if declined[snapshot.runId] then
            declined[snapshot.runId] = nil
            return
        end
        if (settling[snapshot.runId] or 0) > 0 and os.clock() - armedAt < hardLimit then
            task.delay(5, check)
            return
        end
        warn("[Be Dino] BD-1096 watchdog: run " .. tostring(snapshot.runId) .. " was still Ending, forcing its settlement once")
        local called, ok = callSettle(player, snapshot, reason)
        declined[snapshot.runId] = nil
        if called and ok then
            finishSettlement(player, character)
        elseif called and player.Parent and player:GetAttribute("ProfileState") == "Loaded" then
            player:SetAttribute("ProfileState", "SaveFailed")
        end
    end
    task.delay(Config.EndingWatchdogSeconds or 20, check)
end

local function settlementSnapshot(character: Model)
    local runId = character:GetAttribute("RunId")
    local catchScore = character:GetAttribute("CatchScore")
    if typeof(runId) ~= "string" then return nil end
    if typeof(catchScore) ~= "number" or catchScore % 1 ~= 0 then return nil end
    local ok,events=pcall(function() return HttpService:JSONDecode(character:GetAttribute("RunEggEvents") or "[]") end)
    local startedAt = runStartedAt[runId]
    runStartedAt[runId] = nil
    local runSeconds = if startedAt then math.max(0, workspace:GetServerTimeNow() - startedAt) else 0 -- unknown start = 0 s = no nest
    local clampedCatches = math.clamp(catchScore, 0, Config.RunEggMaxPerRun) -- one run egg per catch
    -- BD-479: the ledger so far, topped up with the weather now for any nest that was somehow not noted when it qualified
    local nestWeather = RewardMath.recordNestWeather(runNestWeather[runId] or {}, clampedCatches, runSeconds, workspace:GetAttribute("WeatherId"))
    runNestWeather[runId] = nil
    local killEggs = character:GetAttribute("PredationEggs")
    return {
        runId = runId,
        killEggs = if typeof(killEggs) == "number" then math.max(0, math.floor(killEggs)) else 0, -- BD-448: hunting bonus shown on Run Complete
        runSeconds = runSeconds,
        catchScore = clampedCatches,
        nestWeather = nestWeather, -- BD-479: weather id per nest ordinal ("clear" = none)
        eggEvents=if ok and typeof(events)=="table" then events else {},
    }
end

local function respawnAfterSettlement(player: Player, character: Model, snapshot, reason: string)
    task.spawn(function()
        local called, ok = callSettle(player, snapshot, reason)
        if called and not ok then
            if player.Parent and player:GetAttribute("ProfileState") == "Loaded" then
                player:SetAttribute("ProfileState", "SaveFailed")
            end
            return
        end
        if not called then return end -- the callback threw: the run stays Ending and the watchdog settles it
        finishSettlement(player, character)
    end)
end

-- BD-359: the settlement failed its whole retry window and was committed later by the lease renew tick. Finish what
-- respawnAfterSettlement skipped on failure: mark the run Settled and bring the dinosaur back.
function RunLifecycle.recoverAfterSettlement(player: Player)
    local character = player.Character
    if character and character:GetAttribute("RunState") == "Ending" then character:SetAttribute("RunState", "Settled") end
    task.spawn(function()
        task.wait(Config.RespawnDelaySeconds)
        if player.Parent and player:GetAttribute("ProfileState") == "Loaded" then
            local loaded, err = pcall(function() player:LoadCharacterAsync() end)
            if not loaded then warn("[Be Dino] respawn failed: " .. tostring(err)) end
        end
    end)
end

function RunLifecycle.tryEnd(player: Player, character: Model, reason: string, sourceUserId: number?): boolean
    if player.Character ~= character or character:GetAttribute("RunState") ~= "Active" then
        return false
    end
    local snapshot = settlementSnapshot(character)
    if not snapshot then
        return false
    end
    snapshot.wildCatches = wildCatchesFor(snapshot.runId, reason) -- BD-1395

    character:SetAttribute("RunState", "Ending")
    player:SetAttribute("LastRunEndReason", reason)
    player:SetAttribute("LastRunCatchScore", snapshot.catchScore)
    player:SetAttribute("LastRunKillEggs", snapshot.killEggs)
    local growthScore = character:GetAttribute("GrowthScore")
    player:SetAttribute("LastRunGrowthScore", if typeof(growthScore) == "number" then growthScore else 0)
    player:SetAttribute("LastRunId", snapshot.runId)
    player:SetAttribute("LastRunEndAt", workspace:GetServerTimeNow())
    if Config.PlayAgainEnabled == true then pcall(function() require(script.Parent.RunStreakService).onEnd(player, snapshot.runId, workspace:GetServerTimeNow()) end) end -- BD-1199
    lastPredator[player] = sourceUserId or 0 -- BD-618 (e): server memory only (was a public Player attribute that told everyone who ate you)

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health > 0 then
        humanoid.Health = 0
    end

    armEndingWatchdog(player, character, snapshot, reason)
    respawnAfterSettlement(player, character, snapshot, reason)
    return true
end

function RunLifecycle.endForDisconnect(player: Player): string
    local character = player.Character
    if not character then return "none" end
    if character:GetAttribute("RunState") == "Ending" then
        return "busy"
    end
    if character:GetAttribute("RunState") ~= "Active" then
        return "none"
    end
    local snapshot = settlementSnapshot(character)
    if not snapshot then return "none" end
    snapshot.wildCatches = wildCatchesFor(snapshot.runId, "Disconnect") -- BD-1395: a crash must not punish a child (docs/261 s5.3)

    character:SetAttribute("RunState", "Ending")
    player:SetAttribute("LastRunEndReason", "Disconnect")
    player:SetAttribute("LastRunCatchScore", snapshot.catchScore)
    player:SetAttribute("LastRunKillEggs", snapshot.killEggs)
    local growthScore = character:GetAttribute("GrowthScore")
    player:SetAttribute("LastRunGrowthScore", if typeof(growthScore) == "number" then growthScore else 0)
    if settleRun then
        local ok = settleRun(player, snapshot.runId, snapshot.catchScore, "Disconnect", snapshot.eggEvents, snapshot.runSeconds, snapshot.nestWeather, snapshot.wildCatches)
        return if ok then "settled" else "failed"
    end
    return "settled"
end

-- BD-052: without the old stay-still channel, Home must not be an instant escape from a
-- predator that is already closing in. Mirrors PredationService's size rule.
local function predatorNearby(player: Player, character: Model): boolean
    if Config.PlayerPredationEnabled == false then return false end -- BD-1427: nobody can eat you, so Home is never blocked
    local root = character:FindFirstChild("HumanoidRootPart")
    if not root or not root:IsA("BasePart") then return false end
    local rawScore = character:GetAttribute("GrowthScore")
    local score = if typeof(rawScore) == "number" then rawScore else 0
    local now = workspace:GetServerTimeNow()
    if RunLifecycle.isProtected(character, now) then return false end
    for _, other in Players:GetPlayers() do
        local otherCharacter = if other ~= player then activeCharacter(other) else nil
        local otherRoot = if otherCharacter then otherCharacter:FindFirstChild("HumanoidRootPart") else nil
        if otherCharacter and otherRoot and otherRoot:IsA("BasePart") and not RunLifecycle.isProtected(otherCharacter, now) then
            local rawOther = otherCharacter:GetAttribute("GrowthScore")
            local otherScore = if typeof(rawOther) == "number" then rawOther else 0
            if otherScore > score and otherScore >= score * Config.PredationScoreMultiplier
                and (otherRoot.Position - root.Position).Magnitude <= Config.HomeThreatRadius then
                return true
            end
        end
    end
    return false
end

-- The one run-start path: the RequestStartRun remote and the cave Island Gate (BD-290) both call this, so every check and
-- the exactly-once begin() live in one place. Returns true when the run began.
function RunLifecycle.requestStart(player: Player): boolean
    if player:GetAttribute("ProfileState") ~= "Loaded" then return false end
    local character = player.Character
    if not character or character:GetAttribute("RunState") ~= "Sanctuary" or not character:GetAttribute("DinoAttached") then return false end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return false end
    -- BD-210: never drop a dinosaur onto the island before the terrain exists on the server and, unless the
    -- client is unusually slow, before this client reports the terrain under the spawn as loaded.
    if not RunLifecycle.worldReady(player) then
        player:SetAttribute("LastRunStartStatus", "") -- BD-1441: clear first so every early tap shows the note again (same value = no change event)
        player:SetAttribute("LastRunStartStatus", "WorldLoading")
        return false
    end
    if workspace.StreamingEnabled then -- BD-498 (docs/150): load the island around the spawn on this client BEFORE the teleport, so the dino never lands on empty ground
        if streamingStart[player] then return false end
        streamingStart[player] = true
        StreamingTeleport.request(player, SpawnGeometry.islandPoint(Layout), 8) -- BD-503 helper: pcall'd, the run start waits up to 8 s for the island
        streamingStart[player] = nil
        if player.Parent ~= Players or player.Character ~= character or character:GetAttribute("RunState") ~= "Sanctuary" then return false end
    end
    require(script.Parent.FallRecovery).teleport(player, character, CFrame.new(SpawnGeometry.islandPoint(Layout)), true) -- true: streamed above
    RunLifecycle.begin(player, character)
    return true
end

function RunLifecycle.start()
    local folder = ReplicatedStorage:FindFirstChild("BeDinoRemotes")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "BeDinoRemotes"
        folder.Parent = ReplicatedStorage
    end

    local startRemote = Instance.new("RemoteEvent")
    startRemote.Name = "RequestStartRun"
    startRemote.Parent = folder
    startRemote.OnServerEvent:Connect(function(player: Player, ...)
        if select("#", ...) ~= 0 then return end
        RunLifecycle.requestStart(player)
    end)

    local readyRemote = Instance.new("RemoteEvent")
    readyRemote.Name = "ClientWorldReady"
    readyRemote.Parent = folder
    readyRemote.OnServerEvent:Connect(function(player: Player, ...)
        if select("#", ...) ~= 0 then return end
        -- BD-618 (b): the server cannot see the client's terrain, so this stays an honour-system flag, but it is only believed once, and only
        -- after the SERVER terrain exists (an honest client fires after IslandTerrainReady too). A forged early call can no longer pre-clear the gate.
        if player:GetAttribute("WorldReady") == true or workspace:GetAttribute("IslandTerrainReady") ~= true then return end
        player:SetAttribute("WorldReady", true)
    end)
    local function joined(player: Player) player:SetAttribute("JoinedAt", os.clock()) end
    Players.PlayerAdded:Connect(joined)
    for _, player in Players:GetPlayers() do if player:GetAttribute("JoinedAt") == nil then joined(player) end end

    local existing = folder:FindFirstChild("RequestEndRun")
    if existing and existing:IsA("RemoteEvent") then
        requestEndRun = existing
    else
        if existing then existing:Destroy() end
        local remote = Instance.new("RemoteEvent")
        remote.Name = "RequestEndRun"
        remote.Parent = folder
        requestEndRun = remote
    end

    local remote = requestEndRun :: RemoteEvent
    remote.OnServerEvent:Connect(function(player: Player, ...)
        if select("#", ...) ~= 0 then return end
        if player:GetAttribute("ProfileState") ~= "Loaded" then return end
        local now = os.clock()
        if not exitMemory.allow(player.UserId, "exit", now, Config.ExitRequestCooldownSeconds) then return end
        local character = activeCharacter(player)
        if not character then return end
        if predatorNearby(player, character) then
            player:SetAttribute("LastExitStatus", "predator_nearby")
            player:SetAttribute("LastExitStatusAt", workspace:GetServerTimeNow())
            return
        end
        player:SetAttribute("LastExitStatus", "returning")
        player:SetAttribute("LastExitStatusAt", workspace:GetServerTimeNow())
        -- BD-052: the client already showed a Return/Cancel confirmation, so Home ends the
        -- run immediately (no stay-still channel). tryEnd is the same idempotent path as
        -- death and predation: the first caller flips Active -> Ending and settles once.
        RunLifecycle.tryEnd(player, character, "ManualExit")
    end)
end

return RunLifecycle
