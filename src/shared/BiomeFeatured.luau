--!strict
-- BD-1316 (docs/250 S3; owner 2026-11-23: "featured dinos get a boost, every dino stays hatchable"): the featured dinos of the biome on the island now
-- hatch about twice as often. Pure data and pure functions, no Instances, no world reads: RewardMath (server: the species roll), HatchSequence (client: the
-- "Featured in <Biome>" ribbon) and tools/verify_biome_featured.py read it. The lists are BiomeRotation.Featured (one place, S1 data).
-- Live only while BiomeRotation is on (WorldV3Enabled + BiomeRotationEnabled), BiomeIdentityEnabled (the identity base every biome rule needs, the same
-- gate as BiomeRules.ruleLive) AND Config.BiomeFeaturedEnabled; off = the species roll is exactly what it was.
-- The boost is a WEIGHT multiplier on the existing rarity-weighted table: nobody is ever at 0 (every dino stays hatchable in every biome), and no
-- weight moves up a rarity tier (a x2 on a 0.003 weight is still 0.006), so the tier order of magnitude stays. x2 is PROVISIONAL (LEAD) until a playtest.
-- No profile or save change: the roll still stores the same speciesId in the egg; no Robux, no paid line.
local BiomeRotation = require(script.Parent.BiomeRotation)
local BiomeRules = require(script.Parent.BiomeRules)

local BiomeFeatured = {}

BiomeFeatured.Multiplier = 2 -- PROVISIONAL: the share of the weight a featured dino gets on top (x2)
BiomeFeatured.MaxMultiplier = 3 -- the verifier's ceiling: a boost above this would break the rarity order of magnitude

-- Live gate: the same as a biome play rule (BiomeRules.enabled) plus this slice's own flag.
function BiomeFeatured.enabled(config: any): boolean
    return BiomeRules.enabled(config) and config.BiomeFeaturedEnabled == true
end

-- True when `speciesId` is on the featured list of `biome`.
function BiomeFeatured.isFeatured(biome: any, speciesId: any): boolean
    if type(biome) ~= "string" or type(speciesId) ~= "string" then return false end
    local list = BiomeRotation.Featured[biome]
    if list == nil then return false end
    for _, id in list do
        if id == speciesId then return true end
    end
    return false
end

-- The weight multiplier of one species in one biome: Multiplier for a featured dino, 1 for everybody else (an unknown biome too). Never 0.
function BiomeFeatured.multiplier(biome: any, speciesId: any): number
    return if BiomeFeatured.isFeatured(biome, speciesId) then BiomeFeatured.Multiplier else 1
end

-- A new table of {speciesId, weight} rows with the featured weights multiplied. Other row fields are copied; the input is not changed.
function BiomeFeatured.apply(rows: {any}, biome: any): {any}
    local out = {}
    for _, row in rows do
        local copy = table.clone(row)
        copy.weight = row.weight * BiomeFeatured.multiplier(biome, row.speciesId)
        table.insert(out, copy)
    end
    return out
end

-- The odds (each weight over the total) of a row list, keyed by species id.
function BiomeFeatured.odds(rows: {any}): {[string]: number}
    local total = 0
    for _, row in rows do total += row.weight end
    local out = {}
    for _, row in rows do out[row.speciesId] = if total > 0 then row.weight / total else 0 end
    return out
end

-- The words on the hatch ribbon ("FEATURED IN JUNGLE"), or nil when the flags are off or the species is not featured now. Short name, kid text.
function BiomeFeatured.badgeText(config: any, biome: any, speciesId: any): string?
    if not BiomeFeatured.enabled(config) or not BiomeFeatured.isFeatured(biome, speciesId) then return nil end
    local short = BiomeRules.Short[biome :: string]
    if short == nil then return nil end
    return "FEATURED IN " .. string.upper(short)
end

return BiomeFeatured
