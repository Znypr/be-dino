--!strict
-- BD-1342 (docs/253 base slice, BD-1327 identity cards): the per-biome rule data. Pure data and pure functions, no Instances:
-- BiomeService (server: the lagoon disc per biome), WeatherVisuals (client: the title card line) and tools/verify_biome_identity.py read it.
-- Active only while BiomeRotation is on (WorldV3Enabled + BiomeRotationEnabled) AND Config.BiomeIdentityEnabled; off = nothing changes.
-- Every number is PROVISIONAL (LEAD, docs/253) until a Studio and phone check.
--
-- Base slice only: the water rule per biome (lagoon level, size, material, tint) and the kid title lines. The play rules (frozen lake
-- floor BD-1343, steam vents BD-1344, fruit shake BD-1345, oasis drink BD-1346) are named here but not built; their title line shows
-- only once their own flag is on (ruleLive), so a kid is never told about a rule that is not there yet.
-- Egg pace (docs/119, docs/253 s2 rule 2): no biome adds food. foodShift is the share of the calm food per minute a biome moves; it must
-- stay inside FoodPace and is 0 for every biome in this slice (no extra food, no second food layer).
local BiomeRotation = require(script.Parent.BiomeRotation)

local BiomeRules = {}

BiomeRules.FoodPace = {min = -.05, max = .10} -- docs/253 s2 rule 2: each biome within -5 % .. +10 % of the calm food per minute

-- The water of the lagoon (WorldV3.Pools[1]) per biome, relative to the disc as Arena built it (meadow = as built).
--   rise = studs added to the water level, scale = the disc's radius factor (rx and rz), material = an Enum.Material name,
--   color = {r,g,b} 0..245 (soft-colour rule), transparency 0..1. The disc never collides in this slice (the ice floor is BD-1343).
--   sea / seaClear = Terrain.WaterColor and WaterTransparency (terrain water: the sea AND the visible lagoon surface, which covers the disc;
--   Studio 2026-12-03: the disc colour alone barely showed). meadow = IslandTerrain's built water (64,182,214 / .35) exactly.
export type Water = {rise: number, scale: number, material: string, color: {number}, transparency: number, sea: {number}, seaClear: number}
BiomeRules.Water = {
    meadow = {rise = 0, scale = 1, material = "Glass", color = {78, 132, 122}, transparency = .2, sea = {64, 182, 214}, seaClear = .35}, -- the lagoon at its normal level
    jungle = {rise = 1, scale = 1, material = "Glass", color = {60, 140, 112}, transparency = .22, sea = {44, 160, 140}, seaClear = .4}, -- about 1 stud higher (lush green water)
    desert = {rise = -.3, scale = .55, material = "Glass", color = {72, 176, 182}, transparency = .18, sea = {60, 196, 204}, seaClear = .3}, -- a small oasis: lower, smaller disc, bright oasis blue
    tundra = {rise = 0, scale = 1, material = "Ice", color = {196, 226, 240}, transparency = .05, sea = {120, 176, 212}, seaClear = .3}, -- frozen solid (look only until BD-1343), cold steel-blue sea
    -- volcano: a milky aqua hot spring against the red ground (Studio 2026-12-03: the old 128,176,150 disc read as a pale blue puddle)
    volcano = {rise = 0, scale = 1, material = "Glass", color = {104, 204, 192}, transparency = .1, sea = {104, 204, 192}, seaClear = .3},
}
-- The materials a water rule may use (verify_biome_identity checks every rule against this list).
BiomeRules.Materials = {Glass = true, Ice = true}

