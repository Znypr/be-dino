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

-- Playtest economy: leave physical sizes and the legacy curve unchanged.
R.CatchBaseV2 = {30, 125, 500, 2000, 7750, 30000, 125000}
R.CatchSizeV2 = {tiny = .8, small = .9, normal = 1, big = 1.35, gigantic = 2, jurassic = 3}
R.CatchRankV2 = {common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5, mythic = 6, secret = 7}
R.WeightsV2 = {86, 11, 2.4, .5, .09, .009, .001}
local dense = table.clone(C)
dense.WildMax, dense.NearCap = 80, 16
R.DenseConfig = table.freeze(dense)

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

-- BD-1477 (slice 6): a caught dino's shown number as the boards keep it: a whole number 1..BoardMaxNumber, else nil (never trust shapes).
R.BoardMaxNumber = 100000
local function boardNumber(n: any): number?
    if not finite(n) then return nil end
    local v = n :: number
    if v % 1 ~= 0 or v < 1 or v > R.BoardMaxNumber then return nil end
    return v
end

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

-- BD-1476 (docs/261 slice 5c, Config.WildCatchMutationPerksEnabled): the server's check of ONE named caught copy before it stores or
-- plays its perk. instances = the identity sidecar's `instances` (keyed by instance id); true only when that id still names a CAUGHT
-- plain base copy of speciesId with exactly that size word (a forged, foreign, fused-away or Gold / Emerald / Diamond copy never counts).
function R.ownsCaughtInstance(instances: any, speciesId: any, word: any, instanceId: any): boolean
    if typeof(instances) ~= "table" or typeof(speciesId) ~= "string" or typeof(instanceId) ~= "string" or not R.validWord(word) then return false end
    local d = instances[instanceId]
    return typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word and (d.stage == "base" or d.stage == nil)
        and typeof(d.origin) == "table" and d.origin.kind == "catch"
end

