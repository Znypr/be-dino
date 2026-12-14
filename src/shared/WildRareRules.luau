--!strict
-- BD-1421 (docs/261 slice 2, owner 2026-12-10 "rarities like Steal an Egg; rare spawns are announced to the whole server"): the PURE
-- rules of wild-dino rarity, the announced rare spawns and the starter herd. No Roblox APIs, no requires: plain numbers and tables, so
-- tools/verify_wild_rare.py runs this same file in the pinned Luau runner and drives every branch.
-- Glue (all behind Config.WildRareSpawnsEnabled, which needs Config.WildCatchEnabled): src/server/WildCatchService.luau (roll, place,
-- claim, despawn, starter herd), src/server/RareHatchService.luau (spawnNews: the shared rare-news rate limit), src/client/HatchNewsChat
-- (postSpawn: one TextChatService system line), src/client/WildTagClient.client.luau (rarity line on the tag, beam, rare edge arrow).
-- Every number marked PROVISIONAL is a lead pick (owner delegated 2026-10-16) that slice 7 retunes from telemetry.
local R = {}

-- docs/261 s3.1: rarity per spawn. Ranks 1..6 are the existing rarity table (Theme.RarityColors / RarityWord.Names); Secret is the
-- secret-species look, which docs/149 SS3 draws in the tier-5 colour.
R.Rarities = {"common", "uncommon", "rare", "epic", "legendary", "mythic", "secret"}
R.Names = {common = "Common", uncommon = "Uncommon", rare = "Rare", epic = "Epic", legendary = "Legendary", mythic = "Mythic", secret = "Secret"}
R.Weights = {70, 20, 7, 2.3, 0.6, 0.08, 0.02} -- PROVISIONAL percent, in R.Rarities order (sum 100)
R.ColourRank = {common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5, mythic = 6, secret = 5}
-- Which species tier a rarity draws from (Config.SpeciesRarities); Mythic = tier 5 with a Mythic colour; Secret = a secret species.
R.SpeciesTier = {common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5, mythic = 5, secret = 1}
-- Announced to the whole server (chat line, beam and edge arrow for everyone, 3-minute life, the race).
R.Announced = {legendary = true, mythic = true, secret = true}
-- docs/261 s3.1: Mythic = a tier-5 dino in a Mythic colour (ProgressionConfig.EggColors rows with rarity "Mythic").
R.MythicColours = {"Red", "Black"}

R.Config = table.freeze({
    Lifetime = 180, -- PROVISIONAL WildRareLifetime: an announced dino runs away after 3 minutes
    SpawnMinPlayerDistance = 90, -- an announced dino appears at least this far from EVERY player (no camping)
    BandLow = 0.5, -- its number lands between half ...
    BandHigh = 0.9, -- ... and 0.9 x the median player number, so most players CAN catch it
    BeamCooldown = 300, -- PROVISIONAL: the catcher sees no beam for the next announced dino for 5 minutes
    MaxAnnouncedAlive = 1, -- one race at a time; an announced roll while one is alive becomes Epic (LEAD)
    EpicBeamRange = 120, -- an Epic gets a beam only for players this close (no chat, no arrow)
    PlaceTries = 40, -- random spots tried for an announced dino before the roll is given up
    StarterMin = 2, -- the first 30 seconds (gap 8): a brand-new save meets 2 ...
    StarterMax = 3, -- ... or 3 ...
    StarterWord = "small", -- ... Small ...
    StarterTier = 1, -- ... tier-1 wild dinos ...
    StarterRadius = 25, -- ... within 25 studs ...
    StarterRingMin = 10, -- ... but not on top of the player
})
local C = R.Config

local function finite(n: any): boolean
    return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function planar(ax: number, az: number, bx: number, bz: number): number
    local dx, dz = bx - ax, bz - az
    return math.sqrt(dx * dx + dz * dz)
end

function R.valid(rarity: any): boolean
    return typeof(rarity) == "string" and R.Names[rarity] ~= nil
end

