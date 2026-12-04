--!strict
-- BD-1378 (docs/259): 3D anime FX. The owner judged the particle auras "too 2D"; top Roblox combat games build their anime
-- effects from real 3D shells that spin, flicker, swell and fade. These recipes say which Blender shells (slots fx3d_*_mesh,
-- assets/blender/fx3d) a dino wears and how each one moves. Pure data + pure maths, so tools/verify_fx3d.py checks it offline;
-- Client/Fx3D builds and animates the parts. Flag Fx3DEnabled (off by default). Never with Reduce Motion, never in the lite look.
local R = {}

-- Every shell is about 4 studs across at mul 1 (FBX in centimetres: the mesh data is 100x, so SpecialMesh.Scale = mul * 0.01).
R.NATIVE = 100
-- A dino at scale 1 is about 5 studs tall and 7 long: the shells are drawn 1.7x their native 4 studs so they wrap the whole body.
R.Size = 1.7
R.Meshes = {"swirl", "flame", "spikes", "slash", "tornado", "ring", "burst"}
R.Slot = {swirl = "fx3d_swirl_mesh", flame = "fx3d_flame_mesh", spikes = "fx3d_spikes_mesh", slash = "fx3d_slash_mesh",
    tornado = "fx3d_tornado_mesh", ring = "fx3d_ring_mesh", burst = "fx3d_burst_mesh"}

-- Shell parts per dino by device (each layer is one Part + SpecialMesh; a trail pool counts its pool size).
R.Budget = {phone = 2, tablet = 4, desktop = 6}

local WHITE = {255, 255, 255}

local function mix(a: {number}, b: {number}, t: number): {number}
    return {math.floor(a[1] + (b[1] - a[1]) * t + 0.5), math.floor(a[2] + (b[2] - a[2]) * t + 0.5), math.floor(a[3] + (b[3] - a[3]) * t + 0.5)}
end

-- layer fields:
--   mesh       one of R.Meshes
--   color      {r, g, b}
--   alpha      resting transparency (0 = solid). Neon material: the colour glows in daylight without washing out
--   mul        {x, y, z} size multiplier of the native ~4 stud shell, at dino scale 1
--   y          height of the shell's base above the feet (studs at scale 1)
--   spin       turns the shell around Y (radians per second; negative = the other way)
--   flicker    {amp, hz}: height wobble of a flame (fraction of mul.y); 0 = none
--   cycle      {period, phase, from, to, fadeFrom}: a looping swell; scale goes from -> to (fraction of mul) with ease-out,
--              transparency goes alpha -> 1 from fadeFrom (fraction of the period) on. nil = a steady loop
--   trail      {gap, life}: a pool shell dropped behind the moving dino every `gap` seconds, living `life` seconds (trails only)
--   priority   lower = kept first when the device budget is small

local function auraLayers(tier: number, c: {number}, a: {number})
    local light = mix(c, WHITE, 0.55)
    local out = {
        {mesh = "ring", color = light, alpha = 0, mul = {1.1, 1, 1.1}, y = 0.05, spin = 0, flicker = {0, 0},
            cycle = {period = 1.1, phase = 0, from = 0.2, to = 1.15, fadeFrom = 0}, priority = 1},
        {mesh = "swirl", color = c, alpha = 0.12, mul = {1.1, 1.15, 1.1}, y = 0, spin = -6, flicker = {0, 0}, priority = 2},
    }
    if tier >= 3 then
        table.insert(out, {mesh = "flame", color = a, alpha = 0.2, mul = {1.2, 1.3, 1.2}, y = 0, spin = 1.4, flicker = {0.12, 2.1}, priority = 3})
        table.insert(out, {mesh = "flame", color = mix(a, WHITE, 0.8), alpha = 0.05, mul = {0.8, 0.9, 0.8}, y = 0, spin = -1.1, flicker = {0.12, 2.1}, priority = 4})
    end
    if tier >= 4 then
        table.insert(out, {mesh = "spikes", color = a, alpha = 0.05, mul = {1.2, 1.3, 1.2}, y = 0, spin = 0.6, flicker = {0, 0},
            cycle = {period = 1.25, phase = 0.5, from = 0.35, to = 1, fadeFrom = 0.25}, priority = 5})
    end
    return out
end

local function trailLayers(tier: number, c: {number}, a: {number})
    if tier < 2 then return {} end
    local pool = if tier >= 4 then 4 else if tier >= 3 then 3 else 2
    local out = {}
    for i = 1, pool do
        table.insert(out, {mesh = "slash", color = if i % 2 == 1 then c else a, alpha = 0.05, mul = {0.9, 1, 0.9}, y = 0.9, spin = 0, flicker = {0, 0},
            trail = {gap = 0.5 / pool, life = 0.45, index = i}, priority = i})
    end
    return out
