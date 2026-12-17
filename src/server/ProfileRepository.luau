--!strict
-- The profile store: lease-checked UpdateAsync transactions over one DataStore key per player. THIS file keeps the shared
-- infrastructure (store wrappers, lease, retry, write budget, profile defaults / migration / validity, syncAttributes, load, renew,
-- release); the transaction groups live in ProfileEggs, ProfileFusion, ProfileObjectives, ProfileGifts, ProfileSkins, ProfileShop,
-- ProfileCollection, ProfilePrefs and ProfileTestGrants and are installed on this table at the bottom (docs/150, BD-607).
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RewardMath = require(script.Parent.RewardMath)
local ProgressionRules = require(ReplicatedStorage.Shared.ProgressionRules)
local EggTraits = require(ReplicatedStorage.Shared.EggTraits)
local EggGenetics = require(ReplicatedStorage.Shared.EggGenetics)
local FtueRules = require(ReplicatedStorage.Shared.FtueRules)
local NestQueue = require(ReplicatedStorage.Shared.NestQueue)
local ProgressionConfig = require(ReplicatedStorage.Shared.ProgressionConfig)

local ProfileRepository: any = {}
local PrivateState = require(script.Parent.PrivateState)
local RareHatchService = require(script.Parent.RareHatchService) -- BD-428
local DinosaurIdentity = require(script.Parent.DinosaurIdentity)
local IdentityFusion = require(script.Parent.IdentityFusion)
local FusionOdds = require(script.Parent.FusionOdds)
local CosmeticOwnership = require(script.Parent.CosmeticOwnership) -- BD-059 phase 2, only used when Config.PerDinoCosmeticsEnabled
local SettingsModel = require(ReplicatedStorage.Shared.SettingsModel)
local PaidRandomGate = require(ReplicatedStorage.Shared.PaidRandomGate) -- BD-532

-- BD-074 (docs/66 s18): a committed gameplay fact is reported to ObjectiveService AFTER its transaction (never before, never from
-- the client). Every call site is `if Config.ObjectivesEnabled == true then objectives().x(...) end`: with the flag off that is one
-- boolean test, ObjectiveService is never even required, and no argument is evaluated. Required lazily so offline harnesses that
-- do not carry the module are unaffected while the flag is off (tools/verify_objective_hooks.py checks every site).
local objectiveService: any = nil
local function objectives(): any
    if objectiveService == nil then objectiveService = require(script.Parent.ObjectiveService) end
    return objectiveService
end

-- BD-1199 (docs/239): the run-streak crystal bonus. Same lazy pattern: call sites are `if Config.PlayAgainEnabled == true then runStreak().x(...) end`.
local runStreakService: any = nil
local function runStreak(): any
    if runStreakService == nil then runStreakService = require(script.Parent.RunStreakService) end
    return runStreakService
end

local RunService = game:GetService("RunService")
local localPreview = RunService:IsStudio() and game.GameId == 0 and Config.StudioLocalProfilesEnabled
local demoActive = localPreview and Config.DemoDirectorEnabled == true -- docs/133: Studio-only, unpublished, flag-gated demo triggers
local store: any
if localPreview then
    -- Unpublished F5 sessions have no DataStore. Deep copies mirror transaction boundaries.
    local memory = {}
    store = {UpdateAsync = function(_, key, transform)
        local current = if memory[key] then HttpService:JSONDecode(HttpService:JSONEncode(memory[key])) else nil
        local updated = transform(current)
        if updated == nil then return nil end
        memory[key] = HttpService:JSONDecode(HttpService:JSONEncode(updated))
        return updated
    end}
else
    store = DataStoreService:GetDataStore(Config.ProfileDataStoreName)
end
-- Identity gating helpers. Unpublished memory-only Studio keeps the BD-060 behavior.
-- Persistent profiles get the sidecar only when Config.IdentityPersistentEnabled is
-- true (Milestone 1 private playtest with a fresh DataStore; default false).
local function identityPersistent(): boolean
    return not localPreview and Config.IdentityPersistentEnabled == true
end
-- True when the sidecar exists, is enabled for this server and is not suspended.
local function identityAvailable(state: any): boolean
    return (localPreview or identityPersistent()) and type(state) == "table" and state.suspendedReason == nil
end
-- Fail closed for identity features only: keep the last good sidecar untouched (never
-- delete identities, cosmetics or fused results) and mark it suspended. A later write
-- whose grouped collection reconciles again clears the mark automatically.
local function suspendIdentity(before: any, reason: string)
    if type(before) == "table" then before.suspendedReason = reason end
    return before
end
local function persistentIdentityTransform(key: string, current: any, transform)
    local before = if type(current) == "table" then DinosaurIdentity.copy(current.dinosaurIdentity) else nil
    local updated = transform(current)
    if updated == nil then return nil end
    local identity, reason = DinosaurIdentity.reconcile(updated.collection, updated.dinosaurIdentity, key)
    if identity then
        identity.suspendedReason = nil
        updated.dinosaurIdentity = identity
    else
        -- Legacy/over-capacity/protected profiles keep loading and playing.
        updated.dinosaurIdentity = suspendIdentity(before, reason :: string)
    end
    -- Whole-profile byte preflight (estimate matched Roblox JSONEncode in Studio).
    local limit = Config.IdentityProfileHardLimitBytes
    if IdentityFusion.encodedSize(updated) > limit then
        if identity then updated.dinosaurIdentity = suspendIdentity(DinosaurIdentity.copy(before), "storage_limit") end
        if IdentityFusion.encodedSize(updated) > limit then return nil end
    end
    return updated
end
-- Development integration (unpublished memory-only profiles): unchanged BD-060 path.
if localPreview then
    local backingStore = store
    store = {UpdateAsync = function(_, key, transform)
        return backingStore:UpdateAsync(key, function(current)
            local updated = transform(current)
            if updated == nil then return nil end
            local identity, reason = DinosaurIdentity.reconcile(updated.collection, updated.dinosaurIdentity, key)
            if not identity then error(reason) end
            updated.dinosaurIdentity = identity
            return updated
        end)
    end}
elseif identityPersistent() then
    -- Persistent identity (Milestone 1 playtest): reconcile in the SAME UpdateAsync
    -- transform as every grouped change, so sidecar and collection commit together.
    local backingStore = store
    store = {UpdateAsync = function(_, key, transform)
        return backingStore:UpdateAsync(key, function(current)
            return persistentIdentityTransform(key, current, transform)
        end)
    end}
end
-- BD-358: every store request is counted (sliding 60 s window) so routine writes can respect the server's DataStore budget of
-- 60 + 10 x players requests per minute. Counting is the only thing this wrapper does; behaviour is unchanged.
local PlayersService = game:GetService("Players")
local requestLog: {[number]: number} = {}
local requestHead, requestTail = 1, 0
local function requestsInWindow(at: number): number
    while requestHead <= requestTail and requestLog[requestHead] <= at - 60 do
        requestLog[requestHead] = nil
        requestHead += 1
    end
    return requestTail - requestHead + 1
end
do
    local countedStore = store
    store = {UpdateAsync = function(_, key, transform)
        requestTail += 1
        requestLog[requestTail] = os.clock()
        return countedStore:UpdateAsync(key, transform)
    end}
end
local leaseId = HttpService:GenerateGUID(false)
local profiles: {[Player]: any} = {}
-- BD-044 hatch pages: one claim transaction commits up to Config.HatchPageSize queued run
-- eggs; committed (already credited) results wait here so the client still reveals them
-- one at a time (~1 s each) without a DataStore request per egg. Memory only: a rejoin
-- mid-page loses just the animation, never a credit (see docs/50).
local revealBuffer: {[Player]: {any}} = {}
local renewing = false
-- BD-354: userIds whose lease release is still in flight. A rejoin of the same user on this server shares our leaseId, so a late
-- release would clear the NEW session; load waits for it instead.
local releasing: {[number]: number} = {}

-- BD-358: one token bucket per player for ROUTINE writes (anything a client remote can trigger repeatedly). PRIORITY writes (run
-- settlement, lease renew/release, load, purchases) never call admit, so a spamming client cannot starve them. A routine write
-- that is not admitted is answered "rate_limited" without touching the store; preference writes are coalesced instead.
local writeBuckets: {[Player]: {tokens: number, at: number}} = setmetatable({}, {__mode = "k"}) :: any
local coalesced: {[Player]: {[string]: {value: any}}} = setmetatable({}, {__mode = "k"}) :: any
local flushing: {[Player]: boolean} = setmetatable({}, {__mode = "k"}) :: any
local coalesceWriters: {[string]: (Player, any) -> any} = {}
-- A preference write that is still retrying when a NEWER one for the same preference is issued must not commit afterwards (stale
-- overwrite). Each write takes a number; a transform of an out-of-date write cancels itself and the write counts as superseded.
local prefSeq: {[Player]: {[string]: number}} = setmetatable({}, {__mode = "k"}) :: any
local function takePrefSeq(player: Player, kind: string): number
    local seqs = prefSeq[player]
    if not seqs then seqs = {}; prefSeq[player] = seqs end
    seqs[kind] = (seqs[kind] or 0) + 1
    return seqs[kind]
