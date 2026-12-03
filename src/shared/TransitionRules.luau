--!strict
-- BD-1364 (docs/257): pure rules for the scene transition and mini cutscene kit. Plain numbers and tables only (no Instances,
-- no services, no Config require): the client player (client/SceneKit + client/SceneTransitions.client) and
-- tools/verify_scene_transitions.py run this same file. Everything is behind Config.SceneTransitionsEnabled (off by default).
-- All timings are PROVISIONAL (docs/257 s4). Reduce Motion (calm) = a short plain fade: no iris, no letterbox, no camera move.
local R = {}

local function finite(n: any): boolean return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge end

R.Version = 1

-- Colours as plain {r, g, b} so this file stays service-free. Plum matches the Island Gate bar, cream matches the hub travel fade.
R.Colors = table.freeze({
    plum = table.freeze({40, 28, 70}),
    cream = table.freeze({255, 244, 220}),
    bar = table.freeze({12, 10, 20}),
})

-- One recipe per transition kind. close/hold/open are seconds. The iris radius is a fraction of the half screen diagonal
-- (1 = fully open, 0 = fully closed).
R.Recipes = table.freeze({
    iris = table.freeze({kind = "iris", color = "plum", close = 0.45, hold = 0.12, open = 0.55}),
    fade = table.freeze({kind = "fade", color = "cream", close = 0.18, hold = 0.05, open = 0.22}),
    calm = table.freeze({kind = "fade", color = "plum", close = 0.08, hold = 0.0, open = 0.12}),
})

-- Letterbox bars (cinema bars) for mini cutscenes: each bar covers this fraction of the screen height.
R.Letterbox = table.freeze({fraction = 0.11, inSeconds = 0.3, outSeconds = 0.35})

-- Gate departure: the iris starts closing while the player stands in the Island Gate arch, scrubbed by the gate's own dwell
-- progress (CaveGateRules, 1.5 s). From CloseFrom to 1 the iris goes from open to closed, so it is shut the moment the run
-- starts. Stepping out of the arch opens it again (the gate progress falls back to 0).
R.Gate = table.freeze({closeFrom = 0.7, settle = 20}) -- settle: how fast the shown radius chases the target (per second)

-- The arrival swoop: a short camera glide from high over the island down to the dino, under letterbox bars. Only on the
-- FIRST run of a session (later runs: iris only), never with Reduce Motion, any tap or key skips it.
R.Swoop = table.freeze({
    seconds = 1.6,
    from = table.freeze({back = 70, up = 55}), -- studs behind and above the dino at the start
    to = table.freeze({back = 16, up = 9}), -- default end; the client passes the player's own follow camera offset instead
    toMin = table.freeze({back = 6, up = 2}), toMax = table.freeze({back = 40, up = 30}), -- a measured end is clamped to this
    lookUp = 2, -- look at a point this far above the dino's root
    maxStep = 0.1, -- seconds: one frame never moves the swoop on more than this (the island load hitch must not skip the glide;
    -- 0.05 stretched the intro to 9 s at the 13 fps of the agent Studio, so slow phones keep real time down to 10 fps)
})

-- The swoop end: the measured follow camera offset {back, up} if it is sane (clamped), else the default.
function R.swoopEnd(measured: any): any
    local S = R.Swoop
    if typeof(measured) ~= "table" or not finite(measured.back) or not finite(measured.up) then return S.to end
    return {back = math.clamp(measured.back, S.toMin.back, S.toMax.back), up = math.clamp(measured.up, S.toMin.up, S.toMax.up)}
end

-- Advance the swoop clock by one frame: a long frame (a hitch) counts as at most maxStep.
function R.swoopStep(t: any, dt: any): number
    local base = if finite(t) then t :: number else 0
    if not finite(dt) or (dt :: number) <= 0 then return base end
    return base + math.min(dt :: number, R.Swoop.maxStep)
end

