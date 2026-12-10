--!strict
-- BD-480 (OWNER 2026-10-16, docs/104 s2.4, docs/115): every dinosaur is exactly 1x in the cave hub, whatever its BIG trait,
-- potions or growth. Pure numbers and tables only (no Instances, no Config require) so the server (Dinosaur.luau) and
-- tools/verify_hub_scale.py run this same file. The size curve moved here from Dinosaur.luau unchanged.
-- Potions never change the drawn size: Growth Sip .. Titan Tonic only raise the GrowthMultiplier (how fast GrowthScore
-- rises), so "no potion effect in the hub" is automatic; this file only decides the SCALE that is drawn.
-- Behind Config.CaveHub (state.caveHub): with the flag false nothing here changes any scale.
local HubScaleRules = {}
HubScaleRules.HubScale = 1 -- the cave hub size of every dinosaur
HubScaleRules.MaxGrowthScale = 4 -- same cap as DinosaurVisual / HudRules (BIG multiplies on top of it)

local function finite(n: any): boolean return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge end

-- Growth-curve scale for a GrowthScore (CODE since BD-386: min(4, sqrt(1 + growth / 50))).
function HubScaleRules.growthScale(score: any): number
    local s = if finite(score) then math.max(0, score :: number) else 0
    return math.min(HubScaleRules.MaxGrowthScale, math.sqrt(1 + s / 50))
end

-- BD-1419 (OWNER 2026-12-10: "spawn size should be like 4 studs or so, so the dinos start smaller"; LEAD design): the DRAWN growth
-- scale. smallSpawn ~= true: exactly growthScale (today). smallSpawn == true: the growth scale s (1..4) is remapped linearly so a fresh
-- dino is spawnScale (Config.SmallSpawnScale, 0.6: Compy 6.6 -> 3.96 studs) and the top stays exactly MaxGrowthScale (4), so the max,
-- BIG max (4.8), camera, vegetation and hub envelope do not move: drawn = p + (s - 1) x (4 - p) / 3. THE one function that turns
-- growth into a drawn size (body, collider, hit radius, mouth reach and camera follow the VisualScale it decides; the catch-loop size
-- number reads it too). Junk spawnScale (not a number in (0, 1]) = DefaultSpawnScale.
HubScaleRules.DefaultSpawnScale = 0.6
function HubScaleRules.drawnGrowthScale(score: any, smallSpawn: any, spawnScale: any): number
    local s = HubScaleRules.growthScale(score)
    if smallSpawn ~= true then return s end
    local p = if finite(spawnScale) and (spawnScale :: number) > 0 and (spawnScale :: number) <= 1 then spawnScale :: number else HubScaleRules.DefaultSpawnScale
    local top = HubScaleRules.MaxGrowthScale
    return p + (s - 1) * (top - p) / (top - 1)
end

-- The size on the island: drawn growth scale times the BIG trait multiplier (smallSpawn nil/false = unchanged behaviour).
function HubScaleRules.islandScale(score: any, big: any, bigMultiplier: any, smallSpawn: any, spawnScale: any): number
    local factor = if big == true and finite(bigMultiplier) then bigMultiplier :: number else 1
    return HubScaleRules.drawnGrowthScale(score, smallSpawn, spawnScale) * factor
end

-- state = {caveHub, inHub, score, big, bigMultiplier, smallSpawn, spawnScale}. In the cave hub (flag on AND the root is inside the
-- hub) the answer is always 1, small spawn or not; everywhere else it is the island size. The run's own score/BIG are untouched, so
-- leaving the hub restores them.
function HubScaleRules.scale(state: any): number
    if typeof(state) ~= "table" then return 1 end
    if state.caveHub == true and state.inHub == true then return HubScaleRules.HubScale end
    return HubScaleRules.islandScale(state.score, state.big, state.bigMultiplier, state.smallSpawn, state.spawnScale)
end

return HubScaleRules