end
local function prefSuperseded(player: Player, kind: string, seq: number): boolean
    local seqs = prefSeq[player]
    return seqs ~= nil and (seqs[kind] or 0) ~= seq
end
local writeStats = {admitted = 0, rejected = 0, coalesced = 0, flushed = 0}
-- BD-614 (docs/151): the server-wide share is a SOFT limit. A player who has used less than their fair part of it in the last 60 s is
-- still admitted when the window is full (up to Config.WriteFairCeiling of the DataStore budget), so one account that spams its own
-- bucket empty cannot make everyone else's routine writes answer rate_limited. The spammer's own writes are shed first; priority
-- writes keep at least the rest of the budget; the DataStore request ceiling is never raised. Memory only, no profile field.
local fairLogs: {[Player]: {at: {number}, head: number, tail: number}} = setmetatable({}, {__mode = "k"}) :: any
local function fairUsed(player: Player, at: number): number
    local log = fairLogs[player]
    if not log then return 0 end
    while log.head <= log.tail and log.at[log.head] <= at - 60 do
        log.at[log.head] = nil
        log.head += 1
    end
    return log.tail - log.head + 1
end
local function fairRecord(player: Player, at: number)
    local log = fairLogs[player]
    if not log then log = {at = {}, head = 1, tail = 0}; fairLogs[player] = log end
    log.tail += 1
    log.at[log.tail] = at
end
-- `label` (BD-650, optional): the calling transaction group. Only a caller that ANSWERS "rate_limited" passes it (the coalescing preference
-- writes and the flush do not), so a refused write is counted once under that label when telemetry is on (docs/167).
local function admit(player: Player, label: string?): boolean
    if Config.WriteBudgetEnabled == false then return true end
    local at = os.clock()
    local bucket = writeBuckets[player]
    if not bucket then
        bucket = {tokens = Config.WriteBurst, at = at}
        writeBuckets[player] = bucket
    end
    bucket.tokens = math.min(Config.WriteBurst, bucket.tokens + (at - bucket.at) * Config.WriteRefillPerSecond)
    bucket.at = at
    local players = if PlayersService then #PlayersService:GetPlayers() else 1 -- offline mocks may not model Players
    local total = 60 + 10 * math.max(1, players)
    local share = total * (1 - Config.WriteBudgetReserve)
    local used = requestsInWindow(at)
    local admitted = bucket.tokens >= 1 and used < share
    if not admitted and bucket.tokens >= 1 and Config.WriteFairShareEnabled ~= false then
        -- window full: a player under their fair part (share / players) still gets through, below the fair ceiling
        admitted = used < total * Config.WriteFairCeiling and fairUsed(player, at) < share / math.max(1, players)
    end
    if not admitted then
        writeStats.rejected += 1
        if label and Config.RunTelemetryEnabled == true then pcall(function() require(script.Parent.TelemetryHook).count("rate_limited", label) end) end
        return false
    end
    bucket.tokens -= 1
    fairRecord(player, at)
    writeStats.admitted += 1
    return true
end

-- Latest value wins: a preference write that is over budget is remembered and written when a token is free (or merged into the
-- lease release), so a slider dragged quickly costs one write, not one per tick.
local function coalesce(player: Player, kind: string, value: any): (boolean, string)
    local pending = coalesced[player]
    if not pending then pending = {}; coalesced[player] = pending end
    pending[kind] = {value = value}
    writeStats.coalesced += 1
    if not flushing[player] then
        flushing[player] = true
        task.spawn(function()
            while profiles[player] and coalesced[player] and next(coalesced[player]) ~= nil do
                task.wait(1.1)
                local waiting = coalesced[player]
                if waiting and profiles[player] and player:GetAttribute("ProfileState") == "Loaded" then
                    for waitingKind, entry in waiting do
                        if admit(player) then
                            waiting[waitingKind] = nil
                            writeStats.flushed += 1
                            local saved, status = coalesceWriters[waitingKind](player, entry.value)
                            -- A failed save is not a lost value: keep it for the next token unless a newer value arrived meanwhile.
                            local still = coalesced[player]
                            if not saved and status == "save_failed" and still and still[waitingKind] == nil then
                                still[waitingKind] = entry
                            end
                        end
                    end
                end
            end
            flushing[player] = nil
        end)
    end
    return true, "queued"
end

-- BD-354: adopt a transaction result only while the player is still loaded. A player who left (release already ran) must not get
-- a profile entry back: it would leak the Player instance plus up to megabytes of profile for the rest of the server's life.
local function adopt(player: Player, updated: any)
    local live = profiles[player]
    if live ~= nil and updated.revision >= live.revision then profiles[player] = updated end
end

local function keyFor(player: Player): string
    return "u:" .. tostring(player.UserId)
end

-- BD-604 (docs/149): the secret species data/rules module, required lazily so a harness that does not carry it is unaffected while
-- Config.SecretSpeciesEnabled is false (every use below is behind that flag).
local secretModule: any = nil
local function secretSpecies(): any
    if secretModule == nil then secretModule = require(ReplicatedStorage.Shared.SecretSpeciesConfig) end
    return secretModule
end

-- BD-604: knownSpecies stays the NORMAL 22 on purpose. A secret species is never mutable by request, and BD-606 (docs/115 SS7) equips it through the
-- additive `equippedSecret` record (see equippedOf), so no profile ever stores a secret id in equippedSpeciesId or a reward.speciesId, and Build 020
-- keeps loading every profile (RB1).
local function knownSpecies(speciesId: any): boolean
    if typeof(speciesId) ~= "string" then return false end
    for _, configuredId in Config.SpeciesOrder do
        if configuredId == speciesId then return true end
    end
    return false
end

-- BD-606 (docs/115 SS7): the dino a profile actually PLAYS. The stored pair (equippedSpeciesId, equippedVariantKey) is always a species Build 020
-- knows; a found secret species is the additive `equippedSecret` record beside it. With the flag off, an empty model slot, a lost secret or a
-- stale record this is just the stored pair, so nothing changes for anyone who never equipped a secret and a rollback plays the fallback dino.
local function entryOwned(entry: any): boolean
    return typeof(entry) == "table" and typeof(entry.base) == "number" and typeof(entry.gold) == "number" and typeof(entry.diamond) == "number"
        and (entry.base + entry.gold + (entry.emerald or 0) + entry.diamond > 0 or ProgressionRules.eventMutation(entry) ~= nil or EggTraits.selected(entry) ~= nil)
end
local function equippedOf(profile: any): (string, string?)
    if profile.equippedSecret ~= nil and Config.SecretSpeciesEnabled == true then
        local id, key = secretSpecies().readEquip(profile.equippedSecret, profile.equippedSpeciesId)
        if id ~= nil then
            local entry = profile.collection[id]
            local variants = if typeof(entry) == "table" then entry.variants else nil
            local variant = if key ~= nil and typeof(variants) == "table" then variants[key] else nil
            if entryOwned(entry) and (key == nil or (typeof(variant) == "table" and typeof(variant.count) == "number" and variant.count > 0)) then
                return id, key
            end
        end
    end
    return profile.equippedSpeciesId, profile.equippedVariantKey
end
-- BD-1000: "the plain copy" is a real choice. With no variant key the game used to play the BEST variant of the species, so a child who
-- tapped the plain starter Compy kept seeing the fancy one (and the answer was "already_equipped"). The additive flag `profile.equippedPlain`
-- (set only by an equip of the plain copy, never rewritten for existing profiles; Build 020 ignores it) says: play no traits. It only counts
-- while the species is still held as a plain copy (base or event-only), so a stale flag falls back to the old behaviour.
local function equippedPlain(profile: any): boolean
    if profile.equippedPlain ~= true or profile.equippedVariantKey ~= nil or profile.equippedSecret ~= nil then return false end
    local entry = profile.collection[profile.equippedSpeciesId]
    return typeof(entry) == "table" and typeof(entry.base) == "number" and (entry.base > 0 or ProgressionRules.eventMutation(entry) ~= nil)