-- One play rule per biome (docs/253 s3). flag = the Config flag of the slice that builds it (none of them exist yet: nil reads as off).
-- hint = the title line once that rule is live; base = the line until then (the water change this slice does build).
export type Rule = {rule: string?, row: string?, flag: string?, hint: string, base: string, foodShift: number}
BiomeRules.Rules = {
    meadow = {rule = nil, row = nil, flag = nil, hint = "Easy eating.", base = "Easy eating.", foodShift = 0},
    jungle = {rule = "fruit_shake", row = "BD-1345", flag = "BiomeFruitShakeEnabled", hint = "Bump big trees for fruit.", base = "Warm rain and a full lake.", foodShift = 0},
    desert = {rule = "oasis_drink", row = "BD-1346", flag = "BiomeOasisDrinkEnabled", hint = "Drink at the oasis to run fast.", base = "The lake is a small oasis.", foodShift = 0},
    tundra = {rule = "frozen_lake", row = "BD-1343", flag = "BiomeFrozenLakeEnabled", hint = "The lake is ice. Slide!", base = "The lake is frozen.", foodShift = 0},
    volcano = {rule = "steam_vents", row = "BD-1344", flag = "BiomeSteamVentsEnabled", hint = "Steam vents pop treats.", base = "The lake is a hot spring.", foodShift = 0},
}
-- The short name on the title line ("Jungle! ..."): docs/253 s3 title lines.
BiomeRules.Short = {meadow = "Sunny Meadow", jungle = "Jungle", desert = "Desert", tundra = "Tundra", volcano = "Volcano"}

function BiomeRules.enabled(config: any): boolean
    return BiomeRotation.enabled(config) and config.BiomeIdentityEnabled == true
end

-- True when the biome's play rule is built and switched on (its own slice flag), with the identity base on too.
function BiomeRules.ruleLive(id: string, config: any): boolean
    local r = BiomeRules.Rules[id]
    return r ~= nil and r.flag ~= nil and BiomeRules.enabled(config) and config[r.flag] == true
end

-- The line under the biome name on the title card: the rule's hint once it is live, else the base line.
function BiomeRules.hint(id: string, config: any): string
    local r = BiomeRules.Rules[id] or BiomeRules.Rules.meadow
    return if BiomeRules.ruleLive(id, config) then r.hint else r.base
end

-- The full title line ("Jungle! Bump big trees for fruit."), docs/253 s3.
function BiomeRules.titleLine(id: string, config: any): string
    return (BiomeRules.Short[id] or BiomeRules.Short.meadow) .. "! " .. BiomeRules.hint(id, config)
end

-- True when a food shift keeps the egg pace (docs/119).
function BiomeRules.paceOk(shift: number): boolean
    return shift == shift and shift >= BiomeRules.FoodPace.min and shift <= BiomeRules.FoodPace.max
end

local function lerp(a: number, b: number, s: number): number return a + (b - a) * s end

-- The water between two biomes at blend s (0 = from, 1 = to; BiomeRotation.mix). Level, size, colour and transparency glide;
-- the material switches at the middle of the blend, inside the storm.
function BiomeRules.waterBlend(from: string, to: string, s: number): Water
    local a, b = BiomeRules.Water[from] or BiomeRules.Water.meadow, BiomeRules.Water[to] or BiomeRules.Water.meadow
    s = if s == s then math.clamp(s, 0, 1) else 1
    return {rise = lerp(a.rise, b.rise, s), scale = lerp(a.scale, b.scale, s), material = if s < .5 then a.material else b.material,
        color = {lerp(a.color[1], b.color[1], s), lerp(a.color[2], b.color[2], s), lerp(a.color[3], b.color[3], s)},
        transparency = lerp(a.transparency, b.transparency, s),
        sea = {lerp(a.sea[1], b.sea[1], s), lerp(a.sea[2], b.sea[2], s), lerp(a.sea[3], b.sea[3], s)},
        seaClear = lerp(a.seaClear, b.seaClear, s)}
end

-- The water at biome-clock time t.
function BiomeRules.waterAt(t: number): Water
    local from, to, s = BiomeRotation.mix(t)
    return BiomeRules.waterBlend(from, to, s)
end

-- The lagoon disc for a pool ({level, rx, rz}) under water w: the water surface y and the disc's diameters (x across, z across).
function BiomeRules.disc(pool: {level: number, rx: number, rz: number}, w: Water): (number, number, number)
    return pool.level + w.rise, pool.rx * 2 * w.scale, pool.rz * 2 * w.scale
end

return BiomeRules