end

local function mutationLayers(spark: {number}, rim: {number})
    return {
        {mesh = "tornado", color = rim, alpha = 0.3, mul = {1.1, 1, 1.1}, y = 0, spin = -5, flicker = {0.05, 1.1}, priority = 1},
        {mesh = "flame", color = spark, alpha = 0.15, mul = {1, 1.1, 1}, y = 0, spin = 2, flicker = {0.15, 2.7}, priority = 2},
        {mesh = "flame", color = mix(spark, WHITE, 0.7), alpha = 0.1, mul = {0.7, 0.8, 0.7}, y = 0, spin = -2.6, flicker = {0.15, 2.7}, priority = 3},
        {mesh = "burst", color = mix(spark, WHITE, 0.4), alpha = 0.1, mul = {0.6, 0.6, 0.6}, y = 2.2, spin = 1.5, flicker = {0, 0},
            cycle = {period = 0.9, phase = 0.3, from = 0.3, to = 1, fadeFrom = 0.2}, priority = 4},
    }
end

-- kind "aura" | "trail" | "mutation"; item = the ProgressionConfig row or MutationLook entry; opts {device, reduce, detail}.
-- Returns the layers to build (already cut to the device budget, highest priority first). Empty = no 3D look for this dino.
function R.layers(kind: string, item, opts): {any}
    opts = opts or {}
    if opts.reduce or opts.detail == "lite" or type(item) ~= "table" then return {} end
    local out
    if kind == "mutation" then
        if type(item.spark) ~= "table" or type(item.rim) ~= "table" then return {} end
        out = mutationLayers(item.spark, item.rim)
    else
        local tierName = item.rarity or "Common"
        local tier = ({Common = 1, Uncommon = 2, Rare = 3, Epic = 3, Legendary = 4, Mythic = 4})[tierName] or 1
        local c = item.color or WHITE
        local a = item.accent or (if item.id == "royal" then {255, 215, 115} else mix(c, WHITE, 0.4))
        out = if kind == "aura" then auraLayers(tier, c, a) elseif kind == "trail" then trailLayers(tier, c, a) else {}
    end
    table.sort(out, function(x, y) return x.priority < y.priority end)
    local cap = R.Budget[opts.device or "desktop"] or R.Budget.desktop
    while #out > cap do table.remove(out) end
    return out
end

function R.easeOut(t: number): number
    t = math.clamp(t, 0, 1)
    return 1 - (1 - t) ^ 3
end

-- One frame of one looping layer. Returns (scale multiplier per axis {x, y, z}, transparency, yaw radians).
function R.frame(layer, t: number): ({number}, number, number)
    local m = layer.mul
    local yaw = layer.spin * t
    local fl = 1
    if layer.flicker[1] > 0 then
        fl = 1 + layer.flicker[1] * math.sin(t * layer.flicker[2] * 2 * math.pi) + layer.flicker[1] * 0.5 * math.sin(t * layer.flicker[2] * 4.6 * math.pi)
    end
    local cyc = layer.cycle
    if not cyc then return {m[1], m[2] * fl, m[3]}, layer.alpha, yaw end
    local k = ((t / cyc.period) + cyc.phase) % 1
    local g = cyc.from + (cyc.to - cyc.from) * R.easeOut(k)
    local f = if k <= cyc.fadeFrom then 0 else ((k - cyc.fadeFrom) / (1 - cyc.fadeFrom)) ^ 1.5
    -- a ring flattens as it spreads out (a shock wave); everything else keeps its proportions
    local flat = if layer.mesh == "ring" then (1 - 0.8 * k) else 1
    return {m[1] * g, m[2] * g * fl * flat, m[3] * g}, layer.alpha + (1 - layer.alpha) * f, yaw
end

-- One frame of a trail shell `age` seconds after it was dropped. Returns (scale {x, y, z}, transparency, extra yaw); nil when gone.
function R.trailFrame(layer, age: number): ({number}?, number, number)
    local k = age / layer.trail.life
    if k < 0 or k >= 1 then return nil, 1, 0 end
    local e = R.easeOut(k)
    local m = layer.mul
    return {m[1] * (0.8 + 0.5 * e), m[2] * (1 - 0.6 * k), m[3] * (0.8 + 0.5 * e)}, layer.alpha + (1 - layer.alpha) * k ^ 1.6, 0.5 * k
end

return R
