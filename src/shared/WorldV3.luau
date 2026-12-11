--!strict
-- BD-1208 world redesign, step 1 (docs/241 W1-W3): a round island with a beach and soft cliffs, one spawn plaza in the middle,
-- five spoke paths and a ring road, and five readable zones around the plaza (meadow, broadleaf forest, pine hill, palm beach with
-- a lagoon, volcano corner). Pure math, no Instances: IslandLayout and BiomeMap switch to these functions while
-- Config.WorldV3Enabled is true, so the terrain painter, the prop grammar, food, spawn and NPCs all read the same island.
-- Every number is PROVISIONAL (LEAD, docs/241 s4); the plan picture is docs/evidence/2026-11-15-world/map-plan-v1.png.
-- BD-1371 (owner 2026-12-03 "thinner paths, and center zone, more organic map"): version 2. The spokes are curving trails (a smooth sideways
-- offset from two fixed sine octaves, zero where the trail leaves the plaza and where it reaches its landmark), half width 3.5-5 varying along
-- the trail, the ring road is an irregular loop (radius bent by three fixed octaves, +-20 studs), and the paved plaza is a small disc (30) inside
-- a planted centre zone (CentreRadius) with one centrepiece (Centrepiece). Deterministic: fixed numbers only, the same on server, client and tools.
local WorldV3 = {}
WorldV3.Version = 2
WorldV3.CenterX, WorldV3.CenterZ = 0, 30 -- the spawn plaza (IslandLayout.SpawnZ)
WorldV3.CoastRadius = 352 -- mean coast radius; the arena boundary square is 416, so the corners and edges are sea
WorldV3.PlazaRadius = 30 -- BD-1371: the paved spawn disc (was 72); 25 studs round the spawn stay clear
WorldV3.CentreRadius = 72 -- BD-1371: the planted centre zone round the plaza (beds, groves, the centrepiece; the plaza hub stalls stand in it)
WorldV3.RingRadius = 205 -- mean radius of the ring road; WorldV3.ringRadius bends it
WorldV3.PathHalfWidth = 4.25 -- BD-1371: mean half width (was 7); WorldV3.trailHalfWidth / ringHalfWidth vary it inside PathHalfWidthRange
WorldV3.PathHalfWidthRange = {3.5, 5}
-- BD-1371: the biggest dino must fit on every trail. A grown dino is scaled up, so its hip width is checked against the narrowest trail by
-- tools/verify_organic_paths.py (ScaleLadder max scale x the rig hip width).
WorldV3.SeaLevel = 0
-- Sea floor: the lowest floor and its drop per stud out from the coast. BD-1220 (Config.RealSeaEnabled, Shared/WorldSea) deepens it.
WorldV3.SeaFloor, WorldV3.SeaSlope = -6, .22

