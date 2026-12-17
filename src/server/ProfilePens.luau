--!strict
-- ProfileRepository part (docs/150): the crystal pens (BD-1430, docs/266 slice 1). Inert while Config.CrystalPensEnabled ~= true: one boolean
-- test, no store request, no profile read, and Shared/PenRules is never required.
-- Additive and lazy: `pens` (identity ids of the dinos in the pens) and `penClaimAt` (server os.time of the last credit) are created by the
-- first pen transaction (the join refresh); the Build 020 reader ignores and preserves them (docs/111 RB1). A value of another shape is never
-- a validity condition: it is read as "no pens yet" and replaced by this part only.
-- Exactly-once: a collect credits the crystals AND moves penClaimAt forward in the SAME UpdateAsync, lease-checked; a replay, a lost
-- acknowledgement, a reconnect or a second server reads the moved clock and pays nothing twice. The clock is the server's (os.time).
return function(ProfileRepository: any, shared: any)
local Config = shared.Config
local ReplicatedStorage = shared.ReplicatedStorage
local adopt = shared.adopt
local handleLeaseLost = shared.handleLeaseLost
local identityAvailable = shared.identityAvailable
local isValidProfile = shared.isValidProfile
local keyFor = shared.keyFor
local ownSession = shared.ownSession
local profiles = shared.profiles
local retry = shared.retry
local store = shared.store
local syncAttributes = shared.syncAttributes

local function rules(): any
    return require(ReplicatedStorage.Shared.PenRules)
end

local function rarityOf(speciesId: string): number
    local rank = Config.SpeciesRarities[speciesId]
    if type(rank) == "number" then return rank end
    local ok, secret = pcall(function() return require(ReplicatedStorage.Shared.SecretSpeciesConfig).isSecret(speciesId) end)
    if ok and secret == true then return rules().SecretRank end
    return 1
end

-- Every dino the profile owns as {id, speciesId, rarity, sizeTag, big, shiny, mutationId, stage}. With the identity sidecar: one per identity
-- (its id, its catch size word). Without it: one per grouped copy, id "c:<bucket>#<n>" (at most MaxPens per bucket, enough to fill every pen).
local function ownedDinos(profile: any): {[string]: any}
    local out = {}
    local balanceV2 = (Config :: any).ProgressionCurveV2Enabled == true and profile.penBalanceVersion == 2
    local identity = profile.dinosaurIdentity
    if identityAvailable(identity) and type(identity.instances) == "table" then
        for id, d in identity.instances do
            if type(id) == "string" and type(d) == "table" and type(d.speciesId) == "string" then
                out[id] = {id = id, speciesId = d.speciesId, rarity = rarityOf(d.speciesId), sizeTag = d.sizeTag, big = d.big == true,
                    shiny = d.shiny == true, mutationId = d.mutationId, stage = d.stage, balanceV2 = balanceV2}
                if balanceV2 then
                    local w = if type(d.wildTraits) == "table" then d.wildTraits else {}
                    local Wild = require(ReplicatedStorage.Shared.WildCatchRules)
                    out[id].rarity = if out[id].rarity == rules().SecretRank then rules().SecretRank else Wild.rankV2(d.speciesId, Config.SpeciesRarities, nil)
                    out[id].shiny = out[id].shiny or w.shiny == true
                    if type(w.mutationId) == "string" and w.mutationId ~= "" then out[id].mutationId = w.mutationId end
                end
            end
        end
        return out
    end
    local max = rules().MaxPens
    local function add(speciesId: string, key: string, count: any, traits: any)
        if type(count) ~= "number" or count ~= count or count < 1 then return end
        for n = 1, math.min(max, math.floor(count)) do
            local id = string.format("c:%s/%s#%d", speciesId, key, n)
            out[id] = {id = id, speciesId = speciesId, rarity = rarityOf(speciesId), big = traits.big == true, shiny = traits.shiny == true,
                mutationId = traits.mutationId, stage = traits.stage, balanceV2 = balanceV2}
            if balanceV2 and out[id].rarity ~= rules().SecretRank then
                out[id].rarity = require(ReplicatedStorage.Shared.WildCatchRules).rankV2(speciesId, Config.SpeciesRarities, nil)
            end
        end
    end
    for speciesId, entry in profile.collection or {} do
        if type(speciesId) == "string" and type(entry) == "table" then
            for _, stage in {"base", "gold", "emerald", "diamond"} do add(speciesId, stage, entry[stage], {stage = stage}) end
            for mutationId, count in (if type(entry.events) == "table" then entry.events else {}) do
                if type(mutationId) == "string" then add(speciesId, "event/" .. mutationId, count, {stage = "base", mutationId = mutationId}) end
            end
            for key, variant in (if type(entry.variants) == "table" then entry.variants else {}) do
                if type(key) == "string" and type(variant) == "table" then
                    add(speciesId, "variant/" .. key, variant.count, {stage = "base", big = variant.big, shiny = variant.shiny, mutationId = variant.mutationId})
                end
            end
        end
    end
    return out
