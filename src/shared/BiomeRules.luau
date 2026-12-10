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

-- BD-1346 part 1 (docs/253 s3, owner 2026-12-03): the desert oasis drink. Walking into the oasis while the desert is the biome gives
-- +15 % run speed for 30 s, then a 60 s rest before it works again. Every number is PROVISIONAL (LEAD) until a Studio and phone check.
--   boost = the extra share of run speed (multiplies on top of the normal speed path), seconds = how long it lasts, rest = the wait after it
--   ends, edge = studs outside the water edge that still count as in the water (wading at the rim), height = studs above the water surface
--   within which a dino counts as in the water (a dino high on a ledge or in a jump over the oasis does not drink).
BiomeRules.Oasis = {boost = .15, seconds = 30, rest = 60, edge = 1, height = 4, reach = 60}
-- reach (lead Studio pass 2026-12-03): most of the lagoon basin is sand today (the arch stands in it; follow-up row), only a small
-- terrain-water pond is left beside the disc. The service counts a dino as drinking when it is IN terrain water (swimming or water at its
-- feet) within reach studs of the lagoon centre (WorldV3.Pools[1]: rx 48, rz 36, plus a margin), so the sea beach 70+ studs away never counts.
-- The biome the drink belongs to.
BiomeRules.OasisBiome = "desert"
-- The kid text of the cue (short, no numbers: docs/253 s5).
BiomeRules.OasisCue = {title = "Cool!", body = "Run fast!"}

-- Per-player drink state: boostUntil = 0 while no boost runs, else the clock time it ends; restUntil = the clock time a new drink works again.
export type OasisState = {boostUntil: number, restUntil: number}

function BiomeRules.oasisNew(): OasisState
    return {boostUntil = 0, restUntil = 0}
end

-- True when a point is in the water ellipse: centre (cx, cz), half sizes (hx along x, hz along z; the disc as BiomeService draws it), the
-- water surface at waterY. x, y, z = the dino's root. Inside the edge margin and not more than Oasis.height above the surface.
function BiomeRules.inOasis(cx: number, cz: number, hx: number, hz: number, waterY: number, x: number, y: number, z: number): boolean
    if hx ~= hx or hz ~= hz or x ~= x or y ~= y or z ~= z or hx <= 0 or hz <= 0 then return false end
    local dx, dz = (x - cx) / (hx + BiomeRules.Oasis.edge), (z - cz) / (hz + BiomeRules.Oasis.edge)
    return dx * dx + dz * dz < 1 and y - waterY <= BiomeRules.Oasis.height
end

-- True when a dino in terrain water (wet) is within Oasis.reach studs (horizontal) of the lagoon centre (cx, cz). A dry dino never counts.
function BiomeRules.nearOasis(cx: number, cz: number, x: number, z: number, wet: boolean): boolean
    if not wet or cx ~= cx or cz ~= cz or x ~= x or z ~= z then return false end
    local dx, dz = x - cx, z - cz
    return dx * dx + dz * dz <= BiomeRules.Oasis.reach * BiomeRules.Oasis.reach
end

-- True while a boost runs.
function BiomeRules.oasisBoosting(s: OasisState, now: number): boolean
    return s.boostUntil > 0 and now < s.boostUntil
end

-- The speed multiplier the drink adds: 1 + boost while boosting, else exactly 1.
function BiomeRules.oasisSpeedX(s: OasisState, now: number): number
    return if BiomeRules.oasisBoosting(s, now) then 1 + BiomeRules.Oasis.boost else 1
end

-- One step of the drink for one dino: biome = the current biome id, inWater = BiomeRules.inOasis answer, now = a steady clock in seconds.
-- Returns "start" when a boost begins, "end" when one stops (time up, or the biome changed), else nil. A boost never restarts while it runs
-- or during the rest; a boost cut short by a biome change still gets the full rest after it.
function BiomeRules.oasisStep(s: OasisState, biome: string, inWater: boolean, now: number): string?
    if s.boostUntil > 0 then
        if biome ~= BiomeRules.OasisBiome then
            s.boostUntil, s.restUntil = 0, now + BiomeRules.Oasis.rest
            return "end"
        elseif now >= s.boostUntil then
            s.boostUntil = 0
            return "end"
        end
        return nil
    end
    if biome == BiomeRules.OasisBiome and inWater and now >= s.restUntil then
        s.boostUntil = now + BiomeRules.Oasis.seconds
        s.restUntil = s.boostUntil + BiomeRules.Oasis.rest
        return "start"
    end
    return nil
end

-- A dino that dies or leaves the island loses a running boost (the rest keeps counting).
function BiomeRules.oasisCancel(s: OasisState, now: number)
    if s.boostUntil > 0 then
        s.boostUntil, s.restUntil = 0, now + BiomeRules.Oasis.rest
    end
end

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