-- Zones are angular sectors around the plaza (degrees, atan2(z - 30, x), the plan's layout). biome = the existing prop grammar id.
WorldV3.Zones = {
    {id = "meadow", name = "Flower Meadow", biome = "meadow", from = -60, to = 30},
    {id = "forest", name = "Broadleaf Forest", biome = "fern", from = 30, to = 110},
    {id = "pine", name = "Pine Hill", biome = "conifer", from = 110, to = 180},
    {id = "beach", name = "Palm Beach", biome = "badlands", from = 180, to = 250},
    {id = "volcano", name = "Volcano Corner", biome = "volcanic", from = 250, to = 300},
}
-- Spoke trails from the plaza: angle and the radius where each ends (short where it meets the volcano or the pine hill).
-- BD-1371: bend = the sideways swing of the trail, two sine octaves {amp1, wavelength1, phase1, amp2, wavelength2, phase2} (studs, studs,
-- radians) along the walk out from the plaza edge, faded by sin^2 over the trail (WorldV3.trailOffset), so every trail leaves the plaza
-- straight and arrives straight at its landmark. Long wavelengths only: bends, never zig-zags (tools/verify_organic_paths.py).
WorldV3.Spokes = {
    {angle = -15, to = 262, bend = {22, 190, 1.2, 2.5, 95, 2.2}},
    {angle = 70, to = 236, bend = {-17, 185, 1.4, 2, 96, .3}},
    {angle = 145, to = 200, bend = {18, 160, 1.6, 2, 90, 1.1}},
    {angle = 215, to = 238, bend = {-20, 185, 1.3, 2.5, 96, 2.7}},
    {angle = 275, to = 165, bend = {12, 190, 1.7, 1.5, 100, .6}},
}
-- BD-1371: the ring road radius is bent by three slow octaves {amp, waves per turn, phase}: an irregular loop, +-20 studs at most.
WorldV3.RingBend = {{11, 2, .7}, {6, 3, 2.1}, {3, 5, .3}}
-- BD-1371: the centrepiece of the centre zone: an EXISTING generated mesh (the V3 food egg in its twig nest, WorldGeneratedMeshes.Landmarks
-- landmark_v3_hatchery_egg) scaled up as a hatchery-egg monument. It stands off the spawn (25 studs clear) in the open south-west sector between
-- the beach and the volcano trails, where the island spawn faces (-Z). A Blender centrepiece (BD-1281) can replace the mesh on the same spot.
-- BD-1470 (owner 2026-12-11): no monument any more; the spot stays an open clearing (key = nil: no mesh is placed).
WorldV3.Centrepiece = {key = nil, angle = 244, r = 46, radius = 13}
-- BD-1371: planting beds of the centre zone (polar angle, radius from the plaza centre, bed radius, kind): groves (a small tree group with
-- shrubs and flowers at its feet), shrub beds and flower beds, an irregular ring broken by the five trail mouths, mostly behind the four plaza hub
-- stalls (PlazaHubLayout.Radius 46) so the shops get a green backdrop, clear of the spawn herd and the centrepiece (tools/verify_organic_paths.py
-- checks every gap). BiomePlacement.centreBeds plants them.
WorldV3.CentreBeds = {
    {0, 62, 4, "flowers"}, {15, 65, 7, "grove"}, {48, 56, 6, "flowers"}, {100, 66, 6, "grove"}, {126, 56, 6, "grove"},
    {172, 65, 6, "shrubs"}, {192, 66, 5, "flowers"}, {232, 66, 5, "shrubs"}, {256, 66, 6, "grove"}, {292, 69, 4, "flowers"},
    {300, 68, 5, "shrubs"}, {322, 66, 6, "grove"},
}
-- Landmark sites (W4; the models arrive in step 3). r = distance from the plaza centre. Each spoke path ends at its landmark.
WorldV3.Landmarks = {
    {id = "giant_tree", zone = "forest", angle = 70, r = 268},
    {id = "waterfall", zone = "pine", angle = 150, r = 262},
    {id = "lagoon_arch", zone = "beach", angle = 213, r = 285},
    {id = "volcano", zone = "volcano", angle = 275, r = 300},
    {id = "fossil_statue", zone = "meadow", angle = -15, r = 292},
}
local function polar(angle: number, r: number): (number, number)
    local a = math.rad(angle)
    return WorldV3.CenterX + math.cos(a) * r, WorldV3.CenterZ + math.sin(a) * r
end
WorldV3.polar = polar
local PINE_X, PINE_Z = polar(148, 278)
local VOLCANO_X, VOLCANO_Z = polar(275, 300)
local LAGOON_X, LAGOON_Z = polar(212, 285)
-- The lagoon is a flat water disc like the old pools (decorative water; food and NPCs keep out of it).
WorldV3.Pools = {{x = LAGOON_X, z = LAGOON_Z, rx = 48, rz = 36, level = -.6}}

local function smoothstep(a: number, b: number, x: number): number
    local t = math.clamp((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
end
local function lerp(a: number, b: number, t: number): number return a + (b - a) * t end
local function angleOf(x: number, z: number): number
    return math.deg(math.atan2(z - WorldV3.CenterZ, x - WorldV3.CenterX))
end
-- Angular distance in degrees, wrapped to [0, 180].
local function angDist(a: number, b: number): number
    return math.abs((a - b + 540) % 360 - 180)
end

-- Coast radius for an angle (degrees): a rounded shape with two slow wobbles, never a square edge (W1).
function WorldV3.coast(angle: number): number
    local a = math.rad(angle)
    return WorldV3.CoastRadius + 20 * math.sin(a * 3 + .4) + 12 * math.cos(a * 5 + 1.1) + 6 * math.sin(a * 9 + 2.3)
end

-- Which zone sector an angle falls into, with a noisy border so the sectors never meet on a straight line.
function WorldV3.zoneAt(x: number, z: number): any
    local warp = math.noise(x / 90, z / 90, 31.7) * 16
    local a = angleOf(x, z) + warp
    for _, zone in WorldV3.Zones do
        if angDist(a, (zone.from + zone.to) / 2) <= (zone.to - zone.from) / 2 then return zone end
    end
    return WorldV3.Zones[1] -- the meadow covers the gap between the volcano (300) and its own start (-60 = 300)
end

-- BD-1371 trail geometry. A trail is described in its spoke's frame: `along` = studs out from the plaza centre on the spoke line, the trail
-- centre line sits trailOffset(spoke, along) studs to the left of it. Studs, degrees for angles.
local function bendWave(b: {number}, s: number): number
    return b[1] * math.sin(2 * math.pi * s / b[2] + b[3]) + b[4] * math.sin(2 * math.pi * s / b[5] + b[6])
end
function WorldV3.trailOffset(spoke: any, along: number): number
    local b = spoke.bend
    if not b then return 0 end
    local len = spoke.to - WorldV3.PlazaRadius
    local t = (along - WorldV3.PlazaRadius) / len
    if t <= 0 or t >= 1 then return 0 end
    local env = math.sin(math.pi * t) ^ 2 -- 0 with a flat slope at both ends: out of the plaza and into the end clearing straight, gentle on short trails
    return env * bendWave(b, along - WorldV3.PlazaRadius)
end
-- d offset / d along (central difference; the offset is smooth, so this is exact enough for widths and facing).
function WorldV3.trailSlope(spoke: any, along: number): number
    return (WorldV3.trailOffset(spoke, along + .5) - WorldV3.trailOffset(spoke, along - .5))
end
local function spokeAxes(spoke: any): (number, number)
    local a = math.rad(spoke.angle)
    return math.cos(a), math.sin(a)
end
-- World (x, z) of a point `across` studs to the LEFT of the trail centre line (negative = right), at `along` on the spoke, measured square to
-- the trail (its local normal), and the unit direction of the walk out there (tx, tz).
function WorldV3.trailPoint(spoke: any, along: number, across: number): (number, number, number, number)
    local ux, uz = spokeAxes(spoke)
    local vx, vz = -uz, ux
    local o, k = WorldV3.trailOffset(spoke, along), WorldV3.trailSlope(spoke, along)
    local n = math.sqrt(1 + k * k)
    local tx, tz = (ux + vx * k) / n, (uz + vz * k) / n
    local nx, nz = -tz, tx
    return WorldV3.CenterX + ux * along + vx * o + nx * across, WorldV3.CenterZ + uz * along + vz * o + nz * across, tx, tz
end
-- Half width of a trail at `along`: 3.5-5 studs, two slow waves per trail, a small flare into the plaza and a small clearing at its end.
function WorldV3.trailHalfWidth(spoke: any, along: number): number
    local k = spoke.angle * .031
    local base = WorldV3.PathHalfWidth + .5 * math.sin(along / 23 + k * 1.7) + .25 * math.sin(along / 9.7 + k * .9)
    local mouth = 1 - smoothstep(WorldV3.PlazaRadius, WorldV3.PlazaRadius + 14, along)
    return base + mouth * 2 + smoothstep(spoke.to - 30, spoke.to, along) * 2.5
end
-- Ring road radius at a polar angle (degrees) and its half width there.
function WorldV3.ringRadius(angle: number): number
    local a = math.rad(angle)
    local r = WorldV3.RingRadius
    for _, b in WorldV3.RingBend do r += b[1] * math.sin(b[2] * a + b[3]) end
    return r
end
local function ringSlope(angle: number): number -- d radius / d angle (studs per radian)
    local a = math.rad(angle)
    local s = 0
    for _, b in WorldV3.RingBend do s += b[1] * b[2] * math.cos(b[2] * a + b[3]) end
    return s
end
function WorldV3.ringHalfWidth(angle: number): number
    local a = math.rad(angle)
    return WorldV3.PathHalfWidth + .5 * math.sin(a * 5 + 1.1) + .25 * math.sin(a * 13 + .4)
end
-- Distance from (x, z) to the ring road centre line (first order: the radial gap over the slope of the loop) and the half width there.
function WorldV3.ringDistance(x: number, z: number): (number, number)
    local dx, dz = x - WorldV3.CenterX, z - WorldV3.CenterZ
    local r = math.sqrt(dx * dx + dz * dz)
    local angle = math.deg(math.atan2(dz, dx))
    local k = ringSlope(angle) / math.max(r, 1)
    return math.abs(r - WorldV3.ringRadius(angle)) / math.sqrt(1 + k * k), WorldV3.ringHalfWidth(angle)
end
-- Distance from (x, z) to one trail's centre line and the half width there; math.huge outside the trail's span (extra = studs past its end)
-- or further than `reach` studs from it (a quick reject, so the terrain painter stays fast).
function WorldV3.trailDistance(spoke: any, x: number, z: number, extra: number?, reach: number?): (number, number)
    local dx, dz = x - WorldV3.CenterX, z - WorldV3.CenterZ
    local ux, uz = spokeAxes(spoke)
    local along = dx * ux + dz * uz
    if along <= WorldV3.PlazaRadius - 6 or along >= spoke.to + (extra or 0) then return math.huge, 0 end
    local across = -dx * uz + dz * ux
    local b = spoke.bend
    if reach and math.abs(across) > reach + (if b then math.abs(b[1]) + math.abs(b[4]) else 0) then return math.huge, 0 end
    local k = WorldV3.trailSlope(spoke, along)
    return math.abs(across - WorldV3.trailOffset(spoke, along)) / math.sqrt(1 + k * k), WorldV3.trailHalfWidth(spoke, along)
end
-- BD-1371: the trail and ring centre lines as polylines (about `step` studs apart), for corridors, maps and checks. Built on demand, cached.
local lineCache: {[number]: {{points: {{number}}, kind: string, spoke: any?}}} = {}
function WorldV3.centreLines(step: number?): {{points: {{number}}, kind: string, spoke: any?}}
    local s = step or 8
    if lineCache[s] then return lineCache[s] end
    local out = {}
    for _, spoke in WorldV3.Spokes do
        local pts = {{WorldV3.CenterX, WorldV3.CenterZ}}
        local n = math.max(2, math.ceil((spoke.to - WorldV3.PlazaRadius) / s))
        for i = 0, n do
            local x, z = WorldV3.trailPoint(spoke, WorldV3.PlazaRadius + (spoke.to - WorldV3.PlazaRadius) * i / n, 0)
            table.insert(pts, {x, z})
        end
        table.insert(out, {points = pts, kind = "trail", spoke = spoke})
    end
    local ring = {}
    local n = math.ceil(2 * math.pi * WorldV3.RingRadius / s)
    for i = 0, n do
        local angle = 360 * i / n
        table.insert(ring, {polar(angle, WorldV3.ringRadius(angle))})
    end
    table.insert(out, {points = ring, kind = "ring"})
    lineCache[s] = out
    return out
end
-- Where each trail crosses the ring road (trails that reach it): {x, z, spoke}.
function WorldV3.junctions(): {{any}}
    local out = {}
    for _, spoke in WorldV3.Spokes do
        local function gap(along: number): number
            local x, z = WorldV3.trailPoint(spoke, along, 0)
            local dx, dz = x - WorldV3.CenterX, z - WorldV3.CenterZ
            return math.sqrt(dx * dx + dz * dz) - WorldV3.ringRadius(math.deg(math.atan2(dz, dx)))
        end
        local lo, hi = WorldV3.PlazaRadius, spoke.to
        if gap(hi) > 0 then
            for _ = 1, 40 do
                local mid = (lo + hi) / 2
                if gap(mid) > 0 then hi = mid else lo = mid end
            end
            local x, z = WorldV3.trailPoint(spoke, (lo + hi) / 2, 0)
            table.insert(out, {x, z, spoke})
        end
    end
    return out
end

-- 0..1: how much of (x, z) is path (trails + ring road), soft-edged (2 studs either side of the half width).
function WorldV3.path(x: number, z: number): number
    local d, w = WorldV3.ringDistance(x, z)
    local best = 1 - smoothstep(w - 2, w + 2, d)
    for _, spoke in WorldV3.Spokes do
        local ds, ws = WorldV3.trailDistance(spoke, x, z, 0, 12)
        if ds < ws + 2 then best = math.max(best, 1 - smoothstep(ws - 2, ws + 2, ds)) end
    end
    return best
end

-- True on the paved plaza (W2).
function WorldV3.inPlaza(x: number, z: number): boolean
    local dx, dz = x - WorldV3.CenterX, z - WorldV3.CenterZ
    return dx * dx + dz * dz < WorldV3.PlazaRadius * WorldV3.PlazaRadius
end
-- BD-1371: true inside the planted centre zone (the plaza included).
function WorldV3.inCentre(x: number, z: number): boolean
    local dx, dz = x - WorldV3.CenterX, z - WorldV3.CenterZ
    return dx * dx + dz * dz < WorldV3.CentreRadius * WorldV3.CentreRadius
end
-- BD-1371: world (x, z) of the centrepiece.
function WorldV3.centrepiecePoint(): (number, number)
    return polar(WorldV3.Centrepiece.angle, WorldV3.Centrepiece.r)
end

-- Signed distance inland from the coast (negative = sea).
function WorldV3.inland(x: number, z: number): number
    local dx, dz = x - WorldV3.CenterX, z - WorldV3.CenterZ
    return WorldV3.coast(angleOf(x, z)) - math.sqrt(dx * dx + dz * dz)
end

-- BD-1309: rolling relief amplitude per zone (studs) and the hill noise. Blended by angle so a zone border never steps.
WorldV3.Rolling = {meadow = 7, forest = 12, pine = 8, beach = 4, volcano = 5}
function WorldV3.rolling(x: number, z: number): number
    local a = angleOf(x, z) + math.noise(x / 90, z / 90, 31.7) * 16
    local wsum, amp = 0, 0
    for _, zone in WorldV3.Zones do
        local w = math.exp(-(angDist(a, (zone.from + zone.to) / 2) / 38) ^ 2)
        wsum += w
        amp += w * (WorldV3.Rolling[zone.id] or 6)
    end
    amp /= math.max(wsum, 1e-6)
    local n1 = math.noise(x / 85, z / 85, 41.3)
    local n2 = math.noise(x / 38, z / 38, 42.9)
    -- never a pit below the land (an inland pond), and the hills soften within ~30 studs of a path so the paths stay walkable
    return math.max(-1.5, amp * (1.7 * math.max(0, n1 + .12) ^ 1.25 + .45 * n2)) * (1 - .6 * WorldV3.pathNear(x, z))
end

-- 0..1: closeness to a path centre line (1 on the path, 0 from about 34 studs out), smooth, for softening relief next to the paths.
function WorldV3.pathNear(x: number, z: number): number
    local d = WorldV3.ringDistance(x, z)
    for _, spoke in WorldV3.Spokes do d = math.min(d, (WorldV3.trailDistance(spoke, x, z, 20, 42))) end
    return 1 - smoothstep(6, 34, d)
end

-- Land height before the coast and the plaza shape it (zone relief + gentle roll).
local function landHeight(x: number, z: number): number
    local h = 3 + math.noise(x / 70, z / 70, 14) * 2.2 + math.noise(x / 23, z / 23, 15) * .6
    local relief = 0
    -- Pine hill: one broad hill the conifers climb (soft cliff to the sea on its outer side).
    local dp = math.sqrt((x - PINE_X) ^ 2 + (z - PINE_Z) ^ 2)
    relief += 42 * math.exp(-(dp / 100) ^ 2 * 1.4)
    -- Volcano: a cone with a shallow crater, readable from everywhere (W4).
    local dv = math.sqrt((x - VOLCANO_X) ^ 2 + (z - VOLCANO_Z) ^ 2)
    relief += 82 * math.max(0, 1 - dv / 122) ^ 1.5
    if dv < 18 then relief -= (18 - dv) * 1.2 end
    -- Broadleaf forest: two soft hills.
    for _, hill in {{70, 175, 11, 70}, {98, 295, 9, 60}} do
        local hx, hz = polar(hill[1], hill[2])
        relief += hill[3] * math.exp(-(((x - hx) ^ 2 + (z - hz) ^ 2) / hill[4] ^ 2) * 1.5)
    end
    -- The ring road cuts a gentle pass where it meets a hill's foot.
    h += relief * (1 - .85 * (1 - smoothstep(9, 34, (WorldV3.ringDistance(x, z)))))
    -- Palm beach: low and flat, with the lagoon basin.
    local zone = WorldV3.zoneAt(x, z)
    if zone.id == "beach" then h = lerp(h, 1.6, .6) end
    -- BD-1309 (owner 2026-11-23 "map looks really boring and flat"): rolling hills over the whole island (dunes on the beach, after its
    -- flattening). Mostly bumps up (hills, not pits), two noise octaves, amplitude blended between zone centres so no zone border steps;
    -- softened next to every path (WorldV3.pathNear), so the ring road and the spokes stay walkable.
    h += WorldV3.rolling(x, z)
    local dl = ((x - LAGOON_X) / 54) ^ 2 + ((z - LAGOON_Z) / 44) ^ 2
    h -= 7.5 * math.exp(-dl * 1.4)
    return h
end

function WorldV3.height(x: number, z: number): number
    local c = WorldV3.inland(x, z)
    if c < 0 then return math.max(WorldV3.SeaFloor, .4 + c * WorldV3.SeaSlope) end -- sea shelf: wade-able near the beach, deeper further out
    local a = angleOf(x, z)
    -- Soft cliffs where the pine hill and the volcano meet the sea; wide beaches elsewhere.
    local cliffy = math.max(1 - smoothstep(25, 45, angDist(a, 145)), 1 - smoothstep(20, 40, angDist(a, 275)))
    local beach = lerp(42, 12, cliffy)
    local h = landHeight(x, z)
    if c < beach then
        h = lerp(.4, 1.3, c / beach)
    else
        h = lerp(1.3, h, smoothstep(beach, beach + lerp(40, 16, cliffy), c))
    end
    -- Flat plaza with a soft lip into the meadow (BD-1371: the centre zone round the small plaza is a gentle bowl, the rolling hills start past it).
    local dx, dz = x - WorldV3.CenterX, z - WorldV3.CenterZ
    local r = math.sqrt(dx * dx + dz * dz)
    h = lerp(1.6, h, smoothstep(WorldV3.PlazaRadius - 4, WorldV3.CentreRadius + 42, r))
    -- Paths stay walkable: they lose the small bumps (not the hills).
    local p = WorldV3.path(x, z)
    if p > 0 then h -= math.noise(x / 23, z / 23, 15) * .6 * p end
    -- BD-1359: the lagoon basin is carved LAST, over the beach blend, the dunes and the paths (the old dip in landHeight was blended away to
    -- almost nothing by the beach flattening above and the +3 dunes, so the pond was sand).
    return WorldV3.carveLagoon(x, z, h, c)
end

-- BD-1359: distance of (x, z) from the lagoon centre in pool-ellipse units (1 = the rim that inPool and the Arena disc use; rx runs along world X).
function WorldV3.poolD(x: number, z: number): number
    local pool = WorldV3.Pools[1]
    local dx, dz = (x - pool.x) / pool.rx, (z - pool.z) / pool.rz
    return math.sqrt(dx * dx + dz * dz)
end
WorldV3.LagoonDepth = 3 -- studs below the water level at the centre of the basin
WorldV3.LagoonShore = 1.45 -- the sandy shore blends back into the land between d = 1 and this
-- BD-1359: the ground height with the lagoon basin owning every cell inside the pool ellipse (a smooth bowl, deepest at the centre, reaching the
-- pool level exactly at the rim) and a gentle shore up to LagoonShore; fades out towards the sea so the coast never steps. h = height before the
-- carve, c = WorldV3.inland(x, z).
function WorldV3.carveLagoon(x: number, z: number, h: number, c: number): number
    local d = WorldV3.poolD(x, z)
    if d >= WorldV3.LagoonShore then return h end
    local pool = WorldV3.Pools[1]
    local target
    if d < 1 then
        target = pool.level - WorldV3.LagoonDepth * (1 - d * d) + math.noise(x / 14, z / 14, 61.2) * .35 * (1 - d * d)
    else
        target = lerp(pool.level, h, smoothstep(1, WorldV3.LagoonShore, d))
    end
    return lerp(h, target, smoothstep(0, 14, c))
end

function WorldV3.inPool(x: number, z: number, margin: number): boolean
    if WorldV3.inland(x, z) < 10 + margin then return true end -- the sea and the wet edge of the beach
    for _, pool in WorldV3.Pools do
        local dx, dz = (x - pool.x) / (pool.rx + margin), (z - pool.z) / (pool.rz + margin)
        if dx * dx + dz * dz < 1 then return true end
    end
    return false
end
function WorldV3.poolProximity(x: number, z: number): number
    local pool = WorldV3.Pools[1]
    local dx, dz = (x - pool.x) / pool.rx, (z - pool.z) / pool.rz
    local d = math.sqrt(dx * dx + dz * dz) * math.min(pool.rx, pool.rz)
    return math.clamp(1 - (d - math.min(pool.rx, pool.rz)) / 30, 0, 1)
end

-- BiomeMap.weights replacement: per-biome weights (sum 1) and the dominant biome; the sector borders blend over ~30 degrees.
local ORDER = {"meadow", "fern", "conifer", "marsh", "badlands", "volcanic"}
function WorldV3.weights(x: number, z: number, h: number, _seed: number): ({[string]: number}, string)
    local s = {meadow = 0, fern = 0, conifer = 0, marsh = 0, badlands = 0, volcanic = 0}
    local warp = math.noise(x / 90, z / 90, 31.7) * 16
    local a = angleOf(x, z) + warp
    for _, zone in WorldV3.Zones do
        local half = (zone.to - zone.from) / 2
        local d = angDist(a, (zone.from + zone.to) / 2) - half
        s[zone.biome] = math.max(s[zone.biome], 1 - smoothstep(-12, 14, d))
    end
    -- The meadow also wraps the plaza, and the beach ring belongs to the beach biome everywhere.
    local dx, dz = x - WorldV3.CenterX, z - WorldV3.CenterZ
    local r = math.sqrt(dx * dx + dz * dz)
    s.meadow = math.max(s.meadow, 1 - smoothstep(WorldV3.CentreRadius + 24, WorldV3.CentreRadius + 74, r)) -- BD-1371: about the reach it had round the old plaza (92-142)
    local c = WorldV3.inland(x, z)
    s.badlands = math.max(s.badlands, 1 - smoothstep(10, 34, c))
    if h > 30 then s.conifer = math.max(s.conifer, s.fern) s.fern = 0 end
    local total, best, bestW = 0, "meadow", -1
    for _, id in ORDER do total += s[id] end
    if total <= 1e-9 then s.meadow, total = 1, 1 end
    for _, id in ORDER do
        s[id] /= total
        if s[id] > bestW then best, bestW = id, s[id] end
    end
    return s, best
end

-- Terrain surface override: plaza, paths, beach and sea floor (nil = let the biome bands pick).
function WorldV3.surface(x: number, z: number, h: number): string?
    if WorldV3.inPlaza(x, z) then return "Limestone" end
    if WorldV3.path(x, z) > .5 and h < 30 then return "Limestone" end
    local c = WorldV3.inland(x, z)
    if c < 0 or (c < 30 and h < 2.4) then return "Sand" end
    -- BD-1359: the lagoon bed and its low shore are soft sand (a gentle sandy shore, no grass under the water)
    local d = WorldV3.poolD(x, z)
    if d < 1.15 or (d < WorldV3.LagoonShore and h < 1.6) then return "Sand" end
    -- Volcano foot: warm dirt, not black basalt (the dark rock belongs to the cone itself).
    if h < 12 and WorldV3.zoneAt(x, z).id == "volcano" then return if math.noise(x / 30, z / 30, 6.1) > .1 then "Ground" else "Grass" end
    -- Palm beach inland: sunny grass with sandy patches (not a desert).
    if WorldV3.zoneAt(x, z).id == "beach" then
        return if math.noise(x / 46, z / 46, 4.4) > -.18 then "Sand" else "Grass"
    end
    return nil
end
-- The path/plaza colour (Limestone is unused elsewhere on the island) and a lighter beach sand.
WorldV3.Colors = {Limestone = {216, 186, 128}, Sand = {236, 216, 166}}
-- Step 2 (W5): grove centres per zone (polar angle, radius): trees gather here in clumps with open grass between.
WorldV3.Groves = {
    {70, 300}, {50, 200}, {95, 165}, {100, 300}, {35, 290}, -- broadleaf forest
    {130, 300}, {160, 225}, {175, 300}, {125, 200}, -- pine hill
    {195, 310}, {232, 250}, {245, 315}, {222, 330}, -- palm beach
    {-40, 200}, {10, 300}, -- meadow orchards
}
return WorldV3
