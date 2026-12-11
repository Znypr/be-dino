--!strict
-- BD-1467 run HUD v3 (Config.RunHudV3Enabled; OWNER 2026-12-11 "Yes, build it" for the run HUD mock build/hud-mock, lead answers in docs/115):
-- the pure words and decisions of the run HUD. No Roblox services, no Instances: tools/verify_run_hud.py runs it (and its mutants) in the pinned
-- Luau runner. client/RunHud draws it; Shared/PhoneHudLayout places it.
--   * the dino card: the kit card in the dino's RARITY colour, the name, word chips that apply (size word, Shiny, the mutation as a coloured chip);
--   * the size number: THE shared number (WildCatchRules.playerNumber, BD-1452), so it always equals the tags and the catch step; "+N" when it
--     rises (bites closer than MergeSeconds add up), "BIG!" (the size step word + "!") when a new growth step is reached or the size word grows;
--   * the event line: rare spawn news and weather news, one line, EventSeconds long;
--   * the first-run world cue "Catch dinos smaller than you!" over the nearest smaller wild dino, first run only, nothing stored.
local Wild = require(script.Parent.WildCatchRules)
local Star = require(script.Parent.GrowthStarRules)

local R = {}

-- ---------------------------------------------------------------- the card
-- Kit card slot per species rarity rank (Config.SpeciesRarities 1..5; AssetSlots toybox_card_<rarity>, uploaded Toybox kit art, docs/77).
R.CardSlots = {"toybox_card_common", "toybox_card_uncommon", "toybox_card_rare", "toybox_card_epic", "toybox_card_legendary"}
function R.cardSlot(rank: any): string
    local i = if typeof(rank) == "number" and rank == rank then math.clamp(math.floor(rank), 1, #R.CardSlots) else 1
    return R.CardSlots[i]
end

-- The size word chip: words above Normal shout in capitals on green (the mock's "BIG"), Normal and smaller are grey title case ("Normal").
function R.wordChip(word: any): {text: string, colour: string}
    local w = if Wild.validWord(word) then word else "normal"
    if Wild.WordRank[w] > Wild.WordRank.normal then return {text = string.upper(Wild.WordNames[w]), colour = "green"} end
    return {text = Wild.WordNames[w], colour = "grey"}
end

-- The mutation chip: the kit button nearest the mutation's own colour (MutationLook.badge), white words (the mock's red "Ember").
R.MutationButton = {ember = "red", bloodmoon = "red", charged = "gold", seismic = "gold", frost = "blue", dewdrop = "green", aurora = "purple"}
R.ShinyChip = {text = "Shiny", colour = "gold"}

-- s = {word, shiny, mutation (id or ""), mutationName}. Only the chips that apply, in this order: size word, Shiny, mutation.
function R.chips(s: any): {{text: string, colour: string}}
    local t = if typeof(s) == "table" then s else {}
    local out = {R.wordChip(t.word)}
    if t.shiny == true then table.insert(out, R.ShinyChip) end
    local id = t.mutation
    if typeof(id) == "string" and id ~= "" and R.MutationButton[id] then
        local name = if typeof(t.mutationName) == "string" and t.mutationName ~= "" then t.mutationName else id
        table.insert(out, {text = name, colour = R.MutationButton[id]})
    end
    return out
end

-- The name on the card: the display name, else the id with a capital.
function R.name(speciesId: any, names: any): string
    local id = if typeof(speciesId) == "string" and speciesId ~= "" then speciesId else "compy"
    local n = if typeof(names) == "table" then names[id] else nil
    if typeof(n) == "string" and n ~= "" then return n end
    return string.upper(string.sub(id, 1, 1)) .. string.sub(id, 2)
end

-- ---------------------------------------------------------------- the size number
-- THE number (BD-1452): word = WildCatchRules.playerWord(BigDinosaur, SizeTag); cfg = Config; hub = HubScaleRules.
function R.number(speciesId: any, big: any, sizeTag: any, growth: any, cfg: any, hub: any): number
    return Wild.playerNumber(speciesId, Wild.playerWord(big, sizeTag), growth, cfg, hub)
end

R.MergeSeconds = 0.45 -- rises closer than this become one "+N"
R.PopSeconds = 1.2 -- the "+N" and "BIG!" pops stay this long, then fade
function R.plusText(gained: any): string?
    if typeof(gained) ~= "number" or gained ~= gained or gained < 1 or gained == math.huge then return nil end
    return "+" .. tostring(math.floor(gained))
end

-- The "BIG!" pop: the new growth step's word ("BIGGER!", "BIG!", "HUGE!", "GIANT!") when a rise inside a run crosses a step (GrowthStarRules),
-- else the size word when it grows ("BIG!", "GIGANTIC!"), else nil. Never on the first reading or outside a run.
function R.bigPop(before: any, after: any, wordBefore: any, wordAfter: any, running: boolean): string?
    if not running then return nil end
    local step = Star.grown(before, after, true)
    if step then return Star.Steps[step].word .. "!" end
    if Wild.validWord(wordBefore) and Wild.validWord(wordAfter) and Wild.WordRank[wordAfter] > Wild.WordRank[wordBefore] then
        return string.upper(Wild.WordNames[wordAfter]) .. "!"
    end
    return nil
end

-- ---------------------------------------------------------------- the event line
R.EventSeconds = 4
-- Weather news when an event starts (clear -> an event): "Rain is here!"; nil otherwise (between events the top middle stays empty).
function R.weatherLine(before: any, now: any, name: any): string?
    if now == nil or now == "" or now == "clear" or now == before then return nil end
    local what = if typeof(name) == "string" and name ~= "" then name else tostring(now)
    return what .. " is here!"
end

-- ---------------------------------------------------------------- the first-run world cue
R.CueText = "Catch dinos smaller than you!"
R.CueRange = 60 -- studs (the tags show within 60 studs: WildCatchRules.Config.FinderRange)
R.CueSeconds = 25 -- shown at most this long (run time), then done for the session
-- s = {starter (PrivateState StarterRun == 1), runState, caught (WildCatchCount), shown (seconds already shown), menuOpen, done}
-- First run only: the starter run of a brand-new save (read from the save, nothing new stored); gone after the first catch or CueSeconds.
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