end

-- The pens of a profile now: ids (stored, cleaned), the dino in each (nil when it is gone), the rate and the ids it should hold (`best`:
-- BD-1431 PenRules.fill = the player's picks first, then the best earners not taken out; no picks / nothing out = PenRules.best exactly).
local function penState(profile: any)
    local R = rules()
    local owned = ownedDinos(profile)
    local ids = R.storedIds(profile.pens)
    local dinos = {}
    for i, id in ids do dinos[i] = owned[id] or false end
    local candidates = {}
    for id, d in owned do table.insert(candidates, {id = id, income = R.income(d)}) end
    local spots = R.spots(profile.penSpots)
    local picks, out = R.storedIds(profile.penPicks), R.storedIds(profile.penOut, R.MaxPenOut)
    local best = R.fill(candidates, spots, picks, out)
    local bestDinos = {}
    for i, id in best do bestDinos[i] = owned[id] end
    local live = {}
    for _, d in dinos do if d then table.insert(live, d) end end
    local ownedCount = 0
    for _ in owned do ownedCount += 1 end
    return {ids = ids, dinos = dinos, rate = R.rate(live), best = best, bestDinos = bestDinos, bestRate = R.rate(bestDinos), full = ownedCount > spots, spots = spots,
        owned = owned, picks = picks, out = out}
end

-- BD-1431: a pen write drops stale ids (gone dinos) from the player's lists; a list that was never stored stays nil (lazy, additive).
local function dropStale(profile: any, s: any)
    local R = rules()
    if profile.penPicks ~= nil then profile.penPicks = R.keepOwned(s.picks, s.owned) end
    if profile.penOut ~= nil then profile.penOut = R.keepOwned(s.out, s.owned) end
end

-- PenRules.rebase, plus BD-1431: a pen emptied by the player (new rate 0) would strand the grown heap (nothing earns it back), so it is nil
-- (the caller pays the heap first or keeps the old pens) while something whole has grown.
local function keepHeap(claimAt: number, now: number, oldRate: number, newRate: number): number?
    local R = rules()
    if newRate <= 0 and R.earned(oldRate, R.elapsed(claimAt, now)) > 0 then return nil end
    return R.rebase(claimAt, now, oldRate, newRate)
end

-- What the plot shows, from the cached profile (no store request): {ids, dinos, rate, claimAt, heap, perPen}; nil while off or not loaded.
function ProfileRepository.penView(player: Player): any?
    if Config.CrystalPensEnabled ~= true then return nil end
    if not ProfileRepository.isLoaded(player) then return nil end
    local profile = profiles[player]
    if not profile then return nil end
    local R = rules()
    local s = penState(profile)
    local claimAt = if type(profile.penClaimAt) == "number" then profile.penClaimAt else nil
    local seconds = R.elapsed(claimAt, os.time())
    local perPen = {}
    for i, d in s.dinos do perPen[i] = if d then R.earned(R.income(d), seconds) else 0 end
    local incomes = {}
    for i, d in s.dinos do incomes[i] = if d then R.income(d) else 0 end
    -- slice 3 (docs/266 s6.1 B): the next spot's price and whether the cached crystals afford it (the sign line and the prompt; the buy
    -- itself re-checks the stored crystals)
    local price = R.nextSpotPrice(s.spots, profile.penBalanceVersion == 2 and (Config :: any).ProgressionCurveV2Enabled == true)
    local crystals = if type(profile.progression) == "table" and type(profile.progression.crystals) == "number" then profile.progression.crystals else 0
    return {ids = s.ids, dinos = s.dinos, incomes = incomes, rate = s.rate, claimAt = claimAt, heap = R.earned(s.rate, seconds), perPen = perPen, full = s.full,
        spots = s.spots, nextPrice = price, canBuy = price ~= nil and crystals >= price,
        signState = R.signState(price, crystals)} -- BD-1548: the Upgrade Pen sign's 3 states
