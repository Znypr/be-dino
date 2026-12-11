--!strict
-- BD-1395 (docs/261 slice 1, owner 2026-12-10 "catch loop"): the PURE rules of the wild-dino catch loop. No Roblox APIs, no requires:
-- plain numbers and tables only, so tools/verify_wild_catch.py runs this same file in the pinned Luau runner and drives every branch.
-- Glue: src/server/WildCatchService.luau (spawn, wander, flee, catch step, carry bag), src/client/WildTagClient.client.luau (tags,
-- finder arrow, toasts, DINOS count). Names are WildCatch* so they never mix with CatchScore (= run eggs, AGENTS.md); the player
-- sees "DINOS". Every number marked PROVISIONAL is a lead pick (owner delegated 2026-10-16) that slice 7 retunes from telemetry.
--
-- OWNER D2 2026-12-10: SIZE NUMBER = species base number x size-word multiplier x in-run growth. You catch a wild dino when your
-- OWNER 2026-12-10 (BD-1428, replaces the 1.1 margin): you catch a wild dino when YOUR SHOWN whole number is bigger than ITS
-- shown whole number (87 catches 86; equal cannot). The catch rule has its own logic and no margin; predation keeps its 1.1
-- (Config.PredationScoreMultiplier) untouched. Tag colour from your own view: green = its number is smaller than yours,
-- red = bigger, white = equal.
local R = {}

R.FolderName = "BeDinoWild" -- the world folder the server builds the wild dinos in (the client reads it)

-- Size words (docs/261 s2.2). Tiny/Small/Big multipliers are OWNER numbers; Normal is the new neutral word; Gigantic/Jurassic PROVISIONAL.
R.Words = {"tiny", "small", "normal", "big", "gigantic", "jurassic"}
R.WordNames = {tiny = "Tiny", small = "Small", normal = "Normal", big = "Big", gigantic = "Gigantic", jurassic = "Jurassic"}
R.Multiplier = {tiny = 0.5, small = 0.7, normal = 1.0, big = 1.2, gigantic = 1.5, jurassic = 2.0}
R.WordRank = {tiny = 1, small = 2, normal = 3, big = 4, gigantic = 5, jurassic = 6}

-- Base size number per unlock tier (docs/261 s2.1): 10 x the ScaleLadder.Sizing height target, rounded to the nearest 5.
-- tools/verify_wild_catch.py recomputes it from ScaleLadder.Sizing so it never drifts. The king (T-Rex, BD-992) is one step above tier 5.
R.TierBase = {65, 75, 80, 90, 95}
R.KingSpecies = "tyrannosaurus"
R.KingBase = 105

R.Config = table.freeze({
    WildMax = 12, -- PROVISIONAL slice 1 (docs/261 s6): at most this many wild dinos in one server
    NearCap = 6, -- the phone cap: the spawner never adds a 7th wild dino within NearRadius of any player
    NearRadius = 120,
    SpawnRingMin = 35, -- a new wild dino appears this far from the player it is spawned for ...
    SpawnRingMax = 105, -- ... and no farther (inside NearRadius, so the near cap counts it)
    SpawnMinPlayerDistance = 30, -- never pops in right beside ANY player
    SpawnMinSeparation = 10, -- nor on top of another wild dino
    FarDespawnDistance = 200, -- a wild dino farther than this from every player ...
    FarDespawnSeconds = 20, -- ... for this long is removed (gap 13)
    SleepRange = 160, -- no player this close: it stands still (NpcPredatorRules.SleepRange)
    TagRange = 60, -- tags show within this distance (gap 12) ...
    FinderRange = 300, -- ... or, for a dino you can catch (green), up to this far; the finder arrow looks this far
    CueRange = 40, -- a soft pickup_lo cue when the nearest green dino first comes this close (gap 1)
    CueGapSeconds = 4,
    FleeTriggerRange = 22, -- a smaller dino notices a player who can catch it this close and runs (gap 3)
    FleeSpeedBonus = 0.10, -- it runs at your speed + 10 % ...
    FleeSeconds = 3, -- ... for 3 s ...
    TireSeconds = 4, -- ... then walks for 4 s before it can run again, so a short chase always ends in a catch
    FleeDistance = 20, -- how far ahead it aims each flee step
    PatrolSpeed = 5, -- NpcPredatorRules.PatrolSpeed
    PatrolRadius = 25,
    IdleMin = 2,
    IdleMax = 5,
    VerticalLimit = 7, -- = Config.PredationVerticalLimit (the bump must be on the same level)
    CarryMax = 5, -- PROVISIONAL carry bag (docs/261 s5.2): the trip length
    StoreCap = 900, -- refuse a new catch before the stored-dino limit (identity sidecar ~1,000, docs/261 s5.4)
    NoteGapSeconds = 3, -- "Too big! Grow first" and friends at most once per 3 s
    TickSeconds = 0.1, -- = Config.PredationTickSeconds: the server catch step
    SpawnEverySeconds = 1,
})
local C = R.Config

