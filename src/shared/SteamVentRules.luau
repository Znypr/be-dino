--!strict
-- BD-1344 (docs/253 Volcano card, rank 2): the steam vents of the volcano biome. Pure data and functions, no Instances: SteamVentService (server:
-- the vent parts, the treats), client/SteamVent (glow, steam, the soft hop) and tools/verify_steam_vents.py read it.
-- Active only while BiomeRotation is on AND Config.BiomeIdentityEnabled (the identity base, like every play rule) AND Config.BiomeSteamVentsEnabled.
-- Every number is PROVISIONAL (LEAD, docs/253) until a Studio and phone check.
--
-- Time: the server clock only (GetServerTimeNow), so the server, every client and the tests agree on the same cycle with no messages.
-- A vent cycles every Period seconds (40-60, a different one per vent): it glows for Warn seconds, then PUFFS (steam burst, treats, the hop), then rests.
-- Egg pace (docs/119, docs/253 s2 rule 2): the treats are MOVED from the zone food map (FoodService.lendFood); no food is ever added, so the
-- volcano's foodShift stays 0 (inside BiomeRules.FoodPace).
local BiomeRotation = require(script.Parent.BiomeRotation)

local SteamVentRules = {}

-- The six vents: open ground picked from WorldV3 (every spot checked by tools/verify_steam_vents.py): off every path and the plaza keep-out, away from the
-- lagoon and the landmark sites, gentle ground (under 4 degrees), far inland (the coast is 150+ studs away). x, z in studs; the height comes from the terrain at run time.
SteamVentRules.Spots = {
    {x = -20.2, z = -86.9}, -- BD-1371: 10 studs west of -10.5, -89.5 (the curving volcano trail runs there now)
    {x = 41.4, z = -124.5},
    {x = 101.8, z = -35.9}, -- BD-1371: was 126.9, -29.2 (the curving meadow trail runs there now)
    {x = -41.0, z = 142.8},
    {x = -118.2, z = 9.2},
    {x = 99.6, z = 113.6},
}
-- A spot that fails the ground check at run time (water, steep, a rock on it) tries these shifts (studs) in order, then is skipped (logged once).
SteamVentRules.Shifts = {{6, 0}, {-6, 0}, {0, 6}, {0, -6}, {9, 9}, {-9, -9}, {9, -9}, {-9, 9}}

SteamVentRules.Timing = {minPeriod = 40, maxPeriod = 60, warn = 2, rest = .5} -- seconds; rest = how long after the puff the vent counts as "just puffed"
SteamVentRules.Count = {minTreats = 3, maxTreats = 5}
-- The soft hop (client only): a small upward speed, never sideways. Gravity is 250 and a jump is 50 (Config), so 30 is a hop of under 2 studs.
SteamVentRules.Hop = {up = 30, radius = 4.5, maxAbove = 12, cooldown = 6, maxRiseSpeed = 6}
-- Treats: taken from foods within `reach` studs of the vent and set down on a ring `ring` studs round it; an uneaten treat goes home after `lifetime` seconds.
SteamVentRules.Treat = {reach = 60, ring = {5, 7.5}, lifetime = 25, arc = 3}
SteamVentRules.SinkStuds = .2 -- the mesh sits this far into the ground
SteamVentRules.RiseSeconds = 1.2 -- the mound grows out of the ground when the volcano arrives (inside the storm) and sinks back when it leaves
-- Phone budget (docs/107): +6 parts and +6 emitters in the volcano only, inside WeatherLooks.Budget.concurrent (checked by the verifier).
SteamVentRules.Budget = {parts = 6, emitters = 6, lights = 6, burst = 28, burstPhone = 16, warnRate = 5, lifetime = 3.2}
SteamVentRules.MeshSize = {6.1, 2.9, 6.4} -- BiomeArt.VentSizeStuds (the mound as uploaded)
SteamVentRules.ModelAsset = 85299916084155 -- BiomeArt.VentModelAsset (BD-1347: the Blender mound, 214 triangles, embedded palette texture); used when BiomeArt is not in the build

function SteamVentRules.enabled(config: any): boolean
    return BiomeRotation.enabled(config) and config.BiomeIdentityEnabled == true and config.BiomeSteamVentsEnabled == true
end

-- True when the vents are on the island at biome-clock time t: the volcano is the biome, and inside the storm they appear / disappear at the middle
-- of the blend (the same moment the terrain colours cross over).
function SteamVentRules.present(t: number): boolean
    local from, to, s = BiomeRotation.mix(t)
    s = if s == s then math.clamp(s, 0, 1) else 1
    return if s < .5 then from == "volcano" else to == "volcano"
end