-- BD-1317 landmark variants, slice 1 (docs/253 Landmark lines, docs/255 finding 1): the lagoon arch and the giant tree are recoloured per biome.
-- Existing Blender meshes only: no new parts, no new art. Read by client/BiomeLandmarks. A biome with no row for a landmark leaves it exactly as built
-- (the meadow has no rows at all = today's look). A row is:
--   flat = true : the texture is switched off and the mesh takes one flat colour and a material (the only way to lose the green top of the arch;
--                 a tint multiplier can only darken a texture). false = the texture stays and colour multiplies it (a tint).
--   color = {r,g,b} 0..245 (soft-colour rule), material = an Enum.Material name from BiomeRules.LandmarkMaterials, or "" = the mesh's own.
--   texture (optional, BD-1390) = an rbxassetid TextureID baked in Blender on the SAME mesh and UVs (a biome variant of the landmark); it replaces
--                 the built texture (flat must be false). colour still glides but a MeshPart's Color does not tint its TextureID.
-- Keys are the landmark mesh names in Workspace.BeDinoArena.Landmarks (WorldGeneratedMeshes.Landmarks).
export type LandmarkLook = {flat: boolean, color: {number}, material: string, texture: string?}
BiomeRules.LandmarkKeys = {arch = "landmark_v3_lagoon_arch", tree = "landmark_v3_giant_tree"}
BiomeRules.LandmarkMaterials = {[""] = true, Ice = true, Sandstone = true, Basalt = true, Slate = true}
BiomeRules.Landmarks = {
    meadow = {},
    -- frozen arch: pale icy blue stone (the one flat colour carries the snow-white top too); the tree is a paler, bluer canopy (a tint can only darken)
    tundra = {
        landmark_v3_lagoon_arch = {flat = true, color = {200, 226, 244}, material = "Ice"},
        landmark_v3_giant_tree = {flat = false, color = {208, 226, 244}, material = ""},
    },
    -- red sandstone arch, sandy and green-free (docs/253 desert card)
    desert = {
        landmark_v3_lagoon_arch = {flat = true, color = {198, 122, 88}, material = "Sandstone"},
    },
    -- mossy green stone, flat (lead Studio pass 2026-12-03: the texture tint 160,205,170 looked the same as the meadow arch)
    jungle = {
        landmark_v3_lagoon_arch = {flat = true, color = {84, 112, 108}, material = "Slate"},
    },
    -- the tree is an ashier, greyer canopy. BD-1390 (owner volcano picture 2026-12-10 "doesn't look like one game"): the flat basalt 58,52,54
    -- read as one smooth purple-black blob under the red sky, and a tint cannot help (a MeshPart's Color does not tint its TextureID). The
    -- arch now wears the Blender volcano variant texture (model 110169860316149: warm dark basalt, dark cooled cracks, ash crust instead of
    -- moss, no glow or lava; same mesh and UVs). colour = how it reads, for the glide.
    volcano = {
        landmark_v3_lagoon_arch = {flat = false, color = {96, 70, 62}, material = "", texture = "rbxassetid://110207433467140"},
        landmark_v3_giant_tree = {flat = false, color = {172, 162, 156}, material = ""},
    },
}

-- BD-1345 (docs/253 Jungle, rank 3): the jungle fruit shake numbers. Read by Shared/FruitShakeRules (the pure rules), server/FruitShakeService and
-- FoodService.shakeDown. All PROVISIONAL (LEAD) until a Studio and phone check. Fruits are MOVED from the food map, never added.
--   fruits = how many pickups drop per bump, rest = seconds that tree rests after a bump, radius = studs from the trunk (plus half the dino's
--   VisualScale) that count as a bump, height = studs above or below the trunk foot, drop = the ring the fruits land on round the trunk,
--   zone = studs round the tree the fruits are taken from (that food zone), back = seconds a dropped fruit nobody ate waits before it goes
--   home, sizes = the canopy tree sizes that shake (the small satellites do not), kinds = what may drop (fruit first, then berries; never
--   egg, amber or the special food).
BiomeRules.FruitShake = {biome = "jungle", fruits = 3, rest = 30, radius = 5.5, height = 7, drop = 5.5, zone = 45, back = 90,
    sizes = {m = true, l = true}, kinds = {"fruit", "berry"}}

function BiomeRules.landmarksEnabled(config: any): boolean
    return BiomeRotation.enabled(config) and config ~= nil and config.BiomeLandmarksEnabled == true
end

-- A landmark's look between two biomes at blend s (0 = from, 1 = to). original = true means "leave the mesh exactly as built" (both ends
-- without a row, or the end that has no row once the blend has arrived there). Colours glide; flat and material switch at the middle of the
-- blend, inside the storm, like the water material. A side without a row is a white tint (no change) while the other side's colour glides in.
export type LandmarkBlend = {original: boolean, flat: boolean, color: {number}, material: string, texture: string?}
local WHITE = {255, 255, 255}
function BiomeRules.landmarkBlend(from: string, to: string, s: number, key: string): LandmarkBlend
    local a = (BiomeRules.Landmarks[from] or {})[key]
    local b = (BiomeRules.Landmarks[to] or {})[key]
    s = if s == s then math.clamp(s, 0, 1) else 1
    if (a == nil and b == nil) or (a == nil and s <= 0) or (b == nil and s >= 1) then
        return {original = true, flat = false, color = WHITE, material = ""}
    end
    local ac, bc = if a then a.color else WHITE, if b then b.color else WHITE
    local pick = if s < .5 then a else b
    return {original = false, flat = if pick then pick.flat else false,
        color = {lerp(ac[1], bc[1], s), lerp(ac[2], bc[2], s), lerp(ac[3], bc[3], s)}, material = if pick then pick.material else "",
        texture = if pick then pick.texture else nil}
end

-- The landmark's look at biome-clock time t.
function BiomeRules.landmarkAt(t: number, key: string): LandmarkBlend
    local from, to, s = BiomeRotation.mix(t)
    return BiomeRules.landmarkBlend(from, to, s, key)
end

return BiomeRules
