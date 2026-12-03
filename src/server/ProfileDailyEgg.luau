--!strict
-- ProfileRepository part (docs/150): the daily free egg claim (BD-1173). Inert while Config.DailyEggEnabled ~= true: one boolean test, no store
-- request, no profile read, and Shared/DailyEggRules is never required.
-- Additive and lazy, like the code tokens: `dailyEgg` ({day, streak, freezes, refill}) is created by the first claim that gives an egg (a load, a renew
-- and a refused claim never add it), the Build 020 reader ignores and preserves it (docs/111 RB1), and a value of another shape there is never a
-- validity condition: it only makes THIS call answer "invalid_state" and leaves the profile alone. The stored day makes it exactly-once per UTC day
-- across retries, a lost acknowledgement or a second server. The day comes from the server clock (os.time), never from the client.
-- The egg is the common Crystal Shop egg (prepareEgg + one-egg species odds, clear weather) through the same enqueueChestIds path; it is free and
-- never sold: no crystals, no Robux, no paid line.
return function(ProfileRepository: any, shared: any)
local Config = shared.Config
local HttpService = shared.HttpService
local ReplicatedStorage = shared.ReplicatedStorage
local RewardMath = shared.RewardMath
local admit = shared.admitAs("ProfileDailyEgg")
local adopt = shared.adopt
local availableChestCapacity = shared.availableChestCapacity
local enqueueChestIds = shared.enqueueChestIds
local handleLeaseLost = shared.handleLeaseLost
local isValidProfile = shared.isValidProfile
local keyFor = shared.keyFor
local ownSession = shared.ownSession
local profiles = shared.profiles
local retry = shared.retry
local store = shared.store
local syncAttributes = shared.syncAttributes

local function rules(): any
    return require(ReplicatedStorage.Shared.DailyEggRules)
end

-- What the player sees before claiming ({ready, streak, freezes}) from the cached profile, no store request; nil while off or not loaded.
function ProfileRepository.dailyEggInfo(player: Player): any?
    if Config.DailyEggEnabled ~= true then return nil end
    if not ProfileRepository.isLoaded(player) then return nil end
    local profile = profiles[player]
    if not profile then return nil end
    return rules().preview(profile.dailyEgg, os.time())
end

-- Claim today's egg. Returns ok, status, info: ok = true with "applied" (info = {streak, usedFreeze, reset, first}), "already" or "later";
-- ok = false with "disabled", "profile_not_loaded", "rate_limited", "full", "bad_time", "invalid_state", "invalid_profile", "lease_lost", "save_failed".
function ProfileRepository.claimDailyEgg(player: Player): (boolean, string, any)
    if Config.DailyEggEnabled ~= true then return false, "disabled", nil end
    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded", nil end
    local Rules = rules()
    local now = os.time()
    -- today's claim already in the cached profile: answered without a store request (the transform below still guards a second server)
    local cached = profiles[player]
    if cached then
        local seen = Rules.step(cached.dailyEgg, now)
        if seen == "already" or seen == "later" then return true, seen, nil end
    end
    if not admit(player) then return false, "rate_limited", nil end
    local progress = ProfileRepository.progression(player)
    local eggId = HttpService:GenerateGUID(false)
    local egg = ProfileRepository.prepareEgg(player, {eventId = "clear", mutationId = ""})
    egg.source = {kind = "daily", conditionLevel = if progress then progress.conditionLevel else 0}
    egg.reward = RewardMath.computeChestReward(Random.new(), 1)
    local status, info = "already", nil
    local leaseLost = false
    local ok, updated = retry("dailyEgg", function()
        return store:UpdateAsync(keyFor(player), function(profile)
            status, info, leaseLost = "already", nil, false
            if not isValidProfile(profile) then status = "invalid_profile" return nil end
            if not ownSession(profile) then leaseLost = true return nil end
            local result, nextState, detail = Rules.step(profile.dailyEgg, now)
            if result ~= "claim" then status = result return nil end
            if availableChestCapacity(profile) < 1 then status = "full" return nil end
            enqueueChestIds(profile, {eggId}, now, {egg})
            profile.dailyEgg = nextState
            status, info = "applied", detail
            profile.revision += 1
            profile.session.expiresAt = now + Config.ProfileLeaseSeconds
            return profile
        end)
    end)
    if not ok then
        player:SetAttribute("ProfileState", "SaveFailed")
        return false, "save_failed", nil
    end
    if leaseLost then handleLeaseLost(player) return false, "lease_lost", nil end
    if updated ~= nil then
        adopt(player, updated)
        if profiles[player] then syncAttributes(player, profiles[player]) end
    end
    if status == "applied" or status == "already" or status == "later" then return true, status, info end
    return false, status, nil
end
end