-- Species tier roll per spawn (docs/261 s3.1 weights, Common..Legendary only in slice 1; Mythic/Secret come with slice 2). PROVISIONAL.
R.TierWeights = {70, 20, 7, 2.3, 0.6}

-- Word roll per biome (docs/261 s2.4, PROVISIONAL). Columns follow R.Words. Unknown biome = fern.
R.BiomeWords = {
    meadow = {45, 45, 10, 0, 0, 0},
    fern = {20, 35, 30, 12, 3, 0},
    conifer = {10, 25, 35, 20, 9, 1},
    marsh = {10, 25, 35, 20, 9, 1},
    badlands = {0, 15, 30, 30, 20, 5},
    volcanic = {0, 0, 25, 35, 28, 12},
}
-- Rarer = bigger (docs/261 s2.4 point 2): Rare and up are at least Small, Epic and up at least Normal.
R.MinWordForTier = {"tiny", "tiny", "small", "normal", "normal"}

local function finite(n: any): boolean
    return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function planar(ax: number, az: number, bx: number, bz: number): number
    local dx, dz = bx - ax, bz - az
    return math.sqrt(dx * dx + dz * dz)
end
R.planar = planar

function R.validWord(word: any): boolean
    return typeof(word) == "string" and R.Multiplier[word] ~= nil
end