end
-- BD-1448 (docs/261 slice 3, Config.WildCatchEquipSizeEnabled): the caught size word the equipped dino plays, or nil. The additive field
-- `profile.equippedSizeTag` counts only with the flag on, for the plain copy of the equipped species, while the identity sidecar still
-- holds a caught copy of that species with that word; anything else (old profiles have no field) = nil = today's Normal / Big.
local function wildRules(): any return require(ReplicatedStorage.Shared.WildCatchRules) end -- the one require here (verify harnesses swap it)
local function equippedSizeTag(profile: any): string?
    if (Config :: any).WildCatchEquipSizeEnabled ~= true or profile.equippedSizeTag == nil or not equippedPlain(profile) then return nil end
    local Wild = wildRules()
    local identity = profile.dinosaurIdentity
    if not identityAvailable(identity) or not Wild.ownsCaughtWord(identity.instances, profile.equippedSpeciesId, profile.equippedSizeTag) then return nil end
    return profile.equippedSizeTag
end
-- BD-1476 (docs/261 slice 5c, Config.WildCatchMutationPerksEnabled): the event mutation row of the equipped CAUGHT copy, or nil. The additive
-- field `profile.equippedWildInstance` counts only with the flag on, on top of a valid caught size word (equippedSizeTag above), while the
-- identity sidecar still names that exact caught plain copy (re-checked on every sync: a copy fused away or let go takes its perk with it);
-- its wildTraits.mutationId must be a known EventMutations id. Shiny / Gold / Emerald / Diamond never reach here (look only). nil = today.
local function equippedWildMutation(profile: any): any
    if (Config :: any).WildCatchMutationPerksEnabled ~= true or type(profile.equippedWildInstance) ~= "string" then return nil end
    local word = equippedSizeTag(profile)
    if word == nil then return nil end
    local instances = profile.dinosaurIdentity.instances
    if not wildRules().ownsCaughtInstance(instances, profile.equippedSpeciesId, word, profile.equippedWildInstance) then return nil end
    local wildTraits = instances[profile.equippedWildInstance].wildTraits
    return if type(wildTraits) == "table" then ProgressionRules.item(ProgressionConfig.EventMutations, wildTraits.mutationId) else nil
end

-- BD-044: metrics.rarest and revealSkip were saved on the old three-tier species scale
-- (1 Common, 2 Rare, 3 Legendary) until profile.rarityScale exists. Migrate once, additively, and
-- never overclaim: old Rare covered today's Uncommon/Rare, old Legendary today's Epic/Legendary, so
-- rarest takes the lowest new tier of its old band, raised to the best owned species inside that band.
local LEGACY_RAREST_BAND = {[0] = {0, 0}, [1] = {1, 2}, [2] = {2, 3}, [3] = {4, 5}}
local LEGACY_SKIP_TIERS = {{1}, {2, 3}, {4, 5}}
local function ownsAny(entry: any): boolean
    if typeof(entry) ~= "table" then return false end
    for _, key in {"base", "gold", "diamond"} do
        if typeof(entry[key]) == "number" and entry[key] > 0 then return true end
    end
    return (typeof(entry.variants) == "table" and next(entry.variants) ~= nil)
        or (typeof(entry.events) == "table" and next(entry.events) ~= nil)
end
local function upgradeRarityScale(profile: any)
    if profile.rarityScale ~= nil then return end
    local band = LEGACY_RAREST_BAND[profile.metrics.rarest]
    if band == nil then return end -- malformed legacy value: validation rejects it unchanged
    local skip = nil
    if profile.revealSkip ~= nil then
        if typeof(profile.revealSkip) ~= "table" then return end
        local set = {}
        for _, legacy in profile.revealSkip do
            local tiers = LEGACY_SKIP_TIERS[legacy]
            if tiers == nil then return end
            for _, tier in tiers do set[tier] = true end
        end
        skip = {}
        for tier = 1, Config.SpeciesRarityScale do if set[tier] then table.insert(skip, tier) end end
    end
    local rarest = band[1]
    if rarest > 0 then
        for id, entry in profile.collection do
            local tier = Config.SpeciesRarities[id]
            if tier and tier <= band[2] and ownsAny(entry) then rarest = math.max(rarest, tier) end
        end
    end
    profile.metrics.rarest = rarest
    profile.revealSkip = skip
    profile.rarityScale = Config.SpeciesRarityScale
end

local function upgradeCollection(profile: any)
    if typeof(profile) ~= "table" or profile.schemaVersion ~= Config.ProfileSchemaVersion
        or typeof(profile.collection) ~= "table" then return end
    for _, id in Config.SpeciesOrder do
        local entry = profile.collection[id]
        -- Add only new catalog fields. Existing malformed balances remain invalid.
        if entry == nil and table.find({"raptor", "stegosaurus", "ankylosaurus", "archaeopteryx", "baryonyx", "brachiosaurus", "dimorphodon", "elasmosaurus", "gallimimus", "ichthyosaurus", "microraptor", "mosasaurus", "pachycephalosaurus", "parasaurolophus", "plesiosaurus", "pteranodon", "quetzalcoatlus", "spinosaurus", "therizinosaurus"}, id) then
            entry = {base = 0, gold = 0, diamond = 0}
            profile.collection[id] = entry
        end
        if typeof(entry) == "table" and entry.diamond == nil then entry.diamond = 0 end
        if typeof(entry) == "table" and entry.events == nil then entry.events = {} end
        if typeof(entry) == "table" and entry.variants == nil then entry.variants = {} end
    end
    if profile.metrics == nil then profile.metrics = {playSeconds = 0, rarest = 0, robux = 0} end
    if profile.purchaseReceipts == nil then profile.purchaseReceipts = {} end
    if typeof(profile.metrics) == "table" then upgradeRarityScale(profile) end
end

local function defaultProfile()
    local collection = {}
    for _, id in Config.SpeciesOrder do collection[id] = {base = if id == "compy" then 1 else 0, gold = 0, diamond = 0} end
    return {
        schemaVersion = Config.ProfileSchemaVersion,
        rarityScale = Config.SpeciesRarityScale,
        revision = 0,
        session = nil,
        equippedSpeciesId = "compy",
        collection = collection,
        pendingChestGrants = 0,
        eggs = {},
        recentOperations = {},
        lastCheckpoint = {
            committedAt = 0,
            lastSettledRunId = nil,
        },
    }
end

