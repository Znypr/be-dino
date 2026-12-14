--!strict
-- BD-049 deterministic biome placement grammar, world v2 (PROVISIONAL tuning). Pure math: no Instances, so server
-- colliders and offline tests derive the same layout from one seed. Only used when Config.WorldArtMode == "BiomeKit";
-- the default "Legacy" keeps the old look.
-- v2: the island is 1.6x wider (IslandLayout.Scale); sub-biomes (BiomeMap) pick which kit ids grow where, with
-- six layers: tree, colossal (BD-473: the old "giant" layer renamed; the same meshes at 80-140 studs so late-game dinos still feel
-- small), fallen log (a dead tree on its side), rock, shrub (understory) and groundcover (clustered tufts and flower meadows, never a grid).
-- v3 (BD-473, docs/139 s5-s6 scope cut): a real Small band of 4-12 studs (shrubs sized by target height), about 25 percent clearings
-- (no trees, colossal trees or logs; kept off the routes and the spawn keep-out) and no 42-80 stud placement gap.
local BiomePlacement = {}
BiomePlacement.Version = 3
-- BD-395 PropGround (bottom-on-terrain rule) lives in this file so every offline tool that wraps BiomePlacement gets it.
-- where a world prop's BOTTOM sits on the terrain. Pure math (no Instances): BiomePlacement uses it for the analytic
-- layout height, Arena uses the same rule with Terrain raycast samples, and tools/verify_world_art.py checks both.
-- Every generated prop mesh (Arena.generatedProp) has its pivot at the BOTTOM CENTRE of the mesh bounding box (the clone is
-- CFrame(0, Size.Y / 2, 0)), so a prop rests on the ground when its pivot y = the highest terrain point under the trunk
-- footprint + Clearance. The old rule used the LOWEST footprint point minus 3% of the prop height, which buried the uphill
-- side of trees and the base of the old giants (scale 2.4x-4x, so up to ~2.3 studs) in the slope.
local PropGround = {}
PropGround.Clearance = 0.2 -- studs the bottom sits above the highest terrain sample under the trunk
-- Layers that must never be buried (the rest embed on purpose: rocks sink a little, logs lie on the ground).
PropGround.Raised = {tree = true, colossal = true, shrub = true, groundcover = true}
-- Bottom offset of the pivot from the mesh bounding-box bottom, per prop kind (studs, before scale). 0 = pivot is the bottom.
-- Rocks embed by a fraction of their height instead (BiomePlacement sink .12).
PropGround.BottomOffset = {tree = 0, shrub = 0, groundcover = 0, rock = 0, landmark = 0}
PropGround.RockSink = 0.12
-- BD-416/417 (raycast placement, Arena): per-kind sampling policy. ONE footprint rule is shared with tools/qa/ground_probe so the gate
-- grades what the placement used. Rationale per kind:
--   plants (tree, colossal, shrub, groundcover): the HIGHEST of the 5 rays at the stem footprint, minus RootSink, so the roots meet the
--     ground on the uphill side and nothing floats (a plant buried 0.15 stud is invisible; a floating one is not).
--   rocks, spires, ledges, landmarks: the LOWEST of the 5 rays at the WHOLE base (footprint 30% of the mesh, max 6 studs), minus the
--     RockSink embed for rocks, so a tall pillar never hangs on its downhill side; the embed hides the uphill side.
--   tall props (spires, ledges) are not placed on slopes steeper than TallMaxSlope degrees (BiomePlacement rock choice).
PropGround.RootSink = 0.15
PropGround.TallMaxSlope = 25
PropGround.Policy = {plant = "highest", rock = "lowest", landmark = "lowest"}
PropGround.MaxRaycastCorrection = 6

-- Layer used for the raycast rule: a colossal prop that is a rock follows the rock policy (none are placed since v3; kept for old data).
function PropGround.rayLayer(layer: string, kind: string?): string
    if kind == "rock" and layer == "colossal" then return "rock" end
    return layer
end

-- Footprint radius of the 5 sample rays from the REAL mesh size (studs, already scaled), the same rule the probe uses.
function PropGround.footprintRadius(layer: string, sizeX: number, sizeZ: number): number
    local m = math.max(sizeX, sizeZ)
    if layer == "rock" or layer == "landmark" then return math.min(6, .3 * m) end
    return math.min(1, .04 * m)
end

-- Pivot y from RAY heights (Terrain raycast): plants highest - RootSink, rocks lowest - embed, landmarks lowest.
function PropGround.restYRay(layer: string, heights: {number}, height: number, scale: number): number
    local hi, lo = -math.huge, math.huge
    for _, h in heights do hi, lo = math.max(hi, h), math.min(lo, h) end
    if layer == "rock" then return lo - PropGround.RockSink * height * scale end
    if layer == "landmark" then return lo end
    return hi - PropGround.RootSink
end -- studs; a raycast answer further than this from the layout height is ignored

-- Radius (studs) of the trunk footprint to sample: the first collider box of the kit id (the trunk), else a fraction of the prop.
function PropGround.trunkRadius(data: any, scale: number, fallback: number): number
    local c = if type(data) == "table" and type(data.colliders) == "table" then data.colliders[1] else nil
    if c then return math.max(c[4], c[6]) * .5 * scale end
    return math.max(fallback, 0)
end

-- The five sample points (centre + 4 around the trunk) as {x, z} pairs.
function PropGround.samplePoints(x: number, z: number, r: number): {{number}}
    return {{x, z}, {x + r, z}, {x - r, z}, {x, z + r}, {x, z - r}}
end

-- Pivot y of a prop whose bottom must rest on the terrain. heights = terrain heights at the sample points.
-- raised layers: highest sample + Clearance. Others (rock, log, landmark) are handled by their own rules; this returns the
-- highest sample minus the embed depth (rockSink * height) for rocks.
function PropGround.restY(layer: string, heights: {number}, height: number, scale: number): number
    local hi, lo = -math.huge, math.huge
    for _, h in heights do hi, lo = math.max(hi, h), math.min(lo, h) end
    if PropGround.Raised[layer] then return hi + PropGround.Clearance end
    if layer == "rock" then return lo - PropGround.RockSink * height * scale end
    return lo
end

-- true when the prop's bottom is below the highest terrain sample under the trunk by more than `tolerance` studs.
function PropGround.submerged(bottomY: number, heights: {number}, tolerance: number): boolean
    local hi = -math.huge
    for _, h in heights do hi = math.max(hi, h) end
    return bottomY < hi - tolerance
end

-- Combine a raycast answer with the layout height: use the ray result when it exists and is within MaxRaycastCorrection of the
-- layout y, else keep the layout y (a wrong ray must never throw a prop into the sky or the ground).
function PropGround.corrected(layoutY: number, hits: {number?}, layer: string, height: number, scale: number): number
    local found: {number} = {}
    for _, h in hits do if h ~= nil and h == h then table.insert(found, h) end end
    if #found < 3 then return layoutY end -- not enough rays hit the terrain
    local y = PropGround.restYRay(layer, found, height, scale)
    if math.abs(y - layoutY) > PropGround.MaxRaycastCorrection then return layoutY end
    return y
end

BiomePlacement.Ground = PropGround

local S = 1.6 -- IslandLayout.Scale; verify_world_art asserts they agree

local function scaled(points: {{number}}): {{number}}
    local out = {}
    for i, p in points do out[i] = if i == 1 then {p[1], p[2]} else {p[1] * S, p[2] * S} end
    return out
end
-- Navigation corridors kept clear of blocking props (x,z polylines, half-width in studs).
BiomePlacement.Paths = {
    {width = 18, points = scaled({{0, 30}, {-40, 8}, {-80, -15}, {-125, -100}})},
    {width = 18, points = scaled({{0, 30}, {40, -30}, {110, -40}, {105, -80}})},
    {width = 16, points = scaled({{0, 30}, {0, -180}})},
    {width = 16, points = scaled({{0, 30}, {15, 190}, {0, 255}})},
    {width = 16, points = scaled({{0, 30}, {-105, 80}, {-190, 15}})},
    {width = 16, points = scaled({{0, 30}, {128, 102}, {182, 20}})},
}
-- Circles that stay clear: spawn meadow, jump stones, legacy arch, spring, sanctuary approach.
BiomePlacement.KeepOuts = {
    {x = 0, z = 30, radius = 64, all = false}, -- BD-460: spawn meadow 56 -> 64 (and paths +2 wide above): clearer main routes, dense elsewhere
    {x = 0, z = 30, radius = 20, all = true},
    {x = 55, z = -30, radius = 26, all = true},
    {x = -128, z = -24, radius = 52, all = true},
    {x = 176, z = -64, radius = 40, all = true},
    {x = 0, z = 400, radius = 40, all = true},
}
-- Sanctuary hub footprint (outside the arena, Config.ArenaHalfWidth + 105 +/- 48); nothing may intersect it.
BiomePlacement.Sanctuary = {minX = -55, maxX = 55, minZ = 473, maxZ = 569}
-- BD-281: with Config.CaveHub on, Arena calls this with CaveHubLayout.hub(config).biome so the rect follows the cave.
function BiomePlacement.useHub(rect: {minX: number, maxX: number, minZ: number, maxZ: number})
    BiomePlacement.Sanctuary = {minX = rect.minX, maxX = rect.maxX, minZ = rect.minZ, maxZ = rect.maxZ}
end
-- Dense lush groves (the lush groveBoost of v1) now supplement the noise forest field.
-- BD-1209: WorldV3 clump strength for the tree layer (nil = the rule below, unchanged).
BiomePlacement.TreeClump = nil :: any
BiomePlacement.Groves = {
    {-168, 128}, {168, -128}, {-200, -160}, {205, 163}, {-304, 24}, {291, 32}, {0, -288}, {24, 304},
    {-60, -250}, {70, 255}, {-300, 300}, {330, -250},
}
BiomePlacement.Landmarks = {
    {id = "world_landmark_dino_statue", x = 96, z = 152},
    {id = "world_landmark_fossil_display", x = -96, z = 200},
    {id = "world_landmark_stone_arch", x = 240, z = -272},
    {id = "world_landmark_ruins_altar", x = -64, z = -192},
}
BiomePlacement.LandmarkScale = 1.4
-- BD-1209 (Config.WorldV3Enabled): the redesigned island's routes, keep-outs and landmark sites (Shared/WorldV3.luau, docs/241 W2/W4).
-- Arena calls this before generate(); the spokes and the ring road stay free of blocking props, the plaza stays open, every landmark
-- site is reserved, and the kit landmarks move onto their zone sites (the big step-3 landmarks replace them later).
-- BD-1224 (Config.ToonWorldEnabled, Shared/WorldToon): the spiky flat-shaded ferns and horsetail leave every shrub list (also the tree-foot
-- undergrowth and the marsh pool edge); the round glossy bushes take their share. swaps = WorldToon.Swaps, swapList = WorldToon.swapList.
BiomePlacement.ToonSwaps = nil :: {[string]: string}?
function BiomePlacement.useToonPlants(swaps: {[string]: string}, swapList: ({{any}}) -> {{any}})
    BiomePlacement.ToonSwaps = swaps
    for _, def in BiomePlacement.Biomes do
        if def.shrubs then def.shrubs = swapList(def.shrubs) end
    end