-- The moments the kit knows (docs/257 s3). built = false: planned, not wired yet (its row is named).
R.Moments = table.freeze({
    departIsland = table.freeze({recipe = "iris", built = true}), -- Island Gate dwell -> run start (closes on the gate)
    arriveIsland = table.freeze({recipe = "iris", built = true, swoopFirstRun = true}), -- run start -> opens on the island
    arriveHome = table.freeze({recipe = "fade", built = true}), -- run end -> cave hub (BD-1377): closes before the respawn, opens at home
    biomeChange = table.freeze({recipe = "none", built = false}), -- the storm already is the transition (BD-1314)
})

local function clamp01(n: any): number return if finite(n) then math.clamp(n :: number, 0, 1) else 0 end

function R.easeInOut(t: any): number
    local x = clamp01(t)
    return if x < 0.5 then 4 * x * x * x else 1 - ((-2 * x + 2) ^ 3) / 2
end
function R.easeOut(t: any): number local x = clamp01(t) return 1 - (1 - x) ^ 3 end
function R.easeIn(t: any): number local x = clamp01(t) return x * x * x end

-- Which recipe a moment uses. calm always wins (Reduce Motion): a short plain fade.
function R.recipe(moment: any, calm: any): any
    if calm == true then return R.Recipes.calm end
    local m = if typeof(moment) == "string" then R.Moments[moment] else nil
    local name = if m then m.recipe else "fade"
    return R.Recipes[name] or R.Recipes.fade
end

-- Total length of a full close + hold + open.
function R.length(recipe: any): number
    return recipe.close + recipe.hold + recipe.open
end

-- Cover amount 0..1 at time t of a full close-hold-open run (0 = clear screen, 1 = fully covered).
-- For the iris the radius is 1 - cover; for a fade the overlay transparency is 1 - cover.
function R.cover(recipe: any, t: any): number
    if not finite(t) or (t :: number) <= 0 then return 0 end
    local tt = t :: number
    if tt < recipe.close then return R.easeIn(tt / recipe.close) end
    tt -= recipe.close
    if tt < recipe.hold then return 1 end
    tt -= recipe.hold
    if recipe.open <= 0 or tt >= recipe.open then return 0 end
    return 1 - R.easeOut(tt / recipe.open)
end

-- Only the opening half (the screen starts covered): used when the run has already started.
function R.openCover(recipe: any, t: any): number
    if not finite(t) or (t :: number) <= 0 then return 1 end
    if recipe.open <= 0 or (t :: number) >= recipe.open then return 0 end
    return 1 - R.easeOut((t :: number) / recipe.open)
end

-- Gate scrub: dwell progress 0..1 -> target cover 0..1. Below closeFrom the screen is clear.
function R.gateCover(progress: any, calm: any): number
    local p = clamp01(progress)
    local from = R.Gate.closeFrom
    if p <= from then return 0 end
    local u = (p - from) / (1 - from)
    if calm == true then return if u >= 1 then 1 else 0 end -- Reduce Motion: no slow close, one cut at the end
    return R.easeIn(u)
end

-- Smoothly chase a target cover (frame-rate independent). Returns the new shown value.
function R.settle(shown: any, target: any, dt: any): number
    local s, g = clamp01(shown), clamp01(target)
    if not finite(dt) or (dt :: number) <= 0 then return s end
    local k = 1 - math.exp(-R.Gate.settle * (dt :: number))
    local v = s + (g - s) * k
    if math.abs(v - g) < 0.002 then v = g end
    return v
end

-- Iris hole radius in pixels for a screen of (w, h) at a cover amount. Fully open = the half diagonal plus a margin.
function R.irisRadius(cover: any, w: any, h: any): number
    if not finite(w) or not finite(h) then return 0 end
    local half = math.sqrt((w :: number) ^ 2 + (h :: number) ^ 2) / 2 + 4
    return math.max(0, half * (1 - clamp01(cover)))
