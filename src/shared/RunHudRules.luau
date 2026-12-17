--!strict
-- BD-1473 run HUD v2 (Config.RunHudV3Enabled; OWNER 2026-12-11 rejected the BD-1467 card HUD: "really ugly and bad hud, just learn from ride a
-- dino or steal an egg, and see exactly what they do, copy that here"). Layout and behaviour of two top Roblox games (layout reference only,
-- none of their art), with our kit art. The pure words and decisions; no Roblox services, no Instances: tools/verify_run_hud.py runs it (and
-- its mutants) in the pinned Luau runner. client/RunHud draws it; Shared/PhoneHudLayout places it.
--   * the stat stack: your size number (THE shared number, WildCatchRules.playerNumber, BD-1452) with a "+N" pop when it rises, crystals,
--     and EGGS only while you carry eggs;
--   * the catch hotbar: one slot per carried catch (WildCatchRules.Config.CarryMax = 5), filled in catch order from the server's catch notes;
--     a short name ("Pachyc." style) and the species rarity colour; it IS the catch progress (no DINOS n/5 text);
--   * the biome strip when a run starts and when the island biome changes in a run (BiomeRotation names);
--   * the big banner for big moments: a new growth step ("BIG!") and a Rare-or-better catch ("EPIC!");
--   * tips as plain outlined words: rare spawn news;
--   * the first-run world cue "Catch dinos smaller than you!" over the nearest smaller wild dino, first run only, nothing stored.
local Wild = require(script.Parent.WildCatchRules)
local Star = require(script.Parent.GrowthStarRules)

local R = {}

-- ---------------------------------------------------------------- the size number
-- THE number (BD-1452): word = WildCatchRules.playerWord(BigDinosaur, SizeTag); cfg = Config; hub = HubScaleRules.
function R.number(speciesId: any, big: any, sizeTag: any, growth: any, cfg: any, hub: any, rarity: any?): number
    return Wild.playerNumber(speciesId, Wild.playerWord(big, sizeTag), growth, cfg, hub, rarity)
end

R.MergeSeconds = 0.45 -- rises closer than this become one "+N"
R.PopSeconds = 1.2 -- the "+N" pop stays this long, then fades
function R.plusText(gained: any): string?
    if typeof(gained) ~= "number" or gained ~= gained or gained < 1 or gained == math.huge then return nil end
    return "+" .. tostring(math.floor(gained))
end

-- The EGGS row shows only while you carry eggs (Ride a Dino shows only what you have).
function R.eggsShown(eggs: any, running: boolean): boolean
    return running and typeof(eggs) == "number" and eggs == eggs and eggs >= 1
end

-- ---------------------------------------------------------------- the catch hotbar
R.Slots = Wild.Config.CarryMax -- one slot per carried catch
-- A server catch note ("caught|small|raptor", WildCatchService) -> {word, species}; anything else nil.
-- BD-1471: a Gold+ / Shiny catch adds a 4th field ("caught|small|raptor|gold", WildCatchTraitsEnabled); the slot ignores it.
function R.parseCatch(note: any): {word: string, species: string}?
    if typeof(note) ~= "string" then return nil end
    local kind, word, species = string.match(note, "^(%a+)|(%a+)|([%w_]+)|?%a*$")
    if kind ~= "caught" or not Wild.validWord(word) then return nil end
    return {word = word :: string, species = species :: string}
end
-- The slots after a change. slots = the current list ({species, word} per filled slot, catch order), count = the character's WildCatchCount,
-- caught = the newest parsed catch (nil = none). A smaller count (HOME banked them, a new run) drops the tail; a catch fills the next slot;
-- a count above what the notes told fills unknown slots (species nil) so the bar never shows fewer than the bag holds. Never more than Slots.
function R.fill(slots: any, count: any, caught: any): {{species: string?, word: string?}}
    local n = if typeof(count) == "number" and count == count then math.clamp(math.floor(count), 0, R.Slots) else 0
    local out = {}
    for i, s in (if typeof(slots) == "table" then slots else {}) do
        if i > n then break end
        table.insert(out, s)
    end
    while #out < n do table.insert(out, {species = nil, word = nil}) end
    R.place(out, caught)
    return out
end
-- A catch goes into the first slot the count opened without a name (the count and the note may arrive in either order); false = no open
-- slot yet (client/RunHud keeps the note and tries again when the count rises).
function R.place(slots: {{species: string?, word: string?}}, caught: any): boolean
    if typeof(caught) ~= "table" or typeof(caught.species) ~= "string" then return false end
    for i, s in slots do
        if s.species == nil then
            slots[i] = {species = caught.species, word = caught.word}
            return true
        end
    end
    return false
end
-- The slot's name: the display name cut to fit, Ride a Dino style ("Pachycephalosaurus" -> "Pachyc."). maxChars counts the dot.
function R.slotName(name: any, maxChars: any): string
    local text = if typeof(name) == "string" then name else ""
    local m = if typeof(maxChars) == "number" and maxChars == maxChars then math.max(2, math.floor(maxChars)) else 6
    if #text <= m then return text end
    return string.sub(text, 1, m - 1) .. "."
end
-- The slot border = the species rarity (Config.SpeciesRarities 1..5); unknown = Common.
function R.slotRank(rank: any, curveV2: any?): number
    return if typeof(rank) == "number" and rank == rank then math.clamp(math.floor(rank), 1, if curveV2 then 7 else 5) else 1
end