local function isValidProfile(profile: any): boolean
    upgradeCollection(profile)
    if typeof(profile) ~= "table" then return false end
    if profile.schemaVersion ~= Config.ProfileSchemaVersion then return false end
    if typeof(profile.revision) ~= "number" or profile.revision < 0 then return false end
    if typeof(profile.collection) ~= "table" then return false end
    if typeof(profile.recentOperations) ~= "table" then return false end
    if typeof(profile.eggs) ~= "table" then return false end
    if typeof(profile.pendingChestGrants) ~= "number"
        or profile.pendingChestGrants < 0 or profile.pendingChestGrants % 1 ~= 0 then
        return false
    end
    if not knownSpecies(profile.equippedSpeciesId) then return false end
    local function validEgg(egg, active: boolean?)
        if not ProgressionRules.validEgg(egg) then return false end
        if active and (typeof(egg.eggId) ~= "string" or #egg.eggId < 1 or #egg.eggId > 80
            or typeof(egg.readyAt) ~= "number" or egg.readyAt ~= egg.readyAt
            or egg.readyAt < 0 or egg.readyAt % 1 ~= 0 or egg.readyAt == math.huge) then return false end
        if egg.big ~= nil and typeof(egg.big) ~= "boolean" then return false end
        if egg.shiny ~= nil and typeof(egg.shiny) ~= "boolean" then return false end
        local reward = egg.reward
        return reward == nil or (typeof(reward) == "table" and knownSpecies(reward.speciesId)
            and typeof(reward.count) == "number" and reward.count >= 1 and reward.count <= 3 and reward.count % 1 == 0)
    end
    for _,egg in profile.eggs do if not validEgg(egg,true) then return false end end
    if profile.pendingEggEvents~=nil then
        if typeof(profile.pendingEggEvents)~="table" or #profile.pendingEggEvents~=profile.pendingChestGrants then return false end
        for _,metadata in profile.pendingEggEvents do if not validEgg(metadata) then return false end end
    end
    -- BD-044 additive fields. Absent on older saves; capacities gate run starts, not loads,
    -- so only a generous structural ceiling is enforced here (never strand a save).
    local function validId(id) return typeof(id) == "string" and #id >= 1 and #id <= 80 end
    local function validBankedEgg(egg) return validEgg(egg) and validId(egg.eggId) end
    local function validNest(nest, slotted: boolean)
        if typeof(nest) ~= "table" or not validId(nest.nestId) or typeof(nest.eggs) ~= "table" or #nest.eggs > 20 then return false end
        if slotted and (typeof(nest.readyAt) ~= "number" or nest.readyAt ~= nest.readyAt or nest.readyAt < 0
            or nest.readyAt % 1 ~= 0 or nest.readyAt == math.huge) then return false end
        for _, egg in nest.eggs do if not validBankedEgg(egg) then return false end end
        return true
    end
    if profile.runEggBank ~= nil then
        if typeof(profile.runEggBank) ~= "table" or #profile.runEggBank > 5000 then return false end
        for _, egg in profile.runEggBank do if not validBankedEgg(egg) then return false end end
    end
    if profile.nests ~= nil then
        if typeof(profile.nests) ~= "table" or #profile.nests > 50 then return false end -- structural ceiling only
        for _, nest in profile.nests do if not validNest(nest, true) then return false end end
    end
    if profile.pendingNests ~= nil then
        if typeof(profile.pendingNests) ~= "table" or #profile.pendingNests > 1000 then return false end
        for _, nest in profile.pendingNests do if not validNest(nest, false) then return false end end
    end
    if profile.eggNests ~= nil then -- BD-090 nests v2
        if typeof(profile.eggNests) ~= "table" or #profile.eggNests > 50 then return false end -- structural ceiling only
        for _, nest in profile.eggNests do
            if typeof(nest) ~= "table" or not validId(nest.nestId) or not validId(nest.droppedFromRun)
                or typeof(nest.size) ~= "number" or nest.size % 1 ~= 0 or nest.size < 1 or nest.size > 50
                or typeof(nest.luck) ~= "number" or nest.luck % 1 ~= 0 or nest.luck < 1 or nest.luck > #Config.NestLuckTiers
                or (nest.state ~= "waiting" and nest.state ~= "incubating" and nest.state ~= "ready") then return false end
            -- BD-156 (additive): the weather active when the nest dropped; absent on older nests (rolls no mutations).
            if nest.weatherId ~= nil and (not validId(nest.weatherId) or not ProgressionRules.item(ProgressionConfig.Weather, nest.weatherId)) then return false end
            if nest.state ~= "waiting" and (typeof(nest.readyAt) ~= "number" or nest.readyAt ~= nest.readyAt
                or nest.readyAt < 0 or nest.readyAt % 1 ~= 0 or nest.readyAt == math.huge) then return false end
            if nest.eggs ~= nil then -- legacy precommitted eggs (migrated Build 020 nests)
                if typeof(nest.eggs) ~= "table" or #nest.eggs > 20 or #nest.eggs ~= nest.size then return false end
                for _, egg in nest.eggs do if not validBankedEgg(egg) then return false end end
            end
        end
    end
    if profile.revealSkip ~= nil then
        if typeof(profile.revealSkip) ~= "table" or #profile.revealSkip > Config.SpeciesRarityScale then return false end
        for _, rarity in profile.revealSkip do if typeof(rarity) ~= "number" or rarity % 1 ~= 0 or rarity < 1 or rarity > Config.SpeciesRarityScale then return false end end
    end
    -- BD-264/BD-320: profile.settings is cosmetic and additive. It is NEVER a validity condition: a non-table or
    -- corrupted value reads as defaults (SettingsModel.normalize) and stays untouched in the store until the player
    -- saves settings again. Rejecting it would lock a player out over a volume slider.
    if profile.settledRuns ~= nil then
        if typeof(profile.settledRuns) ~= "table" then return false end
        for _, id in profile.settledRuns do if not validId(id) then return false end end
    end
    for _, speciesId in Config.SpeciesOrder do
        local entry = profile.collection[speciesId]
        if typeof(entry) ~= "table"
            or typeof(entry.base) ~= "number" or entry.base < 0 or entry.base % 1 ~= 0
            or typeof(entry.gold) ~= "number" or entry.gold < 0 or entry.gold % 1 ~= 0
            or typeof(entry.diamond) ~= "number" or entry.diamond < 0 or entry.diamond % 1 ~= 0
            or entry.base > 2000000000 or entry.gold > 2000000000 or entry.diamond > 2000000000 then
            return false
        end
        -- Additive optional Emerald counter (fusion ladder 6/3/2); nil == 0.
        if entry.emerald ~= nil and (typeof(entry.emerald) ~= "number" or entry.emerald < 0
            or entry.emerald % 1 ~= 0 or entry.emerald > 2000000000) then return false end
        if not ProgressionRules.validEvents(entry.events) then return false end
        if not EggTraits.valid(entry.variants) then return false end
        for _,variant in entry.variants do
            if variant.mutationId ~= "" and not ProgressionRules.knownEventMutation(variant.mutationId) then return false end
        end
    end
    if typeof(profile.metrics) ~= "table" or typeof(profile.purchaseReceipts) ~= "table" then return false end
    for id,processed in profile.purchaseReceipts do
        if typeof(id) ~= "string" or #id < 1 or #id > 120 or processed ~= true then return false end
    end
    if typeof(profile.session) == "table" and profile.session.metricsAt ~= nil then
        local at=profile.session.metricsAt
        if typeof(at) ~= "number" or at ~= at or at < 0 or at % 1 ~= 0 or at == math.huge then return false end
    end
    for _,key in {"playSeconds", "rarest", "robux"} do
        local n = profile.metrics[key]
        if typeof(n) ~= "number" or n ~= n or n < 0 or n % 1 ~= 0 or n > 2000000000 then return false end
    end
    if profile.rarityScale ~= Config.SpeciesRarityScale or profile.metrics.rarest > Config.SpeciesRarityScale then return false end
    return ProgressionRules.valid(profile.progression)
end

-- BD-359: a run settlement that failed after its whole retry window. Memory only; the lease renew tick retries it by run id
-- (exactly once: settledRuns + recentOperations), so a store hiccup longer than the window delays rewards instead of dropping them.
local pendingSettlements: {[Player]: any} = setmetatable({}, {__mode = "k"}) :: any
local recoveringSettlement: {[Player]: boolean} = setmetatable({}, {__mode = "k"}) :: any
local settlementRecovered: ((Player, string, any) -> ())? = nil
local settlementStats = {attempts = 0, failedWindows = 0, recovered = 0}

local function retrySettlement(label: string, fn, maxAttempts: number?)
    local started = os.clock()
    local lastError = nil
    local attempts = maxAttempts or Config.SettlementMaxAttempts
    for attempt = 1, attempts do
        settlementStats.attempts += 1
        local ok, result = pcall(fn)
        if ok then return true, result end
        lastError = result
        warn(string.format("[Be Dino] %s attempt %d failed: %s", label, attempt, tostring(result)))
        if attempt < attempts then
            local jitter = 1 + Config.SettlementJitter * (2 * math.random() - 1)
            local delay = Config.SettlementBaseDelaySeconds * (2 ^ (attempt - 1)) * jitter
            if os.clock() - started + delay > Config.SettlementRetryWindowSeconds then break end
            task.wait(delay)
        end
    end
    return false, lastError
end

local function retry(label: string, fn)
    local lastError = nil
    for attempt = 1, Config.ProfileMaxAttempts do
        local ok, result = pcall(fn)
        if ok then
            return true, result
        end
        lastError = result
        warn(string.format("[Be Dino] %s attempt %d failed: %s", label, attempt, tostring(result)))
        if attempt < Config.ProfileMaxAttempts then
            task.wait(0.5 * (2 ^ (attempt - 1)))
        end
    end
    return false, lastError
end

-- BD-059 phase 2: with the flag on, reads see the equipped dino's own + legacy cosmetics (stored data is unchanged).
local function progressionView(profile: any)
    local progress=ProgressionRules.upgrade(profile)
    if Config.PerDinoCosmeticsEnabled==true and identityAvailable(profile.dinosaurIdentity) then
        local equippedId,equippedKey=equippedOf(profile)
        return CosmeticOwnership.view(progress,profile.dinosaurIdentity,equippedId,equippedKey)
    end
    return progress
end

