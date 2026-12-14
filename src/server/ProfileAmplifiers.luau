--!strict
-- ProfileRepository part (docs/150): the amplifiers (BD-1535, owner 2026-12-14 "REAL bonuses"). Inert while Config.AmplifiersEnabled ~= true: one
-- boolean test, no store request, no profile read, and Shared/AmplifierRules / ShopV2Rules are never required.
-- Additive and lazy: `amplifiers` (a sorted list of "<bundleId>:<partId>" keys, Shared/AmplifierRules) is created by the first grant; the
-- Build 020 reader ignores and preserves it. A value of another shape is never a validity condition: it is read as "none" and only this part
-- replaces it. Packs CANNOT be bought (the paid line is off): the only way to own one is grantAmplifierPack, which refuses unless this is an
-- unpublished Studio session with the local in-memory profile and the Studio test wallet (the same gate as the Studio test crystals).
return function(ProfileRepository: any, shared: any)
local Config = shared.Config
local ReplicatedStorage = shared.ReplicatedStorage
local adopt = shared.adopt
local handleLeaseLost = shared.handleLeaseLost
local isValidProfile = shared.isValidProfile
local keyFor = shared.keyFor
local ownSession = shared.ownSession
local profiles = shared.profiles
local retry = shared.retry
local store = shared.store
local syncAttributes = shared.syncAttributes

local function rules(): any
    return require(ReplicatedStorage.Shared.AmplifierRules)
end
local function bundles(): {any}
    return require(ReplicatedStorage.Shared.ShopV2Rules).Bundles
end

-- The percent each kind adds ({growth, speed, food}), from the CACHED profile (no store request); nil while off or not loaded.
function ProfileRepository.amplifierTotals(player: Player): any?
    if Config.AmplifiersEnabled ~= true then return nil end
    if not ProfileRepository.isLoaded(player) then return nil end
    local profile = profiles[player]
    if not profile then return nil end
    return rules().totals(profile.amplifiers, bundles())
end

-- STUDIO ONLY: own every part of one bundle ("fire" / "electric"), in ONE lease-checked transaction on the stored profile. Returns ok, status:
-- "granted", "unchanged" (already owned: no write), or false with "disabled", "studio_only", "bad_request", "profile_not_loaded",
-- "invalid_profile", "lease_lost", "save_failed". Nothing a client sends reaches this: only server code calls it.
function ProfileRepository.grantAmplifierPack(player: Player, bundleId: any): (boolean, string)
    if Config.AmplifiersEnabled ~= true then return false, "disabled" end
    local A = rules()
    local localPreview = shared.localPreview -- ProfileRepository hands over IsStudio() and game.GameId == 0 and the local-profiles flag (docs/150)
    if localPreview ~= true or not A.grantAllowed(game:GetService("RunService"):IsStudio(), game.GameId, Config.StudioLocalProfilesEnabled and localPreview, Config.StudioTestWalletEnabled and localPreview) then
        return false, "studio_only"
    end
    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded" end
    local list = bundles()
    local add = A.packKeys(bundleId, list)
    if #add == 0 then return false, "bad_request" end
    local now = os.time()
    local status, leaseLost = "save_failed", false
    local ok, updated = retry("amplifierGrant", function()
        return store:UpdateAsync(keyFor(player), function(profile)
            status, leaseLost = "save_failed", false
            if not isValidProfile(profile) then status = "invalid_profile" return nil end
            if not ownSession(profile) then leaseLost = true return nil end
            local merged, changed = A.merge(profile.amplifiers, add, list)
            if not changed then status = "unchanged" return nil end
            profile.amplifiers = merged
            profile.revision += 1
            profile.session.expiresAt = now + Config.ProfileLeaseSeconds
            status = "granted"
            return profile
        end)
    end)
    if leaseLost then handleLeaseLost(player) return false, "lease_lost" end
    if status == "unchanged" then return true, "unchanged" end
    if status ~= "granted" then return false, status end
    if not ok then
        player:SetAttribute("ProfileState", "SaveFailed")
        return false, "save_failed"
    end
    if updated ~= nil then
        adopt(player, updated)
        if profiles[player] then syncAttributes(player, profiles[player]) end
    end
    return true, "granted"
end
end