function R.baseForTier(tier: any): number
    if not finite(tier) then return R.TierBase[1] end
    return R.TierBase[math.clamp(math.floor(tier :: number), 1, #R.TierBase)]
end

-- rarities = Config.SpeciesRarities. Unknown and secret species are tier 1 for size (docs/261 s2.1).
function R.baseNumber(speciesId: any, rarities: any): number
    if speciesId == R.KingSpecies then return R.KingBase end
    local tier = if typeof(rarities) == "table" and typeof(speciesId) == "string" then rarities[speciesId] else nil
    return R.baseForTier(tier or 1)
end

-- growth = the in-run growth SCALE (HubScaleRules.growthScale(GrowthScore)); wild dinos pass 1. Unrounded.
function R.sizeNumber(base: any, word: any, growth: any): number
    local b = if finite(base) then base :: number else R.TierBase[1]
    local m = if R.validWord(word) then R.Multiplier[word] else 1
    local g = if finite(growth) and (growth :: number) > 0 then growth :: number else 1
    return b * m * g
end

-- The whole number the player sees and every rule compares (kids read "Small 74", never decimals).
function R.display(n: any): number
    if not finite(n) then return 0 end
    return math.floor((n :: number) + 0.5)
end

-- Your own word: hatched / old dinos are Normal, the BIG trait is Big (docs/261 s2.5). BD-1448 (slice 3, Config.WildCatchEquipSizeEnabled):
-- an equipped caught copy plays its own word (sizeTag = the character's SizeTag attribute, set by the server only with the flag on), so a
-- Big Raptor catch starts at 65 x 1.2 = 78. Anything that is not a valid word falls back to today's Normal / Big.
function R.playerWord(big: any, sizeTag: any): string
    if R.validWord(sizeTag) then return sizeTag :: string end
    return if big == true then "big" else "normal"
end

-- BD-1448: the server's check before it stores an equipped word. instances = the DinosaurIdentity sidecar's `instances`; true only when
-- it still holds a CAUGHT plain copy of speciesId with exactly that word (a client can never claim a word it did not catch; a copy fused
-- away or let go takes its word with it).
function R.ownsCaughtWord(instances: any, speciesId: any, word: any): boolean
    if typeof(instances) ~= "table" or typeof(speciesId) ~= "string" or not R.validWord(word) then return false end
    for _, d in instances do
        if typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word and (d.stage == nil or d.stage == "base")
            and typeof(d.origin) == "table" and d.origin.kind == "catch" then
            return true
        end
    end
    return false
end

-- BD-1448: the shape check of the optional size word on the equip remote (before any profile read). nil = an ordinary equip.
function R.equipWordShape(word: any): boolean
    return word == nil or (typeof(word) == "string" and #word <= 12 and R.validWord(word))
end

-- BD-1452: THE size number of a player's dino, the one helper the server catch step (WildCatchService), the tags (WildTagClient) and
-- the My Dinos card share so they can never drift: base x word x DRAWN growth (HubScaleRules.drawnGrowthScale, so SmallSpawnScale counts).
-- cfg = Config (SpeciesRarities, SmallSpawnEnabled, SmallSpawnScale); hub = the HubScaleRules module, passed in so this file stays pure.
function R.playerNumber(speciesId: any, word: any, growthScore: any, cfg: any, hub: any): number
    local c = if typeof(cfg) == "table" then cfg else {}
    local drawn = if typeof(hub) == "table" then hub.drawnGrowthScale(growthScore, c.SmallSpawnEnabled == true, c.SmallSpawnScale) else 1
    return R.display(R.sizeNumber(R.baseNumber(speciesId, c.SpeciesRarities), word, drawn))
end

-- BD-1452 (QA: the card said 78, the run starts at 47 with small spawn): the short card text of a copy = its word and the number a run
-- really starts at ("Big 47" in the playtest, "Big 78" without small spawn), or nil for a junk word.
function R.startLabel(speciesId: any, word: any, cfg: any, hub: any): string?
    if not R.validWord(word) then return nil end
    return R.tagText(word, R.playerNumber(speciesId, word, 0, cfg, hub))
end

-- BD-1452: the size word of a listed copy: a caught copy's own word, else Big for the BIG trait, else Normal (docs/261 s2.5).
function R.copyWord(d: any): string
    if typeof(d) ~= "table" then return "normal" end
    return R.playerWord(d.big == true, d.sizeTag)
end

-- BD-1448 (docs/261 s2.2 "body follows the number"): the drawn body of an equipped word is word multiplier x drawn growth, capped at
-- today's largest drawn size (growth 4 x BIG 1.2 = 4.8) so camera, collider, movement and vegetation rules stay inside what is verified;
-- only a Gigantic / Jurassic dino near full growth reaches the cap (its number keeps growing).
R.MaxBodyScale = 4.8
function R.bodyScale(word: any, drawnGrowth: any): number
    local m = if R.validWord(word) then R.Multiplier[word] else 1
    local g = if finite(drawnGrowth) and (drawnGrowth :: number) > 0 then drawnGrowth :: number else 1
    return math.min(R.MaxBodyScale, m * g)
end

function R.canCatch(mine: any, theirs: any): boolean
    if not finite(mine) or not finite(theirs) then return false end
    return R.display(mine) > R.display(theirs) -- the SHOWN numbers (same rounding as the tag), strictly bigger, no margin
end

-- "green" (its shown number is smaller than yours), "red" (bigger), "white" (equal). No grey tier (owner 2026-12-10).
function R.tagColour(mine: any, theirs: any): string
    if R.canCatch(mine, theirs) then return "green" end
    if R.canCatch(theirs, mine) then return "red" end
    return "white"
end

function R.tagText(word: any, number: any): string
    return (R.WordNames[word] or "Normal") .. " " .. tostring(R.display(number))
end

-- Tags only within TagRange, or for a green dino up to FinderRange (gap 12: HUD noise).
function R.tagVisible(distance: any, colour: any): boolean
    if not finite(distance) then return false end
    local d = distance :: number
    return d <= C.TagRange or (colour == "green" and d <= C.FinderRange)
end

-- ---------------------------------------------------------------- the bump (server catch step)
-- carried = dinos in the bag now, stored = dinos the profile already holds. Returns "caught" or why not.
function R.bump(mine: any, theirs: any, carried: any, stored: any): string
    if not R.canCatch(mine, theirs) then
        return if R.canCatch(theirs, mine) then "too_big" else "same"
    end
    local n = if finite(carried) then carried :: number else 0
    if n >= C.CarryMax then return "full" end
    if R.homeFull(stored, n) then return "home_full" end
    return "caught"
end

function R.bagFull(carried: any): boolean
    return finite(carried) and (carried :: number) >= C.CarryMax
end

function R.homeFull(stored: any, carried: any): boolean
    local s = if finite(stored) then stored :: number else 0
    local c = if finite(carried) then carried :: number else 0
    return s + c + 1 > C.StoreCap
end

-- Every dino a profile holds (grouped collection: base, gold, emerald, diamond, event copies and variant copies).
function R.storedCount(collection: any): number
    if typeof(collection) ~= "table" then return 0 end
    local total = 0
    for _, entry in collection do
        if typeof(entry) == "table" then
            for _, key in {"base", "gold", "emerald", "diamond"} do
                if finite(entry[key]) then total += math.max(0, entry[key]) end
            end
            for _, n in (if typeof(entry.events) == "table" then entry.events else {}) do
                if finite(n) then total += math.max(0, n) end
            end
            for _, v in (if typeof(entry.variants) == "table" then entry.variants else {}) do
                if typeof(v) == "table" and finite(v.count) then total += math.max(0, v.count) end
            end
        end
    end
    return total
end

-- ---------------------------------------------------------------- keeping (docs/261 s5.3)
-- HOME (ManualExit) and a disconnect keep the bag; every defeat loses it in slice 1 (OWNER D1 drop-and-grab is slice 5).
function R.keepsOnEnd(reason: any): boolean
    return reason == "ManualExit" or reason == "Disconnect"
end

-- What settlement credits: a clean copy of the bag (at most CarryMax, valid words and species only), or nothing.
function R.settlementList(list: any, reason: any): {any}
    local out = {}
    if not R.keepsOnEnd(reason) or typeof(list) ~= "table" then return out end
    for _, c in list do
        if #out >= C.CarryMax then break end
        if typeof(c) == "table" and typeof(c.speciesId) == "string" and #c.speciesId > 0 and #c.speciesId <= 40 and R.validWord(c.sizeTag) then
            table.insert(out, {speciesId = c.speciesId, sizeTag = c.sizeTag, n = #out + 1})
        end
    end
    return out
end

-- ---------------------------------------------------------------- flee (gap 3)
-- state = {mode = "calm" | "flee" | "tired", untilT}. threatened = a player who can catch it is within FleeTriggerRange.
function R.newFlee(): any
    return {mode = "calm", untilT = 0}
end

function R.fleeStep(state: any, now: number, threatened: boolean): string
    if state.mode == "flee" and now >= state.untilT then
        state.mode, state.untilT = "tired", now + C.TireSeconds
    end
    if state.mode == "tired" and now >= state.untilT then
        state.mode, state.untilT = "calm", 0
    end
    if state.mode == "calm" and threatened then
        state.mode, state.untilT = "flee", now + C.FleeSeconds
    end
    return state.mode
end

function R.fleeSpeed(chaserSpeed: any): number
    local s = if finite(chaserSpeed) and (chaserSpeed :: number) > 0 then chaserSpeed :: number else 16
    return s * (1 + C.FleeSpeedBonus)
end

-- ---------------------------------------------------------------- spawning (phone caps, gap 13)
function R.countNear(x: number, z: number, points: any, radius: number): number
    local n = 0
    for _, p in points do
        if planar(x, z, p.x, p.z) <= radius then n += 1 end
    end
    return n
end

-- wilds / players = lists of {x, z}. Returns ok, reason.
function R.spawnAllowed(x: number, z: number, wilds: any, players: any): (boolean, string)
    if #wilds >= C.WildMax then return false, "server_cap" end
    for _, p in players do
        local d = planar(x, z, p.x, p.z)
        if d < C.SpawnMinPlayerDistance then return false, "too_close" end
        if d <= C.NearRadius and R.countNear(p.x, p.z, wilds, C.NearRadius) >= C.NearCap then return false, "near_cap" end
    end
    for _, w in wilds do
        if planar(x, z, w.x, w.z) < C.SpawnMinSeparation then return false, "crowded" end
    end
    return true, "ok"
end

-- farSince = when it was first seen far from every player (nil = near). Returns the new farSince and whether to remove it now.
function R.farStep(farSince: number?, nearestDistance: any, now: number): (number?, boolean)
    if not finite(nearestDistance) or (nearestDistance :: number) > C.FarDespawnDistance then
        local since = farSince or now
        return since, now - since >= C.FarDespawnSeconds
    end
    return nil, false
end

local function pickWeighted(weights: {number}, u: any): number
    local total = 0
    for _, w in weights do total += w end
    if total <= 0 then return 1 end
    local x = (if finite(u) then math.clamp(u :: number, 0, 0.999999) else 0) * total
    for i, w in weights do
        if x < w then return i end
        x -= w
    end
    return #weights
end

function R.rollTier(u: any): number
    return pickWeighted(R.TierWeights, u)
end

-- The word for one spawn: the biome row, restricted to words at or above the tier's minimum (re-roll inside the row);
-- a row with nothing left gives the minimum word.
function R.rollWord(biome: any, tier: any, u: any): string
    local row = R.BiomeWords[biome] or R.BiomeWords.fern
    local minWord = R.MinWordForTier[if finite(tier) then math.clamp(math.floor(tier :: number), 1, #R.MinWordForTier) else 1]
    local minRank = R.WordRank[minWord]
    local weights = {}
    local any = false
    for i, w in row do
        local ok = i >= minRank
        weights[i] = if ok then w else 0
        if ok and w > 0 then any = true end
    end
    if not any then return minWord end
    return R.Words[pickWeighted(weights, u)]
end

-- order = Config.SpeciesOrder, rarities = Config.SpeciesRarities -> {[tier] = {speciesId, ...}} in catalogue order.
function R.speciesByTier(order: any, rarities: any): {[number]: {string}}
    local out = {}
    for t = 1, #R.TierBase do out[t] = {} end
    for _, id in (if typeof(order) == "table" then order else {}) do
        local t = if typeof(rarities) == "table" then rarities[id] else nil
        if finite(t) and out[t] then table.insert(out[t], id) end
    end
    return out
end

-- ---------------------------------------------------------------- finder arrow (gaps 1 and 4)
-- greens = list of {x, z} the player can catch. Bag full: the arrow points HOME (home = {x, z}). Otherwise the nearest green
-- within FinderRange, or nil.
function R.finderTarget(carried: any, x: number, z: number, greens: any, home: any): any
    if R.bagFull(carried) then
        return if home then {kind = "home", x = home.x, z = home.z} else nil
    end
    local best, bestD = nil, C.FinderRange
    for _, g in greens or {} do
        local d = planar(x, z, g.x, g.z)
        if d <= bestD then best, bestD = g, d end
    end
    if not best then return nil end
    return {kind = "dino", x = best.x, z = best.z, distance = bestD, id = best.id}
end

-- The soft cue plays when the nearest green FIRST comes within CueRange (edge, not every tick).
function R.cueDue(distance: any, wasInside: boolean): (boolean, boolean)
    local inside = finite(distance) and (distance :: number) <= C.CueRange
    return inside and not wasInside, inside
end

-- ---------------------------------------------------------------- kid words (docs/72, docs/261 s5.6)
function R.speciesName(speciesId: any, names: any): string
    local n = if typeof(names) == "table" and typeof(speciesId) == "string" then names[speciesId] else nil
    return if typeof(n) == "string" then n else "Dino"
end

function R.caughtText(word: any, speciesName: any): string
    return "Caught a " .. (R.WordNames[word] or "Normal") .. " " .. tostring(speciesName) .. "!"
end

-- BD-1426 (lead smoke 2026-12-10: Run Complete said nothing about catches): the kept dinos as one short kid line, at most 3 names
-- then "+N more" ("Tiny Raptor, Small Compy +2 more"). list = settlement entries {speciesId, sizeTag}.
function R.runNames(list: any, names: any): string
    if typeof(list) ~= "table" then return "" end
    local parts, n = {}, 0
    for _, c in list do
        if typeof(c) == "table" then
            n += 1
            if n <= 3 then table.insert(parts, (R.WordNames[c.sizeTag] or "Normal") .. " " .. R.speciesName(c.speciesId, names)) end
        end
    end
    local text = table.concat(parts, ", ")
    if n > 3 then text ..= " +" .. tostring(n - 3) .. " more" end
    return text
end

R.Notes = {
    full = "Bag full! Go HOME",
    too_big = "Too big! Grow first",
    same = "Same size!",
    home_full = "Your dino home is full!",
    too_slow = "Too slow!", -- BD-1421 (slice 2): another player claimed this dino first (sent only with WildRareSpawnsEnabled)
}

function R.countText(carried: any): string
    local n = if finite(carried) then math.clamp(math.floor(carried :: number), 0, C.CarryMax) else 0
    return "DINOS " .. n .. "/" .. C.CarryMax
end

return R
