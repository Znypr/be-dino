--!strict
-- ProfileRepository part (docs/150): selling dinos for crystals (BD-1528, OWNER 2026-12-14 menu 5 "Sell Dinos"). Inert while
-- Config.SellDinosEnabled ~= true: one boolean test, no store request, no profile read, and Shared/SellRules is never required.
-- ONE lease-checked transaction on the STORED profile (the way ProfileFusion consumes donors): the rules (Shared/SellRules.check) re-check
-- everything from the stored profile (owned, not in a pen, not ridden, not locked, never the last dino, list size, no duplicates, finite
-- numbers); then every sold dino leaves the identity sidecar AND the grouped collection counter in lockstep, the sidecar is reconciled, and
-- the crystals are added (capped at MaxCrystals), all in the same write. Additive: no new stored field; only the dino list and the crystal
-- counter change, nothing else is rewritten. A replay (the same ids again) finds them gone: "not_owned", nothing paid twice.
return function(ProfileRepository: any, shared: any)
local Config = shared.Config
local DinosaurIdentity = shared.DinosaurIdentity
local ReplicatedStorage = shared.ReplicatedStorage
local adopt = shared.adopt
local equippedOf = shared.equippedOf
local handleLeaseLost = shared.handleLeaseLost
local identityAvailable = shared.identityAvailable
local isValidProfile = shared.isValidProfile
local keyFor = shared.keyFor
local ownSession = shared.ownSession
local profiles = shared.profiles
local retry = shared.retry
local store = shared.store
local syncAttributes = shared.syncAttributes

local function rarityOf(speciesId: string): number
    local rank = Config.SpeciesRarities[speciesId]
    if type(rank) == "number" then return rank end
    local ok, secret = pcall(function() return require(ReplicatedStorage.Shared.SecretSpeciesConfig).isSecret(speciesId) end)
    if ok and secret == true then return require(ReplicatedStorage.Shared.PenRules).SecretRank end
    return 1
end