local function syncAttributes(player: Player, profile: any)
    local progress=progressionView(profile)
    PrivateState.set(player, "StudioTestWallet", localPreview and Config.StudioTestWalletEnabled)
    PrivateState.set(player, "CollectionJson", HttpService:JSONEncode(profile.collection))
    PrivateState.set(player, "Crystals",progress.crystals)
    PrivateState.set(player, "ProgressionJson",HttpService:JSONEncode(progress))
    local discovery = ProgressionRules.discoveryCounts(profile) -- BD-436 counts
    if Config.PatternColourIndexEnabled == true then discovery.ids = ProgressionRules.discoveryIds(profile) end -- BD-1039: the ids of the player's own finds, only with the Index flag
    PrivateState.set(player, "DiscoveryJson",HttpService:JSONEncode(discovery))
    player:SetAttribute("EquippedAura",progress.equippedAura)
    local collection = profile.collection
    PrivateState.set(player, "CompyCopies", collection.compy.base)
    PrivateState.set(player, "CompyGold", collection.compy.gold)
    PrivateState.set(player, "TriceratopsCopies", collection.triceratops.base)
    PrivateState.set(player, "TriceratopsGold", collection.triceratops.gold)
    PrivateState.set(player, "TyrannosaurusCopies", collection.tyrannosaurus.base)
    PrivateState.set(player, "TyrannosaurusGold", collection.tyrannosaurus.gold)
    PrivateState.set(player, "PendingChestGrants", profile.pendingChestGrants or 0)
    PrivateState.set(player, "ProfileRevision", profile.revision or 0)
    local equippedId, equippedKey = equippedOf(profile) -- BD-606: the secret species when one is equipped and honoured
    player:SetAttribute("EquippedSpeciesId", equippedId)
    local traits = if equippedPlain(profile) then nil else EggTraits.selected(collection[equippedId], equippedKey) -- BD-1000: the plain copy plays no traits
    player:SetAttribute("EquippedBig", traits ~= nil and traits.big)
    if (Config :: any).WildCatchEquipSizeEnabled == true then player:SetAttribute("EquippedSizeTag", equippedSizeTag(profile)) end -- BD-1448
    if (Config :: any).ProgressionCurveV2Enabled == true then
        local rarity = nil
        local word = equippedSizeTag(profile)
        local identity = profile.dinosaurIdentity
        if word and identityAvailable(identity) and wildRules().ownsCaughtInstance(identity.instances, equippedId, word, profile.equippedWildInstance) then
            rarity = identity.instances[profile.equippedWildInstance].catchRarity
        end
        if profile.equippedSecret ~= nil then rarity = "secret" end
        player:SetAttribute("EquippedCatchRarity", rarity)
    end
    player:SetAttribute("EquippedShiny", traits ~= nil and traits.shiny)
    player:SetAttribute("EquippedGenesJson",HttpService:JSONEncode(if traits then traits.genes else nil))
    player:SetAttribute("AccountLevel",ProgressionRules.level(progress))
    PrivateState.set(player, "AccountXP",progress.accountXP or 0)
    PrivateState.set(player, "PlaySeconds", profile.metrics.playSeconds)
    PrivateState.set(player, "RarestCaught", profile.metrics.rarest)
    PrivateState.set(player, "RobuxSpent", profile.metrics.robux)
    if (Config :: any).CatchLoopSlice6Enabled == true and (Config :: any).WildCatchEnabled == true then -- BD-1477: the catch boards' values (catchBoard) + leaderstats
        pcall(function() require(script.Parent.Leaderboards).catchBoard(player, profile.catchBoard) end)
    end
    -- BD-1476: an equipped caught mutated copy (flag on, re-checked) wins over the species' hatched event-only fallback; otherwise today
    local eventMutation=if traits then ProgressionRules.item(ProgressionConfig.EventMutations,traits.mutationId) else (equippedWildMutation(profile) or ProgressionRules.eventMutation(collection[equippedId]))
    player:SetAttribute("EquippedEventMutation",if eventMutation then eventMutation.id else "")
    PrivateState.set(player, "ActiveChestCount", #profile.eggs)
    local chestSummary = {}
    for index, chest in profile.eggs do
        if index > Config.ChestQueueCapacity then break end
        table.insert(chestSummary, {
            id = chest.eggId,
            readyAt = chest.readyAt,
            eventId=chest.eventId or "clear",
            mutationId=chest.mutationId or "",
            rarity=if chest.reward then Config.SpeciesRarities[chest.reward.speciesId] else 1,
            shiny=chest.shiny or false,
            big=chest.big or false,
            genes=chest.genes,
        })
    end
    PrivateState.set(player, "ChestQueueJson", HttpService:JSONEncode(chestSummary))
    -- BD-044: banked run eggs and separate bonus nests (counts and slot summaries only).
    local banked = if typeof(profile.runEggBank) == "table" then #profile.runEggBank else 0
    PrivateState.set(player, "BankedRunEggCount", banked)
    PrivateState.set(player, "QueuedEggsWaiting", banked + (profile.pendingChestGrants or 0))
    -- BD-380: eggs of the current hatch page are already credited and out of profile.eggs, so neither count above includes
    -- them; the hatch hint ("N left", "Egg 2 of 4") adds this number so it equals the eggs really left to open.
    local pendingPage = revealBuffer[player]
    PrivateState.set(player, "BufferedRevealCount", if pendingPage then #pendingPage else 0)
    local nestSummary = {}
    for _, nest in profile.eggNests or {} do
        table.insert(nestSummary, {id = nest.nestId, size = nest.size, luck = nest.luck, state = nest.state, readyAt = nest.readyAt})
    end
    PrivateState.set(player, "NestsJson", HttpService:JSONEncode(nestSummary))
    -- BD-1230: the Dino Index milestones this save already got (additive field, absent = none); only with the flag on
    if Config.IndexMilestonesEnabled == true then PrivateState.set(player, "IndexMilestonesJson", HttpService:JSONEncode(if typeof(profile.indexMilestones) == "table" then profile.indexMilestones else {})) end
    -- BD-1299: the Dino Index zone rewards this save already claimed (additive field, absent = none); only with the flag on
    if Config.IndexZonesEnabled == true then PrivateState.set(player, "IndexZonesJson", HttpService:JSONEncode(if typeof(profile.indexZoneRewards) == "table" then profile.indexZoneRewards else {})) end
    PrivateState.set(player, "RevealSkipJson", HttpService:JSONEncode(profile.revealSkip or {}))
    -- BD-264: per-player settings; profiles saved before settings v2 have no field and read as defaults.
    PrivateState.set(player, "SettingsJson", HttpService:JSONEncode(SettingsModel.toStore(SettingsModel.fromStore(profile.settings))))
    PrivateState.set(player, "RunStartBlocked", ProfileRepository.runStartBlockReason(profile))
    local nextChest = profile.eggs[1]
    local buffered = revealBuffer[player]
    if buffered and #buffered > 0 then
        PrivateState.set(player, "NextChestId", buffered[1].eggId)
        PrivateState.set(player, "NextChestReadyAt", 0)
    elseif typeof(nextChest) == "table" then
        PrivateState.set(player, "NextChestId", nextChest.eggId)
        PrivateState.set(player, "NextChestReadyAt", nextChest.readyAt)
    else
        PrivateState.set(player, "NextChestId", "")
        PrivateState.set(player, "NextChestReadyAt", 0)
    end
    -- BD-1163 (docs/225): 1 while this save has no settled run, so the server auto-starts the starter run and the client shows its card. Flag off: never set.
    if Config.StarterRunEnabled == true then PrivateState.set(player, "StarterRun", if FtueRules.starterQualifies(profile) then 1 else 0) end
end

-- BD-363 (docs/111 L4): the lease is gone (another server took the profile over). It used to be silent: the player kept running
-- while every settlement was refused. Now it is logged once, the client gets a message through ProfileState, and after a short
-- grace the player is sent back to rejoin and load the authoritative profile. Nothing is rewritten here: every settled run is
-- already committed in the store by run id, and an unsettled one is logged with its run id (this server cannot write it anymore).
local LEASE_LOST_KICK_SECONDS = 6
local leaseLostHandled: {[Player]: boolean} = setmetatable({}, {__mode = "k"}) :: any
local leaseLostStats = {handled = 0, kicked = 0}
local function handleLeaseLost(player: Player)
    player:SetAttribute("ProfileState", "LeaseLost")
    if leaseLostHandled[player] then return end
    leaseLostHandled[player] = true
    leaseLostStats.handled += 1
    local pending = pendingSettlements[player]
    warn(string.format("[Be Dino] LeaseLost for user %d%s; sending the player back to rejoin", player.UserId,
        if pending then " with an unsettled run " .. tostring(pending.runId) else ""))
    task.spawn(function()
        task.wait(LEASE_LOST_KICK_SECONDS)
        if player.Parent and player:GetAttribute("ProfileState") == "LeaseLost" then
            leaseLostStats.kicked += 1
            player:Kick("Your save session changed. Please rejoin.")
        end
    end)
end

function ProfileRepository.leaseLostStats() return leaseLostStats end

local function ownSession(profile: any): boolean
    local session = profile.session
    return typeof(session) == "table" and session.leaseId == leaseId
end

local function findOperation(profile: any, operationId: string)
    for _, entry in profile.recentOperations do
        if entry.id == operationId then
            return entry
        end
    end
    return nil
end

local function trimOperations(profile: any)
    while #profile.recentOperations > Config.ProfileMaxRecentOperations do
        table.remove(profile.recentOperations, 1)
    end
end

local function lastChestReadyAt(profile: any, now: number): number
    local result = now
    for _, chest in profile.eggs do
        if typeof(chest) == "table" and typeof(chest.readyAt) == "number" then
            result = math.max(result, chest.readyAt)
        end
    end
    return result
end

local function availableChestCapacity(profile: any): number
    return (Config.ChestQueueCapacity - #profile.eggs)
        + (Config.ChestOverflowCapacity - profile.pendingChestGrants)
end

local function enqueueChestIds(profile: any, chestIds: {string}, now: number, events)
    local nextReadyAt = if Config.ChestTimerSeconds == 0 then now else lastChestReadyAt(profile, now)
    if not profile.pendingEggEvents then
        profile.pendingEggEvents={}
        for _=1,profile.pendingChestGrants do table.insert(profile.pendingEggEvents,{eventId="clear",mutationId=""}) end
    end
    for i, chestId in chestIds do
        local metadata=if events then events[i] else nil
        metadata=table.clone(metadata or {eventId="clear",mutationId=""})
        if metadata.source then
            metadata.source = table.clone(metadata.source)
            metadata.source.originalEggId = chestId
        end
        if #profile.eggs < Config.ChestQueueCapacity then
            nextReadyAt += Config.ChestTimerSeconds
            table.insert(profile.eggs, {
                eggId = chestId,
                kind = "alpha_chest",
                readyAt = nextReadyAt,
                eventId=metadata.eventId,
                mutationId=metadata.mutationId,
                reward=metadata.reward,
                shiny=metadata.shiny,
                big=metadata.big,
                genes=metadata.genes,
                source=metadata.source,
                traitRollVersion=metadata.traitRollVersion,
            })
        else
            profile.pendingChestGrants += 1
            table.insert(profile.pendingEggEvents,metadata)
        end
    end
end

-- BD-044 egg bank. The five-slot queue stays the reveal window; banked run eggs wait
-- behind it (and behind any legacy pending grants) in committed reveal order.
function ProfileRepository.runStartBlockReason(profile: any): string
    local banked = if typeof(profile.runEggBank) == "table" then #profile.runEggBank else 0
    if banked > Config.RunEggBankCapacity - Config.RunEggMaxPerRun then return "egg_bank_full" end
    return ""
end

local function queueEntry(egg: any, readyAt: number)
    local entry = table.clone(egg)
    entry.readyAt = readyAt
    return entry
end

-- Moves banked eggs into free queue slots, preserving FIFO behind legacy overflow.
local function refillFromBank(profile: any, now: number)
    local bank = profile.runEggBank
    if typeof(bank) ~= "table" then return end
    while #profile.eggs < Config.ChestQueueCapacity and profile.pendingChestGrants == 0 and #bank > 0 do
        local readyAt = if Config.ChestTimerSeconds == 0 then now else lastChestReadyAt(profile, now) + Config.ChestTimerSeconds
        table.insert(profile.eggs, queueEntry(table.remove(bank, 1), readyAt))
    end
end

local function bankEggs(profile: any, eggs: {any}, now: number, atFront: boolean?)
    profile.runEggBank = profile.runEggBank or {}
    local bank = profile.runEggBank
    if atFront then
        for i = #eggs, 1, -1 do table.insert(bank, 1, eggs[i]) end
    else
        for _, egg in eggs do table.insert(bank, egg) end
    end
    refillFromBank(profile, now)
end

-- BD-090: advance the one-at-a-time incubation queue on server time.
local function advanceNests(profile: any, now: number)
    if typeof(profile.eggNests) == "table" then NestQueue.advance(profile.eggNests, now, Config.NestIncubationSeconds) end
end

-- BD-615 (docs/151 F5): would a settlement that earns NOTHING still change the stored profile? Its transaction also moves time-driven state forward
-- (the run-egg bank into the queue, the one-at-a-time nest incubation). True when that would change anything, so such a settlement keeps its write;
-- false means the empty write would only add a ledger entry, so commitRunSettlement may skip it. Reads only, never mutates the profile.
local function settlementAdvancesState(profile: any, now: number): boolean
    if typeof(profile.runEggBank) == "table" and #profile.runEggBank > 0 then return true end
    if typeof(profile.pendingChestGrants) == "number" and profile.pendingChestGrants > 0 then return true end
    if typeof(profile.eggNests) == "table" then
        local copy = {}
        for i, nest in profile.eggNests do copy[i] = if typeof(nest) == "table" then table.clone(nest) else nest end
        if NestQueue.advance(copy, now, Config.NestIncubationSeconds) then return true end
    end
    return false
end

-- Old (Build 020) nests/pendingNests become v2 records that keep their precommitted eggs, so
-- nothing is lost: ready ones are ready, the first unready slotted one keeps its readyAt and
-- incubates, everything else waits in the one-at-a-time queue. Idempotent (fields are cleared).
local function migrateLegacyNests(profile: any, now: number)
    if profile.nests == nil and profile.pendingNests == nil then return end
    local list = if typeof(profile.eggNests) == "table" then profile.eggNests else {}
    local incubating = false
    for _, nest in list do if nest.state == "incubating" then incubating = true end end
    local function convert(old: any, state: string, readyAt: number?)
        local record: any = {nestId = old.nestId, droppedFromRun = (old.source and old.source.runId) or "legacy",
            size = #old.eggs, luck = 1, state = state, eggs = old.eggs}
        if state ~= "waiting" then record.readyAt = readyAt end
        table.insert(list, record)
    end
    for _, old in profile.nests or {} do
        if old.readyAt <= now then convert(old, "ready", old.readyAt)
        elseif not incubating then incubating = true convert(old, "incubating", old.readyAt)
        else convert(old, "waiting") end
    end
    for _, old in profile.pendingNests or {} do convert(old, "waiting") end
    profile.eggNests = list
    profile.nests, profile.pendingNests = nil, nil
    advanceNests(profile, now)
end

local function hasSettledRun(profile: any, runId: string): boolean
    return typeof(profile.settledRuns) == "table" and table.find(profile.settledRuns, runId) ~= nil
end

local function recordSettledRun(profile: any, runId: string)
    profile.settledRuns = profile.settledRuns or {}
    table.insert(profile.settledRuns, runId)
    while #profile.settledRuns > Config.SettledRunLedgerSize do table.remove(profile.settledRuns, 1) end
end

function ProfileRepository.isLoaded(player: Player): boolean
    return profiles[player] ~= nil and player:GetAttribute("ProfileState") == "Loaded"
end

-- Catch-time assignment is immutable; upgraded odds only affect future eggs.
function ProfileRepository.prepareEgg(player: Player,tag)
    local rng=Random.new()
    local p=ProfileRepository.progression(player)
    local result=table.clone(tag)
    -- bd045-genes-v2 = Build 020 genes with ProgressionConfig.ConditionOddsVersion
    -- (bd045-conditions-v1). Older eggs keep "build020-genes-v1" and their saved genes.
    result.traitRollVersion="bd045-genes-v2"
    result.genes=EggGenetics.roll(if p then p.conditionLevel else 0,rng)
    local traits=EggTraits.roll(tag.eventId or "clear",rng:NextNumber(),rng:NextNumber())
    result.shiny,result.big=traits.shiny,traits.big
    return result
end

-- BD-1166 (docs/122): two facts about the save at join for the anonymous first-session funnel, memory only: was it brand new, and
-- the day number of the previous visit. The ONE stored field is `lastSessionDay` (whole days since 1970, additive, lazily created,
-- written inside the load transaction that already writes the lease, so no extra request). Only while Config.RunTelemetryEnabled
-- is on: the default build never writes it. It is never validated on load (a bad value can not strand a save; readers ignore it).
local joinInfos: {[Player]: {isNew: boolean, previousDay: any, today: number}} = setmetatable({}, {__mode = "k"}) :: any
function ProfileRepository.joinInfo(player: Player): any
    return joinInfos[player]
end

-- BD-1168 (docs/223): three facts about the nests at join for the welcome-back card, memory only, nothing stored: was the save brand
-- new, how many nests were ready in the save as stored, and how many are ready after the queue moved to the join time. Only while
-- Config.WelcomeBackEnabled is on. The rule (Shared/WelcomeBack.finishedAway) is applied by WelcomeBackService.
local welcomeInfos: {[Player]: {isNew: boolean, readyBefore: number, readyAfter: number}} = setmetatable({}, {__mode = "k"}) :: any
function ProfileRepository.welcomeInfo(player: Player): any
    return welcomeInfos[player]
end
local function readyNests(profile: any): number
    local count = 0
    if typeof(profile.eggNests) == "table" then
        for _, nest in profile.eggNests do if nest.state == "ready" then count += 1 end end
    end
    return count
end

function ProfileRepository.load(player: Player): boolean
    if profiles[player] then return true end
    local releaseWait = 0
    while (releasing[player.UserId] or 0) > 0 and releaseWait < 150 do -- <= 15 s (release retries are bounded)
        task.wait(0.1)
        releaseWait += 1
    end
    if not player.Parent then return false end
    player:SetAttribute("ProfileMode", if localPreview then "Studio preview (not saved)" else "Persistent")
    player:SetAttribute("ProfileState", "Loading")

    local blockedByLease = false
    local invalidSchema = false
    local now = os.time()
    local trackJoin = Config.RunTelemetryEnabled == true -- BD-1166
    local joinNew, joinPreviousDay = false, nil
    local trackWelcome = Config.WelcomeBackEnabled == true -- BD-1168
    local welcome = {isNew = true, readyBefore = 0, readyAfter = 0}

    local ok, updated = retry("profile load", function()
        return store:UpdateAsync(keyFor(player), function(current)
            local profileValue = current
            if profileValue == nil then
                profileValue = defaultProfile()
            end
            if trackJoin then joinNew = current == nil end
            if not isValidProfile(profileValue) then
                invalidSchema = true
                return nil
            end
            migrateLegacyNests(profileValue, now)
            if trackWelcome then welcome.isNew, welcome.readyBefore = current == nil, readyNests(profileValue) end -- BD-1168: the save as stored (a retried transform reads it again)
            advanceNests(profileValue, now)
            if trackWelcome then welcome.readyAfter = readyNests(profileValue) end

            local progress = ProgressionRules.upgrade(profileValue)
            ProgressionRules.backfillDiscovered(profileValue, Config.PatternColourIndexEnabled == true) -- BD-436: add-only, idempotent (BD-1039: with the Index flag the accent colours count too)
            if localPreview and Config.StudioTestWalletEnabled then progress.crystals = Config.StudioTestCrystals end
            local session = profileValue.session
            if typeof(session) == "table"
                and session.leaseId ~= leaseId
                and typeof(session.expiresAt) == "number"
                and session.expiresAt > now then
                blockedByLease = true
                return nil
            end

            profileValue.session = {
                leaseId = leaseId,
                jobId = game.JobId,
                expiresAt = now + Config.ProfileLeaseSeconds,
                metricsAt = now,
            }
            if trackJoin then -- BD-1166: read the previous visit's day, then stamp today's (a retried transform reads the stored value again)
                joinPreviousDay = profileValue.lastSessionDay
                profileValue.lastSessionDay = now // 86400
            end
            profileValue.revision += 1
            return profileValue
        end)
    end)

    if not ok or updated == nil or blockedByLease or invalidSchema then
        if blockedByLease then
            player:SetAttribute("ProfileState", "SessionBusy")
        elseif invalidSchema then
            player:SetAttribute("ProfileState", "SchemaError")
        else
            player:SetAttribute("ProfileState", "LoadFailed")
        end
        return false
    end

    if not player.Parent then
        -- BD-354: the player left while the load was in flight. Take the lease we just wrote back instead of holding it for
        -- ProfileLeaseSeconds (a rejoin would see SessionBusy) and never cache a profile for a departed Player.
        profiles[player] = updated
        ProfileRepository.release(player)
        return false
    end
    if not profiles[player] or updated.revision >= profiles[player].revision then profiles[player] = updated end
    if trackJoin then joinInfos[player] = {isNew = joinNew, previousDay = joinPreviousDay, today = now // 86400} end -- before "Loaded": FunnelService reads it on that signal
    if trackWelcome then welcomeInfos[player] = welcome end -- BD-1168, before "Loaded": WelcomeBackService reads it on that signal
    player:SetAttribute("ProfileState", "Loaded")
    if profiles[player] then syncAttributes(player, profiles[player]) end
    return true
end

function ProfileRepository.progression(player: Player)
    if not ProfileRepository.isLoaded(player) then return nil end
    return progressionView(profiles[player])
end

-- BD-073 (docs/66): kept here because release() below flushes it; the objective transactions are in ProfileObjectives.
local objectivePending: {[Player]: {any}} = setmetatable({}, {__mode = "k"}) :: any

local function objectiveRules(): any
    return require(ReplicatedStorage.Shared.ObjectiveRules)
end

-- The queued batch leaves memory only inside a transaction that commits it (flush, claim, lease renew, lease release). BD-625: the
-- lease renew carries it, so objectives cost no write of their own.
local function takeObjectiveBatch(player: Player): {any}
    local batch = objectivePending[player] or {}
    objectivePending[player] = {}
    return batch
end

-- A batch that did not commit goes back in FRONT of whatever queued meanwhile. A player who left (release cleared the queue) drops it.
local function requeueObjectiveBatch(player: Player, batch: {any})
    local live = objectivePending[player]
    if live == nil then return end
    local rules = objectiveRules()
    local merged: {any} = {}
    for _, event in batch do rules.queue(merged, event) end
    for _, event in live do rules.queue(merged, event) end
    objectivePending[player] = merged
end

-- BD-359: retry the settlement that exhausted its window. Called by the renew tick; one at a time per player.
-- Two attempts per tick keep a long outage from adding more than ~2 requests / 30 s per stuck player. Returns true when nothing
-- is pending any more.
local function recoverSettlement(player: Player): boolean
    local pending = pendingSettlements[player]
    if not pending then return true end
    if recoveringSettlement[player] or not profiles[player] then return false end
    recoveringSettlement[player] = true
    local ok, outcome, status = ProfileRepository.commitRunSettlement(player, pending.runId, pending.catchScore, pending.eggEvents, pending.runSeconds, pending.nestWeather, 2, pending.wildCatches)
    recoveringSettlement[player] = nil
    if ok then
        settlementStats.recovered += 1
        if settlementRecovered and player.Parent then
            local hooked, err = pcall(settlementRecovered, player, pending.runId, outcome)
            if not hooked then warn("[Be Dino] settlement recovery hook failed: " .. tostring(err)) end
        end
    elseif status == "lease_lost" or status == "invalid_profile" then
        pendingSettlements[player] = nil -- not retryable: another server owns the profile / the stored copy is invalid
    end
    return ok == true
end

-- Called once by Bootstrap: what to do (respawn the player) after a delayed settlement finally commits.
function ProfileRepository.setSettlementRecoveredHook(hook: (Player, string, any) -> ())
    settlementRecovered = hook
end

-- Offline-test and diagnostics counters (no profile data).
function ProfileRepository.budgetStats()
    return {admitted = writeStats.admitted, rejected = writeStats.rejected, coalesced = writeStats.coalesced, flushed = writeStats.flushed,
        settlementAttempts = settlementStats.attempts, settlementFailedWindows = settlementStats.failedWindows, settlementRecovered = settlementStats.recovered}
end

function ProfileRepository.pendingSettlement(player: Player): string?
    local pending = pendingSettlements[player]
    return if pending then pending.runId else nil
end

function ProfileRepository.renew(player: Player): boolean
    -- BD-359: first commit the settlement that outlasted its retry window. It also renews the lease, so when it fails (store
    -- still down) skip the renew's own retries instead of adding more requests to an outage.
    if pendingSettlements[player] and not recoverSettlement(player) then return false end
    local state = player:GetAttribute("ProfileState")
    -- BD-354: "SaveFailed" is recoverable. Every write is one atomic UpdateAsync that is checked against our lease, so a
    -- successful renew proves the store is consistent and hands back the authoritative copy; without this one failed
    -- equip/potion write bricked the player (no runs, no claims, settlement refused) until they rejoined.
    if not profiles[player] or (state ~= "Loaded" and state ~= "SaveFailed") then return false end
    local leaseLost = false
    local now = os.time()
    -- BD-625: while ObjectivesEnabled, the queued objective progress is committed by THIS write (no separate flush request).
    -- Flag off or nothing queued: batch stays nil and the transform below is exactly the old one (profile bytes unchanged).
    local queuedObjectives = if Config.ObjectivesEnabled == true then objectivePending[player] else nil
    local batch: {any}? = nil
    local batchId: string? = nil
    if queuedObjectives ~= nil and #queuedObjectives > 0 then
        batch = takeObjectiveBatch(player)
        batchId = HttpService:GenerateGUID(false)
    end
    local ok, updated = retry("lease renew", function()
        return store:UpdateAsync(keyFor(player), function(profileValue)
            if not isValidProfile(profileValue) or not ownSession(profileValue) then
                leaseLost = true
                return nil
            end
            if batch ~= nil then
                -- A rules bug or a newer build's objectives field must never block the lease renew: applyToProfile only assigns on
                -- success, pcall absorbs a throw (the batch is then dropped like a "newer_version" one, never retried forever).
                pcall(function() objectiveRules().applyToProfile(profileValue, batch :: {any}, now, batchId) end)
            end
            profileValue.session.expiresAt = now + Config.ProfileLeaseSeconds
            local since = profileValue.session.metricsAt or now
            profileValue.metrics.playSeconds = math.min(2000000000, profileValue.metrics.playSeconds + math.max(0, now - since))
            profileValue.session.metricsAt = now
            profileValue.revision += 1
            return profileValue
        end)
    end)
    if not ok or updated == nil then
        if batch ~= nil then requeueObjectiveBatch(player, batch) end -- not committed: the next renew (or the release) carries it
        if leaseLost then handleLeaseLost(player) else player:SetAttribute("ProfileState", "SaveFailed") end
        return false
    end
    adopt(player, updated) -- the store copy is authoritative after a recovery (its revision is never older)
    if state == "SaveFailed" then player:SetAttribute("ProfileState", "Loaded") end
    if profiles[player] then syncAttributes(player, profiles[player]) end
    return true
end

function ProfileRepository.release(player: Player)
    revealBuffer[player] = nil
    local pendingObjectives = objectivePending[player] -- BD-073: unflushed progress rides the lease release (nil while the flag is off)
    objectivePending[player] = nil
    local objectiveBatchId = if pendingObjectives ~= nil and #pendingObjectives > 0 and Config.ObjectivesEnabled == true then HttpService:GenerateGUID(false) else nil
    local pendingPrefs = coalesced[player]
    coalesced[player] = nil
    pendingSettlements[player] = nil
    local cached = profiles[player]
    profiles[player] = nil
    PrivateState.forget(player) -- BD-360: the owner-only values go with the profile
    if not cached then return end

    local userId = player.UserId
    releasing[userId] = (releasing[userId] or 0) + 1
    local ok, updated = retry("lease release", function()
        return store:UpdateAsync(keyFor(player), function(profileValue)
            if not isValidProfile(profileValue) or not ownSession(profileValue) then return nil end
            profileValue.metrics.playSeconds = math.min(2000000000, profileValue.metrics.playSeconds + math.max(0, os.time() - (profileValue.session.metricsAt or os.time())))
            -- BD-358: coalesced preferences that were still waiting for a token are saved here, never dropped.
            if pendingPrefs and pendingPrefs.settings then profileValue.settings = table.clone(pendingPrefs.settings.value) end
            if pendingPrefs and pendingPrefs.revealSkip then profileValue.revealSkip = table.clone(pendingPrefs.revealSkip.value) end
            if objectiveBatchId ~= nil and pendingObjectives ~= nil then
                -- A rules bug must never block the lease release: applyToProfile only assigns on success, pcall absorbs a throw.
                pcall(function() objectiveRules().applyToProfile(profileValue, pendingObjectives, os.time(), objectiveBatchId) end)
            end
            profileValue.session = nil
            profileValue.revision += 1
            return profileValue
        end)
    end)
    releasing[userId] = (releasing[userId] or 1) - 1
    if releasing[userId] <= 0 then releasing[userId] = nil end
    return if ok and updated then updated.metrics else nil
end

function ProfileRepository.start()
    if renewing then return end
    renewing = true
    task.spawn(function()
        while renewing do
            task.wait(Config.ProfileRenewSeconds)
            for player in profiles do
                if player.Parent then task.spawn(ProfileRepository.renew, player) end
            end
        end
    end)
end

-- Split modules (docs/150): each part holds one group of transactions, moved out unchanged, and installs its functions on this table.
-- Everything they share with the code above is handed over here, after the store wrappers, `profiles` and the helpers exist.
local shared = {
    Config = Config,
    CosmeticOwnership = CosmeticOwnership,
    DinosaurIdentity = DinosaurIdentity,
    EggGenetics = EggGenetics,
    EggTraits = EggTraits,
    FtueRules = FtueRules,
    FusionOdds = FusionOdds,
    HttpService = HttpService,
    IdentityFusion = IdentityFusion,
    PaidRandomGate = PaidRandomGate,
    PrivateState = PrivateState,
    ProgressionConfig = ProgressionConfig,
    ProgressionRules = ProgressionRules,
    RareHatchService = RareHatchService,
    ReplicatedStorage = ReplicatedStorage,
    RewardMath = RewardMath,
    SettingsModel = SettingsModel,
    admit = admit,
    admitAs = function(label: string): (Player) -> boolean -- BD-650: admit with a service label, for the transaction groups that answer "rate_limited"
        return function(player: Player): boolean return admit(player, label) end
    end,
    adopt = adopt,
    advanceNests = advanceNests,
    availableChestCapacity = availableChestCapacity,
    bankEggs = bankEggs,
    coalesce = coalesce,
    coalesceWriters = coalesceWriters,
    coalesced = coalesced,
    demoActive = demoActive,
    enqueueChestIds = enqueueChestIds,
    equippedOf = equippedOf,
    equippedPlain = equippedPlain,
    equippedSizeTag = equippedSizeTag,
    findOperation = findOperation,
    handleLeaseLost = handleLeaseLost,
    hasSettledRun = hasSettledRun,
    settlementAdvancesState = settlementAdvancesState,
    identityAvailable = identityAvailable,
    identityPersistent = identityPersistent,
    isValidProfile = isValidProfile,
    keyFor = keyFor,
    knownSpecies = knownSpecies,
    lastChestReadyAt = lastChestReadyAt,
    localPreview = localPreview,
    migrateLegacyNests = migrateLegacyNests,
    objectivePending = objectivePending,
    objectiveRules = objectiveRules,
    objectives = objectives,
    runStreak = runStreak,
    ownSession = ownSession,
    ownsAny = ownsAny,
    pendingSettlements = pendingSettlements,
    prefSuperseded = prefSuperseded,
    profiles = profiles,
    recordSettledRun = recordSettledRun,
    refillFromBank = refillFromBank,
    requeueObjectiveBatch = requeueObjectiveBatch,
    retry = retry,
    retrySettlement = retrySettlement,
    revealBuffer = revealBuffer,
    secretSpecies = secretSpecies,
    settlementStats = settlementStats,
    store = store,
    syncAttributes = syncAttributes,
    takeObjectiveBatch = takeObjectiveBatch,
    takePrefSeq = takePrefSeq,
    trimOperations = trimOperations,
}
require(script.Parent.ProfileFusion)(ProfileRepository, shared)
require(script.Parent.ProfileEggs)(ProfileRepository, shared)
require(script.Parent.ProfilePrefs)(ProfileRepository, shared)
require(script.Parent.ProfileCollection)(ProfileRepository, shared)
require(script.Parent.ProfileTestGrants)(ProfileRepository, shared)
require(script.Parent.ProfileShop)(ProfileRepository, shared)
require(script.Parent.ProfileObjectives)(ProfileRepository, shared)
require(script.Parent.ProfileGifts)(ProfileRepository, shared)
require(script.Parent.ProfileSkins)(ProfileRepository, shared)
-- BD-1233: one-use codes and the group gift chest (inert while Config.CodesEnabled is false)
require(script.Parent.ProfileCodes)(ProfileRepository, shared)
-- BD-1299: the Dino Index zone reward claim (inert while Config.IndexZonesEnabled is false)
require(script.Parent.ProfileIndexZones)(ProfileRepository, shared)
-- BD-1173: the daily free egg with a free streak freeze (inert while Config.DailyEggEnabled is false)
require(script.Parent.ProfileDailyEgg)(ProfileRepository, shared)
-- BD-1430: the crystal pens, additive fields pens + penClaimAt (inert while Config.CrystalPensEnabled is false)
require(script.Parent.ProfilePens)(ProfileRepository, shared)
-- BD-1528: Sell Dinos, one transaction (inert while Config.SellDinosEnabled is false)
require(script.Parent.ProfileSell)(ProfileRepository, shared)
-- BD-1535: the amplifiers, additive field amplifiers (inert while Config.AmplifiersEnabled is false; the pack grant is Studio-only)
require(script.Parent.ProfileAmplifiers)(ProfileRepository, shared)

return ProfileRepository