end

-- One pen transaction. collect = true pays the heap to the crystal counter; both kinds also fill the pens with the best dinos (auto-fill,
-- docs/266 s4) keeping the heap already grown (PenRules.rebase). Returns ok, status, credit:
--   ok = true: "applied" (something stored), "unchanged" (nothing to store, no write);
--   ok = false: "disabled", "profile_not_loaded", "invalid_profile", "lease_lost", "save_failed".
local function penTransaction(player: Player, collect: boolean): (boolean, string, number, number)
    if Config.CrystalPensEnabled ~= true then return false, "disabled", 0, 0 end
    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded", 0, 0 end
    local R = rules()
    local now = os.time()
    local status, credit, gift, leaseLost = "unchanged", 0, 0, false
    local ok, updated = retry("pens", function()
        return store:UpdateAsync(keyFor(player), function(profile)
            status, credit, gift, leaseLost = "unchanged", 0, 0, false
            if not isValidProfile(profile) then status = "invalid_profile" return nil end
            if not ownSession(profile) then leaseLost = true return nil end
            local s = penState(profile)
            local claimAt = if type(profile.penClaimAt) == "number" and profile.penClaimAt == profile.penClaimAt then profile.penClaimAt else nil
            local changed = false
            -- First V2 refresh pays old-rate accrual before switching; never retroactively multiply a saved heap.
            if (Config :: any).ProgressionCurveV2Enabled == true and profile.penBalanceVersion ~= 2 then
                local paid = if claimAt then R.earned(s.rate, R.elapsed(claimAt, now)) else 0
                if paid > 0 then
                    local progress = shared.ProgressionRules.upgrade(profile)
                    progress.crystals = math.min(shared.ProgressionConfig.MaxCrystals, progress.crystals + paid)
                    credit = paid
                end
                profile.penBalanceVersion = 2
                claimAt, changed = now, true
                s = penState(profile)
            end
            if claimAt == nil then
                -- first pen transaction for this profile: the pens open now, nothing earned yet
                claimAt = now
                changed = true
            elseif collect then
                local paid, nextClaim = R.collect(claimAt, now, s.rate)
                if paid > 0 then
                    local progress = shared.ProgressionRules.upgrade(profile)
                    progress.crystals = math.min(shared.ProgressionConfig.MaxCrystals, progress.crystals + paid)
                    credit = paid
                end
                if nextClaim ~= claimAt then claimAt, changed = nextClaim, true end
            end
            -- BD-1431: an empty fill is real only when the player chose (every dino taken out); old saves keep the slice 1 rule
            if not R.sameIds(s.ids, s.best) and (#s.best > 0 or profile.penPicks ~= nil or profile.penOut ~= nil) then
                local rebased = keepHeap(claimAt, now, s.rate, s.bestRate)
                if rebased ~= nil then -- nil: the heap would not fit at the new rate; the old pens stay until a collect empties it
                    claimAt = rebased
                    profile.pens = table.clone(s.best)
                    changed = true
                end
            end
            -- docs/266 s6.1 A (LEAD 2026-12-11): the starter gift, once per profile, in this same transaction (a replay, a reconnect or a
            -- second server reads penStarterPaid and pays nothing); only once a dino stands in the pens
            if profile.penStarterPaid ~= true and type(profile.pens) == "table" and #profile.pens > 0 then
                local progress = shared.ProgressionRules.upgrade(profile)
                progress.crystals = math.min(shared.ProgressionConfig.MaxCrystals, progress.crystals + R.StarterGift)
                profile.penStarterPaid = true
                gift = R.StarterGift
                changed = true
            end
            if not changed then return nil end
            dropStale(profile, s)
            profile.penClaimAt = claimAt
            status = "applied"
            profile.revision += 1
            profile.session.expiresAt = now + Config.ProfileLeaseSeconds
            return profile
        end)
    end)
    if leaseLost then handleLeaseLost(player) return false, "lease_lost", 0, 0 end
    if status == "invalid_profile" then return false, status, 0, 0 end
    if not ok then
        player:SetAttribute("ProfileState", "SaveFailed")
        return false, "save_failed", 0, 0
    end
    if updated ~= nil then
        adopt(player, updated)
        if profiles[player] then syncAttributes(player, profiles[player]) end
    end
    return true, status, credit, gift
end

-- Pay every pen's grown crystals (BD-1442: called by PenService by itself once a minute and on arrival). Returns ok, status, credit, gift
-- (gift = the one-time starter gift paid in this transaction, docs/266 s6.1 A; 0 almost always).
function ProfileRepository.collectPens(player: Player): (boolean, string, number, number)
    if Config.CrystalPensEnabled ~= true then return false, "disabled", 0, 0 end
    return penTransaction(player, true)
end

-- Open the pens (first time) and fill them with the best dinos; pays nothing. Writes only when something changes.
-- Slice 3 (docs/266 s6 / s6.1 B, LEAD 2026-12-11): buy the next pen spot with crystals, in ONE lease-checked transaction on the STORED profile:
-- the stored crystals must cover the stored next price, the price is taken and penSpots rises by one, then the pens refill with the best dinos
-- keeping the heap (PenRules.rebase). `spot` is the spot number the player saw (stored spots + 1): a double press, a replay or a second
-- server sees the moved count and buys nothing twice. Returns ok, status: "bought", "insufficient_crystals", "max_spots", "stale", or the
-- usual "disabled" / "profile_not_loaded" / "invalid_profile" / "lease_lost" / "save_failed".
function ProfileRepository.buyPenSpot(player: Player, spot: number): (boolean, string)
    if Config.CrystalPensEnabled ~= true then return false, "disabled" end
    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded" end
    if type(spot) ~= "number" or spot ~= spot then return false, "stale" end
    if not shared.admit(player, "penSpot") then return false, "rate_limited" end -- a player press: the routine write budget (docs/151 s3)
    local R = rules()
    local now = os.time()
    local status, leaseLost = "save_failed", false
    local ok, updated = retry("penSpot", function()
        return store:UpdateAsync(keyFor(player), function(profile)
            status, leaseLost = "save_failed", false
            if not isValidProfile(profile) then status = "invalid_profile" return nil end
            if not ownSession(profile) then leaseLost = true return nil end
            local spots = R.spots(profile.penSpots)
            local price = R.nextSpotPrice(spots, profile.penBalanceVersion == 2 and (Config :: any).ProgressionCurveV2Enabled == true)
            if price == nil then status = "max_spots" return nil end
            if spot ~= spots + 1 then status = "stale" return nil end
            local progress = shared.ProgressionRules.upgrade(profile)
            if type(progress.crystals) ~= "number" or progress.crystals < price then status = "insufficient_crystals" return nil end
            local before = penState(profile)
            progress.crystals -= price
            profile.penSpots = spots + 1
            local claimAt = if type(profile.penClaimAt) == "number" and profile.penClaimAt == profile.penClaimAt then profile.penClaimAt else now
            local after = penState(profile)
            if not R.sameIds(before.ids, after.best) and #after.best > 0 then
                local rebased = keepHeap(claimAt, now, before.rate, after.bestRate)
                if rebased ~= nil then claimAt = rebased profile.pens = table.clone(after.best) end
            end
            profile.penClaimAt = claimAt
            status = "bought"
            profile.revision += 1
            profile.session.expiresAt = now + Config.ProfileLeaseSeconds
            return profile
        end)
    end)
    if leaseLost then handleLeaseLost(player) return false, "lease_lost" end
    if status ~= "bought" then
        if not ok and status == "save_failed" then player:SetAttribute("ProfileState", "SaveFailed") end
        return false, status
    end
    if not ok then
        player:SetAttribute("ProfileState", "SaveFailed")
        return false, "save_failed"
    end
    if updated ~= nil then
        adopt(player, updated)
        if profiles[player] then syncAttributes(player, profiles[player]) end
    end
    return true, "bought"
end

-- BD-1431 (docs/266 s8 slice 2, LEAD 2026-12-13): the player puts a dino in the pen (inPen = true) or takes it out (false), in ONE lease-checked
-- transaction on the STORED profile. Put in: the id must be an owned dino ("not_owned"); it leaves penOut and joins penPicks; when every spot
-- is already a pick: "pen_full" (PenRules.PenFullText, never a silent swap). Take out: it leaves penPicks and joins penOut (newest last; over
-- MaxPenOut the OLDEST is dropped, never an error); the spot refills with the next best not taken out; the last dino may go (0 / min).
-- Both refill the pens with PenRules.fill keeping the grown heap (PenRules.rebase; a heap that cannot be kept, e.g. an emptied pen, is paid
-- to the crystal counter first in the same transaction, so nothing is lost or paid twice). A replay, a double press or a second server
-- reads the stored lists and changes nothing twice ("unchanged", no write). Returns ok, status: "applied", "unchanged", or false with
-- "not_owned", "pen_full", "bad_request", "rate_limited", "disabled", "profile_not_loaded", "invalid_profile", "lease_lost", "save_failed".
function ProfileRepository.setPenDino(player: Player, id: any, inPen: any): (boolean, string)
    if Config.CrystalPensEnabled ~= true then return false, "disabled" end
    if not ProfileRepository.isLoaded(player) then return false, "profile_not_loaded" end
    if type(id) ~= "string" or #id < 1 or #id > 120 or type(inPen) ~= "boolean" then return false, "bad_request" end
    if not shared.admit(player, "penPick") then return false, "rate_limited" end -- a player press: the routine write budget (docs/151 s3)
    local R = rules()
    local equipBest = id == R.EquipBestId
    if equipBest and not inPen then return false, "bad_request" end
    local now = os.time()
    local status, leaseLost = "save_failed", false
    local ok, updated = retry("penPick", function()
        return store:UpdateAsync(keyFor(player), function(profile)
            status, leaseLost = "save_failed", false
            if not isValidProfile(profile) then status = "invalid_profile" return nil end
            if not ownSession(profile) then leaseLost = true return nil end
            local before = penState(profile)
            if not equipBest and before.owned[id] == nil then status = "not_owned" return nil end
            local picks, out = R.keepOwned(before.picks, before.owned), R.keepOwned(before.out, before.owned)
            local picked, wasOut = table.find(picks, id), table.find(out, id)
            if equipBest then
                -- Atomic best: clear manual exclusions and picks so fill ranks the entire owned inventory.
                if #picks == 0 and #out == 0 and R.sameIds(before.ids, before.best) then status = "unchanged" return nil end
                picks, out = {}, {}
            elseif inPen then
                if picked then status = "unchanged" return nil end
                if #picks >= before.spots then status = "pen_full" return nil end
                if wasOut then table.remove(out, wasOut) end
                table.insert(picks, id)
            else
                if not picked and wasOut then status = "unchanged" return nil end
                if picked then table.remove(picks, picked) end
                table.insert(out, id)
                while #out > R.MaxPenOut do table.remove(out, 1) end -- LEAD 2026-12-13: the oldest drops out of the list (auto-fillable again)
            end
            profile.penPicks, profile.penOut = picks, out
            local after = penState(profile)
            local claimAt = if type(profile.penClaimAt) == "number" and profile.penClaimAt == profile.penClaimAt then profile.penClaimAt else now
            if not R.sameIds(before.ids, after.best) then
                local rebased = keepHeap(claimAt, now, before.rate, after.bestRate)
                if rebased == nil then
                    -- the heap cannot ride on the new pens: pay it now (exactly once: the clock moves in this same write), then the new pens
                    local paid, nextClaim = R.collect(claimAt, now, before.rate)
                    if paid > 0 then
                        local progress = shared.ProgressionRules.upgrade(profile)
                        progress.crystals = math.min(shared.ProgressionConfig.MaxCrystals, progress.crystals + paid)
                    end
                    rebased = keepHeap(nextClaim, now, before.rate, after.bestRate) or now
                end
                claimAt = rebased :: number
                profile.pens = table.clone(after.best)
            end
            profile.penClaimAt = claimAt
            status = "applied"
            profile.revision += 1
            profile.session.expiresAt = now + Config.ProfileLeaseSeconds
            return profile
        end)
    end)
    if leaseLost then handleLeaseLost(player) return false, "lease_lost" end
    if status ~= "applied" then
        if not ok and status == "save_failed" then player:SetAttribute("ProfileState", "SaveFailed") end
        return status == "unchanged", status
    end
    if not ok then
        player:SetAttribute("ProfileState", "SaveFailed")
        return false, "save_failed"
    end
    if updated ~= nil then
        adopt(player, updated)
        if profiles[player] then syncAttributes(player, profiles[player]) end
    end
    return true, "applied"
end

-- BD-1431 (docs/266 s8 slice 2): what My Dinos shows per dino, from the cached profile (no store request): inPen[id] = true for a dino in the
-- stored pens, income[id] = its PenRules.income per minute. nil while off or not loaded.
function ProfileRepository.penRows(player: Player): any?
    if Config.CrystalPensEnabled ~= true then return nil end
    if not ProfileRepository.isLoaded(player) then return nil end
    local profile = profiles[player]
    if not profile then return nil end
    local R = rules()
    local s = penState(profile)
    local inPen, income = {}, {}
    for _, penId in s.ids do if s.owned[penId] ~= nil then inPen[penId] = true end end
    for dinoId, d in s.owned do income[dinoId] = R.income(d) end
    return {inPen = inPen, income = income}
end

-- Returns ok, status, gift (the one-time starter gift paid in this transaction, docs/266 s6.1 A).
function ProfileRepository.refreshPens(player: Player): (boolean, string, number)
    if Config.CrystalPensEnabled ~= true then return false, "disabled", 0 end
    local ok, status, _, gift = penTransaction(player, false)
    return ok, status, gift
end

-- True when the stored pens are not the best dinos any more (a refresh would change them). Cached profile only, no store request.
function ProfileRepository.pensStale(player: Player): boolean
    if Config.CrystalPensEnabled ~= true then return false end
    local profile = profiles[player]
    if not profile or not ProfileRepository.isLoaded(player) then return false end
    if type(profile.penClaimAt) ~= "number" then return true end
    if profile.penStarterPaid ~= true and #penState(profile).best > 0 then return true end -- docs/266 s6.1 A: the first dino brings the gift
    local s = penState(profile)
    return (#s.best > 0 or profile.penPicks ~= nil or profile.penOut ~= nil) and not rules().sameIds(s.ids, s.best) -- BD-1431: as penTransaction
end
end