-- True when the vents may cycle: the volcano is fully the biome and no storm is running (so nothing pops while the world is changing).
function SteamVentRules.cycling(t: number): boolean
    local from, to = BiomeRotation.mix(t)
    return from == "volcano" and to == "volcano" and BiomeRotation.state(t).phase ~= "storm"
end

local function hash(i: number, k: number): number
    local h = (i * 7919 + k * 104729 + 13) % 1000003
    h = (h * 48271) % 2147483647
    return (h % 10000) / 10000
end

-- The cycle length of vent i (40-60 s, one per vent, whole seconds so the numbers read well).
function SteamVentRules.period(i: number): number
    local T = SteamVentRules.Timing
    return T.minPeriod + math.floor(hash(i, 1) * (T.maxPeriod - T.minPeriod + 1))
end
-- Where in its cycle vent i starts (so the six never puff together).
function SteamVentRules.offset(i: number): number
    return hash(i, 2) * SteamVentRules.period(i)
end

-- One vent at time t: cycle = the whole cycle number (it rises by 1 at each puff), phase = "rest" | "warn" | "puff", warnLeft = seconds to the puff while warning
-- (nil otherwise), glow = 0..1 warning strength, sincePuff = seconds since the last puff.
export type VentState = {cycle: number, phase: string, warnLeft: number?, glow: number, sincePuff: number, period: number}
function SteamVentRules.state(i: number, t: number): VentState
    t = if t == t and math.abs(t) < 1e12 then t else 0
    local T = SteamVentRules.Timing
    local p = SteamVentRules.period(i)
    local u = t + SteamVentRules.offset(i)
    local cycle = math.floor(u / p)
    local into = u - cycle * p -- 0 = the puff
    local sincePuff = into
    if into >= p - T.warn then
        local left = p - into
        return {cycle = cycle, phase = "warn", warnLeft = left, glow = 1 - left / T.warn, sincePuff = sincePuff, period = p}
    end
    if into < T.rest then
        return {cycle = cycle, phase = "puff", warnLeft = nil, glow = 0, sincePuff = sincePuff, period = p}
    end
    return {cycle = cycle, phase = "rest", warnLeft = nil, glow = 0, sincePuff = sincePuff, period = p}
end

-- How many treats cycle `cycle` of vent i pops (3-5, the same on the server whoever asks).
function SteamVentRules.treats(i: number, cycle: number): number
    local C = SteamVentRules.Count
    return C.minTreats + math.floor(hash(i, 3 + cycle) * (C.maxTreats - C.minTreats + 1))
end

-- The treat's landing spot on the ring round the vent: n treats spread evenly, a turn per cycle so the same cycle never lands twice on the same side.
function SteamVentRules.ring(i: number, cycle: number, k: number, n: number): (number, number)
    local R = SteamVentRules.Treat.ring
    local a = (k - 1) / math.max(n, 1) * 2 * math.pi + hash(i, 40 + cycle) * 2 * math.pi
    local r = R[1] + (R[2] - R[1]) * hash(i * 31 + k, 50 + cycle)
    local s = SteamVentRules.Spots[i]
    return s.x + math.cos(a) * r, s.z + math.sin(a) * r
end

-- True when a character standing at (x, y, z) (its root) is on vent (vx, vy, vz) and may get the hop: close enough sideways, not high above it, not
-- already rising fast (a jump in progress), not in calm motion, and not just hopped.
function SteamVentRules.hops(calm: boolean, x: number, y: number, z: number, vx: number, vy: number, vz: number, riseSpeed: number, sinceLastHop: number): boolean
    if calm then return false end
    local H = SteamVentRules.Hop
    local dx, dz = x - vx, z - vz
    if dx * dx + dz * dz > H.radius * H.radius then return false end
    if y - vy > H.maxAbove or y < vy - 2 then return false end
    if riseSpeed > H.maxRiseSpeed then return false end
    return sinceLastHop >= H.cooldown
end

-- The hop's new vertical speed: straight up only, never sideways (the client keeps X and Z as they are, so nothing can throw a dino off the island or
-- into a wall), and never less than the current rise.
function SteamVentRules.hopUp(currentY: number): number
    return math.max(currentY, SteamVentRules.Hop.up)
end

-- Steam burst size for this device (a phone gets fewer particles).
function SteamVentRules.burst(phone: boolean, calm: boolean): number
    local B = SteamVentRules.Budget
    local n = if phone then B.burstPhone else B.burst
    return if calm then math.floor(n * .75) else n
end

-- Peak particles alive at once from all vents (burst + warn wisps in the same instant, worst case): must stay a small share of the weather budget.
function SteamVentRules.peakParticles(): number
    local B = SteamVentRules.Budget
    return #SteamVentRules.Spots * (B.burst + math.ceil(B.warnRate * B.lifetime))
end

return SteamVentRules
