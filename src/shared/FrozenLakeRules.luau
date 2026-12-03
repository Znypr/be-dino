--!strict
-- BD-1343 (docs/253 rank 1, Frozen Tundra card): the frozen lake. While the lagoon water is ice (the tundra), one invisible anchored slab under the
-- lagoon disc's surface collides, so dinos walk on the lake, and it is a little slidy (low friction) unless Calm motion is on (normal grip).
-- Pure data and pure functions, no Instances (server/FrozenLakeService builds the slab and reads this). Every number is PROVISIONAL (LEAD) until the
-- Studio feel test with the dino controller. Active only while BiomeRules.ruleLive("tundra") = identity base + BiomeFrozenLakeEnabled.
local BiomeRotation = require(script.Parent.BiomeRotation)
local BiomeRules = require(script.Parent.BiomeRules)

local FrozenLakeRules = {}

-- thickness: the slab's height in studs, its top = the lagoon disc's top, so it is flush with the visible ice (no lip).
-- margin: the slab is this much wider than the disc on every side, so its rim is buried in the shore and nobody meets a wall at the ice edge.
-- friction / frictionWeight: the slab's grip (default floor about 0.3 to 0.7); weight 100 makes the slab win the friction mix against the dino's own parts.
-- calmFriction / calmWeight: a Calm motion player's character parts out-weigh the slab (500 vs 100), so their grip is a normal floor again.
-- liftAbove: a swimmer under the surface when the ice appears is put this far above the top (the root centre, studs).
-- maxDepth: how far under the top a root still counts as "under the ice" and gets lifted (deeper = fell out of the world, FallRecovery's job).
-- tickSeconds: the service's check rate (ice on and off, lift, grip).
FrozenLakeRules.Ice = {
    thickness = 6, margin = 1.5,
    friction = .04, frictionWeight = 100, density = .7,
    calmFriction = .8, calmWeight = 500,
    liftAbove = 4, maxDepth = 30, tickSeconds = .5,
}

function FrozenLakeRules.enabled(config: any): boolean
    return config ~= nil and BiomeRules.ruleLive("tundra", config)
end

-- True while the lagoon is ice: the same switch as the water material (BiomeRules.waterBlend: the material changes at the middle of the storm),
-- so the floor and the look never disagree. from/to/s as BiomeRotation.mix gives them.
function FrozenLakeRules.solid(from: string, to: string, s: number): boolean
    local w = BiomeRules.waterBlend(from, to, s)
    return w.material == "Ice"
end

-- True at biome-clock time t.
function FrozenLakeRules.solidAt(t: number): boolean
    local from, to, s = BiomeRotation.mix(t)
    return FrozenLakeRules.solid(from, to, s)
end

-- The slab for the lagoon disc as it stands now. disc = {x, y, z (its centre), thick (its height), sy, sz (its two diameters across, as the part's
-- Size.Y and Size.Z: the disc is a cylinder turned on its side, so these are the world X and Z diameters)}.
export type Disc = {x: number, y: number, z: number, thick: number, sy: number, sz: number}
export type Slab = {x: number, y: number, z: number, top: number, bottom: number, height: number, dy: number, dz: number}
function FrozenLakeRules.slab(disc: Disc): Slab
    local I = FrozenLakeRules.Ice
    local top = disc.y + disc.thick / 2
    -- dy / dz: the Size.Y and Size.Z of the slab (same cylinder-on-its-side layout as the disc), margin added on every side
    return {x = disc.x, z = disc.z, top = top, bottom = top - I.thickness, height = I.thickness, y = top - I.thickness / 2,
        dy = disc.sy + I.margin * 2, dz = disc.sz + I.margin * 2}
end

-- True when a root at (px, py, pz) is inside the slab's footprint (an ellipse; Size.Y runs along world X) and under its top, so the slab would be
-- around it or above it: it is lifted out. A dino standing on the ice has its root above the top and never counts.
function FrozenLakeRules.under(slab: Slab, px: number, py: number, pz: number): boolean
    local I = FrozenLakeRules.Ice
    if py ~= py or px ~= px or pz ~= pz then return false end
    if py >= slab.top or py < slab.top - I.maxDepth then return false end
    local hx, hz = slab.dy / 2, slab.dz / 2
    local ex, ez = (px - slab.x) / hx, (pz - slab.z) / hz
    return ex * ex + ez * ez <= 1
end

-- The height the root is lifted to.
function FrozenLakeRules.liftTo(slab: Slab): number
    return slab.top + FrozenLakeRules.Ice.liftAbove
end

-- The Calm motion setting (SettingsModel.calm) or the Reduce Motion attribute: normal grip on the ice.
function FrozenLakeRules.calm(settings: any, reduceAttribute: any): boolean
    if reduceAttribute == true then return true end
    return type(settings) == "table" and settings.calm == true
end

-- The physical properties a part gets: the slab (calm = false) or a calm player's character part (calm = true). {density, friction, frictionWeight}.
function FrozenLakeRules.grip(calm: boolean): {friction: number, weight: number}
    local I = FrozenLakeRules.Ice
    if calm then return {friction = I.calmFriction, weight = I.calmWeight} end
    return {friction = I.friction, weight = I.frictionWeight}
end

-- The friction two touching parts end up with (Roblox: the weighted mean). Used by the check to prove calm grip beats the ice.
function FrozenLakeRules.mix(f1: number, w1: number, f2: number, w2: number): number
    return (f1 * w1 + f2 * w2) / (w1 + w2)
end

return FrozenLakeRules