-- ---------------------------------------------------------------- the roll
-- u in [0, 1). secretOk = Config.SecretSpeciesEnabled and a secret model is ready; otherwise a Secret roll counts as Common (s3.1).
-- weights (BD-1465, optional): WildCatchRules.boostWeights(R.Weights, weather) during a weather event; nil = R.Weights exactly as before.
function R.roll(u: any, secretOk: any, weights: any): string
    local list: {number} = if typeof(weights) == "table" and #weights == #R.Weights then weights else R.Weights
    local total = 0
    for _, w in list do total += w end
    local x = (if finite(u) then math.clamp(u :: number, 0, 0.999999) else 0) * total
    local pick = R.Rarities[#R.Rarities]
    for i, w in list do
        if x < w then pick = R.Rarities[i] break end
        x -= w
    end
    if pick == "secret" and secretOk ~= true then return "common" end
    return pick
end

function R.isAnnounced(rarity: any): boolean
    return typeof(rarity) == "string" and R.Announced[rarity] == true
end

-- One race at a time: an announced roll while another announced dino is alive becomes Epic.
function R.limitAlive(rarity: string, aliveAnnounced: any): string
    local n = if finite(aliveAnnounced) then aliveAnnounced :: number else 0
    if R.isAnnounced(rarity) and n >= C.MaxAnnouncedAlive then return "epic" end
    return rarity
end

-- ---------------------------------------------------------------- fairness (s3.2)
-- players = list of {x, z} (every player in the server). True when the spot is at least SpawnMinPlayerDistance from each.
function R.farFromAll(x: number, z: number, players: any): boolean
    for _, p in (if typeof(players) == "table" then players else {}) do
        if planar(x, z, p.x, p.z) < C.SpawnMinPlayerDistance then return false end
    end
    return true
end

function R.median(numbers: any): number?
    if typeof(numbers) ~= "table" or #numbers == 0 then return nil end
    local list = table.clone(numbers)
    table.sort(list)
    local n = #list
    if n % 2 == 1 then return list[(n + 1) // 2] end
    return (list[n // 2] + list[n // 2 + 1]) / 2
end

-- The word for an announced dino: its number (base x word, already scaled) lands in [BandLow, BandHigh] x the median player number.
-- words / multipliers = WildCatchRules.Words / .Multiplier. Picks the BIGGEST word inside the band (a proud catch that most can still
-- take); with no word inside, the word whose number is nearest the band (Tiny at worst). The catch rule itself never changes.
function R.bandWord(base: any, median: any, words: {string}, multipliers: {[string]: number}): string
    local b = if finite(base) and (base :: number) > 0 then base :: number else 1
    if not finite(median) or (median :: number) <= 0 then return words[1] end
    local lo, hi = (median :: number) * C.BandLow, (median :: number) * C.BandHigh
    local best: string? = nil
    for _, word in words do
        local n = b * multipliers[word]
        if n >= lo - 1e-9 and n <= hi + 1e-9 then best = word end
    end
    if best then return best end
    local nearest, gap = words[1], math.huge
    for _, word in words do
        local n = b * multipliers[word]
        local d = if n < lo then lo - n else n - hi
        if d < gap then nearest, gap = word, d end
    end
    return nearest
end

-- ---------------------------------------------------------------- the race (first catch wins)
-- record = the server's spawn record. claimedBy is set ONCE inside the single-threaded catch step; every later claim is refused.
function R.claim(record: any, who: any): boolean
    if typeof(record) ~= "table" or who == nil then return false end
    if record.claimedBy ~= nil then return false end
    record.claimedBy = who
    return true
end

-- One catch step: touchers in the order the step sees them. Returns the winner (or nil) and the refused list ("Too slow!").
function R.raceStep(record: any, touchers: {any}): (any, {any})
    local winner, refused = nil, {}
    for _, who in touchers do
        if R.claim(record, who) then winner = who else table.insert(refused, who) end
    end
    return winner, refused
end

function R.expired(spawnedAt: any, now: any): boolean
    if not finite(spawnedAt) or not finite(now) then return true end
    return (now :: number) - (spawnedAt :: number) >= C.Lifetime
end

-- The catcher's beam pause: until = when the catcher may see a beam again.
function R.cooldownUntil(caughtAt: number): number
    return caughtAt + C.BeamCooldown
end

-- Who sees the beam over a wild dino: announced = everyone (not the recent catcher); Epic = players within EpicBeamRange.
function R.beamVisible(rarity: any, distance: any, now: any, pauseUntil: any): boolean
    if R.isAnnounced(rarity) then
        return not (finite(pauseUntil) and finite(now) and (now :: number) < (pauseUntil :: number))
    end
    if rarity == "epic" then return finite(distance) and (distance :: number) <= C.EpicBeamRange end
    return false
end

-- ---------------------------------------------------------------- kid words (docs/72, s3.2)
function R.mythicColour(u: any): string
    local i = math.clamp(math.floor((if finite(u) then u :: number else 0) * #R.MythicColours) + 1, 1, #R.MythicColours)
    return R.MythicColours[i]
end

local function title(rarity: any, colour: any, speciesName: any): string
    local col = if rarity == "mythic" and typeof(colour) == "string" and colour ~= "" then colour .. " " else ""
    return (R.Names[rarity] or "Rare") .. " " .. col .. tostring(speciesName)
end

-- "Legendary T-Rex has spawned!", "Mythic Red Spinosaurus has spawned!", "Secret Duck has spawned!" (a spawn NAMES a secret, s3.2).
function R.spawnText(rarity: any, colour: any, speciesName: any): string
    return title(rarity, colour, speciesName) .. " has spawned!"
end

-- "Sam caught the Legendary T-Rex!"
function R.caughtText(playerName: any, rarity: any, colour: any, speciesName: any): string
    return tostring(playerName) .. " caught the " .. title(rarity, colour, speciesName) .. "!"
end

-- "The Legendary T-Rex ran away!"
function R.goneText(rarity: any, colour: any, speciesName: any): string
    return "The " .. title(rarity, colour, speciesName) .. " ran away!"
end

R.TooSlow = "Too slow!"

-- The small second tag line: the rarity word in its colour; Common shows nothing (less HUD noise, gap 12).
function R.tagLine(rarity: any): string
    if not R.valid(rarity) or rarity == "common" then return "" end
    return R.Names[rarity]
end

-- The client re-checks a spawn news payload ({k = "spawn", kind, rarity, species, colour, name}): known kind, announced rarity,
-- clean species (and catcher) name, a known Mythic colour. Returns the line or nil.
R.NewsKinds = {spawn = true, caught = true, gone = true}
R.MaxName = 20
R.MaxSpecies = 24
R.MaxLine = 80
function R.lineFromPayload(data: any): string?
    if typeof(data) ~= "table" or data.k ~= "spawn" or R.NewsKinds[data.kind] ~= true or not R.isAnnounced(data.rarity) then return nil end
    local species = data.species
    if typeof(species) ~= "string" or #species < 1 or #species > R.MaxSpecies or not string.find(species, "^[%w][%w %-'%.]*$") then return nil end
    local colour = data.colour
    if colour ~= nil and table.find(R.MythicColours, colour) == nil then return nil end
    local line
    if data.kind == "spawn" then
        line = R.spawnText(data.rarity, colour, species)
    elseif data.kind == "gone" then
        line = R.goneText(data.rarity, colour, species)
    else
        local name = data.name
        if typeof(name) ~= "string" or #name < 1 or #name > R.MaxName or not string.find(name, "^[%w_][%w_ ]*$") then return nil end
        line = R.caughtText(name, data.rarity, colour, species)
    end
    if #line > R.MaxLine then line = string.sub(line, 1, R.MaxLine) end
    return line
end

-- Owner 2026-12-13 ("too much of the same color... legendary would be gold"): the chat line is not one flat colour. The rarity
-- word wears its rarity colour (UITheme.RarityColors: Legendary gold, Mythic red; Secret pink, PROVISIONAL), a Mythic colour word
-- wears that colour, the species is white, the rest a soft grey so the coloured words stand out. Built only from checked fields.
R.ChatColours = {
    legendary = "#FFB800", mythic = "#FF2A2A", -- = UITheme.RarityColors (OWNER 2026-12-13 Roblox palette)
    -- OWNER 2026-12-14 "secret color is sometimes pink": Secret looks the same everywhere = black letters with a white outline
    -- (the tag look, UITheme), so it does not vanish on the dark chat; it was a PROVISIONAL pink here.
    secret = "#000000", secretOutline = "#FFFFFF",
    Red = "#FF6A5C", Black = "#A59BC8", -- Mythic colour words; Black in a light violet-grey so it reads on the dark chat
    species = "#FFFFFF", rest = "#D9DCE4", name = "#FFFFFF",
}
local function paint(hex: string, text: string): string
    return '<font color="' .. hex .. '">' .. text .. "</font>"
end
-- Owner 2026-12-13 ("doesnt show different colors, or weight" / "name of dinos also weight"): the rarity word, the Mythic colour
-- word and the species are bold; the rest of the line stays regular so the bold words stand out.
local function bold(hex: string, text: string): string
    return "<b>" .. paint(hex, text) .. "</b>"
end
local function richTitle(rarity: string, colour: any, species: string): string
    local cc = R.ChatColours
    local out = bold(cc[rarity] or cc.rest, R.Names[rarity] or "Rare")
    if rarity == "secret" then out = '<stroke color="' .. cc.secretOutline .. '" thickness="1">' .. out .. "</stroke>" end
    if rarity == "mythic" and typeof(colour) == "string" and cc[colour] then out ..= " " .. bold(cc[colour], colour) end
    return out .. " " .. bold(cc.species, species)
end
-- The same line as lineFromPayload, as rich text. nil whenever lineFromPayload is nil; plain-text length rules stay there.
function R.richLineFromPayload(data: any): string?
    if R.lineFromPayload(data) == nil then return nil end
    local cc = R.ChatColours
    local t = richTitle(data.rarity, data.colour, data.species)
    if data.kind == "spawn" then return t .. paint(cc.rest, " has spawned!") end
    if data.kind == "gone" then return paint(cc.rest, "The ") .. t .. paint(cc.rest, " ran away!") end
    return paint(cc.name, data.name) .. paint(cc.rest, " caught the ") .. t .. paint(cc.rest, "!")
end

-- ---------------------------------------------------------------- the first 30 seconds (gap 8)
function R.starterCount(u: any): number
    return if finite(u) and (u :: number) >= 0.5 then C.StarterMax else C.StarterMin
end

-- Spots for the starter herd around the player: evenly spread angles (offset by u), between StarterRingMin and StarterRadius.
-- radii = one number in [0, 1) per dino (the caller's rng); always within StarterRadius.
function R.starterSpots(x: number, z: number, count: number, angleU: any, radii: {number}): {{x: number, z: number}}
    local out = {}
    local n = math.clamp(math.floor(count), 0, C.StarterMax)
    local a0 = (if finite(angleU) then angleU :: number else 0) * 2 * math.pi
    for i = 1, n do
        local a = a0 + (i - 1) * 2 * math.pi / math.max(1, n)
        local u = radii[i]
        local r = C.StarterRingMin + (if finite(u) then math.clamp(u :: number, 0, 1) else 0.5) * (C.StarterRadius - C.StarterRingMin)
        table.insert(out, {x = x + math.cos(a) * r, z = z + math.sin(a) * r})
    end
    return out
end

-- BD-1523 (owner 2026-12-13 "add like some tiny compies, or big ones next to spawn, so the player learns fast the concept of not big
-- enough, or big enough to eat, 2 options and choosing the better one"; Config.WildSpawnLessonEnabled): the starter herd becomes a fixed
-- lesson of three Compies: Tiny and Small (both green for the starter Normal Compy, the Small one is the better catch) and Big (red, "Too
-- big! Grow first"). Starter Normal Compy 65 x spawn scale vs Tiny 0.5 / Small 0.7 / Big 1.2 of the same base: green, green, red at any scale.
R.LessonSpecies = "compy"
R.LessonWords = table.freeze({"tiny", "small", "big"})
-- The starter herd's {species?, word} list: the lesson set with the flag on (species fixed), else count x StarterWord (species = the
-- caller's tier pick, nil here).
function R.starterPlan(lessonOn: any, count: any): {{species: string?, word: string}}
    local out = {}
    if lessonOn == true then
        for _, word in R.LessonWords do table.insert(out, {species = R.LessonSpecies, word = word}) end
        return out
    end
    local n = if finite(count) then math.clamp(math.floor(count :: number), 0, C.StarterMax) else C.StarterMin
    for _ = 1, n do table.insert(out, {species = nil, word = C.StarterWord}) end
    return out
end

-- In the starter run the finder arrow turns HOME after the first catch (gap 8: "first catch inside 20 s, then the arrow points home").
function R.starterGoHome(starter: any, carried: any): boolean
    return starter == true and finite(carried) and (carried :: number) >= 1
end

return R