-- ---------------------------------------------------------------- the big banner
R.BigSeconds = 1.6 -- the angled banner pops, holds, then fades
R.BigTilt = -4 -- degrees (Ride a Dino's banner leans up to the right)
R.RareCatchRank = 3 -- a Rare (3) or better catch gets the banner
R.RankWords = {"COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY"}
-- A new growth step in a run ("BIG!", "HUGE!", the step words), else the size word growing ("GIGANTIC!"); never on the first reading.
function R.bigPop(before: any, after: any, wordBefore: any, wordAfter: any, running: boolean): string?
    if not running then return nil end
    local step = Star.grown(before, after, true)
    if step then return Star.Steps[step].word .. "!" end
    if Wild.validWord(wordBefore) and Wild.validWord(wordAfter) and Wild.WordRank[wordAfter] > Wild.WordRank[wordBefore] then
        return string.upper(Wild.WordNames[wordAfter]) .. "!"
    end
    return nil
end
-- A catch of rank >= RareCatchRank: its rarity word ("EPIC!"); otherwise nil (the slot pop says it).
function R.catchBanner(rank: any, curveV2: any?): string?
    if curveV2 and rank == 6 then return "MYTHIC!" end
    if curveV2 and rank == 7 then return "SECRET!" end
    if typeof(rank) ~= "number" or rank ~= rank then return nil end
    local r = math.clamp(math.floor(rank), 1, #R.RankWords)
    if r < R.RareCatchRank then return nil end
    return R.RankWords[r] .. "!"
end

-- ---------------------------------------------------------------- the biome strip
R.StripSeconds = 3 -- shown, then fades
-- The biome to announce: on entering a run (wasRunning false -> running) and when the island biome changes in a run; else nil.
-- before/now = BiomeRotation biome ids; names = BiomeRotation.Names.
function R.biomeStrip(wasRunning: boolean, running: boolean, before: any, now: any, names: any): string?
    if not running or typeof(now) ~= "string" then return nil end
    if wasRunning and now == before then return nil end
    local name = if typeof(names) == "table" then names[now] else nil
    return if typeof(name) == "string" and name ~= "" then name else nil
end
-- The strip's icon: an uploaded weather icon (UIIconAssets) per biome until dedicated biome icons exist.
R.BiomeIcons = {meadow = "weather", jungle = "rain", desert = "quake", tundra = "blizzard", volcano = "volcano"}
-- LEAD 2026-12-11 (BD-1473 gate): biome news shows ONLY on the island in a run, never in the hub or the cave homes room (the old top
-- banner's "Desert Canyon! Frozen Tundra in 3 min" covered the pen sign there). With the flag on:
--   * the old top banner: never in a run (the strip and the big banner speak there); at home only for weather events, never a biome line;
--   * the WeatherVisuals biome cards: "Storm incoming" only in a run; the "<biome> time" arrival card never (the strip says it).
function R.oldBannerShown(running: boolean, biomeLine: boolean): boolean
    if running then return false end
    return not biomeLine
end
function R.biomeCardShown(running: boolean, kind: string): boolean
    return running and kind == "warning"
end

-- ---------------------------------------------------------------- the plate look
-- LEAD review of #806: stat plates, hotbar slots and the right buttons are near-black, about half see-through, with a thin light edge
-- (Ride a Dino's look), never olive or khaki; an empty slot's border is the same thin white/grey line. Numbers are white, only icons
-- carry colour.
-- transparency 0.25: at the asked 0.45-0.55 (and at 0.35) the yellow meadow sand shows through as olive / khaki (Studio A/B 2026-12-11),
-- so the plates are more solid; they still let the world through.
R.Plate = {rgb = {10, 10, 12}, transparency = 0.25, edge = {235, 235, 240}, edgeTransparency = 0.55, edgePx = 1.5}
R.NumberRGB = {255, 255, 255}

-- ---------------------------------------------------------------- the catch tip
R.CatchFallback = "Caught a dino!"
-- The toast for a catch: "Caught a Compy!" (species only, no size word). fits(text) says whether the words fit the toast lane (the client
-- measures with TextService, room kept for a "  x9" count); a name that would not fit gives "Caught a dino!", never a cut-off "...".
function R.catchTip(speciesName: any, fits: ((string) -> boolean)?): string
    if typeof(speciesName) ~= "string" or speciesName == "" then return R.CatchFallback end
    local full = "Caught a " .. speciesName .. "!"
    if fits == nil or fits(full) then return full end
    return R.CatchFallback
end

-- ---------------------------------------------------------------- tips
R.TipSeconds = 4 -- rare spawn news (weather news stays the WeatherVisuals title card: one announcement per event)

-- ---------------------------------------------------------------- the first-run world cue
R.CueText = "Catch dinos smaller than you!"
R.CueRange = 60 -- studs (the tags show within 60 studs: WildCatchRules.Config.TagRange)
R.CueSeconds = 25 -- shown at most this long (run time), then done for the session
-- s = {starter (PrivateState StarterRun == 1), runState, caught (WildCatchCount), shown (seconds already shown), menuOpen, done}
function R.cueOn(s: any): boolean
    if typeof(s) ~= "table" or s.done == true or s.menuOpen == true then return false end
    if s.starter ~= true or s.runState ~= "Active" then return false end
    if typeof(s.caught) == "number" and s.caught > 0 then return false end
    return typeof(s.shown) ~= "number" or s.shown < R.CueSeconds
end
-- The cue's dino: the nearest wild dino SMALLER than you (its number below yours) within CueRange. list = {{number, distance}}; returns the index.
function R.cueTarget(mine: any, list: any): number?
    if typeof(mine) ~= "number" or typeof(list) ~= "table" then return nil end
    local best, bestD = nil, R.CueRange
    for i, w in list do
        if typeof(w) == "table" and typeof(w.distance) == "number" and Wild.canCatch(mine, w.number) and w.distance <= bestD then
            best, bestD = i, w.distance
        end
    end
    return best
end

return R