-- BD-1476: the shape check of the optional instance id on the equip remote (before any profile read). nil = an ordinary equip.
function R.equipInstanceShape(instanceId: any): boolean
    return instanceId == nil or (typeof(instanceId) == "string" and #instanceId >= 1 and #instanceId <= 80)
end

-- BD-1448: the shape check of the optional size word on the equip remote (before any profile read). nil = an ordinary equip.
function R.equipWordShape(word: any): boolean
    return word == nil or (typeof(word) == "string" and #word <= 12 and R.validWord(word))
end

-- BD-1452: THE size number of a player's dino, the one helper the server catch step (WildCatchService), the tags (WildTagClient) and
-- the My Dinos card share so they can never drift: base x word x DRAWN growth (HubScaleRules.drawnGrowthScale, so SmallSpawnScale counts).
-- cfg = Config (SpeciesRarities, SmallSpawnEnabled, SmallSpawnScale); hub = the HubScaleRules module, passed in so this file stays pure.
function R.rankV2(speciesId: any, rarities: any, spawnRarity: any): number
    -- A species has ONE rarity. Tyrannosaurus is the Mythic; other tier-5 species stay Legendary.
    if speciesId == R.KingSpecies then return 6 end
    if spawnRarity == "secret" then return 7 end
    local tier = if typeof(rarities) == "table" and typeof(speciesId) == "string" then rarities[speciesId] else nil
    return if finite(tier) then math.clamp(math.floor(tier), 1, 7) else 1
end

function R.speciesByTierV2(order: any, rarities: any): {[number]: {string}}
    local out = {{}, {}, {}, {}, {}, {}, {}}
    for _, species in order do table.insert(out[R.rankV2(species, rarities, nil)], species) end
    return out
end

function R.requirementV2(speciesId: any, word: any, rarities: any, spawnRarity: any): number
    return R.display(R.CatchBaseV2[R.rankV2(speciesId, rarities, spawnRarity)] * (R.CatchSizeV2[word] or 1))
end

function R.playerNumber(speciesId: any, word: any, growthScore: any, cfg: any, hub: any, spawnRarity: any?): number
    local c = if typeof(cfg) == "table" then cfg else {}
    if c.ProgressionCurveV2Enabled == true then
        local growth = if finite(growthScore) then math.max(0, growthScore) else 0
        local perFood = if finite(c.GrowthPerFood) and c.GrowthPerFood > 0 then c.GrowthPerFood else .1
        return R.display(R.requirementV2(speciesId, word, c.SpeciesRarities, spawnRarity) + growth / perFood)
    end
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

-- Tags only within TagRange (gap 12: HUD noise). BD-1523 (owner 2026-12-13 "remove wildtags of dinos too far away"): green dinos no longer
-- keep their tag out to FinderRange; the finder arrow still looks that far. colour is kept for the callers.
function R.tagVisible(distance: any, colour: any): boolean
    if not finite(distance) then return false end
    return (distance :: number) <= C.TagRange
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
-- traits (BD-1465, only with Config.WildCatchTraitsEnabled): {genesValid = EggGenetics.valid}; each kept dino then also carries its checked
-- traits (R.cleanTraits). nil = slice 1 exactly: the same three fields, nothing else.
-- board (BD-1477, only with Config.CatchLoopSlice6Enabled): true = each kept dino also keeps its shown number (a whole 1..BoardMaxNumber)
-- and rare = true (exactly true) for the boards; anything else is dropped. nil = no board fields.
function R.settlementList(list: any, reason: any, traits: any, board: any): {any}
    local out = {}
    if not R.keepsOnEnd(reason) or typeof(list) ~= "table" then return out end
    for _, c in list do
        if #out >= C.CarryMax then break end
        if typeof(c) == "table" and typeof(c.speciesId) == "string" and #c.speciesId > 0 and #c.speciesId <= 40 and R.validWord(c.sizeTag) then
            local kept = {speciesId = c.speciesId, sizeTag = c.sizeTag, n = #out + 1}
            if typeof(traits) == "table" then
                local t = R.cleanTraits(c, traits.genesValid)
                kept.stage, kept.shiny, kept.mutationId, kept.genes = t.stage, t.shiny, t.mutationId, t.genes
            end
            if typeof(c.rarity) == "string" and R.CatchRankV2[c.rarity] then kept.rarity = c.rarity end
            if board == true then
                kept.number = boardNumber(c.number)
                kept.rare = if c.rare == true then true else nil
            end
            table.insert(out, kept)
        end
    end
    return out
end

-- ---------------------------------------------------------------- BD-1465 slice 5a: wild traits, featured spawns, weather boost
-- docs/261 slice 5a + s3.3, behind Config.WildCatchTraitsEnabled (WildCatchService, WildTagClient, ProfileEggs settlement). Every chance
-- is PROVISIONAL (slice 7 retunes). Pure: the caller passes every uniform u in [0, 1) and every table it needs (ProgressionConfig.Weather,
-- BiomeRotation.Featured, EggGenetics.valid), so tools/verify_wild_traits.py drives every branch deterministically.
R.TraitChance = table.freeze({
    shiny = 0.006, -- = Config.ShinyChance; no weather gate for wild dinos (s3.3)
    gold = 0.01, emerald = 0.0025, diamond = 0.0005, -- OWNER D3: a REAL fusion stage, credited to collection gold/emerald/diamond
    biomeMutation = 0.03, -- the biome's own mutation (BiomeMutation below)
})
R.Stages = {"diamond", "emerald", "gold"} -- rarest first (one roll decides the stage)
-- The biome's mutation (s3.3): volcanic Ember, conifer Frost, marsh Dewdrop, badlands Seismic. Meadow and fern have none.
R.BiomeMutation = {volcanic = "ember", conifer = "frost", marsh = "dewdrop", badlands = "seismic"}
-- = MutationLook.Order (tools/verify_wild_traits.py checks it never drifts); the only mutation ids settlement accepts.
R.MutationIds = {"dewdrop", "charged", "frost", "seismic", "ember", "aurora", "bloodmoon"}
-- LEAD 2026-12-11 (docs/261 slice 5a point 4): with BiomeRotationEnabled the whole island is one rotation biome; its word row (s2.4) and
-- biome mutation come from this map. meadow -> fern (the gentle all-round row: the whole-island meadow must not be Tiny/Small only),
-- jungle -> marsh (wet: Dewdrop), desert -> badlands (Seismic), tundra -> conifer (Frost), volcano -> volcanic (Ember).
-- The start meadow (NpcPredatorRules safe zone) keeps the harmless meadow row in every biome.
R.RotationRow = {meadow = "fern", jungle = "marsh", desert = "badlands", tundra = "conifer", volcano = "volcanic"}
R.FeaturedWeight = 2 -- PROVISIONAL: a featured species is x2 as likely inside its rarity tier (= BiomeFeatured.Multiplier)
R.WeatherBoost = 2 -- PROVISIONAL: during a weather event the Rare-and-up rarity weights double ...
R.RareFrom = 3 -- ... = weight index 3 and up (Rare, Epic, Legendary, Mythic, Secret); Common + Uncommon shrink to keep 100 %
-- The one word on the tag's trait line (docs/72: one word), highest first: Diamond > Emerald > Gold > Shiny > mutation.
R.TraitNames = {diamond = "Diamond", emerald = "Emerald", gold = "Gold", shiny = "Shiny", dewdrop = "Dewdrop", charged = "Charged",
    frost = "Frost", seismic = "Seismic", ember = "Ember", aurora = "Aurora", bloodmoon = "Blood Moon"}
-- Existing uploaded icons (AssetSlots / Theme.ImageIds names): fusion tier badges, mutation badges, the star for Shiny.
R.TraitIcons = {diamond = "tier_diamond", emerald = "tier_emerald", gold = "tier_gold", shiny = "notify_star", dewdrop = "mutation_dewdrop",
    charged = "mutation_charged", frost = "mutation_frost", seismic = "mutation_seismic", ember = "mutation_ember", aurora = "mutation_aurora",
    bloodmoon = "mutation_bloodmoon"}

local function validMutation(id: any): boolean
    return typeof(id) == "string" and table.find(R.MutationIds, id) ~= nil
end
R.validMutation = validMutation

local function validStage(stage: any): boolean
    return typeof(stage) == "string" and table.find(R.Stages, stage) ~= nil
end
R.validStage = validStage

-- BD-1413 wild tag v2 (OWNER 2026-12-13, "similar to what ride a dino does": every modifier and the dino label shown). The tag's top row:
-- every modifier word in CAPS (docs/264 s3.3), rarest first like the chips (docs/264 s3.1): stage, Shiny, mutation, then the size word
-- ("Normal" is never written). Each entry: key = the colour key for the client (a stage / "shiny" / a mutation id / "size"), text = the word.
function R.tagMods(stage: any, shiny: any, mutation: any, word: any): {{key: string, text: string}}
    local out = {}
    if validStage(stage) and R.TraitNames[stage] then table.insert(out, {key = stage, text = string.upper(R.TraitNames[stage])}) end
    if shiny == true then table.insert(out, {key = "shiny", text = string.upper(R.TraitNames.shiny)}) end
    if validMutation(mutation) then table.insert(out, {key = mutation, text = string.upper(R.TraitNames[mutation] or mutation)}) end
    if typeof(word) == "string" and word ~= "normal" and R.WordNames[word] then table.insert(out, {key = "size", text = string.upper(R.WordNames[word])}) end
    return out
end
-- The bottom line: "Required:" + the shown number (green = you can catch it, red = bigger than you, white = the same; R.tagColour).
R.RequiredWord = "Required:"
function R.requiredNumber(number: any): string
    return tostring(R.display(number))
end

-- The word row a spawn uses: the start meadow is always "meadow"; with rotation on (rotationBiome = the CurrentBiome attribute) the mapped row;
-- else the BiomeMap region (slice 1).
function R.wordBiome(region: any, rotationBiome: any, inSafe: any): string
    if inSafe == true then return "meadow" end
    local mapped = if typeof(rotationBiome) == "string" then R.RotationRow[rotationBiome] else nil
    if mapped then return mapped end
    return if typeof(region) == "string" and R.BiomeWords[region] then region else "fern"
end

-- A weather event is active while the WeatherId attribute is a real id other than "clear".
function R.weatherActive(weatherId: any): boolean
    return typeof(weatherId) == "string" and weatherId ~= "" and weatherId ~= "clear"
end

-- The active weather's mutation and its own chance (ProgressionConfig.Weather rows {id, mutation, chance}); nil when clear / unknown.
function R.weatherMutation(weatherId: any, rows: any): (string?, number)
    if not R.weatherActive(weatherId) or typeof(rows) ~= "table" then return nil, 0 end
    for _, row in rows do
        if typeof(row) == "table" and row.id == weatherId and validMutation(row.mutation) and finite(row.chance) then
            return row.mutation, math.clamp(row.chance, 0, 1)
        end
    end
    return nil, 0
end

-- Weather boost (s3.3 / slice 5a point 5): a NEW list with every weight from RareFrom up doubled and the lower ones scaled down so the
-- total is unchanged. Not active (or nothing left to shrink) = an unchanged copy.
function R.boostWeights(weights: {number}, active: any): {number}
    local out = table.clone(weights)
    if active ~= true then return out end
    local total, rare = 0, 0
    for i, w in weights do
        total += w
        if i >= R.RareFrom then rare += w end
    end
    local low, lowLeft = total - rare, total - rare * R.WeatherBoost
    if low <= 0 or lowLeft <= 0 then return out end
    for i, w in weights do
        out[i] = if i >= R.RareFrom then w * R.WeatherBoost else w * lowLeft / low
    end
    return out
end

-- One species from its rarity tier's pool; a species on `featured` (BiomeRotation.Featured[biome], nil = none) is FeaturedWeight x as likely.
function R.pickSpecies(pool: {string}, featured: any, u: any): string?
    if #pool == 0 then return nil end
    local weights = {}
    for i, id in pool do
        weights[i] = if typeof(featured) == "table" and table.find(featured, id) ~= nil then R.FeaturedWeight else 1
    end
    return pool[R.pickWeighted(weights, u)] -- (defined further down, with the spawn rolls)
end

-- The stage of one spawn (one roll, rarest first): "diamond" / "emerald" / "gold", or nil (a plain dino).
function R.rollStage(u: any): string?
    local x = if finite(u) then u :: number else 1
    local edge = 0
    for _, stage in R.Stages do
        edge += (R.TraitChance :: any)[stage]
        if x < edge then return stage end
    end
    return nil
end

-- The mutation of one spawn: the weather's at its own chance first, else the biome's at TraitChance.biomeMutation, else nil.
function R.rollMutation(uWeather: any, uBiome: any, weatherMutation: any, weatherChance: any, row: any): string?
    if validMutation(weatherMutation) and finite(uWeather) and finite(weatherChance) and (uWeather :: number) < (weatherChance :: number) then
        return weatherMutation
    end
    local own = if typeof(row) == "string" then R.BiomeMutation[row] else nil
    if own and finite(uBiome) and (uBiome :: number) < R.TraitChance.biomeMutation then return own end
    return nil
end

-- All traits of one spawn. u = {stage, shiny, weather, biome} uniforms; ctx = {row (the word row), weatherMutation, weatherChance}.
-- LEAD: a Gold/Emerald/Diamond dino has no mutation (MutationLook: fused tiers never get a mutation tint; the grouped gold/emerald/diamond
-- counters hold no mutation). Shiny is independent of everything (looks only).
function R.rollTraits(u: any, ctx: any): {stage: string?, shiny: boolean, mutationId: string?}
    local uu = if typeof(u) == "table" then u else {}
    local c = if typeof(ctx) == "table" then ctx else {}
    local stage = R.rollStage(uu.stage)
    local shiny = finite(uu.shiny) and (uu.shiny :: number) < R.TraitChance.shiny
    local mutation = if stage then nil else R.rollMutation(uu.weather, uu.biome, c.weatherMutation, c.weatherChance, c.row)
    return {stage = stage, shiny = shiny, mutationId = mutation}
end

-- The one trait the tag shows (priority Diamond > Emerald > Gold > Shiny > mutation), or nil for a plain dino.
function R.tagTrait(traits: any): string?
    if typeof(traits) ~= "table" then return nil end
    if validStage(traits.stage) then return traits.stage end
    if traits.shiny == true then return "shiny" end
    if validMutation(traits.mutationId) then return traits.mutationId end
    return nil
end

local GENE_KEYS = {conditionId = "string", hatchSuccess = "boolean", primaryColorId = "string", secondaryColorId = "string", blend = "number", patternId = "string"}
-- Never trust shapes (settlement): a checked copy of a carried dino's traits. Unknown stage / mutation dropped; shiny only when exactly true;
-- genes = a fresh table of the known gene keys only (short strings, finite blend), kept only when genesValid (EggGenetics.valid) accepts it.
function R.cleanTraits(c: any, genesValid: any): {stage: string?, shiny: boolean?, mutationId: string?, genes: any?}
    local out = {}
    if typeof(c) ~= "table" then return out end
    if validStage(c.stage) then out.stage = c.stage end
    if c.shiny == true then out.shiny = true end
    if validMutation(c.mutationId) and out.stage == nil then out.mutationId = c.mutationId end
    local g = c.genes
    if typeof(g) == "table" and getmetatable(g) == nil and typeof(genesValid) == "function" then
        local copy, ok = {}, true
        for key, kind in GENE_KEYS do
            local v = rawget(g, key)
            if v ~= nil then
                if typeof(v) ~= kind or (kind == "string" and #(v :: string) > 40) or (kind == "number" and not finite(v)) then ok = false break end
                copy[key] = v
            end
        end
        if ok then
            local valid = pcall(function() ok = genesValid(copy) == true end)
            if valid and ok then out.genes = copy end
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
function R.spawnAllowed(x: number, z: number, wilds: any, players: any, denseEnabled: any?): (boolean, string)
    local C = if denseEnabled == true then R.DenseConfig else R.Config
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
R.pickWeighted = pickWeighted

-- weights (BD-1465, optional): the tier weights to roll with (R.boostWeights during weather); nil = R.TierWeights exactly as before.
function R.rollTier(u: any, weights: any): number
    return pickWeighted(if typeof(weights) == "table" then weights else R.TierWeights, u)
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

-- BD-1471 (docs/261 slice 5a leftovers, Config.WildCatchTraitsEnabled): the special catch toast. Only Gold / Emerald / Diamond and Shiny,
-- highest first (Diamond > Emerald > Gold > Shiny); a mutation or a plain catch = nil (the plain catch toast stays). One line, kid text
-- (docs/72): at most CatchToastMax characters with the species, else "Caught a Gold dino!".
R.CatchToastMax = 30
R.CatchToastTraits = {"diamond", "emerald", "gold", "shiny"}
function R.catchTrait(traits: any): string?
    if typeof(traits) ~= "table" then return nil end
    if validStage(traits.stage) then return traits.stage end
    if traits.shiny == true then return "shiny" end
    return nil
end
function R.traitCaughtText(trait: any, speciesName: any): string?
    if typeof(trait) ~= "string" or not table.find(R.CatchToastTraits, trait) then return nil end
    local word = R.TraitNames[trait]
    local article = if string.match(word, "^[AEIOU]") then "an" else "a"
    local text = "Caught " .. article .. " " .. word .. " " .. tostring(speciesName) .. "!"
    if #text > R.CatchToastMax then text = "Caught " .. article .. " " .. word .. " dino!" end
    return text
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

-- ---------------------------------------------------------------- BD-1477 slice 6: run summary and boards
-- docs/261 slice 6, behind Config.CatchLoopSlice6Enabled (ScreensCohesion Run Complete, ProfileEggs settlement, Leaderboards).

-- Run Complete's summary line (kid text, docs/72): "You kept 4 dinos!", "You kept 1 dino!"; nil at 0 (nothing is shown).
function R.keptText(count: any): string?
    if not finite(count) then return nil end
    local n = math.floor(count :: number)
    if n <= 0 then return nil end
    return if n == 1 then "You kept 1 dino!" else "You kept " .. tostring(n) .. " dinos!"
end

-- R.runNames' line split back into its names and the "+N more" count ("Tiny Raptor, Small Compy +2 more" -> {..2 names}, 2).
function R.splitRunNames(text: any): ({string}, number)
    if typeof(text) ~= "string" or text == "" then return {}, 0 end
    local body, more = text, 0
    local head, extra = string.match(text, "^(.-) %+(%d+) more$")
    if head then body, more = head, tonumber(extra) or 0 end
    local parts = {}
    for part in string.gmatch(body, "[^,]+") do
        local p = string.match(part, "^%s*(.-)%s*$")
        if p and p ~= "" then table.insert(parts, p) end
    end
    return parts, more
end

-- The kept names fitted to ONE line (Studio QA: "Tiny Pachycephalosaur" was cut off). fits(text) = true when the text fits the line at
-- the kit's 14 px floor (the client measures with TextService). Fewer names first (the "+N more" count grows), then the first name
-- without its size word ("Pachycephalosaur +3 more"); nothing fits = "" (the summary line stands alone). Never a cut word.
function R.fitRunNames(text: any, fits: any): string
    local parts, more = R.splitRunNames(text)
    if #parts == 0 or typeof(fits) ~= "function" then return "" end
    local function line(k: number, first: string?): string
        local shown = table.move(parts, 1, k, 1, {})
        if first then shown[1] = first end
        local s = table.concat(shown, ", ")
        local rest = more + #parts - k
        if rest > 0 then s ..= " +" .. tostring(rest) .. " more" end
        return s
    end
    for k = #parts, 1, -1 do
        local s = line(k, nil)
        if fits(s) then return s end
    end
    local species = string.match(parts[1], "^%S+%s+(.+)$")
    if species then
        local s = line(1, species)
        if fits(s) then return s end
    end
    return ""
end

-- "Rare catches" counts Rare and up (docs/82 tiers). With the slice 2 rarity roll the spawn's own rarity decides; without it the species
-- tier (Config.SpeciesRarities, Rare = 3, the same line as ObjectiveService.RareTier "Hatch Rare or better").
R.RareTier = 3
R.RareRarities = {rare = true, epic = true, legendary = true, mythic = true, secret = true}
function R.isRareCatch(rarity: any, speciesTier: any): boolean
    if typeof(rarity) == "string" then return R.RareRarities[rarity] == true end
    return finite(speciesTier) and (speciesTier :: number) >= R.RareTier
end

-- The board day: whole UTC days since 1970 (the server clock; "today" resets at UTC midnight like the daily goals).
function R.boardDay(now: any): number
    return if finite(now) then math.floor((now :: number) / 86400) else 0
end

-- The additive profile field catchBoard = {day, best, rare}: best = the highest shown number banked on `day`, rare = Rare-and-up dinos
-- banked ever. Credited from the kept list (R.settlementList with board = true) inside the run settlement transaction, so the run id
-- ledger makes it exactly-once. Returns the SAME value (nil stays nil) when the list adds nothing; a new day starts best at 0.
function R.creditBoard(board: any, list: any, day: any): any
    if not finite(day) or typeof(list) ~= "table" then return board end
    local best, rare = 0, 0
    for _, c in list do
        if typeof(c) == "table" then
            local n = boardNumber(c.number)
            if n and n > best then best = n end
            if c.rare == true then rare += 1 end
        end
    end
    if best == 0 and rare == 0 then return board end
    local old = if typeof(board) == "table" then board else {}
    local oldBest = if old.day == day then (boardNumber(old.best) or 0) else 0
    local oldRare = if finite(old.rare) and old.rare > 0 then math.floor(old.rare) else 0
    return {day = day, best = math.max(oldBest, best), rare = math.min(oldRare + rare, 1000000000)}
end

-- What the boards show for `day`: best today (0 on another day) and the rare count.
function R.boardView(board: any, day: any): (number, number)
    if typeof(board) ~= "table" then return 0, 0 end
    local best = if board.day == day then (boardNumber(board.best) or 0) else 0
    local rare = if finite(board.rare) and board.rare > 0 then math.floor(board.rare) else 0
    return best, rare
end

return R