end
-- BD-1371: half width (studs from the centre line) of the corridor that stays free of blocking props along a V3 trail or the ring road (was 15 /
-- 14 round the 7-stud paths). 11 keeps a 22-stud lane: wider than the biggest dino's collider (2.6 x 4.8 = 12.5 studs, ScaleLadder.Dino) with room
-- to pass, while the planting comes closer to the thinner trails.
BiomePlacement.TrailCorridor = 11
function BiomePlacement.useV3(V3: any)
    -- BD-1371: the curving trails and the bent ring road as polylines (8-stud steps; WorldV3.centreLines)
    local paths = {}
    for _, line in V3.centreLines(8) do table.insert(paths, {width = BiomePlacement.TrailCorridor, points = line.points}) end
    BiomePlacement.Paths = paths
    -- BD-1371: the whole centre zone (plaza + planted ring) is kept free of the layers and the map fill (it was the plaza + 12); only the centre
    -- beds plant it (centreBeds). This entry stays first: tools read keepouts[1] as the centre.
    local keep = {
        {x = V3.CenterX, z = V3.CenterZ, radius = V3.CentreRadius, all = true},
        {x = 0, z = 400, radius = 40, all = true},
    }
    local beds = {}
    for _, b in V3.CentreBeds or {} do
        local x, z = V3.polar(b[1], b[2])
        table.insert(beds, {x, z, b[3], b[4]})
    end
    BiomePlacement.CentreBeds = beds
    BiomePlacement.CentrePlaza, BiomePlacement.CentreX, BiomePlacement.CentreZ = V3.PlazaRadius, V3.CenterX, V3.CenterZ
    for _, site in V3.Landmarks do
        local x, z = V3.polar(site.angle, site.r)
        table.insert(keep, {x = x, z = z, radius = if site.id == "volcano" then 60 else 34, all = true})
    end
    for _, pool in V3.Pools do table.insert(keep, {x = pool.x, z = pool.z, radius = math.max(pool.rx, pool.rz) + 10, all = true}) end
    if V3.Centrepiece then -- BD-1371: the centrepiece footprint (the food maps read it like a landmark disc)
        local cx, cz = V3.centrepiecePoint()
        table.insert(keep, {x = cx, z = cz, radius = V3.Centrepiece.radius, all = true})
    end
    BiomePlacement.KeepOuts = keep
    local function site(id: string, dr: number): (number, number)
        for _, s in V3.Landmarks do if s.id == id then return V3.polar(s.angle + 8, s.r + dr) end end
        return 0, 0
    end
    local sx, sz = site("fossil_statue", 0)
    local ax, az = site("lagoon_arch", 10)
    local rx, rz = site("volcano", -95)
    local fx, fz = site("giant_tree", -40)
    -- The stone arch (the "lone gate frame" of docs/241 s1) is not used; the step-3 lagoon arch replaces it.
    local _ = ax + az + sx + sz
    BiomePlacement.Landmarks = {
        -- no statue on the fossil_statue site: the kit dino statue is not used and the generated fossil statue was removed (BD-1470, owner 2026-12-11)
        {id = "world_landmark_ruins_altar", x = rx, z = rz},
        {id = "world_landmark_fossil_display", x = fx, z = fz},
    }
    -- W5: trees in intentional clumps around the zone groves, open grass and clearings between (replace, don't add).
    local groves = {}
    for _, g in V3.Groves do table.insert(groves, {V3.polar(g[1], g[2])}) end
    BiomePlacement.Groves = groves
    BiomePlacement.TreeClump = {base = .04, gain = 2.6, power = 2.4, grove = 3.2, groveRadius = 42}
    -- Palm beach: palm clumps (cycad = the palm family), sunny bushes and flowers, few rocks, no dead trees.
    BiomePlacement.Biomes.badlands = {
        tree = .8, colossal = .25, log = .1, rock = .35, shrub = .7, groundcover = .55,
        trees = {{"cycad", .9}, {"canopy", .1}},
        colossals = {{"cycad", 1}},
        rocks = {{"bare", .6}, {"mossy", .4}},
        shrubs = {{"world_bush_a", .35}, {"world_bush_b", .3}, {"world_fern_b", .2}, {"world_horsetail_a", .15}},
        cover = {{"world_flowers_a", .45}, {"world_grass_a", .3}, {"world_grass_b", .25}},
        bloom = .6,
    }
    -- Flower meadow: open grass and flowers with a few orchard clumps.
    local meadow = BiomePlacement.Biomes.meadow
    meadow.tree, meadow.log, meadow.rock, meadow.groundcover = .35, .15, .3, 1.5
    meadow.trees = {{"canopy", .75}, {"cycad", .15}, {"conifer", .1}}
    meadow.cover = {{"world_flowers_a", .55}, {"world_grass_a", .25}, {"world_grass_b", .2}}
    meadow.bloom = 1
end
-- Layers: grid cell size, base acceptance chance (times biome weight, forest field and density), slope limit, cap, blocking.
BiomePlacement.Layers = {
    {name = "tree", cell = 10, chance = .105, maxSlope = 32, cap = 560, blocking = true},
    {name = "colossal", cell = 28, chance = 1.0, maxSlope = 22, cap = 40, blocking = true}, -- BD-473: was "giant" (cap 46); 40 at density 1 per docs/139 s6
    {name = "log", cell = 20, chance = .06, maxSlope = 20, cap = 62, blocking = true},
    {name = "rock", cell = 14, chance = .075, maxSlope = 46, cap = 150, blocking = true},
    {name = "shrub", cell = 6.4, chance = .12, maxSlope = 36, cap = 900, blocking = false},
    {name = "groundcover", cell = 4.6, chance = .11, maxSlope = 32, cap = 1300, blocking = false},
}
-- Placed-part budget at density 1: MeshPart props cost 1 part (+ their invisible collider boxes); a prop whose mesh is not
-- available costs the native fallback (2 wedge parts per triangle + colliders), so a failed upload thins the world instead
-- of blowing the phone budget. Whole-scene accounting (food, hub, rigs) is in docs/68 and tools/verify_world_art.py.
BiomePlacement.UndergrowthChance = .5 -- per placed tree
BiomePlacement.UndergrowthCap = 190 -- companion plants at density 1
BiomePlacement.PartBudget = 3800 -- BD-167: +100 at density 1 (+125 parts at the playtest 1.25) pays for tree undergrowth; see docs/68 'World density v3'

-- Per-biome density multiplier for each layer and the weighted kit picks. A pick is {id, weight}; tree/colossal picks use
-- family names ("canopy", ...) that get a size appended, log picks always lie a dead tree on its side.
BiomePlacement.Biomes = {
    meadow = {
        tree = .55, colossal = 0, log = .6, rock = .45, shrub = .75, groundcover = 1.3,
        trees = {{"canopy", .5}, {"conifer", .22}, {"cycad", .2}, {"dead", .04}},
        colossals = {{"canopy", 1}},
        rocks = {{"mossy", .6}, {"bare", .4}},
        shrubs = {{"world_bush_a", .22}, {"world_bush_b", .2}, {"world_fern_b", .14}, {"world_fern_a", .1}, {"world_mushrooms_a", .08}, {"world_horsetail_a", .05}, {"world_bush_b", .21}},
        cover = {{"world_grass_a", .3}, {"world_grass_b", .28}, {"world_flowers_a", .42}},
        bloom = .85,
    },
    fern = {
        tree = 1.35, colossal = 1.0, log = 1.4, rock = .5, shrub = 1.7, groundcover = .9,
        trees = {{"canopy", .46}, {"cycad", .28}, {"conifer", .19}, {"dead", .07}},
        colossals = {{"canopy", .6}, {"cycad", .4}},
        rocks = {{"mossy", .82}, {"bare", .18}},
        shrubs = {{"world_fern_a", .3}, {"world_fern_b", .3}, {"world_bush_a", .08}, {"world_bush_b", .08}, {"world_mushrooms_a", .12}, {"world_horsetail_a", .12}},
        cover = {{"world_grass_a", .4}, {"world_grass_b", .4}, {"world_flowers_a", .2}},
        bloom = .35,
    },
    conifer = {
        tree = 1.5, colossal = 1.4, log = 1.0, rock = 1.25, shrub = 1.0, groundcover = .6,
        trees = {{"conifer", .76}, {"dead", .1}, {"canopy", .08}, {"cycad", .06}},
        colossals = {{"conifer", 1}},
        rocks = {{"bare", .5}, {"mossy", .5}},
        shrubs = {{"world_fern_a", .22}, {"world_fern_b", .2}, {"world_mushrooms_a", .2}, {"world_bush_a", .14}, {"world_bush_b", .14}, {"world_horsetail_a", .1}},
        cover = {{"world_grass_b", .6}, {"world_grass_a", .3}, {"world_flowers_a", .1}},
        bloom = .1,
    },
    marsh = {
        tree = .75, colossal = .6, log = 1.7, rock = .35, shrub = 1.7, groundcover = 1.0,
        trees = {{"cycad", .46}, {"canopy", .25}, {"dead", .25}, {"conifer", .04}},
        colossals = {{"cycad", .55}, {"canopy", .45}},
        rocks = {{"mossy", .85}, {"bare", .15}},
        shrubs = {{"world_horsetail_a", .5}, {"world_fern_a", .12}, {"world_fern_b", .1}, {"world_bush_a", .08}, {"world_bush_b", .08}, {"world_mushrooms_a", .12}},
        cover = {{"world_grass_a", .48}, {"world_grass_b", .37}, {"world_flowers_a", .15}},
        bloom = .3,
    },
    badlands = {
        tree = .2, colossal = 0, log = .6, rock = 2.3, shrub = .32, groundcover = .26,
        trees = {{"dead", .55}, {"conifer", .35}, {"cycad", .1}},
        colossals = {{"dead", 1}},
        rocks = {{"bare", .88}, {"mossy", .12}},
        shrubs = {{"world_bush_b", .6}, {"world_fern_a", .1}, {"world_horsetail_a", .1}, {"world_bush_a", .1}, {"world_mushrooms_a", .1}},
        cover = {{"world_grass_b", .85}, {"world_flowers_a", .15}},
        bloom = .05,
    },
    volcanic = {
        tree = .13, colossal = .35, log = .5, rock = 2.0, shrub = .1, groundcover = .06,
        trees = {{"dead", .88}, {"conifer", .12}},
        colossals = {{"dead", 1}},
        rocks = {{"bare", .92}, {"mossy", .08}},
        shrubs = {{"world_bush_b", .7}, {"world_mushrooms_a", .2}, {"world_fern_a", .1}},
        cover = {{"world_grass_b", 1}},
        bloom = 0,
    },
}
-- Scale ranges per layer (min, max): trees are mature (sizes s/m/l are already different). Shrubs (the Small band) and colossal
-- trees are NOT a fixed scale range: they are sized from a target height, see SmallBand and Colossal below.
BiomePlacement.Scales = {
    tree = {.9, 1.6}, log = {.9, 1.5}, rock = {.85, 1.8},
    groundcover = {1.6, 3.0}, landmark = {1.4, 1.4},
}
-- BD-473 Small band (docs/139 s5): bushes, ferns, mushrooms and horsetail grow to 4-12 studs (a spawn Compy is 4.4-6.6) using the
-- EXISTING kit meshes at larger scales. height = min + (max - min) * u^skew (u uniform, skew 1.5 puts the median near 7 studs);
-- the scale is capped so a plant is never wider than maxWidth studs (a fern is 3.3 wide at x1). Heights are kit extent x scale, i.e.
-- upper bounds (generated meshes are fitted inside the extent box). spawnClear: no Small-band plant within this many studs of the
-- spawn point, so the meadow route and the first seconds stay readable; routes keep the same clearance as before plus half the plant.
BiomePlacement.SmallBand = {minHeight = 4.2, maxHeight = 12, skew = 1.5, maxWidth = 18, spawnClear = 34, pathShare = .55, spacingShare = .6}
-- BD-473 colossal trees (docs/139 s5, stand-in meshes until the BD-474 ids are uploaded; the art exists, the ids are still empty): the old
-- giant meshes sized to 80-140 studs, crown no wider than maxCrown. No vegetation is taller than 140 studs (BD-1337: the old 42-80 gap is gone).
BiomePlacement.Colossal = {minHeight = 80, maxHeight = 140, skew = 1.5, maxCrown = 100, clearingMargin = 12}
-- BD-473 clearings: round-ish glades where no tree, colossal tree or fallen log grows (docs/139 s6 rule 3). One candidate per 96-stud
-- cell, centred in a forest sub-biome, away from every route, keep-out (spawn meadow included), pool and grove core.
BiomePlacement.Clearing = {cell = 48, chance = 1, rMin = 32, rMax = 54, routeMargin = 8, groveGap = 36, shrubKeep = .35, wobble = .14, spacing = .9, forest = {fern = true, conifer = true, marsh = true}}

-- BD-463 / BD-464 step 2 (docs/140 "Placement"): the Blender plants (plant_*_v3) and ground props (ground_*_v3). EVERY rule below is gated on
-- options.props (= WorldGeneratedMeshes.Props): a key is used only when its assetId is a valid pasted id (BiomePlacement.validAssetId). With
-- every id empty (today) or options.props == nil, generate() runs EXACTLY the pre-BD-463 grammar (verify_world_props.py pins a digest of it).
-- Each new item REPLACES existing small clutter, it never adds count:
--   * grass tufts and flower clusters replace the old thin grass/flower placements of their cell (about 6 old per new tuft, 8 per flower cluster:
--     a tuft is 90-120 tris against 16-20), and the clump companions of a replaced cell are dropped too;
--   * the fern plant replaces about 3 of 4 old ferns (fern and conifer biomes only);
--   * jungle-leaf plants take the place of a tree-foot undergrowth item; ground-prop groups (1-3 per decorated tree, from rock, log, stump,
--     mushrooms and bush) take the place of the undergrowth of that tree. Their extra triangles go on a DEBT that is paid by dropping accepted
--     small clutter in the later layers (boulders _s in the rock layer, bushes and mushroom clusters in the shrub layer), each valued at the
--     LOW estimate of its mesh (Payers), so the world never gets heavier even if the real generated meshes are small.
-- Layer per kind: ground rock/log/stump = "rock" (solid, embedded like a rock, one box collider on the big ones), bush, mushrooms, jungle and fern =
-- "shrub" (the 4-12 stud Small band of BD-473, sized by smallScale), grass and flowers = "groundcover". Lanes, keep-outs, water, the spawn
-- keep-out (SmallBand.spawnClear), clearings and the arena edge follow the same rules as the old clutter of that layer.
BiomePlacement.NewProps = {
    ground_rock_small_v3 = {kind = "rock", layer = "rock", family = "ground_rock", scale = {1.5, 3.0}, collider = false},
    ground_rock_medium_v3 = {kind = "rock", layer = "rock", family = "ground_rock", scale = {1.0, 2.0}, collider = true},
    ground_rock_mossy_v3 = {kind = "rock", layer = "rock", family = "ground_rock", scale = {1.0, 1.9}, collider = true},
    ground_log_fallen_v3 = {kind = "rock", layer = "rock", family = "ground_log", scale = {1.0, 1.7}, collider = true},
    ground_stump_roots_v3 = {kind = "rock", layer = "rock", family = "ground_stump", scale = {1.0, 1.7}, collider = true},
    ground_mushrooms_v3 = {kind = "shrub", layer = "shrub", family = "ground_mushrooms", scale = false, collider = false},
    ground_bush_round_v3 = {kind = "shrub", layer = "shrub", family = "ground_bush", scale = false, collider = false},
    ground_bush_berry_v3 = {kind = "shrub", layer = "shrub", family = "ground_bush", scale = false, collider = false},
    plant_grass_broad_v3 = {kind = "groundcover", layer = "groundcover", family = "grass", scale = {1.1, 1.9}, collider = false},
    plant_grass_arch_v3 = {kind = "groundcover", layer = "groundcover", family = "grass", scale = {1.1, 1.9}, collider = false},
    plant_grass_low_v3 = {kind = "groundcover", layer = "groundcover", family = "grass", scale = {1.3, 2.2}, collider = false},
    plant_jungle_leaf_v3 = {kind = "shrub", layer = "shrub", family = "jungle", scale = false, collider = false},
    plant_flowers_daisy_v3 = {kind = "groundcover", layer = "groundcover", family = "flowers", scale = {1.3, 2.1}, collider = false},
    plant_flowers_yellow_v3 = {kind = "groundcover", layer = "groundcover", family = "flowers", scale = {1.3, 2.1}, collider = false},
    plant_flowers_red_v3 = {kind = "groundcover", layer = "groundcover", family = "flowers", scale = {1.3, 2.1}, collider = false},
    plant_fern_arch_v3 = {kind = "shrub", layer = "shrub", family = "fern", scale = false, collider = false},
}
-- Plant families: keep = share of the old grass / flower / fern cells that turn into ONE new plant (the rest are dropped), weights per sub-biome.
BiomePlacement.Plants = {
    grass = {
        keep = .31, ref = 105, -- about 1 tuft per 6-7 old placements (measured by tools/verify_world_props.py): a tuft is 90-120 tris, an old tuft 16-20, so this stays tri-neutral; a shape heavier than ref is kept less often (keep x ref / tris)
        meadow = {{"plant_grass_broad_v3", .55}, {"plant_grass_arch_v3", .3}, {"plant_grass_low_v3", .15}},
        fern = {{"plant_grass_broad_v3", .6}, {"plant_grass_arch_v3", .35}, {"plant_grass_low_v3", .05}},
        conifer = {{"plant_grass_arch_v3", .55}, {"plant_grass_broad_v3", .4}, {"plant_grass_low_v3", .05}},
        marsh = {{"plant_grass_broad_v3", .5}, {"plant_grass_arch_v3", .45}, {"plant_grass_low_v3", .05}},
        badlands = {{"plant_grass_arch_v3", .4}, {"plant_grass_low_v3", .35}, {"plant_grass_broad_v3", .25}},
        volcanic = {{"plant_grass_low_v3", .5}, {"plant_grass_arch_v3", .5}},
    },
    flowers = { -- rare accents: red is the warm accent
        keep = .25, ref = 230, -- about 1 cluster per 8 old flowers (a cluster is 3 blooms, 200-260 tris against 36)
        meadow = {{"plant_flowers_daisy_v3", .4}, {"plant_flowers_yellow_v3", .38}, {"plant_flowers_red_v3", .22}},
        fern = {{"plant_flowers_yellow_v3", .45}, {"plant_flowers_daisy_v3", .4}, {"plant_flowers_red_v3", .15}},
        conifer = {{"plant_flowers_daisy_v3", .5}, {"plant_flowers_yellow_v3", .4}, {"plant_flowers_red_v3", .1}},
        marsh = {{"plant_flowers_yellow_v3", .45}, {"plant_flowers_daisy_v3", .45}, {"plant_flowers_red_v3", .1}},
        badlands = {{"plant_flowers_red_v3", .5}, {"plant_flowers_yellow_v3", .5}},
        volcanic = {{"plant_flowers_red_v3", 1}},
    },
    fern = {keep = .3, key = "plant_fern_arch_v3", biomes = {fern = true, conifer = true}}, -- 1 fern plant per ~3.3 old ferns (48-52 tris each, the plant is 189)
    jungle = {key = "plant_jungle_leaf_v3", share = {fern = .6, marsh = .55, meadow = .25, conifer = .2}}, -- share of the tree-foot undergrowth items
}
-- Ground-prop groups at tree bases: chance = share of the trees of that sub-biome that get a group, counts = how many props (1-3), kinds = weights.
BiomePlacement.GroundGroups = {
    chance = {meadow = .35, fern = .5, conifer = .5, marsh = .4, badlands = .3, volcanic = .15},
    counts = {{1, .5}, {2, .32}, {3, .18}},
    kinds = {
        meadow = {{"ground_bush_round_v3", .2}, {"ground_bush_berry_v3", .16}, {"ground_rock_mossy_v3", .14}, {"ground_stump_roots_v3", .14}, {"ground_mushrooms_v3", .12}, {"ground_rock_small_v3", .1}, {"ground_log_fallen_v3", .09}, {"ground_rock_medium_v3", .05}},
        fern = {{"ground_mushrooms_v3", .24}, {"ground_log_fallen_v3", .18}, {"ground_stump_roots_v3", .16}, {"ground_rock_mossy_v3", .16}, {"ground_bush_round_v3", .12}, {"ground_bush_berry_v3", .08}, {"ground_rock_small_v3", .06}},
        conifer = {{"ground_stump_roots_v3", .24}, {"ground_rock_medium_v3", .2}, {"ground_log_fallen_v3", .16}, {"ground_rock_small_v3", .14}, {"ground_mushrooms_v3", .1}, {"ground_rock_mossy_v3", .1}, {"ground_bush_round_v3", .06}},
        marsh = {{"ground_mushrooms_v3", .26}, {"ground_log_fallen_v3", .26}, {"ground_stump_roots_v3", .16}, {"ground_rock_mossy_v3", .14}, {"ground_bush_round_v3", .1}, {"ground_rock_small_v3", .08}},
        badlands = {{"ground_rock_medium_v3", .34}, {"ground_rock_small_v3", .3}, {"ground_stump_roots_v3", .2}, {"ground_log_fallen_v3", .12}, {"ground_bush_round_v3", .04}},
        volcanic = {{"ground_rock_medium_v3", .4}, {"ground_rock_small_v3", .36}, {"ground_stump_roots_v3", .14}, {"ground_log_fallen_v3", .1}},
    },
}
-- Old clutter that pays the debt of the new ground props and jungle plants: id -> triangles it is valued at. The generated meshes (bushes, boulders)
-- are valued at the LOW estimate of tools/estimate_world_budget.py (GEN_LOW = 500; the mid estimate is 1,630), kit meshes at their baked triangles.
BiomePlacement.Payers = {
    world_boulder_mossy_s = 500, world_boulder_bare_s = 500, world_bush_a = 500, world_bush_b = 500, world_mushrooms_a = 60,
}
-- BD-463/464: true for a pasted Roblox asset id (digits only, no leading zero, 9-18 long); same rule as WorldGeneratedMeshes.validId.
function BiomePlacement.validAssetId(id: any): boolean
    if type(id) ~= "string" then return false end
    return #id >= 9 and #id <= 18 and string.match(id, "^[1-9]%d*$") == id
end
-- The NewProps keys (-> their WorldGeneratedMeshes.Props entry) whose asset id is valid. Empty when props is nil or every id is "".
function BiomePlacement.liveProps(props: any): {[string]: any}
    local live: {[string]: any} = {}
    if type(props) ~= "table" then return live end
    for key in BiomePlacement.NewProps do
        local entry = props[key]
        if type(entry) == "table" and BiomePlacement.validAssetId(entry.assetId) and type(entry.size) == "table" and type(entry.tris) == "number" then live[key] = entry end
    end
    return live
end
-- kit table (WorldKitData shape) plus a virtual entry per live prop: extent = the mesh size, triangles = the FBX triangles, one box collider on
-- the big solid ones. Returns `kit` itself when nothing is live.
function BiomePlacement.withProps(kit: any, props: any): any
    local live = BiomePlacement.liveProps(props)
    if next(live) == nil then return kit end
    local out = table.clone(kit)
    for key, entry in live do
        local spec = BiomePlacement.NewProps[key]
        local x, h, z = entry.size[1], entry.size[2], entry.size[3]
        local colliders = if spec.collider then {{0, h * .4, 0, x * .7, h * .8, z * .7, 0}} else {}
        out[key] = {kind = spec.kind, family = spec.family, size = "m", triangles = entry.tris, extent = {x, h, z}, colliders = colliders}
    end
    return out
end
-- meshes table (id -> true for ids that are real MeshParts) plus every live prop (a new prop is a MeshPart by definition). Returns `meshes` itself when nothing is live.
function BiomePlacement.propMeshes(meshes: any, props: any): any
    local live = BiomePlacement.liveProps(props)
    if next(live) == nil then return meshes end
    local out = table.clone(meshes)
    for key in live do out[key] = true end
    return out
end

-- Scale that gives a kit mesh `height` studs, never wider than `maxWidth`.
function BiomePlacement.scaleFor(data: any, height: number, maxWidth: number): number
    return math.min(height / data.extent[2], maxWidth / math.max(data.extent[1], data.extent[3]))
end
-- BD-1239 follow-up (lead review 2026-11-16: the v2 berry bushes formed solid walls along the paths and round the plaza): with
-- Config.VegetationV2Enabled Arena sets this before generate(). Round bushes (kit family "bush", also at a tree foot) are sized to
-- minHeight..maxHeight kit studs instead of the 4-12 stud Small band, and of the shrub-layer bush picks only `keep` stay bushes, `flowers`
-- become a flower or grass clump on the ground cover layer and the rest are open ground. nil = the grammar exactly as before.
-- BD-1309 (owner 2026-11-23 "most trees are the same size, we need more dynamic growth"): when set (Arena, vegetation v2 island) a tree's
-- scale is a growth curve instead of the flat .9-1.6 range: min + (max - min) * u^skew (many young trees, a few old giants) times an age
-- field (young .. old, a slow noise field of ageScale studs), so a grove grows old together and its edge is young. nil = the old range.
BiomePlacement.TreeGrowth = nil :: {min: number, max: number, skew: number, ageScale: number, young: number, old: number}?
BiomePlacement.BushV2 = nil :: {minHeight: number, maxHeight: number, maxWidth: number, keep: number, flowers: number}?
-- BD-1321 (docs/251 s1.2, s4: "cluster, never scatter"): when set (Arena, vegetation v2 island) an accepted tree is a HERO and gets satellites:
-- the group has an odd size (1, 3, 5 or 7, weights per sub-biome), satellites are smaller (satScale x the hero) and stand round the hero with
-- their crowns touching (spacing x the two trunk radii), mostly the hero's own family (sameFamily). The tree chance is multiplied by heroShare
-- so the island keeps about the same number of trees, now in groups with open ground between. Shrubs gather at the group edges: a shrub cell
-- within edge studs of a tree crown keeps edgeBoost x its chance, a lone shrub cell lone x. Tints come in 3 variants (tintVariant).
-- nil = the grammar exactly as before.
export type ClusterRule = {heroShare: number, sizes: {[string]: {{number}}}, satScale: {number}, spacing: {number}, sameFamily: number,
    edge: number, edgeBoost: number, lone: number, heroMin: number, satMin: number, colossalCap: number, fill: any?}
BiomePlacement.Cluster = nil :: ClusterRule?
-- BD-1381: the jungle-only extra layer (VegetationV2.JungleRule, set by Arena while the biome rotation is on); nil = no extra pieces.
BiomePlacement.JungleRule = nil :: any
function BiomePlacement.smallScale(data: any, u: number): number
    local v2 = BiomePlacement.BushV2
    if v2 and data.family == "bush" then return BiomePlacement.scaleFor(data, v2.minHeight + (v2.maxHeight - v2.minHeight) * u, v2.maxWidth) end
    local b = BiomePlacement.SmallBand
    return BiomePlacement.scaleFor(data, b.minHeight + (b.maxHeight - b.minHeight) * u ^ b.skew, b.maxWidth)
end
-- Farthest reach (studs) of a kit prop's collider boxes from its pivot at `scale`: box centre offset plus half the box diagonal.
function BiomePlacement.colliderReach(data: any, scale: number): number
    local reach = 0
    for _, c in data.colliders do reach = math.max(reach, math.sqrt(c[1] ^ 2 + c[3] ^ 2) + .5 * math.sqrt(c[4] ^ 2 + c[6] ^ 2)) end
    return reach * scale
end
function BiomePlacement.colossalScale(data: any, u: number): number
    local c = BiomePlacement.Colossal
    return BiomePlacement.scaleFor(data, c.minHeight + (c.maxHeight - c.minHeight) * u ^ c.skew, c.maxCrown)
end

local function mul32(a: number, b: number): number
    local lo, hi = a % 65536, math.floor(a / 65536)
    return (lo * b + ((hi * b) % 65536) * 65536) % 4294967296
end
function BiomePlacement.hash(...: number): number
    local h = 2166136261
    for i = 1, select("#", ...) do
        h = mul32(bit32.bxor(h, math.floor(select(i, ...)) % 4294967296), 16777619)
    end
    h = mul32(bit32.bxor(h, bit32.rshift(h, 15)), 2246822519)
    h = bit32.bxor(h, bit32.rshift(h, 13))
    return h / 4294967296
end

local function segmentDistance(px: number, pz: number, a: {number}, b: {number}): number
    local dx, dz = b[1] - a[1], b[2] - a[2]
    local t = math.clamp(((px - a[1]) * dx + (pz - a[2]) * dz) / (dx * dx + dz * dz), 0, 1)
    local x, z = a[1] + dx * t - px, a[2] + dz * t - pz
    return math.sqrt(x * x + z * z)
end
-- Clearance from (x,z) to the nearest corridor edge (negative = inside a path).
function BiomePlacement.pathClearance(x: number, z: number): number
    local best = math.huge
    for _, path in BiomePlacement.Paths do
        for i = 1, #path.points - 1 do
            best = math.min(best, segmentDistance(x, z, path.points[i], path.points[i + 1]) - path.width)
        end
    end
    return best
end
function BiomePlacement.keepOutClearance(x: number, z: number, blocking: boolean): number
    local best = math.huge
    for _, k in BiomePlacement.KeepOuts do
        if k.all or blocking then best = math.min(best, math.sqrt((x - k.x) ^ 2 + (z - k.z) ^ 2) - k.radius) end
    end
    return best
end
function BiomePlacement.slope(height: (number, number) -> number, x: number, z: number): number
    local gx = (height(x + 2, z) - height(x - 2, z)) / 4
    local gz = (height(x, z + 2) - height(x, z - 2)) / 4
    return math.deg(math.atan(math.sqrt(gx * gx + gz * gz)))
end
-- BD-473: deterministic clearings. options = the same table BiomePlacement.generate takes (seed, extent, height, map, layout).
export type Clearing = {x: number, z: number, r: number, phase: number}
function BiomePlacement.clearings(options): {Clearing}
    local C = BiomePlacement.Clearing
    local seed, extent, height, map, layout = options.seed, options.extent - 12, options.height, options.map, options.layout
    local out: {Clearing} = {}
    local candidates: {{x: number, z: number, r: number, phase: number, order: number}} = {}
    local cells = math.floor(2 * extent / C.cell)
    for ix = 0, cells - 1 do
        for iz = 0, cells - 1 do
            local x = -extent + (ix + BiomePlacement.hash(seed, 501, ix, iz, 1)) * C.cell
            local z = -extent + (iz + BiomePlacement.hash(seed, 501, ix, iz, 2)) * C.cell
            if BiomePlacement.hash(seed, 501, ix, iz, 3) >= C.chance then continue end
            local r = C.rMin + (C.rMax - C.rMin) * BiomePlacement.hash(seed, 501, ix, iz, 4)
            if math.max(math.abs(x), math.abs(z)) + r * 1.2 > extent then continue end
            if BiomePlacement.pathClearance(x, z) < r * (1 + C.wobble) + C.routeMargin then continue end
            if BiomePlacement.keepOutClearance(x, z, true) < r * (1 + C.wobble) + C.routeMargin then continue end
            if layout ~= nil and layout.inPool(x, z, r + 4) then continue end
            local grove = math.huge
            for _, g in BiomePlacement.Groves do grove = math.min(grove, math.sqrt((x - g[1]) ^ 2 + (z - g[2]) ^ 2)) end
            if grove < C.groveGap then continue end
            local _, dominant = map.weights(x, z, height(x, z), seed)
            if not C.forest[dominant] then continue end
            table.insert(candidates, {x = x, z = z, r = r, phase = BiomePlacement.hash(seed, 501, ix, iz, 5) * math.pi * 2, order = BiomePlacement.hash(seed, 501, ix, iz, 6)})
        end
    end
    -- Greedy in a seeded random order: a glade may not swallow a neighbour (spacing x the sum of the radii), so they spread out.
    table.sort(candidates, function(p, q) return p.order < q.order end)
    for _, c in candidates do
        local free = true
        for _, o in out do
            if (o.x - c.x) ^ 2 + (o.z - c.z) ^ 2 < (C.spacing * (o.r + c.r)) ^ 2 then free = false break end
        end
        if free then table.insert(out, {x = c.x, z = c.z, r = c.r, phase = c.phase}) end
    end
    return out
end
-- true when (x, z) is inside a clearing grown by `margin` studs (a lobed circle: radius x (1 + wobble sin(3 angle + phase))).
function BiomePlacement.inClearing(list: {Clearing}, x: number, z: number, margin: number): boolean
    local wobble = BiomePlacement.Clearing.wobble
    for _, c in list do
        local dx, dz = x - c.x, z - c.z
        if dx * dx + dz * dz < (c.r * (1 + wobble) + margin) ^ 2 then
            if math.sqrt(dx * dx + dz * dz) < c.r * (1 + wobble * math.sin(3 * math.atan2(dz, dx) + c.phase)) + margin then return true end
        end
    end
    return false
end
local function footprintRange(height: (number, number) -> number, x: number, z: number, r: number): (number, number)
    local lo, hi = height(x, z), height(x, z)
    for i = 0, 5 do
        local a = i * math.pi / 3
        local h = height(x + math.cos(a) * r, z + math.sin(a) * r)
        lo, hi = math.min(lo, h), math.max(hi, h)
    end
    return lo, hi
end
local function pick(list: {{any}}, roll: number): any
    local total = 0
    for _, e in list do total += e[2] end
    local acc, target = 0, roll * total
    for _, e in list do
        acc += e[2]
        if target < acc then return e[1] end
    end
    return list[#list][1]
end
-- Smooth value in [0,1] from two noise octaves (never a grid; used for forest cores, tuft patches, flower meadows).
local function field(seed: number, k: number, x: number, z: number, scale: number): number
    local o = .5 + ((seed * .137 + k * 11.3) % 53)
    local n = math.noise(x / scale, z / scale, o) * .75 + math.noise(x / (scale * .43), z / (scale * .43), o + 5.7) * .35
    return math.clamp(.5 + n * .62, 0, 1)
end
BiomePlacement.field = field

-- BD-167 colour variation: a small multiplicative tint on the (white) MeshPart so the same mesh never repeats exactly. Pure math,
-- deterministic from the placement hash; every channel stays in [0.80, 1.0] so the vertex-colour palette is only dimmed/warmed.
BiomePlacement.TintMin = .8
BiomePlacement.BiomeWarmth = { -- extra (r, g, b) multipliers per sub-biome, each in [0.9, 1.0]
    meadow = {1, .97, .93}, fern = {.96, .98, .93}, conifer = {.93, .98, 1}, marsh = {.92, 1, .97},
    badlands = {1, .96, .9}, volcanic = {1, .92, .9},
}
function BiomePlacement.tint(biome: string, h1: number, h2: number): (number, number, number)
    local w = BiomePlacement.BiomeWarmth[biome] or {1, 1, 1}
    local v = BiomePlacement.TintMin + (1 - BiomePlacement.TintMin) * h1 -- brightness
    local hueShift = (h2 - .5) * .1 -- warm (+) vs cool (-)
    return math.clamp(v * w[1] * (1 + hueShift), BiomePlacement.TintMin * .9, 1),
        math.clamp(v * w[2], BiomePlacement.TintMin * .9, 1),
        math.clamp(v * w[3] * (1 - hueShift), BiomePlacement.TintMin * .9, 1)
end

-- BD-1321 (docs/251 s1.2 "3 tints per mesh (70 / 25 / 5 %)"): on top of tint(), a placement is the main tint (70 %), a deeper cooler
-- variant (25 %) or a warm sun-faded accent (5 %), so groups read as one family with a few stand-outs. Channels keep tint()'s floor.
BiomePlacement.TintVariants = {{.70, 1, 1, 1}, {.25, .9, .95, .88}, {.05, 1, .9, .74}}
function BiomePlacement.tintVariant(biome: string, h1: number, h2: number, h3: number): (number, number, number)
    local r, g, b = BiomePlacement.tint(biome, h1, h2)
    local acc, v = 0, BiomePlacement.TintVariants[1]
    for _, entry in BiomePlacement.TintVariants do
        acc += entry[1]
        v = entry
        if h3 < acc then break end
    end
    local floor = BiomePlacement.TintMin * .9
    return math.clamp(r * v[2], floor, 1), math.clamp(g * v[3], floor, 1), math.clamp(b * v[4], floor, 1)
end

export type Placement ={id: string, x: number, y: number, z: number, yaw: number, roll: number, scale: number, radius: number, layer: string, biome: string, fill: boolean?, centre: boolean?, jungle: boolean?}

-- options: {seed, density, extent, height=(x,z)->y, kit=WorldKitData, meshes=WorldKitMeshAssets (ids that are real MeshParts),
-- map=BiomeMap, layout=IslandLayout (pools)}
function BiomePlacement.generate(options): {Placement}
    -- BD-463/464 step 2: kit gains a virtual entry per live new prop (identical table when none is live, see liveProps)
    local seed, density, extent, height, kit = options.seed, math.clamp(options.density or 1, .25, 2), options.extent - 12, options.height, BiomePlacement.withProps(options.kit, options.props)
    local map, layout = options.map, options.layout
    local placed: {Placement} = {}
    local clearings = BiomePlacement.clearings(options) -- BD-473: no tree, colossal tree or log inside these
    local meshes = options.meshes or {}
    local costMeshes = BiomePlacement.propMeshes(meshes, options.props) -- partCost sees the new props as MeshParts; substitute() keeps the original table
    local parts = 0
    local budget = BiomePlacement.PartBudget * density
    local grid: {[number]: {Placement}} = {}
    local CELL = 40
    local function key(x: number, z: number): number return math.floor(x / CELL) * 4096 + math.floor(z / CELL) end
    local blockingLayer = {tree = true, colossal = true, log = true, rock = true, landmark = true}
    local function clear(x: number, z: number, r: number, blocking: boolean, skip: Placement?): boolean
        local gx, gz = math.floor(x / CELL), math.floor(z / CELL)
        for ix = gx - 1, gx + 1 do
            for iz = gz - 1, gz + 1 do
                for _, p in grid[ix * 4096 + iz] or {} do
                    if p == skip then continue end
                    local need = if blocking or blockingLayer[p.layer] then r + p.radius else (r + p.radius) * .6
                    if (p.x - x) ^ 2 + (p.z - z) ^ 2 < need * need then return false end
                end
            end
        end
        return true
    end
    local function inWater(x: number, z: number, margin: number): boolean
        return layout ~= nil and layout.inPool(x, z, margin)
    end
    -- BD-1321: studs from (x, z) to the nearest tree crown edge (a tree's spacing radius is .42 of its crown, see add), huge when none is near.
    local function crownGap(x: number, z: number): number
        local gx, gz, best = math.floor(x / CELL), math.floor(z / CELL), math.huge
        for ix = gx - 1, gx + 1 do
            for iz = gz - 1, gz + 1 do
                for _, p in grid[ix * 4096 + iz] or {} do
                    if p.layer == "tree" or p.layer == "colossal" then best = math.min(best, math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2) - p.radius / .42) end
                end
            end
        end
        return best
    end
    local function add(id: string, x: number, z: number, yaw: number, scale: number, layer: string, sink: number, biome: string, roll: number?, y: number?, radius: number?)
        local data = kit[id]
        local r = radius or math.max(data.extent[1], data.extent[3]) * .5 * scale * (if layer == "tree" or layer == "colossal" then .42 else .8)
        if layer == "colossal" and radius == nil then r = math.max(r, BiomePlacement.colliderReach(data, scale)) end -- BD-473: at x5-8 the offset trunk box can reach past 0.42 x the crown
        local lo = footprintRange(height, x, z, r * .5)
        if y == nil and PropGround.Raised[layer] and data.kind ~= "rock" then
            -- BD-395: the bottom rests ON the highest terrain point under the trunk (+0.2), never buried in the slope
            local heights = {}
            for _, pt in PropGround.samplePoints(x, z, PropGround.trunkRadius(data, scale, r * .5)) do table.insert(heights, height(pt[1], pt[2])) end
            y = PropGround.restY(layer, heights, data.extent[2], scale)
        end
        local p = {id = id, x = x, y = y or (lo - sink * data.extent[2] * scale), z = z, yaw = yaw, roll = roll or 0, scale = scale, radius = r, layer = layer, biome = biome}
        table.insert(placed, p)
        parts += BiomePlacement.partCost(id, kit, costMeshes)
        local k = key(x, z)
        grid[k] = grid[k] or {}
        table.insert(grid[k], p)
    end
    for i, site in BiomePlacement.Landmarks do
        local data = kit[site.id]
        local sc = BiomePlacement.LandmarkScale
        local r = math.max(data.extent[1], data.extent[3]) * .5 * sc
        local best, bx, bz = math.huge, site.x, site.z
        for step = 0, 24 do -- search a small spiral for the flattest footprint
            local a, d = step * 2.4, math.sqrt(step) * 8
            local x, z = site.x + math.cos(a) * d, site.z + math.sin(a) * d
            local lo, hi = footprintRange(height, x, z, r)
            local score = hi - lo
            if score < best and BiomePlacement.pathClearance(x, z) > r * .6 and BiomePlacement.keepOutClearance(x, z, true) > r and not inWater(x, z, r) then best, bx, bz = score, x, z end
        end
        add(site.id, bx, bz, BiomePlacement.hash(seed, 99, i) * math.pi * 2, sc, "landmark", .04, "meadow", nil, nil, math.sqrt(data.extent[1] ^ 2 + data.extent[3] ^ 2) * .5 * sc) -- BD-410: keep-clear radius = half the footprint DIAGONAL (a yawed box reaches that far)
    end
    local undergrowth, undergrowthCap = 0, math.floor(BiomePlacement.UndergrowthCap * density)
    -- BD-463/464 step 2: which new families have at least one live (valid-id) key. All false = the pre-BD-463 grammar, unchanged.
    local live = BiomePlacement.liveProps(options.props)
    local Plants: any, Groups: any, Spec: any = BiomePlacement.Plants, BiomePlacement.GroundGroups, BiomePlacement.NewProps
    local hasGrass, hasFlowers, hasFern, hasJungle, hasGround = false, false, false, false, false
    for key in live do
        local family = Spec[key].family
        if family == "grass" then hasGrass = true
        elseif family == "flowers" then hasFlowers = true
        elseif family == "fern" then hasFern = true
        elseif family == "jungle" then hasJungle = true
        else hasGround = true end
    end
    local pendingGroups: {{tree: Placement, trunk: number, biome: string, ix: number, iz: number, li: number, n: number, slots: {{c: number, key: string}}}} = {}
    local debt, debtN = 0, 0 -- triangles and placements of new ground props / jungle plants still to be paid by dropping accepted small clutter (Payers) in the later layers
    local function pickLive(list: {{any}}?, roll: number): string?
        if list == nil then return nil end
        local total = 0
        for _, e in list do if live[e[1]] ~= nil then total += e[2] end end
        if total <= 0 then return nil end
        local acc, target, last = 0, roll * total, nil :: string?
        for _, e in list do
            if live[e[1]] ~= nil then
                acc += e[2]
                last = e[1]
                if target < acc then return e[1] end
            end
        end
        return last
    end
    local function newScale(key: string, u: number): number
        local range = Spec[key].scale
        if range then return range[1] + (range[2] - range[1]) * u end
        return BiomePlacement.smallScale(kit[key], u) -- the 4-12 stud Small band (BD-473)
    end
    -- Ground-prop group at a tree foot: 1-3 props from rock, log, stump, mushrooms and bush around the trunk. Solid ones (rock layer) keep route and
    -- keep-out clearance like any blocking prop, soft ones (bush, mushrooms) like the Small band. The parent tree is skipped in the spacing test.
    local function footGroup(tree: Placement, trunk: number, biome: string, ix: number, iz: number, li: number, n: number, slots: {{c: number, key: string}}): number
        local base = BiomePlacement.hash(seed, li, ix, iz, 102) * math.pi * 2
        local placedNow = 0
        for _, slot in slots do
            local c, key = slot.c, slot.key
            local data, spec = kit[key], Spec[key]
            local sc = newScale(key, BiomePlacement.hash(seed, li, ix, iz, 106 + c))
            local r = math.max(data.extent[1], data.extent[3]) * .5 * sc * .8
            local solid = spec.layer == "rock"
            -- a solid prop's invisible box (70 percent of its footprint) reaches half its diagonal from the pivot, and the parent trunk box reaches
            -- colliderReach from the tree pivot: keep those two apart so the boxes never intersect (verify_world_overlap)
            local reachSelf = if solid then .35 * math.sqrt(data.extent[1] ^ 2 + data.extent[3] ^ 2) * sc else r
            local reachTree = if solid then math.max(trunk, BiomePlacement.colliderReach(kit[tree.id], tree.scale)) else trunk
            local a = base + (c - 1) * math.pi * 2 / n + (BiomePlacement.hash(seed, li, ix, iz, 110 + c) - .5) * .9
            local d = reachTree + math.max(r, reachSelf) + .5 + 1.8 * BiomePlacement.hash(seed, li, ix, iz, 113 + c)
            local ux, uz = tree.x + math.cos(a) * d, tree.z + math.sin(a) * d
            if parts + BiomePlacement.partCost(key, kit, costMeshes) <= budget
                and BiomePlacement.pathClearance(ux, uz) >= (if solid then r * .7 else math.max(1.5, r * BiomePlacement.SmallBand.pathShare))
                and BiomePlacement.keepOutClearance(ux, uz, solid) >= (if solid then r * .5 else 0)
                and (solid or math.sqrt(ux ^ 2 + (uz - 30) ^ 2) >= BiomePlacement.SmallBand.spawnClear)
                and math.max(math.abs(ux), math.abs(uz)) + r + 1 < extent and not inWater(ux, uz, if solid then r * .5 else 1.5)
                and not BiomePlacement.inClearing(clearings, ux, uz, 0)
                and BiomePlacement.slope(height, ux, uz) <= (if solid then 38 else 30)
                and clear(ux, uz, if solid then r else r * BiomePlacement.SmallBand.spacingShare, solid, tree) then
                add(key, ux, uz, BiomePlacement.hash(seed, li, ix, iz, 117 + c) * math.pi * 2, sc, spec.layer, if solid then .12 else .02, biome)
                debt += data.triangles
                debtN += 1
                placedNow += 1
            end
        end
        return placedNow
    end
    -- Tufts grow in clumps: one or two smaller companions a stride away (irregular, never gridded). `dry` (BD-463 step 2, a replaced cell) only
    -- COUNTS the companions the old grammar would have placed so the layer cap stays where it was; with dry == false this is the old code.
    local count = 0
    local function groundcoverClump(dry: boolean, ix: number, iz: number, li: number, layer: any, cap: number, id: string, n: number, scale: number, x: number, z: number, biome: string)
        for c = 1, (if BiomePlacement.hash(seed, li, ix, iz, 12) < .4 then 2 else 1) do
            local a = BiomePlacement.hash(seed, li, ix, iz, 20 + c) * math.pi * 2
            local d = 1.1 + 1.7 * BiomePlacement.hash(seed, li, ix, iz, 30 + c)
            local cx, cz = x + math.cos(a) * d, z + math.sin(a) * d
            local cs = scale * (.6 + .35 * BiomePlacement.hash(seed, li, ix, iz, 40 + c))
            local cid = if n > .3 and BiomePlacement.hash(seed, li, ix, iz, 50 + c) < .25 then (if id == "world_flowers_a" then "world_grass_a" else id) else id
            cid = BiomePlacement.substitute(cid, kit, meshes)
            if kit[cid] and parts + BiomePlacement.partCost(cid, kit, costMeshes) <= budget and count < cap
                and BiomePlacement.pathClearance(cx, cz) >= 1 and BiomePlacement.keepOutClearance(cx, cz, false) >= 0
                and math.max(math.abs(cx), math.abs(cz)) + 2 < extent and not inWater(cx, cz, 1)
                and BiomePlacement.slope(height, cx, cz) <= layer.maxSlope and clear(cx, cz, 1.2, false) then
                if not dry then add(cid, cx, cz, BiomePlacement.hash(seed, li, ix, iz, 60 + c) * math.pi * 2, cs, "groundcover", .03, biome) end
                count += 1
            end
        end
    end
    -- BD-1321: satellites round the hero (odd group sizes), smaller, crowns touching, mostly the hero's own family. (li, ix, iz) are the hash
    -- stream of the hero's cell; room = how many more trees may be placed; plazaMargin > 0 (the map fill) keeps the group that far clear of the plaza ring.
    local function satellites(hero: Placement, id: string, data: any, scale: number, x: number, z: number, biome: string, def: any, li: number, ix: number, iz: number, room: number, maxSlope: number, plazaMargin: number, sizes: {[string]: {{number}}}?): number
        local CR = BiomePlacement.Cluster :: ClusterRule
        local made = 0
        local n = pick(((sizes or CR.sizes)[biome]) or CR.sizes[biome] or CR.sizes.meadow, BiomePlacement.hash(seed, li, ix, iz, 200))
        local heroFamily = string.match(id, "^world_tree_(%a+)_") or "canopy"
        local heroHeight = data.extent[2] * scale
        local base = BiomePlacement.hash(seed, li, ix, iz, 201) * math.pi * 2
        for c = 1, n - 1 do
            if made >= room then break end
            local family = if BiomePlacement.hash(seed, li, ix, iz, 210 + c) < CR.sameFamily then heroFamily else pick(def.trees, BiomePlacement.hash(seed, li, ix, iz, 220 + c))
            local sid = BiomePlacement.substitute("world_tree_" .. family .. "_" .. (if BiomePlacement.hash(seed, li, ix, iz, 230 + c) < .6 then "s" else "m"), kit, meshes)
            local sdata = kit[sid]
            if not sdata or parts + BiomePlacement.partCost(sid, kit, meshes) > budget then continue end
            local ss = math.max(CR.satMin, heroHeight * (CR.satScale[1] + (CR.satScale[2] - CR.satScale[1]) * BiomePlacement.hash(seed, li, ix, iz, 240 + c)) / sdata.extent[2])
            local sr = math.max(sdata.extent[1], sdata.extent[3]) * .5 * ss
            local sb = sr * .42
            local a = base + (c - 1) * math.pi * 2 / (n - 1) + (BiomePlacement.hash(seed, li, ix, iz, 250 + c) - .5) * .8
            local d = (hero.radius + sb) * (CR.spacing[1] + (CR.spacing[2] - CR.spacing[1]) * BiomePlacement.hash(seed, li, ix, iz, 260 + c))
            local sx, sz = x + math.cos(a) * d, z + math.sin(a) * d
            if BiomePlacement.pathClearance(sx, sz) >= sb * .7 and BiomePlacement.keepOutClearance(sx, sz, true) >= sr * .5 + plazaMargin
                and math.max(math.abs(sx), math.abs(sz)) + sr <= extent and not inWater(sx, sz, sr * .5)
                and not BiomePlacement.inClearing(clearings, sx, sz, 0) and BiomePlacement.slope(height, sx, sz) <= maxSlope
                and not BiomePlacement.reserved(sx, sz, sr * .6) and clear(sx, sz, sb, true) then
                add(sid, sx, sz, BiomePlacement.hash(seed, li, ix, iz, 270 + c) * math.pi * 2, ss, "tree", .03, biome)
                made += 1
            end
        end
        return made
    end
    for li, layer in BiomePlacement.Layers do
        count = 0
        if layer.name == "rock" then
            for _, g in pendingGroups do footGroup(g.tree, g.trunk, g.biome, g.ix, g.iz, g.li, g.n, g.slots) end
            pendingGroups = {}
        end
        local cap = math.floor(layer.cap * density)
        -- BD-1321: grouped trees free ground the colossal layer would fill; the giants stay as rare as before the cluster rule
        if layer.name == "colossal" and BiomePlacement.Cluster then cap = math.min(cap, math.floor(BiomePlacement.Cluster.colossalCap * density)) end
        local cells = math.floor(2 * extent / layer.cell)
        -- Visit cells in a seeded shuffled order so count caps thin the whole map evenly.
        local order = {}
        for ix = 0, cells - 1 do for iz = 0, cells - 1 do table.insert(order, {ix, iz, BiomePlacement.hash(seed, li, ix, iz, 8)}) end end
        table.sort(order, function(p, q) return p[3] < q[3] end)
        for _, cell in order do
            local ix, iz = cell[1], cell[2]
            do
                if count >= cap then break end
                local x = -extent + (ix + BiomePlacement.hash(seed, li, ix, iz, 1)) * layer.cell
                local z = -extent + (iz + BiomePlacement.hash(seed, li, ix, iz, 2)) * layer.cell
                local h = height(x, z)
                local weights, dominant = map.weights(x, z, h, seed)
                -- Dither between the neighbouring biomes by weight: borders are mixed bands, not lines.
                local biome = map.pick(weights, BiomePlacement.hash(seed, li, ix, iz, 9))
                local def = BiomePlacement.Biomes[biome]
                local forest = field(seed, 1, x, z, 64)
                local grove = math.huge
                for _, g in BiomePlacement.Groves do grove = math.min(grove, math.sqrt((x - g[1]) ^ 2 + (z - g[2]) ^ 2)) end
                local chance = layer.chance * def[layer.name] * density
                local clump = BiomePlacement.TreeClump
                if layer.name == "tree" and clump then
                    -- BD-1209 (WorldV3): stronger clumping, most trees gather around the zone groves
                    chance *= (clump.base + clump.gain * forest ^ clump.power) * (1 + clump.grove * math.exp(-(grove / clump.groveRadius) ^ 2))
                    if h > 52 and biome ~= "conifer" then chance *= .25 end
                    if BiomePlacement.Cluster then chance *= BiomePlacement.Cluster.heroShare end -- BD-1321: fewer heroes, each with satellites
                elseif layer.name == "tree" then
                    chance *= (.18 + 2.1 * forest ^ 1.7) * (1 + 1.4 * math.exp(-(grove / 30) ^ 2))
                    if h > 52 and biome ~= "conifer" then chance *= .25 end
                elseif layer.name == "colossal" then
                    local fromSpawn = math.sqrt(x ^ 2 + (z - 30) ^ 2)
                    -- Colossal trees are outer-zone landmarks: none near the spawn meadow, full strength 260 studs out.
                    chance *= math.clamp((fromSpawn - 150) / 120, 0, 1) * (.4 + 1.2 * forest) * (1 + 1.6 * math.exp(-(grove / 40) ^ 2))
                elseif layer.name == "log" then
                    chance *= (.3 + 1.4 * forest)
                elseif layer.name == "shrub" then
                    chance *= (.3 + 1.5 * forest ^ 1.3) * (1 + .9 * math.exp(-(grove / 40) ^ 2))
                    if BiomePlacement.inClearing(clearings, x, z, 0) then chance *= BiomePlacement.Clearing.shrubKeep end
                    if layout then chance *= 1 + 1.6 * layout.poolProximity(x, z) * (if biome == "marsh" then 1 else .3) end
                    local CR = BiomePlacement.Cluster
                    if CR then chance *= if crownGap(x, z) <= CR.edge then CR.edgeBoost else CR.lone end -- BD-1321: shrubs at the group edges
                elseif layer.name == "groundcover" then
                    -- Clustered tufts: dense in patches, sparse between them, patches drift with the terrain noise.
                    local patch = field(seed, 3, x, z, 22)
                    chance *= .1 + 2.6 * patch ^ 2.2
                end
                if BiomePlacement.hash(seed, li, ix, iz, 3) > chance then continue end
                -- BD-473 clearings: canopy-class props (trees, colossal trees, fallen logs) stay out; colossal trunks keep a margin.
                if (layer.name == "tree" or layer.name == "log" or layer.name == "colossal")
                    and BiomePlacement.inClearing(clearings, x, z, if layer.name == "colossal" then BiomePlacement.Colossal.clearingMargin else 0) then continue end
                local s = BiomePlacement.slope(height, x, z)
                if s > layer.maxSlope then continue end
                local n = BiomePlacement.hash(seed, li, ix, iz, 4)
                local roll = BiomePlacement.hash(seed, li, ix, iz, 5)
                local id: string
                local lay = layer.name
                local dropOld, replaced, oldId = false, false, ""
                local coverSwap = false -- BD-1239 follow-up: a shrub-layer bush pick that became a flower or grass clump (BushV2)
                local sinkRoll = BiomePlacement.hash(seed, li, ix, iz, 10)
                if lay == "tree" or lay == "colossal" then
                    local family = pick(if lay == "tree" then def.trees else def.colossals, n)
                    local sizeRoll = if lay == "colossal" then .95 else math.clamp(roll + (if grove < 40 then .2 else 0) + (if h > 40 then -.15 else 0), 0, 1)
                    local size = if sizeRoll < .28 then "s" elseif sizeRoll < .72 then "m" else "l"
                    if lay == "colossal" then size = "l" end
                    id = "world_tree_" .. family .. "_" .. size
                elseif lay == "log" then
                    id = "world_tree_dead_" .. (if roll < .35 then "s" elseif roll < .8 then "m" else "l")
                elseif lay == "rock" then
                    local family = pick(def.rocks, n)
                    local size = if roll < .4 then "s" elseif roll < .82 then "m" else "l"
                    id = "world_boulder_" .. family .. "_" .. size
                    if (biome == "badlands" or biome == "volcanic" or h > 36) and s > 14 and s <= PropGround.TallMaxSlope and n < .22 then
                        id = if n < .11 then "world_rocks_spires" else "world_rocks_ledge"
                    end
                elseif lay == "shrub" then
                    id = pick(def.shrubs, n)
                    if layout and biome == "marsh" and n > .75 and layout.poolProximity(x, z) > .15 then id = "world_horsetail_a" end
                    if BiomePlacement.ToonSwaps then id = BiomePlacement.ToonSwaps[id] or id end -- BD-1224
                    local v2 = BiomePlacement.BushV2
                    if v2 and (id == "world_bush_a" or id == "world_bush_b") then
                        local keepRoll = BiomePlacement.hash(seed, li, ix, iz, 93)
                        if keepRoll >= v2.keep + v2.flowers then count += 1 continue end -- open ground between the bush clumps
                        if keepRoll >= v2.keep then
                            id = if BiomePlacement.hash(seed, li, ix, iz, 94) < .6 then "world_flowers_a" else "world_grass_b"
                            coverSwap = true
                        end
                    end
                    -- BD-463 step 2: in fern and conifer biomes about 1 in 3 old ferns becomes the fern plant, the rest are dropped (the plant has 4x the triangles)
                    if hasFern and Plants.fern.biomes[biome] and (id == "world_fern_a" or id == "world_fern_b") then
                        if BiomePlacement.hash(seed, li, ix, iz, 92) < Plants.fern.keep then id, replaced = Plants.fern.key, true else dropOld = true end
                    end
                else
                    id = pick(def.cover, n)
                    -- Flower meadows: where the bloom field is high the tufts turn into flowers.
                    if def.bloom > 0 and field(seed, 4, x, z, 40) > 1 - def.bloom * .55 and n > .15 then id = "world_flowers_a" end
                    -- BD-463 step 2: a cell of old grass / flowers (with its clump companions, 1.84 placements) turns into ONE broad tuft / flower cluster
                    -- with chance Plants.x.keep, otherwise it is dropped. It still passes the old checks first, and it still counts toward the layer cap.
                    local plan = if id == "world_flowers_a" then (if hasFlowers then Plants.flowers else nil) elseif hasGrass then Plants.grass else nil
                    if plan ~= nil then
                        local newKey = pickLive(plan[biome], BiomePlacement.hash(seed, li, ix, iz, 91))
                        if newKey ~= nil then
                            oldId = id
                            if BiomePlacement.hash(seed, li, ix, iz, 90) < plan.keep * math.min(1, plan.ref / kit[newKey].triangles) then id, replaced = newKey, true else dropOld = true end
                        end
                    end
                end
                id = BiomePlacement.substitute(id, kit, meshes)
                local data = kit[id]
                if not data or parts + BiomePlacement.partCost(id, kit, meshes) > budget then continue end
                local scale: number
                if lay == "shrub" and not coverSwap then
                    scale = BiomePlacement.smallScale(data, BiomePlacement.hash(seed, li, ix, iz, 6)) -- BD-473: sized by target height (4-12 studs)
                    if math.sqrt(x ^ 2 + (z - 30) ^ 2) < BiomePlacement.SmallBand.spawnClear then continue end
                elseif lay == "colossal" then
                    scale = BiomePlacement.colossalScale(data, BiomePlacement.hash(seed, li, ix, iz, 6)) -- BD-473: 80-140 studs
                elseif lay == "tree" and BiomePlacement.TreeGrowth then
                    local g = BiomePlacement.TreeGrowth
                    local age = field(seed, 9, x, z, g.ageScale)
                    scale = (g.min + (g.max - g.min) * BiomePlacement.hash(seed, li, ix, iz, 6) ^ g.skew) * (g.young + (g.old - g.young) * age)
                    if BiomePlacement.Cluster then scale = math.max(scale, BiomePlacement.Cluster.heroMin) end -- BD-1321: the hero is the group's big tree
                else
                    local range = if replaced then Spec[id].scale elseif coverSwap then BiomePlacement.Scales.groundcover else BiomePlacement.Scales[lay]
                    scale = range[1] + (range[2] - range[1]) * BiomePlacement.hash(seed, li, ix, iz, 6)
                end
                local r = math.max(data.extent[1], data.extent[3]) * .5 * scale
                local blockingR = if lay == "tree" or lay == "colossal" then r * .42 else r
                local needed = if layer.blocking then blockingR * .7 elseif lay == "shrub" then math.max(1, r * BiomePlacement.SmallBand.pathShare) elseif replaced then math.max(1, r * .9) else 1
                if lay == "log" then r = data.extent[2] * .5 * scale * .85 end
                if BiomePlacement.pathClearance(x, z) < (if lay == "log" then r else needed) or BiomePlacement.keepOutClearance(x, z, layer.blocking) < r * .5 then continue end
                if math.max(math.abs(x), math.abs(z)) + r > extent then continue end
                if inWater(x, z, if layer.blocking then r * .5 else 1) then continue end
                if not clear(x, z, if lay == "log" then r * .8 elseif lay == "tree" or lay == "colossal" then blockingR elseif lay == "shrub" then r * BiomePlacement.SmallBand.spacingShare else r, layer.blocking) then continue end
                local yaw = BiomePlacement.hash(seed, li, ix, iz, 7) * math.pi * 2
                if lay == "log" then
                    -- Dead tree lying on its side: needs flat ground along the trunk and dry ends.
                    local len = data.extent[2] * scale * .9
                    local ex, ez = x + math.sin(yaw) * -len, z + math.cos(yaw) * -len
                    local h0, h1 = height(x, z), height(ex, ez)
                    if math.abs(h1 - h0) > 2.2 or inWater(ex, ez, 1) or math.max(math.abs(ex), math.abs(ez)) > extent then continue end
                    if BiomePlacement.pathClearance(ex, ez) < 2 or BiomePlacement.keepOutClearance(ex, ez, true) < 0 then continue end
                    add(id, x, z, yaw, scale, "log", 0, biome, math.pi / 2, math.min(h0, h1) + .3 * scale, r)
                    count += 1
                    continue
                end
                if dropOld then
                    -- BD-463 step 2: the old clutter of this accepted cell is replaced by nothing (the new plants are broader and heavier). It still counts
                    -- toward the layer cap, with its dry-run clump companions, so the cap does not hand the freed slots to other cells.
                    count += 1
                    if lay == "groundcover" and BiomePlacement.hash(seed, li, ix, iz, 11) < .6 and count < cap then groundcoverClump(true, ix, iz, li, layer, cap, oldId, n, scale, x, z, biome) end
                    continue
                end
                -- BD-463/464 step 2: small clutter that pays the debt of the new ground props (valued at the LOW triangle estimate, see Payers)
                if (debt > 0 or debtN > 0) and (lay == "rock" or lay == "shrub") and BiomePlacement.Payers[id] ~= nil then
                    debt -= BiomePlacement.Payers[id]
                    debtN -= 1
                    count += 1
                    continue
                end
                local sink = if lay == "rock" then .12 elseif lay == "tree" or lay == "colossal" then .03 else .02 + .03 * sinkRoll
                add(id, x, z, yaw, scale, if coverSwap then "groundcover" else lay, sink, biome)
                count += 1
                local hero = placed[#placed]
                -- BD-167 undergrowth: ferns, bushes and mushrooms gather around a tree foot (small, never on the trunk, never on a
                -- walkway), limited by its own cap and the part budget. Layer "shrub" so PropGround treats them as plants.
                local grouped = false
                if lay == "tree" and hasGround and BiomePlacement.hash(seed, li, ix, iz, 100) < (Groups.chance[biome] or 0) then
                    -- BD-464 step 2: a ground-prop group (1-3 slots, each a kind rolled over ALL kinds) REPLACES this tree's undergrowth when at least one
                    -- slot's kind is live, so uploading one prop adds only its own share. It also uses up the undergrowth cap the old items would have used.
                    -- The props themselves are placed just before the rock layer (footGroup) so they never take a tree, colossal-tree or log spot.
                    local n = pick(Groups.counts, BiomePlacement.hash(seed, li, ix, iz, 101))
                    local slots: {{c: number, key: string}} = {}
                    for c = 1, n do
                        local key = pick(Groups.kinds[biome], BiomePlacement.hash(seed, li, ix, iz, 103 + c))
                        if live[key] ~= nil then table.insert(slots, {c = c, key = key}) end
                    end
                    if #slots > 0 then
                        grouped = true
                        table.insert(pendingGroups, {tree = placed[#placed], trunk = math.max(PropGround.trunkRadius(data, scale, r * .4), .6), biome = biome, ix = ix, iz = iz, li = li, n = n, slots = slots})
                        if BiomePlacement.hash(seed, li, ix, iz, 70) < BiomePlacement.UndergrowthChance then
                            undergrowth += if BiomePlacement.hash(seed, li, ix, iz, 71) < .45 then 2 else 1
                        end
                    end
                end
                if lay == "tree" and not grouped and undergrowth < undergrowthCap and BiomePlacement.hash(seed, li, ix, iz, 70) < BiomePlacement.UndergrowthChance then
                    local trunk = math.max(PropGround.trunkRadius(data, scale, r * .4), .6)
                    for c = 1, (if BiomePlacement.hash(seed, li, ix, iz, 71) < .45 then 2 else 1) do
                        local a = BiomePlacement.hash(seed, li, ix, iz, 72 + c) * math.pi * 2
                        local d = trunk + 1.6 + 2.6 * BiomePlacement.hash(seed, li, ix, iz, 74 + c)
                        local ux, uz = x + math.cos(a) * d, z + math.sin(a) * d
                        local picked = pick(def.shrubs, BiomePlacement.hash(seed, li, ix, iz, 76 + c))
                        local uid = BiomePlacement.substitute(picked, kit, meshes)
                        -- BD-463 step 2: a jungle-leaf plant takes the place of some tree-foot items; ferns turn into the fern plant (1 in 3) or are dropped
                        local isNew, skipItem = false, false
                        if hasJungle and BiomePlacement.hash(seed, li, ix, iz, 120 + c) < (Plants.jungle.share[biome] or 0) then
                            uid, isNew = Plants.jungle.key, true
                        elseif hasFern and Plants.fern.biomes[biome] and (uid == "world_fern_a" or uid == "world_fern_b") then
                            if BiomePlacement.hash(seed, li, ix, iz, 123 + c) < Plants.fern.keep then uid, isNew = Plants.fern.key, true else skipItem = true end
                        end
                        if skipItem then
                            undergrowth += 1
                        elseif kit[uid] and parts + BiomePlacement.partCost(uid, kit, costMeshes) <= budget and undergrowth < undergrowthCap
                            and BiomePlacement.pathClearance(ux, uz) >= (if isNew then math.max(1.5, math.max(kit[uid].extent[1], kit[uid].extent[3]) * .5 * BiomePlacement.SmallBand.pathShare) else 1.5)
                            and BiomePlacement.keepOutClearance(ux, uz, false) >= 0
                            and (not isNew or math.sqrt(ux ^ 2 + (uz - 30) ^ 2) >= BiomePlacement.SmallBand.spawnClear)
                            and math.max(math.abs(ux), math.abs(uz)) + 3 < extent and not inWater(ux, uz, 1.5)
                            and BiomePlacement.slope(height, ux, uz) <= 30 and clear(ux, uz, 1.6, false) then
                            local us = BiomePlacement.smallScale(kit[uid], BiomePlacement.hash(seed, li, ix, iz, 78 + c))
                            add(uid, ux, uz, BiomePlacement.hash(seed, li, ix, iz, 80 + c) * math.pi * 2, us, "shrub", .02 + .03 * sinkRoll, biome)
                            undergrowth += 1
                            -- a jungle plant replaces the undergrowth item it was rolled over (count-neutral), so it owes only the extra triangles
                            if uid == Plants.jungle.key then debt += math.max(0, kit[uid].triangles - (BiomePlacement.Payers[picked] or kit[picked].triangles)) end
                        end
                    end
                end
                if lay == "tree" and BiomePlacement.Cluster then
                    count += satellites(hero, id, data, scale, x, z, biome, def, li, ix, iz, cap - count, layer.maxSlope, 0)
                end
                if lay == "groundcover" and BiomePlacement.hash(seed, li, ix, iz, 11) < .6 and count < cap then
                    groundcoverClump(replaced, ix, iz, li, layer, cap, if replaced then oldId else id, n, scale, x, z, biome)
                end
            end
        end
    end
    local FR: any = if BiomePlacement.Cluster then BiomePlacement.Cluster.fill else nil
    if FR then BiomePlacement.fillPass(FR, placed, {seed = seed, extent = extent, height = height, kit = kit, meshes = meshes, map = map, clearings = clearings,
        crownGap = crownGap, clear = clear, inWater = inWater, add = add, satellites = satellites, parts = function(): number return parts end, budget = budget}) end
    if #BiomePlacement.CentreBeds > 0 then BiomePlacement.centreBeds(placed, {seed = seed, kit = kit, meshes = meshes, clear = clear, add = add,
        parts = function(): number return parts end, budget = budget}) end
    -- BD-1549: drop the trees whose crowns grow through a neighbour BEFORE the jungle layer, so it fills those holes (and the spacing grid
    -- forgets them); the jungle layer keeps the same crown rule for its own trees, and the last thin below only guards that
    BiomePlacement.thinCrowns(placed, kit)
    table.clear(grid)
    for _, p in placed do
        local k = key(p.x, p.z)
        grid[k] = grid[k] or {}
        table.insert(grid[k], p)
    end
    -- BD-1381: the jungle-only layer comes last, so every placement above keeps its exact position
    if BiomePlacement.JungleRule then BiomePlacement.jungleLayer(BiomePlacement.JungleRule, placed, {seed = seed, extent = extent, height = height, kit = kit, meshes = meshes, clearings = clearings,
        clear = clear, inWater = inWater, add = add, reserved = if FR then FR.reserved else nil}) end
    return BiomePlacement.thinCrowns(placed, kit)
end

-- BD-1549 (owner 2026-12-14: trees growing through each other in the lab): the passes above space trees by .42 of the crown, and groves,
-- satellites and the map fill pack them closer still. Last step: of two trees whose crowns grow through each other, the smaller one goes.
-- A crown may overlap its neighbour (a grove), but the centres must stay CrownRule.share x the summed crown radii apart (jungleShare when
-- either tree is a jungle-only piece); a much shorter tree
-- (under x the taller one's height) may stand under a big canopy, but never inside its trunk zone (trunk x the big crown + half that of
-- the small one). Crown radius = max(extent x, z) / 2 x scale, as the fitted mesh. tools/verify_vegetation_overlap.py checks the same rule.
BiomePlacement.CrownRule = {share = .45, trunk = .3, under = .6, jungleShare = .3}
-- the jungle-only layer (rain forest: canopies interlock, docs/251 s3 jungle open 15-25 %) packs its crowns closer, never into a trunk zone
BiomePlacement.JungleCrownRule = {share = BiomePlacement.CrownRule.jungleShare, trunk = BiomePlacement.CrownRule.trunk, under = BiomePlacement.CrownRule.under}
function BiomePlacement.crownClash(ra: number, ha: number, rb: number, hb: number, d: number, rule: any?): boolean
    local R = rule or BiomePlacement.CrownRule
    local rBig, rSmall = math.max(ra, rb), math.min(ra, rb)
    if d < R.trunk * rBig + R.trunk * .5 * rSmall then return true end
    local hBig, hSmall = if ra >= rb then ha else hb, if ra >= rb then hb else ha
    return hSmall >= R.under * hBig and d < R.share * (ra + rb)
end
function BiomePlacement.thinCrowns(placed: {Placement}, kit: any): {Placement}
    local trees = {}
    for i, p in placed do
        local data = kit[p.id]
        if (p.layer == "tree" or p.layer == "colossal") and data then
            table.insert(trees, {i = i, x = p.x, z = p.z, r = math.max(data.extent[1], data.extent[3]) * .5 * p.scale, h = data.extent[2] * p.scale, j = p.jungle == true})
        end
    end
    -- biggest crowns first (ties: placement order), so a grove keeps its hero and loses the satellite that grows into it
    table.sort(trees, function(a, b) if a.r ~= b.r then return a.r > b.r end return a.i < b.i end)
    -- a clash needs d < the bigger crown radius (share and trunk shares stay <= .5 each), so one cell of that size reaches every partner
    local CELL, grid, drop = math.max(32, if trees[1] then trees[1].r else 0), {} :: {[number]: {any}}, {} :: {[number]: boolean}
    for _, t in trees do
        local gx, gz, hit = math.floor(t.x / CELL), math.floor(t.z / CELL), false
        for ix = gx - 1, gx + 1 do
            for iz = gz - 1, gz + 1 do
                for _, k in grid[ix * 4096 + iz] or {} do
                    local rule = if t.j or k.j then BiomePlacement.JungleCrownRule else nil
                    if BiomePlacement.crownClash(t.r, t.h, k.r, k.h, math.sqrt((t.x - k.x) ^ 2 + (t.z - k.z) ^ 2), rule) then hit = true break end
                end
                if hit then break end
            end
            if hit then break end
        end
        if hit then
            drop[t.i] = true
        else
            local cell = gx * 4096 + gz
            grid[cell] = grid[cell] or {}
            table.insert(grid[cell], t)
        end
    end
    if next(drop) == nil then return placed end
    -- in place (the placement closures hold this table), order kept
    local n = 0
    for i = 1, #placed do
        if not drop[i] then
            n += 1
            placed[n] = placed[i]
        end
    end
    for i = #placed, n + 1, -1 do placed[i] = nil end
    return placed
end

-- BD-1371 centre zone (owner 2026-12-03 "thinner paths, and center zone, more organic map"): WorldV3.CentreBeds as world circles {x, z, r, kind},
-- set by useV3. The centre zone itself is a keep-out for every layer and the map fill, so ONLY these beds plant it: a ring of groves, shrub beds and
-- flower beds broken by the trail mouths, the plaza hub stalls and the centrepiece. Each bed is a tight group (docs/251 s1.2 "cluster, never
-- scatter"; hero + satellites; ground cover hides the trunk feet), never on a trail corridor, never on the plaza. Pieces are marked fill = true
-- (VegetationV2.thin keeps them) and centre = true (tools/verify_organic_paths.py judges them; the map fill guard skips them).
BiomePlacement.CentreBeds = {} :: {{any}}
BiomePlacement.CentrePlaza = 0 -- the plaza radius round (CentreX, CentreZ): no bed piece inside it + 2 studs
BiomePlacement.CentreX, BiomePlacement.CentreZ = 0, 30
BiomePlacement.CentreRule = {
    grove = {trees = {{"world_tree_canopy_m", .55}, {"world_tree_canopy_s", .25}, {"world_tree_cycad_m", .2}}, hero = {1.05, 1.4}, sats = 3, satScale = {.6, .85},
        shrubs = 4, cover = 8},
    shrubs = {shrubs = 6, cover = 7},
    flowers = {shrubs = 1, cover = 13},
    shrubIds = {{"world_bush_a", .45}, {"world_bush_b", .35}, {"world_fern_b", .2}},
    coverIds = {{"world_flowers_a", .7}, {"world_grass_a", .15}, {"world_grass_b", .15}},
}
function BiomePlacement.centreBeds(placed: {Placement}, ctx: any)
    local seed, kit, meshes, clear, add = ctx.seed, ctx.kit, ctx.meshes, ctx.clear, ctx.add
    local R = BiomePlacement.CentreRule
    local hash = BiomePlacement.hash
    local CB = 120 -- hash stream of the centre beds
    local function room(id: string): boolean
        return kit[id] ~= nil and ctx.parts() + BiomePlacement.partCost(id, kit, meshes) <= ctx.budget
    end
    local function free(x: number, z: number, r: number): boolean
        local dx, dz = x - BiomePlacement.CentreX, z - BiomePlacement.CentreZ
        if dx * dx + dz * dz < (BiomePlacement.CentrePlaza + 2 + r) ^ 2 then return false end
        return BiomePlacement.pathClearance(x, z) >= r + 1
    end
    local function put(id: string, x: number, z: number, scale: number, layer: string, sink: number, yawRoll: number)
        add(id, x, z, yawRoll * math.pi * 2, scale, layer, sink, "meadow")
        placed[#placed].fill = true
        placed[#placed].centre = true
    end
    for bi, bed in BiomePlacement.CentreBeds do
        local bx, bz, br, kind = bed[1], bed[2], bed[3], bed[4]
        local rule = R[kind]
        if not rule then continue end
        -- 1. groves: a hero tree a little off the bed centre and two smaller satellites round it, crowns touching
        if rule.trees then
            local hid = BiomePlacement.substitute(pick(rule.trees, hash(seed, CB, bi, 1)), kit, meshes)
            local data = kit[hid]
            if data and room(hid) then
                local hs = rule.hero[1] + (rule.hero[2] - rule.hero[1]) * hash(seed, CB, bi, 2)
                local a0 = hash(seed, CB, bi, 3) * math.pi * 2
                local hx, hz = bx + math.cos(a0) * br * .2, bz + math.sin(a0) * br * .2
                local hr = math.max(data.extent[1], data.extent[3]) * .5 * hs
                if free(hx, hz, hr * .42) and clear(hx, hz, hr * .42, true) then
                    put(hid, hx, hz, hs, "tree", .03, hash(seed, CB, bi, 4))
                    for s = 1, rule.sats do
                        local sid = BiomePlacement.substitute(pick(rule.trees, hash(seed, CB, bi, 10 + s)), kit, meshes)
                        local sd = kit[sid]
                        if sd and room(sid) then
                            local ss = hs * (rule.satScale[1] + (rule.satScale[2] - rule.satScale[1]) * hash(seed, CB, bi, 20 + s))
                            local sr = math.max(sd.extent[1], sd.extent[3]) * .5 * ss
                            local a = a0 + math.pi * (.7 + .6 * s) + (hash(seed, CB, bi, 30 + s) - .5) * .8
                            local d = (hr + sr) * .42 * 2.1
                            local sx, sz = hx + math.cos(a) * d, hz + math.sin(a) * d
                            if free(sx, sz, sr * .42) and clear(sx, sz, sr * .42, true) then put(sid, sx, sz, ss, "tree", .03, hash(seed, CB, bi, 40 + s)) end
                        end
                    end
                end
            end
        end
        -- 2. shrubs round the bed edge (the grove's skirt) or through a shrub bed
        for s = 1, rule.shrubs do
            local id = pick(R.shrubIds, hash(seed, CB, bi, 50 + s))
            if BiomePlacement.ToonSwaps then id = BiomePlacement.ToonSwaps[id] or id end
            id = BiomePlacement.substitute(id, kit, meshes)
            local data = kit[id]
            if data and room(id) then
                local u = hash(seed, CB, bi, 60 + s)
                local scale = BiomePlacement.smallScale(data, u)
                local r = math.max(data.extent[1], data.extent[3]) * .5 * scale
                local a = (s + hash(seed, CB, bi, 70 + s) * .7) / rule.shrubs * math.pi * 2
                local d = br * (if rule.trees then .75 + .25 * hash(seed, CB, bi, 80 + s) else .2 + .6 * hash(seed, CB, bi, 80 + s))
                local x, z = bx + math.cos(a) * d, bz + math.sin(a) * d
                if free(x, z, math.max(1.5, r * .5)) and clear(x, z, r * BiomePlacement.SmallBand.spacingShare, false) then
                    put(id, x, z, scale, "shrub", .02 + .03 * u, hash(seed, CB, bi, 90 + s))
                end
            end
        end
        -- 3. ground cover: flower and grass clumps packed in a sunflower spiral (dense centre, ragged edge), the bed's floor
        for c = 1, rule.cover do
            local id = BiomePlacement.substitute(pick(R.coverIds, hash(seed, CB, bi, 100 + c)), kit, meshes)
            local data = kit[id]
            if data and room(id) then
                local range = BiomePlacement.Scales.groundcover
                local scale = range[1] + (range[2] - range[1]) * hash(seed, CB, bi, 110 + c)
                local a = c * 2.39996 + hash(seed, CB, bi, 120 + c) * .5
                local d = br * (.15 + .95 * math.sqrt(c / rule.cover)) * (.85 + .3 * hash(seed, CB, bi, 130 + c))
                local x, z = bx + math.cos(a) * d, bz + math.sin(a) * d
                if free(x, z, 1.5) and clear(x, z, 1.4, false) then put(id, x, z, scale, "groundcover", .03, hash(seed, CB, bi, 140 + c)) end
            end
        end
    end
end

-- BD-1373 map fill (owner 2026-12-03: "the map feels not dense, not connected and hollow"; docs/251 s3 open share 40-55 % for the meadow, jungle
-- 15-25 %): an ADDITIVE pass after every layer, run only when ClusterRule.fill is set (the vegetation v2 island), so the old placements keep their
-- exact positions. Four steps, each with the same spacing, path, keep-out, water, clearing and slope rules as the layers:
--   1. groves: the biggest voids between tree crowns (farthest first) get a hero + satellite group, sometimes a second group a stride away;
--   2. tree lines: between two neighbouring groves a few small trees with gaps (a hedgerow that leads the eye from grove to grove);
--   3. path shoulders: shrub / flower / small tree bands along both sides of every path, broken by a noise gap field, never on the path;
--   4. grove floor: grass, flower and fern clumps and a few shrubs around the new trees (and ground cover under the old groves), so no tree
--      stands on bare grass. Every fill piece is marked fill = true: VegetationV2.thin keeps it (the ground cover thinning stays for the rest).
-- The plaza ring (25 studs beyond the plaza edge), the paths, landmarks, the lagoon and clearings stay free like for every other prop.
-- Circles {x, z, radius} the map fill keeps free of solid props: the fixed hill-top ambers of the food map stay where they are (tools/food_hosts.py).
BiomePlacement.FillReserved = {} :: {{number}}
function BiomePlacement.reserved(x: number, z: number, r: number): boolean
    for _, c in BiomePlacement.FillReserved do
        if (x - c[1]) ^ 2 + (z - c[2]) ^ 2 < (c[3] + r) ^ 2 then return true end
    end
    return false
end
function BiomePlacement.fillPass(FR: any, placed: {Placement}, ctx: any)
    BiomePlacement.FillReserved = FR.reserved or {}
    local seed, extent, height, kit, meshes, map, clearings = ctx.seed, ctx.extent, ctx.height, ctx.kit, ctx.meshes, ctx.map, ctx.clearings
    local crownGap, clear, inWater, add, satellites = ctx.crownGap, ctx.clear, ctx.inWater, ctx.add, ctx.satellites
    local CR = BiomePlacement.Cluster :: ClusterRule
    local hash = BiomePlacement.hash
    local FL = 90 -- hash stream of this pass (the layers use 1..6)
    local function room(id: string): boolean
        return kit[id] ~= nil and ctx.parts() + BiomePlacement.partCost(id, kit, meshes) <= ctx.budget
    end
    local function site(x: number, z: number, a: number, b: number): (string, any, number)
        local h = height(x, z)
        local weights = map.weights(x, z, h, seed)
        local biome = map.pick(weights, hash(seed, FL, a, b, 9))
        return biome, BiomePlacement.Biomes[biome], h
    end
    local function dry(x: number, z: number): boolean
        return height(x, z) >= FR.minHeight and math.max(math.abs(x), math.abs(z)) < extent - 8
    end
    local function treeSpot(x: number, z: number, sr: number, sb: number, off: number): boolean
        return BiomePlacement.pathClearance(x, z) >= sb * .7 + off and BiomePlacement.keepOutClearance(x, z, true) >= sr * .5 + FR.plazaMargin
            and math.max(math.abs(x), math.abs(z)) + sr <= extent and not inWater(x, z, sr * .5)
            and not BiomePlacement.inClearing(clearings, x, z, 0) and BiomePlacement.slope(height, x, z) <= 32
            and not BiomePlacement.reserved(x, z, sr * .6) and clear(x, z, sb, true)
    end
    local fresh: {Placement} = {}
    local function mark(from: number)
        for i = from + 1, #placed do
            if placed[i].layer == "tree" then
                table.insert(fresh, placed[i])
                placed[i].fill = true -- the layer verifiers (vegetation bands) judge the old grammar; the fill has its own guard (tools/verify_map_fill.py)
            end
        end
    end
    -- 1. a hero + satellites at (x, z); (gx, gz) are integers that seed its hashes. Returns the trees placed.
    local function group(x: number, z: number, gx: number, gz: number): number
        local biome, def, h = site(x, z, gx, gz)
        if h > 52 and biome ~= "conifer" then return 0 end
        if hash(seed, FL, gx, gz, 1) > math.clamp(def.tree / FR.accept, 0, 1) then return 0 end
        local family = pick(def.trees, hash(seed, FL, gx, gz, 2))
        local roll = hash(seed, FL, gx, gz, 3)
        local id = BiomePlacement.substitute("world_tree_" .. family .. "_" .. (if roll < FR.heroSizes[1] then "s" elseif roll < FR.heroSizes[2] then "m" else "l"), kit, meshes)
        local data = kit[id]
        if not data or not room(id) then return 0 end
        local scale = FR.heroMin
        local g = BiomePlacement.TreeGrowth
        if g then
            scale = math.max(FR.heroMin, (g.min + (g.max - g.min) * hash(seed, FL, gx, gz, 6) ^ g.skew) * (g.young + (g.old - g.young) * field(seed, 9, x, z, g.ageScale)))
        end
        scale = math.min(scale, FR.heroMax)
        local r = math.max(data.extent[1], data.extent[3]) * .5 * scale
        local blockingR = r * .42
        if not treeSpot(x, z, r, blockingR, FR.trunkOff) then return 0 end
        local before = #placed
        add(id, x, z, hash(seed, FL, gx, gz, 7) * math.pi * 2, scale, "tree", .03, biome)
        satellites(placed[#placed], id, data, scale, x, z, biome, def, FL, gx, gz, 99, 32, FR.plazaMargin, FR.sizes)
        mark(before)
        return #placed - before
    end
    -- the candidate points: one jittered point per cell, farthest from every crown first
    local cells = math.floor(2 * extent / FR.cell)
    local cand = {}
    for ix = 0, cells - 1 do
        for iz = 0, cells - 1 do
            local x = -extent + (ix + hash(seed, FL, ix, iz, 1)) * FR.cell
            local z = -extent + (iz + hash(seed, FL, ix, iz, 2)) * FR.cell
            if dry(x, z) and BiomePlacement.keepOutClearance(x, z, true) >= FR.plazaMargin then
                table.insert(cand, {x = x, z = z, ix = ix, iz = iz, gap = crownGap(x, z)})
            end
        end
    end
    table.sort(cand, function(p, q)
        if p.gap ~= q.gap then return p.gap > q.gap end
        return p.ix * 4096 + p.iz < q.ix * 4096 + q.iz
    end)
    local seeds = 0
    for _, c in cand do
        if seeds >= FR.maxGroves then break end
        if crownGap(c.x, c.z) >= FR.minGap then
            local n = group(c.x, c.z, c.ix, c.iz)
            if n > 0 then
                seeds += 1
                -- a grove is two or three groups: a second one a stride away on the open side
                for j = 1, 2 do
                    if hash(seed, FL, c.ix, c.iz, 20 + j) < FR.second then
                        local a = hash(seed, FL, c.ix, c.iz, 24 + j) * math.pi * 2
                        local d = FR.stride[1] + (FR.stride[2] - FR.stride[1]) * hash(seed, FL, c.ix, c.iz, 28 + j)
                        local sx, sz = c.x + math.cos(a) * d, c.z + math.sin(a) * d
                        if dry(sx, sz) and crownGap(sx, sz) >= FR.minGap * .5 then group(sx, sz, c.ix + 1000 * j, c.iz) end
                    end
                end
            end
        end
    end
    -- 2. tree lines between neighbouring groves: groups = trees within FR.link studs of each other, then the nearest pair of trees of two groups
    local trees: {Placement} = {}
    for _, p in placed do if p.layer == "tree" then table.insert(trees, p) end end
    local comp = {}
    for i = 1, #trees do comp[i] = i end
    local function find(a: number): number
        while comp[a] ~= a do comp[a] = comp[comp[a]] a = comp[a] end
        return a
    end
    for i = 1, #trees do
        for j = i + 1, #trees do
            local dx, dz = trees[i].x - trees[j].x, trees[i].z - trees[j].z
            if dx * dx + dz * dz <= FR.link * FR.link then comp[find(i)] = find(j) end
        end
    end
    local best: {[number]: {d: number, i: number, j: number}} = {}
    for i = 1, #trees do
        for j = i + 1, #trees do
            local ci, cj = find(i), find(j)
            if ci ~= cj then
                local dx, dz = trees[i].x - trees[j].x, trees[i].z - trees[j].z
                local d = math.sqrt(dx * dx + dz * dz)
                if d <= FR.line.max then
                    local key = math.min(ci, cj) * 8192 + math.max(ci, cj)
                    if not best[key] or d < best[key].d then best[key] = {d = d, i = i, j = j} end
                end
            end
        end
    end
    local keys = {}
    for key in best do table.insert(keys, key) end
    table.sort(keys)
    for _, key in keys do
        local e = best[key]
        if e.d >= FR.line.min and hash(seed, FL, key, 1, 40) < FR.line.chance then
            local a, b = trees[e.i], trees[e.j]
            local steps = math.floor(e.d / FR.line.step)
            local nx, nz = -(b.z - a.z) / e.d, (b.x - a.x) / e.d
            for s = 1, steps - 1 do
                if hash(seed, FL, key, s, 41) >= FR.line.gap then
                    local t = (s + (hash(seed, FL, key, s, 42) - .5) * .5) / steps
                    local wob = (hash(seed, FL, key, s, 43) - .5) * 2 * FR.line.wobble
                    local x, z = a.x + (b.x - a.x) * t + nx * wob, a.z + (b.z - a.z) * t + nz * wob
                    if dry(x, z) then
                        local biome, def, h = site(x, z, key, s)
                        if not (h > 52 and biome ~= "conifer") and hash(seed, FL, key, s, 44) <= math.clamp(def.tree / FR.accept, 0, 1) then
                            local family = pick(def.trees, hash(seed, FL, key, s, 45))
                            local id = BiomePlacement.substitute("world_tree_" .. family .. "_" .. (if hash(seed, FL, key, s, 46) < .6 then "s" else "m"), kit, meshes)
                            local data = kit[id]
                            if data and room(id) then
                                local scale = FR.line.scale[1] + (FR.line.scale[2] - FR.line.scale[1]) * hash(seed, FL, key, s, 47)
                                local r = math.max(data.extent[1], data.extent[3]) * .5 * scale
                                if treeSpot(x, z, r, r * .42, FR.trunkOff) then
                                    local before = #placed
                                    add(id, x, z, hash(seed, FL, key, s, 48) * math.pi * 2, scale, "tree", .03, biome)
                                    mark(before)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    -- soft pieces (shrubs, ground cover): one helper, the same rules as the shrub and ground cover layers
    local function soft(x: number, z: number, a: number, b: number, wantCover: boolean): boolean
        if not dry(x, z) then return false end
        local biome, def, h = site(x, z, a, b)
        local n, u = hash(seed, FL, a, b, 50), hash(seed, FL, a, b, 51)
        local lay = if wantCover then "groundcover" else "shrub"
        local id: string
        if wantCover then
            id = pick(def.cover, n)
            if def.bloom > 0 and field(seed, 4, x, z, 40) > 1 - def.bloom * .55 and n > .15 then id = "world_flowers_a" end
            if h > 3 and hash(seed, FL, a, b, 52) < FR.fernShare and (biome == "fern" or biome == "conifer" or biome == "marsh") then id = "world_fern_b" end
        else
            id = pick(def.shrubs, n)
            if BiomePlacement.ToonSwaps then id = BiomePlacement.ToonSwaps[id] or id end
            local v2 = BiomePlacement.BushV2
            if v2 and (id == "world_bush_a" or id == "world_bush_b") then
                local keepRoll = hash(seed, FL, a, b, 53)
                if keepRoll >= v2.keep + v2.flowers then return false end
                if keepRoll >= v2.keep then
                    id = if hash(seed, FL, a, b, 54) < .6 then "world_flowers_a" else "world_grass_b"
                    lay = "groundcover"
                end
            end
        end
        id = BiomePlacement.substitute(id, kit, meshes)
        local data = kit[id]
        if not data or not room(id) then return false end
        local scale: number
        if lay == "shrub" then
            scale = BiomePlacement.smallScale(data, u)
        else
            local range = BiomePlacement.Scales.groundcover
            scale = range[1] + (range[2] - range[1]) * u
        end
        local r = math.max(data.extent[1], data.extent[3]) * .5 * scale
        if BiomePlacement.pathClearance(x, z) < (if lay == "shrub" then math.max(1.5, r * BiomePlacement.SmallBand.pathShare) else 1.5) then return false end
        if BiomePlacement.keepOutClearance(x, z, false) < 0 or BiomePlacement.keepOutClearance(x, z, true) < FR.plazaMargin then return false end
        if inWater(x, z, 1.5) or BiomePlacement.slope(height, x, z) > (if lay == "shrub" then 34 else 30) then return false end
        if not clear(x, z, if lay == "shrub" then r * BiomePlacement.SmallBand.spacingShare else 1.4, false) then return false end
        add(id, x, z, hash(seed, FL, a, b, 55) * math.pi * 2, scale, lay, if lay == "shrub" then .02 + .03 * u else .03, biome)
        placed[#placed].fill = true
        return true
    end
    -- 3. path shoulders
    local SH = FR.shoulder
    for pi, path in BiomePlacement.Paths do
        for si = 1, #path.points - 1 do
            local p0, p1 = path.points[si], path.points[si + 1]
            local dx, dz = p1[1] - p0[1], p1[2] - p0[2]
            local len = math.sqrt(dx * dx + dz * dz)
            if len > 1 then
                local nx, nz = -dz / len, dx / len
                for k = 0, math.floor(len / SH.step) do
                    local t = math.min(len, (k + hash(seed, FL, pi, si * 512 + k, 60) * .8) * SH.step)
                    local cx, cz = p0[1] + dx / len * t, p0[2] + dz / len * t
                    for side = -1, 1, 2 do
                        local s = if side < 0 then 1 else 2
                        local o = SH.inner + (SH.outer - SH.inner) * hash(seed, FL, pi, si * 512 + k, 61 + s)
                        local x, z = cx + nx * side * (path.width + o), cz + nz * side * (path.width + o)
                        if field(seed, 13, x, z, SH.gapScale) >= SH.gate and hash(seed, FL, pi, si * 512 + k, 63 + s) < SH.keep and dry(x, z) then
                            local roll = hash(seed, FL, pi, si * 512 + k, 65 + s)
                            local ka, kb = pi * 100 + s, si * 512 + k
                            if roll < SH.shrub then
                                soft(x, z, ka, kb, false)
                            elseif roll < SH.shrub + SH.cover then
                                if soft(x, z, ka, kb, true) and hash(seed, FL, ka, kb, 67) < .5 then
                                    local a = hash(seed, FL, ka, kb, 68) * math.pi * 2
                                    soft(x + math.cos(a) * 3, z + math.sin(a) * 3, ka, kb + 100000, true)
                                end
                            elseif roll < SH.shrub + SH.cover + SH.tree then
                                local far = path.width + SH.treeOff[1] + (SH.treeOff[2] - SH.treeOff[1]) * hash(seed, FL, ka, kb, 69)
                                local tx, tz = cx + nx * side * far, cz + nz * side * far
                                if dry(tx, tz) then
                                    local biome, def, h = site(tx, tz, ka, kb)
                                    if not (h > 52 and biome ~= "conifer") and hash(seed, FL, ka, kb, 70) <= math.clamp(def.tree / FR.accept, 0, 1) then
                                        local family = pick(def.trees, hash(seed, FL, ka, kb, 71))
                                        local id = BiomePlacement.substitute("world_tree_" .. family .. "_s", kit, meshes)
                                        local data = kit[id]
                                        if data and room(id) then
                                            local scale = FR.line.scale[1] + (FR.line.scale[2] - FR.line.scale[1]) * hash(seed, FL, ka, kb, 72)
                                            local r = math.max(data.extent[1], data.extent[3]) * .5 * scale
                                            if treeSpot(tx, tz, r, r * .42, FR.trunkOff) then
                                                local before = #placed
                                                add(id, tx, tz, hash(seed, FL, ka, kb, 73) * math.pi * 2, scale, "tree", .03, biome)
                                                mark(before)
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    -- 4. grove floor: clumps and a few shrubs round every tree the fill added, ground cover under the older groves too (FR.floor share of them)
    local all: {Placement} = {}
    for _, p in placed do if p.layer == "tree" then table.insert(all, p) end end
    local isFresh: {[Placement]: boolean} = {}
    for _, p in fresh do isFresh[p] = true end
    for i, tree in all do
        local reach = tree.radius / .42 -- the crown radius
        local ka, kb = i, math.floor(tree.x * 4) + 7
        local fr = isFresh[tree]
        for c = 1, FR.floor.count do
            if hash(seed, FL, ka, kb, 80 + c) < (if fr then FR.floor.fresh else FR.floor.old) then
                local a = hash(seed, FL, ka, kb, 84 + c) * math.pi * 2
                local d = reach * (FR.floor.reach[1] + (FR.floor.reach[2] - FR.floor.reach[1]) * hash(seed, FL, ka, kb, 88 + c))
                soft(tree.x + math.cos(a) * d, tree.z + math.sin(a) * d, ka, kb * 4 + c, true)
            end
        end
        if fr and hash(seed, FL, ka, kb, 92) < FR.floor.shrub then
            local a = hash(seed, FL, ka, kb, 93) * math.pi * 2
            local d = reach * (.7 + .5 * hash(seed, FL, ka, kb, 94))
            soft(tree.x + math.cos(a) * d, tree.z + math.sin(a) * d, ka, kb * 4 + 9, false)
        end
    end
    BiomePlacement.FillReserved = {}
end

-- BD-1381 jungle-only layer (docs/251 s3: jungle open 15-25 %, "tall canopy groups, big ferns; deep but never a solid wall"). The biome rotation can
-- only HIDE shared placements, so the jungle stayed as open as the meadow. This pass runs LAST (every older placement keeps its exact position) and
-- adds big canopy crowns and big ferns / bushes where the ground is still open, marked jungle = true: Arena tags them KitJungle and the client biome
-- swap shows them only in the jungle (VegetationV2.kitHidden jungleOnly; BiomeService switches their trunk colliders off elsewhere).
-- Coverage is judged with the same 8 x 8 stud cells as tools/placement_map.py (crowns .8 of their radius, shrubs and rocks full): a piece is placed
-- only when it covers at least `gain` still-open cells, so the parts go where the holes are (big crowns first, then ferns and bushes in what is
-- left). Trails, the centre zone ring, landmarks, the lagoon, clearings and the food hill-top ambers stay clear like for every other prop; a noise
-- field keeps glades open and trunks stand well off the trails, so the sight lines along them stay (never a solid wall). Own piece caps (not
-- the shared part budget; tools/verify_world_budget.py has the numbers).
-- BD-1381: foods stay readable and reachable under the jungle-only layer. Arena (and the offline dump) hand in the food map the server really uses;
-- BiomePlacement.foodMap turns a decoded WorldLayer into a (x, z, r) -> "a food lies within r studs" test (16-stud buckets).
BiomePlacement.FoodNear = nil :: ((number, number, number) -> boolean)?
function BiomePlacement.foodMap(layer: any, WorldLayer: any): (number, number, number) -> boolean
    local buckets: {[number]: {{number}}} = {}
    WorldLayer.forEachNonZero(layer, function(ix: number, iz: number, value: number)
        local x, z = WorldLayer.centreOf(layer, ix, iz)
        local k = math.floor(x / 16) * 4096 + math.floor(z / 16)
        buckets[k] = buckets[k] or {}
        table.insert(buckets[k], {x, z})
    end)
    return function(x: number, z: number, r: number): boolean
        local gx, gz, reach = math.floor(x / 16), math.floor(z / 16), math.ceil(r / 16)
        for ix = gx - reach, gx + reach do
            for iz = gz - reach, gz + reach do
                for _, f in buckets[ix * 4096 + iz] or {} do
                    if (f[1] - x) ^ 2 + (f[2] - z) ^ 2 < r * r then return true end
                end
            end
        end
        return false
    end
end
function BiomePlacement.jungleLayer(JR: any, placed: {Placement}, ctx: any)
    BiomePlacement.FillReserved = ctx.reserved or {}
    local seed, extent, height, kit, meshes, clearings = ctx.seed, ctx.extent, ctx.height, ctx.kit, ctx.meshes, ctx.clearings
    local clear, inWater, add = ctx.clear, ctx.inWater, ctx.add
    local foodNear = BiomePlacement.FoodNear or function(_x: number, _z: number, _r: number): boolean return false end
    local hash = BiomePlacement.hash
    local JL = 130 -- hash stream of this pass
    local CELL = 8
    local occ: {[number]: boolean} = {}
    local function cellsIn(x: number, z: number, r: number, fn: (number, number, number) -> ())
        local k = math.ceil(r / CELL)
        local cx, cz = math.floor(x / CELL), math.floor(z / CELL)
        for ix = cx - k, cx + k do
            for iz = cz - k, cz + k do
                local dx, dz = (ix + .5) * CELL - x, (iz + .5) * CELL - z
                if dx * dx + dz * dz <= r * r then fn(ix * 8192 + iz, (ix + .5) * CELL, (iz + .5) * CELL) end
            end
        end
    end
    local function footprint(p: Placement): number
        local e = kit[p.id].extent
        return math.max(e[1], e[3]) * .5 * p.scale * (if p.layer == "tree" or p.layer == "colossal" then .8 else 1)
    end
    for _, p in placed do
        if p.layer == "tree" or p.layer == "colossal" or p.layer == "shrub" or p.layer == "rock" or p.layer == "log" then
            cellsIn(p.x, p.z, footprint(p), function(k) occ[k] = true end)
        end
    end
    local plazaMargin = JR.plazaMargin
    -- solid pieces (trunks, rocks, landmarks, logs) in 40-stud buckets: a crown may reach over ferns and ground cover, only trunks keep apart
    local solidGrid: {[number]: {{number}}} = {}
    local function solidAdd(x: number, z: number, r: number)
        local k = math.floor(x / 40) * 4096 + math.floor(z / 40)
        solidGrid[k] = solidGrid[k] or {}
        table.insert(solidGrid[k], {x, z, r})
    end
    for _, p in placed do
        if p.layer == "tree" or p.layer == "colossal" or p.layer == "rock" or p.layer == "log" or p.layer == "landmark" then solidAdd(p.x, p.z, p.radius) end
    end
    -- BD-1549: tree crowns (radius, height) in 64-stud buckets; a jungle crown may not grow through any of them (BiomePlacement.crownClash)
    local crownGrid: {[number]: {{number}}} = {}
    local maxCrown = 0
    local function crownAdd(x: number, z: number, r: number, h: number)
        maxCrown = math.max(maxCrown, r)
        local k = math.floor(x / 64) * 4096 + math.floor(z / 64)
        crownGrid[k] = crownGrid[k] or {}
        table.insert(crownGrid[k], {x, z, r, h})
    end
    for _, p in placed do
        if (p.layer == "tree" or p.layer == "colossal") and kit[p.id] then
            local e = kit[p.id].extent
            crownAdd(p.x, p.z, math.max(e[1], e[3]) * .5 * p.scale, e[2] * p.scale)
        end
    end
    local function crownFree(x: number, z: number, r: number, h: number): boolean
        -- a clash needs d < the bigger crown radius
        local gx, gz, reach = math.floor(x / 64), math.floor(z / 64), math.ceil(math.max(r, maxCrown) / 64)
        for ix = gx - reach, gx + reach do
            for iz = gz - reach, gz + reach do
                for _, c in crownGrid[ix * 4096 + iz] or {} do
                    if BiomePlacement.crownClash(r, h, c[3], c[4], math.sqrt((c[1] - x) ^ 2 + (c[2] - z) ^ 2), BiomePlacement.JungleCrownRule) then return false end
                end
            end
        end
        return true
    end
    local function solidFree(x: number, z: number, r: number): boolean
        local gx, gz = math.floor(x / 40), math.floor(z / 40)
        for ix = gx - 1, gx + 1 do
            for iz = gz - 1, gz + 1 do
                for _, s in solidGrid[ix * 4096 + iz] or {} do
                    local need = (r + s[3]) * JR.trunkGap
                    if (s[1] - x) ^ 2 + (s[2] - z) ^ 2 < need * need then return false end
                end
            end
        end
        return true
    end
    -- open cells a footprint at (x, z, r) would newly cover: buildable ground only (off the trails, outside the keep-outs and the plaza ring)
    local function gain(x: number, z: number, r: number): number
        local n = 0
        cellsIn(x, z, r, function(k, cx, cz)
            if not occ[k] and BiomePlacement.pathClearance(cx, cz) >= 0 and BiomePlacement.keepOutClearance(cx, cz, true) >= plazaMargin then n += 1 end
        end)
        return n
    end
    local function take(x: number, z: number, r: number) cellsIn(x, z, r, function(k) occ[k] = true end) end
    local function dry(x: number, z: number): boolean
        return height(x, z) >= JR.minHeight and math.max(math.abs(x), math.abs(z)) < extent - 8
    end
    local cells = math.floor(2 * extent / JR.cell)
    local cand = {}
    for ix = 0, cells - 1 do
        for iz = 0, cells - 1 do
            local x = -extent + (ix + hash(seed, JL, ix, iz, 1)) * JR.cell
            local z = -extent + (iz + hash(seed, JL, ix, iz, 2)) * JR.cell
            if dry(x, z) and field(seed, 17, x, z, JR.glade.scale) >= JR.glade.gate and BiomePlacement.keepOutClearance(x, z, true) >= plazaMargin then
                table.insert(cand, {x = x, z = z, ix = ix, iz = iz, u = hash(seed, JL, ix, iz, 3)})
            end
        end
    end
    table.sort(cand, function(p, q) return p.u < q.u end)
    local mark = function() placed[#placed].jungle = true end
    -- 1. canopy crowns: big trees where at least JR.treePasses[pass] open cells lie under the crown
    local trees = 0
    for pass, minGain in JR.treePasses do
        for _, c in cand do
            if trees >= JR.maxTrees then break end
            local x, z, ix, iz = c.x, c.z, c.ix + pass * 4096, c.iz
            local id = BiomePlacement.substitute(pick(JR.trees, hash(seed, JL, ix, iz, 4)), kit, meshes)
            local data = kit[id]
            if data then
                local scale = JR.treeScale[1] + (JR.treeScale[2] - JR.treeScale[1]) * hash(seed, JL, ix, iz, 5)
                local r = math.max(data.extent[1], data.extent[3]) * .5 * scale
                local sb = r * .42
                if BiomePlacement.pathClearance(x, z) >= sb * .7 + JR.trunkOff and BiomePlacement.keepOutClearance(x, z, true) >= r * .5 + plazaMargin
                    and math.max(math.abs(x), math.abs(z)) + r <= extent and not inWater(x, z, r * .5)
                    and not BiomePlacement.inClearing(clearings, x, z, 0) and BiomePlacement.slope(height, x, z) <= 32
                    and not BiomePlacement.reserved(x, z, r * .6) and solidFree(x, z, sb) and gain(x, z, r * .8) >= minGain
                    and not foodNear(x, z, BiomePlacement.colliderReach(data, scale) + 1.6) and crownFree(x, z, r, data.extent[2] * scale) then
                    add(id, x, z, hash(seed, JL, ix, iz, 6) * math.pi * 2, scale, "tree", .03, "fern")
                    mark()
                    crownAdd(x, z, r, data.extent[2] * scale)
                    take(x, z, r * .8)
                    solidAdd(x, z, sb)
                    trees += 1
                end
            end
        end
    end
    -- 2. big ferns, bushes and horsetails in the holes the crowns left (soft pieces: never on a trail edge, spaced like the Small band)
    local shrubs = 0
    for pass, minGain in JR.shrubPasses do
        for _, c in cand do
            if shrubs >= JR.maxShrubs then break end
            local x, z, ix, iz = c.x, c.z, c.ix + pass * 4096, c.iz
            local id = BiomePlacement.substitute(pick(JR.shrubs, hash(seed, JL, ix, iz, 14)), kit, meshes)
            local data = kit[id]
            if data then
                local scale = BiomePlacement.smallScale(data, .35 + .65 * hash(seed, JL, ix, iz, 15))
                local r = math.max(data.extent[1], data.extent[3]) * .5 * scale
                if BiomePlacement.pathClearance(x, z) >= math.max(2.5, r * BiomePlacement.SmallBand.pathShare) and BiomePlacement.keepOutClearance(x, z, false) >= 0
                    and not inWater(x, z, 1.5) and BiomePlacement.slope(height, x, z) <= 34 and not BiomePlacement.inClearing(clearings, x, z, 0)
                    and not BiomePlacement.reserved(x, z, r * .6) and clear(x, z, r * BiomePlacement.SmallBand.spacingShare, false) and gain(x, z, r) >= minGain and not foodNear(x, z, r * .7) then
                    add(id, x, z, hash(seed, JL, ix, iz, 16) * math.pi * 2, scale, "shrub", .02 + .03 * hash(seed, JL, ix, iz, 17), "fern")
                    mark()
                    take(x, z, r)
                    shrubs += 1
                end
            end
        end
    end
    -- 3. hibiscus and grass clumps at the feet of the new crowns (flat ground cover, no collider)
    local made = 0
    local feet: {Placement} = {}
    for _, p in placed do if p.jungle and p.layer == "tree" then table.insert(feet, p) end end
    for i, tree in feet do
        if made >= JR.maxCover then break end
        if hash(seed, JL, i, 1, 20) < JR.coverShare then
            local id = BiomePlacement.substitute(pick(JR.cover, hash(seed, JL, i, 1, 21)), kit, meshes)
            if kit[id] then
                local a = hash(seed, JL, i, 1, 22) * math.pi * 2
                local d = tree.radius / .42 * (.35 + .5 * hash(seed, JL, i, 1, 23))
                local x, z = tree.x + math.cos(a) * d, tree.z + math.sin(a) * d
                local range = BiomePlacement.Scales.groundcover
                local scale = range[1] + (range[2] - range[1]) * hash(seed, JL, i, 1, 24)
                if dry(x, z) and BiomePlacement.pathClearance(x, z) >= 1.5 and BiomePlacement.keepOutClearance(x, z, false) >= 0
                    and BiomePlacement.keepOutClearance(x, z, true) >= plazaMargin and not inWater(x, z, 1.5) and BiomePlacement.slope(height, x, z) <= 30
                    and clear(x, z, 1.4, false) and not foodNear(x, z, 1.6) then
                    add(id, x, z, hash(seed, JL, i, 1, 25) * math.pi * 2, scale, "groundcover", .03, "fern")
                    mark()
                    made += 1
                end
            end
        end
    end
    BiomePlacement.FillReserved = {}
end

-- An id with no uploaded mesh swaps to another size of the same family that has one (a missing upload must not
-- bring back ~100-part native models); with no mesh info at all (offline native budget) nothing changes.
function BiomePlacement.substitute(id: string, kit, meshes): string
    if meshes[id] or next(meshes) == nil then return id end
    local base = string.match(id, "^(.*)_[sml]$")
    if base then
        for _, size in {"m", "s", "l"} do
            local alt = base .. "_" .. size
            if meshes[alt] and kit[alt] then return alt end
        end
    end
    return id
end
-- Parts one placement adds to the world: 1 MeshPart (or 2 wedges per triangle of the native fallback) + collider boxes.
function BiomePlacement.partCost(id: string, kit, meshes): number
    local data = kit[id]
    return (if meshes[id] then 1 else 2 * data.triangles) + #data.colliders
end
function BiomePlacement.parts(placed: {Placement}, kit, meshes): number
    local total = 0
    for _, p in placed do total += BiomePlacement.partCost(p.id, kit, meshes or {}) end
    return total
end
function BiomePlacement.triangles(placed: {Placement}, kit): number
    local total = 0
    for _, p in placed do total += kit[p.id].triangles end
    return total
end
return BiomePlacement