-- The grouped counter a dino's bucket key points at (the same mapping IdentityFusion uses): get(), set(n); nil for a key it does not know.
local function counterOf(entry: any, bucketKey: any, speciesId: string): (any, any)
    if type(bucketKey) ~= "string" or type(entry) ~= "table" then return nil, nil end
    local prefix = speciesId .. "/"
    if string.sub(bucketKey, 1, #prefix) ~= prefix then return nil, nil end
    local rest = string.sub(bucketKey, #prefix + 1)
    if rest == "base" or rest == "gold" or rest == "emerald" or rest == "diamond" then
        return function() return entry[rest] or 0 end, function(n: number) entry[rest] = n end
    end
    local eventId = string.match(rest, "^event/(.+)$")
    if eventId then
        if type(entry.events) ~= "table" then return nil, nil end
        return function() return entry.events[eventId] end, function(n: number) entry.events[eventId] = n end
    end
    local variantKey = string.match(rest, "^variant/(.+)$")
    if variantKey then
        if type(entry.variants) ~= "table" then return nil, nil end
        return function() local v = entry.variants[variantKey] return if type(v) == "table" then v.count else nil end,
            function(n: number) if n == 0 then entry.variants[variantKey] = nil else entry.variants[variantKey].count = n end end
    end
    return nil, nil
end

-- What SellRules.check needs, from the stored profile.
local function sellContext(profile: any): any
    local Pen = require(ReplicatedStorage.Shared.PenRules)
    local state = profile.dinosaurIdentity
    local owned, marked, count = {}, {}, 0
    for id, d in state.instances do
        if type(id) == "string" and type(d) == "table" and type(d.speciesId) == "string" then
            count += 1
            owned[id] = {rarity = rarityOf(d.speciesId), sizeTag = d.sizeTag, big = d.big == true, shiny = d.shiny == true, mutationId = d.mutationId, stage = d.stage}
            local c = if type(d.cosmetics) == "table" then d.cosmetics else {}
            if d.locked == true or d.favorited == true or next(if type(c.ownedAuraIds) == "table" then c.ownedAuraIds else {}) ~= nil
                or next(if type(c.ownedTrailIds) == "table" then c.ownedTrailIds else {}) ~= nil then marked[id] = true end
        end
    end
    local penned = {}
    for _, id in Pen.storedIds(profile.pens) do penned[id] = true end
    for _, id in Pen.storedIds(profile.penPicks) do penned[id] = true end
    -- the ridden dino: equip is by look (species + variant key / plain flag / size word), not by copy, so at least ONE copy that looks like
    -- it stays; with no exact look to match (Gold, "best of the species") every copy of the species stays. A caught copy that is the
    -- equipped instance never goes.
    local equipped, keepOne = {}, {}
    local speciesId, variantKey = equippedOf(profile)
    if type(profile.equippedWildInstance) == "string" then equipped[profile.equippedWildInstance] = true end
    if type(speciesId) == "string" then
        local group = {}
        local plain = variantKey == nil and profile.equippedPlain == true
        for id, d in state.instances do
            if type(d) == "table" and d.speciesId == speciesId and type(id) == "string" then
                local bucket = if type(d.bucketKey) == "string" then d.bucketKey else ""
                local isVariant = string.find(bucket, "/variant/", 1, true) ~= nil
                if variantKey ~= nil then
                    if bucket == speciesId .. "/variant/" .. variantKey then table.insert(group, id) end
                elseif plain then
                    if d.stage == "base" and not isVariant and (profile.equippedSizeTag == nil or d.sizeTag == profile.equippedSizeTag) then table.insert(group, id) end
                else
                    equipped[id] = true
                end
            end
        end
        if #group > 0 then table.insert(keepOne, group) end
    end
    return {owned = owned, penned = penned, marked = marked, equipped = equipped, keepOne = keepOne, ownedCount = count}
end

-- Sell the dinos `ids` (instance ids) of `player`. Returns ok, status, total (crystals paid), sold (how many dinos):
--   ok = true: status "sold";
--   ok = false: SellRules statuses (bad_request, duplicate, not_owned, in_pen, equipped, locked, last_dino) or "disabled", "profile_not_loaded",
--   "identity_unavailable", "rate_limited", "invalid_profile", "lease_lost", "save_failed".
function ProfileRepository.sellDinos(player: Player, ids: any): (boolean, string, number, number)
    if Config.SellDinosEnabled ~= true then return false, "disabled", 0, 0 end
    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded", 0, 0 end
    local Rules = require(ReplicatedStorage.Shared.SellRules)
    local cached = profiles[player]
    if not cached or not identityAvailable(cached.dinosaurIdentity) then return false, "identity_unavailable", 0, 0 end
    local early, refusal = Rules.check(ids, sellContext(cached)) -- a refusal from the cache costs no store request (the transaction checks again)
    if not early then return false, refusal, 0, 0 end
    if not shared.admit(player, "sell") then return false, "rate_limited", 0, 0 end -- a player press: the routine write budget (docs/151 s3)
    local now = os.time()
    local status, total, sold, leaseLost = "save_failed", 0, 0, false
    local ok, updated = retry("sell", function()
        return store:UpdateAsync(keyFor(player), function(profile)
            status, total, sold, leaseLost = "save_failed", 0, 0, false
            if not isValidProfile(profile) then status = "invalid_profile" return nil end
            if not ownSession(profile) then leaseLost = true return nil end
            if not identityAvailable(profile.dinosaurIdentity) or type(profile.collection) ~= "table" then status = "identity_unavailable" return nil end
            local good, why, price, list = Rules.check(ids, sellContext(profile))
            if not good then status = why return nil end
            local collection = DinosaurIdentity.copy(profile.collection)
            local state = DinosaurIdentity.copy(profile.dinosaurIdentity)
            for _, id in list do
                local d = state.instances[id]
                local entry = collection[d.speciesId]
                local get, set = counterOf(entry, d.bucketKey, d.speciesId)
                if get == nil or set == nil then status = "save_failed" return nil end
                local current = get()
                if type(current) ~= "number" or current < 1 then status = "save_failed" return nil end -- the grouped list and the identities disagree: sell nothing
                set(current - 1)
                state.instances[id] = nil
            end
            local reconciled = DinosaurIdentity.reconcile(collection, state, keyFor(player))
            if not reconciled then status = "save_failed" return nil end
            local progress = shared.ProgressionRules.upgrade(profile)
            profile.collection = collection
            profile.dinosaurIdentity = reconciled
            progress.crystals = math.min(shared.ProgressionConfig.MaxCrystals, progress.crystals + price)
            status, total, sold = "sold", price, #list
            profile.revision += 1
            profile.session.expiresAt = now + Config.ProfileLeaseSeconds
            return profile
        end)
    end)
    if leaseLost then handleLeaseLost(player) return false, "lease_lost", 0, 0 end
    if status ~= "sold" then
        if not ok and status == "save_failed" then player:SetAttribute("ProfileState", "SaveFailed") end
        return false, status, 0, 0
    end
    if not ok then
        player:SetAttribute("ProfileState", "SaveFailed")
        return false, "save_failed", 0, 0
    end
    if updated ~= nil then
        adopt(player, updated)
        if profiles[player] then syncAttributes(player, profiles[player]) end
    end
    return true, "sold", total, sold
end
end
