--!strict
-- BD-1345 (docs/253 Jungle, rank 3): the pure rules of the jungle fruit shake. No Instances, no workspace. Numbers: BiomeRules.FruitShake.
-- server/FruitShakeService runs them (a proximity pass four times a second against a short list of canopy tree positions) and FoodService.shakeDown
-- moves the picked pickups. Egg pace (docs/119): fruits are MOVED from the zone's own food, so `pick` never returns more than exist and never
-- invents one; the total food of a zone is unchanged.
local BiomeRules = require(script.Parent.BiomeRules)

local FruitShakeRules = {}

export type Tree = {restUntil: number}
export type Candidate = {kind: string, d: number, ref: any}

function FruitShakeRules.newTree(): Tree
    return {restUntil = 0}
end

-- The tree kit id is a big canopy tree: world_tree_canopy_m or _l (the small satellites and every other family never shake).
function FruitShakeRules.isShakeTree(id: string): boolean
    local size = string.match(id, "^world_tree_canopy_(%a+)$")
    return size ~= nil and BiomeRules.FruitShake.sizes[size] == true
end

local function finite(n: number): boolean return n == n and n > -1e9 and n < 1e9 end

-- True when a dino at (x, y, z) with the given visual scale bumps a tree whose foot is (tx, ty, tz). NaN and absurd values never count.
function FruitShakeRules.inBump(tx: number, ty: number, tz: number, x: number, y: number, z: number, scale: number): boolean
    if not (finite(tx) and finite(ty) and finite(tz) and finite(x) and finite(y) and finite(z)) then return false end
    local s = if finite(scale) and scale > 0 then math.min(scale, 8) else 1
    local F = BiomeRules.FruitShake
    local reach = F.radius + s * .5
    local dx, dz = x - tx, z - tz
    return dx * dx + dz * dz <= reach * reach and math.abs(y - ty) <= F.height + s
end

-- The largest reach any dino can have (for the grid query); the exact test is inBump.
function FruitShakeRules.maxReach(): number
    return BiomeRules.FruitShake.radius + 4.5
end

-- One bump of one tree: true when it shakes (right biome, the dino is at the trunk, the tree is not resting). Starts that tree's rest. Never
-- shakes a hidden tree (hidden = BD-1321 kitHidden).
function FruitShakeRules.bump(tree: Tree, biome: string, near: boolean, hidden: boolean, now: number): boolean
    if biome ~= BiomeRules.FruitShake.biome or not near or hidden or now < tree.restUntil then return false end
    tree.restUntil = now + BiomeRules.FruitShake.rest
    return true
end

-- Which pickups drop: only kinds in FruitShake.kinds (fruit first, then berries), nearest first inside each kind, at most `count` and at most
-- as many as exist. Returns the picked candidates (the same tables, no copies), never more than the zone has.
function FruitShakeRules.pick(candidates: {Candidate}, count: number): {Candidate}
    local rank: {[string]: number} = {}
    for i, k in BiomeRules.FruitShake.kinds do rank[k] = i end
    local pool: {Candidate} = {}
    for _, c in candidates do
        if rank[c.kind] ~= nil and finite(c.d) then table.insert(pool, c) end
    end
    table.sort(pool, function(a, b)
        if rank[a.kind] ~= rank[b.kind] then return rank[a.kind] < rank[b.kind] end
        return a.d < b.d
    end)
    local out: {Candidate} = {}
    for i = 1, math.min(math.max(0, math.floor(count)), #pool) do out[i] = pool[i] end
    return out
end

-- n spots evenly round (x, z) on a ring of `radius`, turned by `phase` radians.
function FruitShakeRules.ringSpots(x: number, z: number, n: number, radius: number, phase: number): {{x: number, z: number}}
    local out = {}
    for i = 1, n do
        local a = phase + (i - 1) * (math.pi * 2 / math.max(1, n))
        out[i] = {x = x + math.cos(a) * radius, z = z + math.sin(a) * radius}
    end
    return out
end

return FruitShakeRules