end

-- Below this radius (pixels) the client shows a solid cover instead of the ring (a ring on a tiny circle can leave a dot).
R.SolidBelow = 3

-- Letterbox bar fraction at time t of a cutscene that lasts `seconds` (bars slide in, stay, slide out).
function R.letterbox(t: any, seconds: any): number
    if not finite(t) or not finite(seconds) then return 0 end
    local tt, total = t :: number, seconds :: number
    local L = R.Letterbox
    if tt <= 0 or tt >= total then return 0 end
    if tt < L.inSeconds then return L.fraction * R.easeOut(tt / L.inSeconds) end
    local left = total - tt
    if left < L.outSeconds then return L.fraction * R.easeOut(left / L.outSeconds) end
    return L.fraction
end

-- Should this run start play the arrival swoop? First run of the session, not calm.
-- BD-1367 first-join intro: a brand-new player (the server's StarterRun = 1: the save has no settled run yet) sees three slow
-- shots of the world before the arrival swoop: the volcano (the whole island and the sea), the giant tree, the lagoon arch. The cave
-- mouth was tried first and dropped (Studio 2026-12-03: the cave sits across the sea, the shot was a dark rock from the water). Each shot drifts a
-- little around its landmark; a short dip to the cover colour cuts between shots and into the swoop. Any tap skips all of it.
-- The one exception to "a cutscene is at most 2 s" (docs/257 s2): it plays once per player, ever, and is skippable.
R.Intro = table.freeze({
    order = table.freeze({"volcano", "giant_tree", "lagoon_arch"}),
    volcano = table.freeze({size = 120, aim = 0.6}), -- no mesh: WorldV3.Landmarks site, aim at this share of the terrain top height
    shotSeconds = 1.5,
    dip = 0.14, -- seconds either side of a cut where the cover dips in and out
    distK = 1.5, distBase = 45, -- camera distance = size * distK + distBase
    heightK = 0.45, heightBase = 16, -- camera height above the anchor = size * heightK + heightBase
    drift = 16, -- degrees the camera slides around the anchor during one shot
    defaultSize = 50,
    sizeMax = 220, -- a huge bounding box never throws the camera out to sea
})

-- Should this arrival play the intro? First run of the session, a starter (never settled a run), not calm, and the world is not streamed.
function R.introWanted(calm: any, runsThisSession: any, starter: any, streaming: any): boolean
    return calm ~= true and runsThisSession == 1 and starter == true and streaming ~= true
end

function R.introLength(shots: any): number
    local n = if finite(shots) then math.max(0, math.floor(shots :: number)) else 0
    return n * R.Intro.shotSeconds
end

-- Which shot plays at time t, and how far into it (0..1). Past the end: nil.
function R.introShot(t: any, shots: any): (number?, number)
    local n = if finite(shots) then math.floor(shots :: number) else 0
    if not finite(t) or n <= 0 or (t :: number) < 0 or (t :: number) >= R.introLength(n) then return nil, 0 end
    local s = R.Intro.shotSeconds
    local index = math.floor((t :: number) / s) + 1
    return index, ((t :: number) - (index - 1) * s) / s
end

-- Cover dip at time t: up and down around every cut (between shots and from the last shot into the swoop), clear elsewhere.
function R.introDip(t: any, shots: any): number
    local n = if finite(shots) then math.floor(shots :: number) else 0
    if not finite(t) or n <= 0 then return 0 end
    local best = 0
    for k = 1, n do
        local cut = k * R.Intro.shotSeconds
        local v = 1 - math.abs((t :: number) - cut) / R.Intro.dip
        if v > best then best = v end
    end
    return clamp01(best)
end

-- Camera for one shot. anchor = {x, y, z, size?}, center = {x, z} (the island middle: the camera stands on that side of the
-- landmark, so the landmark is seen with the island behind the viewer), u = 0..1 through the shot. Bad input returns nil.
function R.shotCamera(anchor: any, center: any, u: any): (any, any)
    if typeof(anchor) ~= "table" or not finite(anchor.x) or not finite(anchor.y) or not finite(anchor.z) then return nil, nil end
    local I = R.Intro
    local size = if finite(anchor.size) and (anchor.size :: number) > 0 then math.min(anchor.size :: number, I.sizeMax) else I.defaultSize
    local cx, cz = 0, 0
    if typeof(center) == "table" and finite(center.x) and finite(center.z) then cx, cz = center.x, center.z end
    local dx, dz = cx - anchor.x, cz - anchor.z
    local len = math.sqrt(dx * dx + dz * dz)
    if len < 1e-3 then dx, dz, len = 0, 1, 1 end
    local base = math.atan2(dz / len, dx / len)
    local a = base + math.rad(I.drift) * (clamp01(u) - 0.5)
    local dist = size * I.distK + I.distBase
    local eye = {x = anchor.x + math.cos(a) * dist, y = anchor.y + size * I.heightK + I.heightBase, z = anchor.z + math.sin(a) * dist}
    return eye, {x = anchor.x, y = anchor.y, z = anchor.z}
end

function R.swoopWanted(calm: any, runsThisSession: any): boolean
    return calm ~= true and runsThisSession == 1
end

-- Camera of the swoop at time t. root = {x, y, z} of the dino root, facing = {x, z} unit-ish look direction of the dino.
-- `to` = optional end offset {back, up} (R.swoopEnd). Returns (eye {x, y, z}, target {x, y, z}). Bad input returns nil.
function R.swoopCamera(t: any, root: any, facing: any, to: any?): (any, any)
    if typeof(root) ~= "table" or not finite(root.x) or not finite(root.y) or not finite(root.z) then return nil, nil end
    local fx, fz = 0, -1
    if typeof(facing) == "table" and finite(facing.x) and finite(facing.z) then
        local len = math.sqrt(facing.x ^ 2 + facing.z ^ 2)
        if len > 1e-4 then fx, fz = facing.x / len, facing.z / len end
    end
    local S = R.Swoop
    local u = R.easeInOut(clamp01((if finite(t) then t else 0) :: number / S.seconds))
    local finish = R.swoopEnd(to)
    local back = S.from.back + (finish.back - S.from.back) * u
    local up = S.from.up + (finish.up - S.from.up) * u
    local eye = {x = root.x - fx * back, y = root.y + up, z = root.z - fz * back}
    local target = {x = root.x, y = root.y + S.lookUp, z = root.z}
    return eye, target
end

-- BD-1377 going home: the server settles the run ("Settled"), waits Config.RespawnDelaySeconds and respawns the dino in the hub.
-- The fade closes so it is fully covered a little before that respawn (lead), then opens on the new character at home.
-- timeout: never leave the screen covered if no new character comes.
R.Home = table.freeze({lead = 0.1, timeout = 6})

function R.homeCloseDelay(respawnDelay: any, recipe: any): number
    local d = if finite(respawnDelay) then respawnDelay :: number else 0
    return math.max(0, d - recipe.close - R.Home.lead)
end

-- Cover while closing only (the screen then stays covered until the arrival opens it).
function R.closeCover(recipe: any, t: any): number
    if not finite(t) or (t :: number) <= 0 then return 0 end
    if recipe.close <= 0 or (t :: number) >= recipe.close then return 1 end
    return R.easeIn((t :: number) / recipe.close)
end

-- The run is settled now (it was not a moment ago): time to go home.
function R.isRunSettled(before: any, after: any): boolean
    return after == "Settled" and before ~= "Settled"
end

-- A run started = RunState went from "Sanctuary" to "Active". Anything else is not a departure.
function R.isRunStart(before: any, after: any): boolean
    return before == "Sanctuary" and after == "Active"
end

return R
