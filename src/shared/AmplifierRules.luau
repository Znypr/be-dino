--!strict
-- BD-1535 (owner 2026-12-14, "REAL bonuses"; Config.AmplifiersEnabled, off by default): the PURE rules of the amplifiers. An amplifier is an
-- owned part of a shop bundle (Fire / Electric pack: Effect = +growth, Trail = +speed, Footsteps = +food). No Roblox APIs and no requires: the
-- bundle catalog (Shared/ShopV2Rules.Bundles) is PASSED IN by the caller, so tools/verify_amplifiers.py runs this same file in the pinned Luau
-- runner and drives every branch. Glue: server/ProfileAmplifiers (the stored field, the Studio-only grant), server/AmplifierService (the factors
-- ProgressionService multiplies in, once a second, from the cached profile), client/AmplifierRows (the HUD rows).
--
-- Stored (ADDITIVE, lazy; nil = no amplifiers): profile.amplifiers = a sorted list of "<bundleId>:<partId>" strings, at most MaxStored. A stored
-- value of another shape, an unknown bundle / part, a repeat or a part without a perk is dropped when read; it never makes a profile invalid.
-- Every number is PROVISIONAL (owner 2026-12-13 shop test v2: +10 growth, +15 speed, +20 food); the percents themselves live in ShopV2Rules.
local M = {}

M.Kinds = {"growth", "speed", "food"}
M.KindWords = {growth = "Growth", speed = "Speed", food = "Food"}
-- The most any one kind may add, in percent: the two bundles together (PROVISIONAL). A catalog change can never lift a bonus past this.
M.CapPercent = {growth = 20, speed = 30, food = 40}
M.MaxStored = 16 -- the storage ceiling: two bundles x five parts today
M.MaxKeyLength = 40

-- The stored key of one part.
function M.key(bundleId: string, partId: string): string
    return bundleId .. ":" .. partId
end

-- The perk of a stored key in the catalog: {kind, percent} or nil (unknown bundle / part, or a look-only part).
local function perkOf(key: string, bundles: {any}): {kind: string, percent: number}?
    local bundleId, partId = string.match(key, "^([%w_]+):([%w_]+)$")
    if bundleId == nil then return nil end
    for _, b in bundles do
        if b.id == bundleId then
            for _, p in b.parts do
                if p.id == partId and type(p.perk) == "table" and type(p.perk.percent) == "number" and p.perk.percent == p.perk.percent
                    and p.perk.percent > 0 and M.CapPercent[p.perk.kind] ~= nil then
                    return {kind = p.perk.kind, percent = p.perk.percent}
                end
            end
        end
    end
    return nil
end
M.perkOf = perkOf

-- Is this key a real part of a bundle (a perk or a look-only part)?
local function knownPart(key: string, bundles: {any}): boolean
    local bundleId, partId = string.match(key, "^([%w_]+):([%w_]+)$")
    if bundleId == nil then return false end
    for _, b in bundles do
        if b.id == bundleId then
            for _, p in b.parts do if p.id == partId then return true end end
        end
    end
    return false
end

-- The stored value, cleaned: only known parts, no repeats, sorted, at most MaxStored. nil / any other shape = none.
function M.clean(value: any, bundles: {any}): {string}
    local out, seen = {}, {}
    if type(value) ~= "table" then return out end
    for _, key in value do
        if type(key) == "string" and #key <= M.MaxKeyLength and not seen[key] and #out < M.MaxStored and knownPart(key, bundles) then
            seen[key] = true
            table.insert(out, key)
        end
    end
    table.sort(out)
    return out
end

-- Every part key of one bundle (what owning the pack gives), or {} for an unknown bundle id.
function M.packKeys(bundleId: any, bundles: {any}): {string}
    local out = {}
    if type(bundleId) ~= "string" then return out end
    for _, b in bundles do
        if b.id == bundleId then
            for _, p in b.parts do table.insert(out, M.key(b.id, p.id)) end
        end
    end
    return out
end

-- The stored list plus new keys, cleaned. Returns the new list and whether it changed.
function M.merge(value: any, add: {string}, bundles: {any}): ({string}, boolean)
    local before = M.clean(value, bundles)
    local joined = table.clone(before)
    for _, key in add do table.insert(joined, key) end
    local after = M.clean(joined, bundles)
    local changed = #after ~= #before
    if not changed then for i = 1, #after do if after[i] ~= before[i] then changed = true break end end end
    return after, changed
end

-- The percent each kind adds: the sum of the owned parts' perks, never past CapPercent.
function M.totals(value: any, bundles: {any}): {growth: number, speed: number, food: number}
    local sums = {growth = 0, speed = 0, food = 0}
    for _, key in M.clean(value, bundles) do
        local perk = perkOf(key, bundles)
        if perk then sums[perk.kind] += perk.percent end
    end
    for _, kind in M.Kinds do sums[kind] = math.min(sums[kind], M.CapPercent[kind]) end
    return sums
end

-- The multiplier of one percent (1.10 for 10), clamped to 1 .. 1 + cap, so a bad number never lowers or runs away.
function M.factor(kind: string, percent: any): number
    local cap = M.CapPercent[kind]
    if cap == nil or type(percent) ~= "number" or percent ~= percent then return 1 end
    return 1 + math.clamp(percent, 0, cap) / 100
end

-- The three multipliers (growth, speed, food) for a stored value.
function M.factors(value: any, bundles: {any}): (number, number, number)
    local t = M.totals(value, bundles)
    return M.factor("growth", t.growth), M.factor("speed", t.speed), M.factor("food", t.food)
end

-- The HUD rows: one per kind that adds something, as {kind, percent, text}: "+10% Growth".
function M.rows(totals: any): {{kind: string, percent: number, text: string}}
    local out = {}
    if type(totals) ~= "table" then return out end
    for _, kind in M.Kinds do
        local p = totals[kind]
        if type(p) == "number" and p == p and p > 0 then
            local percent = math.min(math.floor(p), M.CapPercent[kind])
            table.insert(out, {kind = kind, percent = percent, text = string.format("+%d%% %s", percent, M.KindWords[kind])})
        end
    end
    return out
end

-- The private state names (Shared/PrivateStateCore) the server publishes to the owner for the rows (whole percents; missing = 0).
M.AttributeNames = {growth = "AmpGrowthPct", speed = "AmpSpeedPct", food = "AmpFoodPct"}

-- The Studio-only grant gate (owner 2026-12-14: packs cannot be bought; owning one in a test is a Studio test setup). EVERY part must hold:
-- Studio, an unpublished place (GameId 0), the local in-memory profile (StudioLocalProfilesEnabled) and the Studio test wallet.
function M.grantAllowed(isStudio: any, gameId: any, localProfiles: any, testWallet: any): boolean
    return isStudio == true and gameId == 0 and localProfiles == true and testWallet == true
end

return M
