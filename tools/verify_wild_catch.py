"""BD-1395 catch loop slice 1 (docs/261): proof of the wild-dino catch rules (src/shared/WildCatchRules.luau) in the pinned Luau runner, plus wiring.

    python tools/verify_wild_catch.py --runner <luau.exe>

1. Rules, the real module run bare with the real Config numbers (species, tiers, PredationScoreMultiplier) and ScaleLadder.Sizing:
   - the base table is 10 x the ScaleLadder height target rounded to 5 (65 75 80 90 95, T-Rex king 105) and every species x word
     (22 + 9 secret species x 6 words) gets the right number; the T-Rex is the biggest at every word;
   - canCatch and the tag colour for every pair of those 186 numbers against each other (BD-1428: strictly bigger shown number catches, equal does not);
   - the owner's examples (87 catches 86, 87 vs 87 white, 80 vs 87 green from the 87 side; Normal Compy 65, Small T-Rex 74, 330 food = 84);
   - tag range, bump verdicts (caught / too big / same / bag full / home full), the flee and tire timer, the chase always ends,
     the server and near caps, far despawn, the word and tier rolls, finder arrow, cue edge, kid words;
   - the phone numbers equal tools/qa/phone_budgets.json "wildCatch".
2. Identity: the real DinosaurIdentity accepts a caught dino (origin kind "catch", size word kept) and reconciles it again unchanged.
3. Settlement, the real ProfileRepository + ProfileEggs in the rewards harness: HOME credits the kept dinos as plain copies exactly once
   (HOME twice, reload = duplicate), a defeat credits none, a disconnect keeps them, a forged list is capped and cleaned, flag off = nothing.
4. Mutants: each broken copy of the rules (and two of the settlement) must fail.
5. Wiring: flag off by default and on in the playtest profile, every glue file gated, CI runs this check.
"""
import argparse
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
RULES = 'src/shared/WildCatchRules.luau'
SERVICE = 'src/server/WildCatchService.luau'
CLIENT = 'src/client/WildTagClient.client.luau'
EGGS = 'src/server/ProfileEggs.luau'
LIFE = 'src/server/RunLifecycle.luau'
IDENTITY = 'src/server/DinosaurIdentity.luau'
CI_LINE = 'python tools/verify_wild_catch.py --runner /tmp/luau/luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8').replace('\r\n', '\n')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


def config_block(name):
    config = read('src/shared/Config.luau')
    a = config.index('    ' + name + ' = {')
    b = config.index('}', a)
    return config[a + len('    ' + name + ' = '):b + 1]


def config_number(name):
    m = re.search(r'^    ' + name + r' = ([0-9.]+),', read('src/shared/Config.luau'), re.M)
    return m.group(1)


def sizing():
    text = read('src/shared/ScaleLadder.luau')
    block = text[text.index('ScaleLadder.Sizing = {'):]
    block = block[:block.index('\n}')]
    get = lambda pattern: re.search(pattern, block).group(1)  # noqa: E731
    return {'growth': get(r'growthPerTier = ([0-9.]+)'), 'top': get(r'topTier = (\d+)'), 'king': get(r'kingSteps = (\d+)'),
            'tier1': get(r'height = \{tier1 = ([0-9.]+)\}'), 'kingSpecies': get(r'kingSpecies = "(\w+)"')}


def secret_ids():
    m = re.search(r'Secret\.Order = table\.freeze\(\{([^}]*)\}\)', read('src/shared/SecretSpeciesConfig.luau'))
    return re.findall(r'"(\w+)"', m.group(1))


def budgets():
    return json.loads(read('tools/qa/phone_budgets.json'))['wildCatch']


RULES_BODY = r'''
local R, H, W = Rules, HubScale, Rules.Config
local function round5(x) return math.floor(x / 5 + 0.5) * 5 end
-- 1. base numbers from ScaleLadder.Sizing (10 x the height target, rounded to 5)
for t = 1, SIZING.top do
    assert(R.TierBase[t] == round5(10 * SIZING.tier1 * SIZING.growth ^ (t - 1)), "tier " .. t .. " base must follow ScaleLadder.Sizing")
end
assert(R.KingBase == round5(10 * SIZING.tier1 * SIZING.growth ^ (SIZING.top + SIZING.king - 1)), "the king base follows ScaleLadder.Sizing")
assert(R.KingSpecies == SIZING.kingSpecies, "the king is ScaleLadder's king")
assert(R.TierBase[1] == 65 and R.TierBase[2] == 75 and R.TierBase[3] == 80 and R.TierBase[4] == 90 and R.TierBase[5] == 95 and R.KingBase == 105, "docs/261 s2.1 table")
-- owner multipliers (D2) and the provisional two
assert(R.Multiplier.tiny == 0.5 and R.Multiplier.small == 0.7 and R.Multiplier.normal == 1 and R.Multiplier.big == 1.2, "OWNER D2 multipliers")
assert(R.Multiplier.gigantic == 1.5 and R.Multiplier.jurassic == 2, "PROVISIONAL Gigantic / Jurassic")
assert(#R.Words == 6, "six words")
assert(W.CatchMargin == nil, "BD-1428: the catch rule has no margin (predation keeps Config.PredationScoreMultiplier " .. MARGIN .. ")")
assert(W.VerticalLimit == VLIMIT and W.TickSeconds == TICK, "the catch step uses the predation step numbers")
-- every species x word
local all = {}
for _, id in ORDER do table.insert(all, id) end
for _, id in SECRETS do table.insert(all, id) end
assert(#ORDER == 22 and #SECRETS == 9, "22 + 9 species")
local numbers = {}
for _, id in all do
    local base = R.baseNumber(id, RARITIES)
    local want = if id == "tyrannosaurus" then 105 elseif RARITIES[id] then R.TierBase[RARITIES[id]] else 65
    assert(base == want, id .. " base " .. base)
    for _, word in R.Words do
        table.insert(numbers, {id = id, word = word, n = R.display(R.sizeNumber(base, word, 1))})
    end
end
assert(R.baseNumber("not-a-dino", RARITIES) == 65 and R.baseNumber(nil, nil) == 65, "unknown = tier 1")
for _, word in R.Words do
    local rex = R.display(R.sizeNumber(105, word, 1))
    for _, id in all do
        if id ~= "tyrannosaurus" then assert(R.display(R.sizeNumber(R.baseNumber(id, RARITIES), word, 1)) < rex, "T-Rex biggest at " .. word .. " (" .. id .. ")") end
    end
end
-- every pair against each other
local pairsChecked = 0
for _, a in numbers do
    for _, b in numbers do
        local can = R.canCatch(a.n, b.n)
        assert(can == (a.n > b.n), "canCatch " .. a.n .. " vs " .. b.n) -- BD-1428: whole numbers, strictly bigger
        local colour = R.tagColour(a.n, b.n)
        if a.n > b.n then assert(colour == "green", "green " .. a.n .. "/" .. b.n)
        elseif a.n < b.n then assert(colour == "red", "red " .. a.n .. "/" .. b.n)
        else assert(colour == "white", "white " .. a.n .. "/" .. b.n) end
        assert(not (R.canCatch(a.n, b.n) and R.canCatch(b.n, a.n)), "never both ways")
        pairsChecked += 1
    end
end
assert(pairsChecked == 186 * 186, "186 numbers against each other")
-- BD-1428 owner 2026-12-10: any smaller SHOWN number can be caught, equal cannot
assert(R.canCatch(87, 86) and not R.canCatch(87, 87) and not R.canCatch(86, 87), "87 catches 86, 87 vs 87 no, 86 vs 87 no")
assert(R.tagColour(87, 86) == "green" and R.tagColour(87, 87) == "white" and R.tagColour(80, 87) == "red" and R.tagColour(87, 80) == "green", "colours: smaller green, equal white, bigger red")
assert(not R.canCatch(87.4, 86.6) and not R.canCatch(86.6, 87.4) and R.canCatch(87.6, 86.4), "compares the SHOWN numbers: 87.4 and 86.6 both show 87 = equal, no catch")
assert(R.tagColour(87.4, 86.6) == "white" and R.tagColour(86.6, 87.4) == "white" and R.tagColour(87.6, 86.4) == "green" and R.tagColour(86.4, 87.6) == "red", "shown numbers decide the colour")
assert(R.bump(87.4, 86.6, 0, 0) == "same", "unrounded 87.4 vs 86.6 does not catch")
assert(not R.canCatch(0 / 0, 1) and not R.canCatch(1, math.huge) and R.tagColour(nil, 5) == "white", "junk never catches")
-- owner examples (docs/261)
assert(R.display(R.sizeNumber(65, "normal", 1)) == 65, "a new Normal Compy is 65")
assert(R.requirementV2("tyrannosaurus", "normal", RARITIES, "common") == 30000, "T-Rex is always mythic")
assert(R.requirementV2("compy", "jurassic", RARITIES, "common") == 90, "Jurassic common needs 90")
assert(R.requirementV2("compy", "jurassic", RARITIES, nil) < R.requirementV2("stegosaurus", "tiny", RARITIES, nil), "rarity dominates size")
assert(R.playerNumber("compy", "normal", 100, {SpeciesRarities = RARITIES, ProgressionCurveV2Enabled = true, GrowthPerFood = .1}, H) == 1030, "catch strength grows with food independent of drawn cap")
local fixedPools = R.speciesByTierV2({"tyrannosaurus", "spinosaurus", "mosasaurus"}, RARITIES)
assert(#fixedPools[6] == 1 and fixedPools[6][1] == "tyrannosaurus" and #fixedPools[5] == 2, "one canonical spawn tier per species")
assert(R.DenseConfig.WildMax == 80 and R.DenseConfig.NearCap == 16, "dense catch caps")
assert(R.display(R.sizeNumber(105, "small", 1)) == 74, "Small T-Rex 74")
assert(R.display(R.sizeNumber(65, "big", 1)) == 78, "Big Compy is 78")
assert(R.canCatch(75, 74) and not R.canCatch(74, 74), "BD-1428: Small T-Rex turns green at 75")
assert(R.tagColour(78, 74) == "green" and R.canCatch(78, 74), "BD-1428: Big Compy 78 now catches Small T-Rex 74")
assert(R.display(R.sizeNumber(65, "normal", H.growthScale(33))) == 84, "about 330 food (growth 33) = 84")
assert(R.playerWord(true) == "big" and R.playerWord(false) == "normal" and R.playerWord(nil) == "normal", "player word: BIG trait = Big")
for _, wild in {46, 33, 38, 40} do assert(R.canCatch(65, wild), "a new Compy catches " .. wild) end
assert(not R.canCatch(65, 65) and R.canCatch(65, R.display(75 * 0.7 + 7)), "but not a Normal Compy; a 60 is smaller, so yes")
assert(R.tagText("small", 74) == "Small 74" and R.tagText("jurassic", 210.4) == "Jurassic 210", "tag words")
for _, x in numbers do assert(not string.find(R.tagText(x.word, x.n), "%."), "no decimals on a tag") end
-- tag range (gap 12)
assert(R.tagVisible(60, "white") and not R.tagVisible(60.5, "white") and not R.tagVisible(61, "red"), "white/red only within 60")
assert(R.tagVisible(60, "green") and not R.tagVisible(61, "green") and not R.tagVisible(299, "green") and not R.tagVisible(nil, "green"), "BD-1523: green tags only within 60 too")
-- the bump
assert(R.bump(66, 65, 0, 0) == "caught" and R.bump(65, 65, 0, 0) == "same" and R.bump(65, 66, 0, 0) == "too_big", "bump verdicts (BD-1428: one bigger catches, equal is same)")
assert(R.bump(80, 46, W.CarryMax - 1, 0) == "caught" and R.bump(80, 46, W.CarryMax, 0) == "full", "carry bag of " .. W.CarryMax)
assert(W.CarryMax == 5, "PROVISIONAL bag 5")
assert(R.bump(80, 46, 0, W.StoreCap - 1) == "caught" and R.bump(80, 46, 0, W.StoreCap) == "home_full" and R.bump(80, 46, 2, W.StoreCap - 2) == "home_full", "refused before the stored-dino limit")
assert(W.StoreCap < 1000, "below the ~1,000 identity limit")
assert(R.bagFull(5) and not R.bagFull(4) and not R.bagFull(nil), "bag full")
-- flee and tire (gap 3)
local s = R.newFlee()
assert(R.fleeStep(s, 0, false) == "calm", "calm")
assert(R.fleeStep(s, 1, true) == "flee", "runs when threatened")
assert(R.fleeStep(s, 3.99, false) == "flee", "keeps running for 3 s")
assert(R.fleeStep(s, 4, true) == "tired", "then tires, even if still chased")
assert(R.fleeStep(s, 7.99, true) == "tired", "tired for 4 s")
assert(R.fleeStep(s, 8, true) == "flee", "then can run again")
assert(math.abs(R.fleeSpeed(22) - 24.2) < 1e-9 and R.fleeSpeed(nil) > 0, "your speed + 10 %")
-- a chase always ends in a catch: player 22 studs/s starts at the flee trigger distance
local gap, t = W.FleeTriggerRange, 0
local st = R.newFlee()
local caughtAt = nil
while t < 30 do
    local mode = R.fleeStep(st, t, gap <= W.FleeTriggerRange)
    local wildSpeed = if mode == "flee" then R.fleeSpeed(22) else W.PatrolSpeed
    gap += (wildSpeed - 22) * 0.1
    t += 0.1
    if gap <= 3 then caughtAt = t break end
end
assert(caughtAt and caughtAt <= W.FleeSeconds + W.TireSeconds, "a short chase ends in a catch before the dino can run again")
-- caps (gap 13)
assert(W.WildMax == BUDGET.wildMax and W.NearCap == BUDGET.nearCap and W.NearRadius == BUDGET.nearRadius, "phone_budgets.json wildCatch caps")
assert(W.FarDespawnDistance == BUDGET.farDespawnDistance and W.FarDespawnSeconds == BUDGET.farDespawnSeconds and W.SleepRange == BUDGET.sleepRange, "phone_budgets.json far/sleep")
assert(W.SpawnRingMax < W.NearRadius and W.SpawnRingMin >= W.SpawnMinPlayerDistance, "a spawn lands inside the near radius, away from the player")
local players = {{x = 0, z = 0}, {x = 500, z = 0}}
local wilds = {}
for i = 1, W.NearCap do table.insert(wilds, {x = 40 + i * 11, z = 0}) end
assert(not R.spawnAllowed(0, 60, wilds, players), "a 7th near the first player is refused")
local ok, why = R.spawnAllowed(0, 200, wilds, players)
assert(ok, "far from that player is fine (" .. why .. ")")
assert(select(2, R.spawnAllowed(10, 10, {}, players)) == "too_close", "never beside a player")
local full = {}
for i = 1, W.WildMax do table.insert(full, {x = 1000 + i * 20, z = 1000}) end
assert(select(2, R.spawnAllowed(0, 300, full, players)) == "server_cap", "the server cap")
-- random fill: the near cap is never broken at spawn time
local seed = 7
local function rnd() seed = (seed * 48271) % 2147483647 return seed / 2147483647 end
local pts = {}
local herd = {}
for _ = 1, 4000 do
    local p = {x = (rnd() - 0.5) * 600, z = (rnd() - 0.5) * 600}
    if R.spawnAllowed(p.x, p.z, herd, players) then table.insert(herd, p) end
end
assert(#herd <= W.WildMax, "never above the server cap")
for _, pl in players do assert(R.countNear(pl.x, pl.z, herd, W.NearRadius) <= W.NearCap, "never above the near cap") end
-- far despawn
local since, gone = R.farStep(nil, 250, 100)
assert(since == 100 and not gone, "far: the clock starts")
since, gone = R.farStep(since, 250, 119.9)
assert(not gone, "not before 20 s")
since, gone = R.farStep(since, 250, 120)
assert(gone, "gone after 20 s far from everybody")
since, gone = R.farStep(100, 150, 130)
assert(since == nil and not gone, "a player came near: the clock resets")
-- keeping (HOME / disconnect keep, defeat loses)
local bag = {{speciesId = "raptor", sizeTag = "small", n = 1}, {speciesId = "compy", sizeTag = "tiny", n = 2}}
assert(#R.settlementList(bag, "ManualExit") == 2 and #R.settlementList(bag, "Disconnect") == 2, "HOME and disconnect keep")
for _, reason in {"Defeated", "Eaten", "Death", "Fell", nil} do assert(#R.settlementList(bag, reason) == 0, "a defeat loses them (" .. tostring(reason) .. ")") end
local forged = {}
for i = 1, 9 do table.insert(forged, {speciesId = "raptor", sizeTag = if i == 2 then "huge" else "small", n = 99}) end
local clean = R.settlementList(forged, "ManualExit")
assert(#clean == W.CarryMax and clean[1].n == 1 and clean[5].n == 5, "capped at the bag and renumbered")
assert(#R.settlementList({{speciesId = 5, sizeTag = "small"}}, "ManualExit") == 0 and #R.settlementList("x", "ManualExit") == 0, "junk dropped")
assert(R.storedCount({compy = {base = 2, gold = 1, diamond = 0, emerald = 1, events = {ember = 2}, variants = {k = {count = 3}}}, raptor = {base = 1}}) == 10, "stored count")
-- rolls
local byTier = R.speciesByTier(ORDER, RARITIES)
local total = 0
for t2 = 1, 5 do total += #byTier[t2] end
assert(total == 22 and #byTier[1] == 5 and #byTier[5] == 3, "species by tier")
local counts = {0, 0, 0, 0, 0}
local N = 100000
for i = 1, N do counts[R.rollTier((i - 0.5) / N)] += 1 end
local tw = 0
for _, w in R.TierWeights do tw += w end
for t2 = 1, 5 do assert(math.abs(counts[t2] / N - R.TierWeights[t2] / tw) < 0.01, "tier odds " .. t2) end
for biome, row in R.BiomeWords do
    local rowTotal = 0
    for _, w in row do rowTotal += w end
    assert(rowTotal == 100, biome .. " row sums to 100")
    for tier = 1, 5 do
        local seen = {}
        for i = 1, 2000 do
            local word = R.rollWord(biome, tier, (i - 0.5) / 2000)
            seen[word] = (seen[word] or 0) + 1
            assert(R.WordRank[word] >= R.WordRank[R.MinWordForTier[tier]], biome .. " tier " .. tier .. " minimum word")
        end
        if tier == 1 then
            for wi, w in row do assert(math.abs((seen[R.Words[wi]] or 0) / 2000 - w / 100) < 0.01, biome .. " odds " .. R.Words[wi]) end
        end
    end
end
for i = 1, 500 do local w = R.rollWord("meadow", 1, i / 500) assert(w == "tiny" or w == "small" or w == "normal", "meadow: Tiny/Small/Normal only") end
assert(R.rollWord("swamp", 1, 0.5) ~= nil and R.rollWord("volcanic", 1, 0) == "normal", "unknown biome = fern; the volcano starts at Normal")
-- finder and cue
local f = R.finderTarget(0, 0, 0, {{x = 100, z = 0, id = "a"}, {x = 30, z = 40, id = "b"}}, {x = 0, z = 30})
assert(f.kind == "dino" and f.id == "b" and f.distance == 50, "nearest green")
assert(R.finderTarget(0, 0, 0, {{x = 400, z = 0}}, nil) == nil, "nothing beyond the finder range")
assert(R.finderTarget(5, 0, 0, {{x = 30, z = 40}}, {x = 0, z = 30}).kind == "home", "a full bag points HOME")
local due, inside = R.cueDue(39, false)
assert(due and inside, "cue when it first comes within 40")
due, inside = R.cueDue(20, true)
assert(not due and inside, "no repeat while it stays near")
due, inside = R.cueDue(41, true)
assert(not due and not inside, "leaving resets")
-- kid words (docs/72)
assert(R.caughtText("small", "Raptor") == "Caught a Small Raptor!", "caught toast")
assert(R.Notes.full == "Bag full! Go HOME" and R.Notes.too_big == "Too big! Grow first", "notes")
assert(R.countText(3) == "DINOS 3/5" and R.countText(9) == "DINOS 5/5", "DINOS n/5")
assert(R.speciesName("tyrannosaurus", NAMES) == "T-Rex" and R.speciesName("zzz", NAMES) == "Dino", "names")
-- BD-1426: Run Complete names the kept dinos, at most 3 then "+N more"
assert(R.runNames({{speciesId = "tyrannosaurus", sizeTag = "tiny"}}, NAMES) == "Tiny T-Rex", "one name")
assert(R.runNames({}, NAMES) == "" and R.runNames(nil, NAMES) == "", "no catches = empty")
local five = {}
for i = 1, 5 do five[i] = {speciesId = "tyrannosaurus", sizeTag = "small"} end
assert(R.runNames(five, NAMES) == "Small T-Rex, Small T-Rex, Small T-Rex +2 more", "3 names then +N more")
print("wild catch rules ok")
'''

IDENTITY_BODY = r'''
local collection = {compy = {base = 1, gold = 0, diamond = 0}, raptor = {base = 0, gold = 0, diamond = 0}}
local state = assert(Identity.reconcile(collection, nil, "u1"))
collection.raptor.base += 1
local id = Identity.catch(state, "raptor", {kind = "catch", runId = "r1", n = 1}, "small")
collection.compy.base += 1
local id2 = Identity.catch(state, "compy", {kind = "catch", runId = "r1", n = 2}, "tiny")
local after, reason = Identity.reconcile(collection, state, "u1")
assert(after, "a caught dino reconciles (" .. tostring(reason) .. ")")
assert(after.instances[id].origin.kind == "catch" and after.instances[id].origin.runId == "r1" and after.instances[id].sizeTag == "small", "origin and word kept")
assert(after.instances[id2].bucketKey == "compy/base" and after.instances[id2].sizeTag == "tiny", "a plain base copy")
local n = 0
for _ in after.instances do n += 1 end
assert(n == 3, "three dinos: the old one and two catches")
local again = assert(Identity.reconcile(collection, after, "u1"))
assert(again.instances[id].sizeTag == "small" and again.nextId == after.nextId, "reconcile again changes nothing")
print("wild catch identity ok")
'''

E2E = r'''
local function settle(u, id, catches, list) return Repository.commitRunSettlement(u, id, catches, nil, 60, nil, nil, list) end
local function base(u, species) return data[key(u)].collection[species].base end
local bag = {{speciesId = "raptor", sizeTag = "small", n = 1}, {speciesId = "compy", sizeTag = "tiny", n = 2}}
-- flag off (the default build): nothing is credited and the stored outcome has no new field
GameConfig.WildCatchEnabled = false
local a = user(95001) assert(Repository.load(a))
local okA, outA = settle(a, "wc-off", 3, bag)
assert(okA and base(a, "raptor") == 0 and base(a, "compy") == 1 and outA.wildCatches == nil, "flag off: no credit")
GameConfig.WildCatchEnabled = true
-- HOME: credited once, as plain copies
local u = user(95002) assert(Repository.load(u))
local ok, out, status = settle(u, "wc-1", 0, WildCatchRulesReal.settlementList(bag, "ManualExit"))
assert(ok and status == "committed", "a run with no eggs but kept dinos is written (" .. tostring(status) .. ")")
assert(base(u, "raptor") == 1 and base(u, "compy") == 2 and out.wildCatches == 2, "HOME keeps both")
local ok2, _, status2 = settle(u, "wc-1", 0, WildCatchRulesReal.settlementList(bag, "ManualExit"))
assert(ok2 and status2 == "duplicate" and base(u, "raptor") == 1 and base(u, "compy") == 2, "HOME twice: exactly once")
assert(Repository.load(u))
local ok3, _, status3 = settle(u, "wc-1", 0, WildCatchRulesReal.settlementList(bag, "ManualExit"))
assert(ok3 and status3 == "duplicate" and base(u, "raptor") == 1, "after a reload: still exactly once")
-- defeat: RunLifecycle hands an empty list
local ok4 = settle(u, "wc-2", 0, WildCatchRulesReal.settlementList(bag, "Defeated"))
assert(ok4 and base(u, "raptor") == 1 and base(u, "compy") == 2, "a defeat loses them")
-- disconnect keeps
local ok5 = settle(u, "wc-3", 2, WildCatchRulesReal.settlementList(bag, "Disconnect"))
assert(ok5 and base(u, "raptor") == 2 and base(u, "compy") == 3, "a disconnect keeps them")
-- a forged list is cleaned: at most the bag, valid words, known species
local forged = {}
for i = 1, 8 do table.insert(forged, {speciesId = if i == 1 then "not-a-dino" else "gallimimus", sizeTag = if i == 2 then "huge" else "big", n = i}) end
local ok6, out6 = settle(u, "wc-4", 0, forged)
assert(ok6 and base(u, "gallimimus") == 4 and out6.wildCatches == 4, "capped and cleaned: " .. tostring(base(u, "gallimimus")))
GameConfig.WildCatchEnabled = false
print("wild catch settlement ok")
'''


def luau(runner, script, marker):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'wild.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and marker in out.stdout, (out.stdout + out.stderr).strip()


def rules_script(rules_text):
    s = sizing()
    b = budgets()
    lua_list = lambda items: '{' + ', '.join('"%s"' % i for i in items) + '}'  # noqa: E731
    head = ('local ORDER = ' + config_block('SpeciesOrder') + '\nlocal RARITIES = ' + config_block('SpeciesRarities')
            + '\nlocal NAMES = ' + config_block('SpeciesDisplayNames') + '\nlocal SECRETS = ' + lua_list(secret_ids())
            + '\nlocal MARGIN = ' + config_number('PredationScoreMultiplier') + '\nlocal VLIMIT = ' + config_number('PredationVerticalLimit')
            + '\nlocal TICK = ' + config_number('PredationTickSeconds')
            + '\nlocal SIZING = {growth = %s, top = %s, king = %s, tier1 = %s, kingSpecies = "%s"}' % (s['growth'], s['top'], s['king'], s['tier1'], s['kingSpecies'])
            + '\nlocal BUDGET = {' + ', '.join('%s = %s' % (k, v['value']) for k, v in b.items() if not k.startswith('_')) + '}'
            + '\nlocal HubScale = ' + wrapped(read('src/shared/HubScaleRules.luau'))
            + '\nlocal Rules = ' + wrapped(rules_text) + '\n')
    return head + RULES_BODY


def identity_script(identity_text):
    return 'local Identity = ' + wrapped(identity_text) + '\n' + IDENTITY_BODY


def e2e_script(eggs_old=None, eggs_new=None):
    import verify_rewards
    s = verify_rewards.script()
    head = s[:s.index('------------------------------------------------------------------ RewardMath')]
    needle = 'require(game:GetService("ReplicatedStorage").Shared.WildCatchRules)'
    assert head.count(needle) == 1, 'the harness copy of ProfileEggs must carry the WildCatchRules require once'
    head = head.replace(needle, 'WildCatchRulesReal')
    if eggs_old is not None:
        assert head.count(eggs_old) == 1, 'mutant target missing in the harness copy: %s' % eggs_old
        head = head.replace(eggs_old, eggs_new)
    return 'WildCatchRulesReal = ' + wrapped(read(RULES)) + '\n' + head + E2E


MUTANTS = [
    ('margin back to 1.1', 'return R.display(mine) > R.display(theirs) --', 'return R.display(mine) >= R.display(theirs) * 1.1 - 1e-9 --'),
    ('compares unrounded numbers', 'return R.display(mine) > R.display(theirs) --', 'return (mine :: number) > (theirs :: number) --'),
    ('equal counts as a catch', 'return R.display(mine) > R.display(theirs) --', 'return R.display(mine) >= R.display(theirs) --'),
    ('catch needs 2 more', 'return R.display(mine) > R.display(theirs) --', 'return R.display(mine) > R.display(theirs) + 1 --'),
    ('tags everywhere', 'return (distance :: number) <= C.TagRange', 'return true'),
    ('green tags far away again', 'return (distance :: number) <= C.TagRange', 'return (distance :: number) <= C.TagRange or (colour == "green" and (distance :: number) <= C.FinderRange)'),
    ('flee for 30 s', 'FleeSeconds = 3,', 'FleeSeconds = 30,'),
    ('never tires', 'state.mode, state.untilT = "tired", now + C.TireSeconds', 'state.mode, state.untilT = "flee", now + C.FleeSeconds'),
    ('flees at your speed', 'FleeSpeedBonus = 0.10,', 'FleeSpeedBonus = 0,'),
    ('bag of 6', 'CarryMax = 5,', 'CarryMax = 6,'),
    ('no bag limit', 'if n >= C.CarryMax then return "full" end', ''),
    ('no storage limit', 'if R.homeFull(stored, n) then return "home_full" end', ''),
    ('defeat keeps', 'return reason == "ManualExit" or reason == "Disconnect"', 'return reason ~= nil'),
    ('disconnect loses', 'return reason == "ManualExit" or reason == "Disconnect"', 'return reason == "ManualExit"'),
    ('more wild dinos', 'WildMax = 12,', 'WildMax = 16,'),
    ('no near cap', 'if d <= C.NearRadius and R.countNear(p.x, p.z, wilds, C.NearRadius) >= C.NearCap then return false, "near_cap" end', ''),
    ('far ones stay', 'return since, now - since >= C.FarDespawnSeconds', 'return since, false'),
    ('base drifts', 'R.TierBase = {65, 75, 80, 90, 95}', 'R.TierBase = {65, 75, 85, 90, 95}'),
    ('small is bigger', 'small = 0.7,', 'small = 0.8,'),
    ('rarer is not bigger', 'local ok = i >= minRank', 'local ok = true'),
    ('meadow gets big ones', 'meadow = {45, 45, 10, 0, 0, 0},', 'meadow = {40, 40, 10, 10, 0, 0},'),
    ('decimals on tags', 'return math.floor((n :: number) + 0.5)', 'return n :: number'),
    ('BIG trait ignored', 'return if big == true then "big" else "normal"', 'return "normal"'),
    ('arrow ignores a full bag', 'if R.bagFull(carried) then', 'if false then'),
    ('cue every tick', 'return inside and not wasInside, inside', 'return inside, inside'),
    ('no kid word', '"Caught a " ..', '"Catch: " ..'),
]

E2E_MUTANTS = [
    ('credit ignores the flag', 'if (Config :: any).WildCatchEnabled == true and typeof(wildCatches) == "table"', 'if typeof(wildCatches) == "table"'),
    ('credit twice', 'entry.base += 1', 'entry.base += 2'),
]

IDENTITY_MUTANT = ('instance.origin.kind ~= "legacy_unknown" and instance.origin.kind ~= "catch" and not fused[id]', 'instance.origin.kind ~= "legacy_unknown" and not fused[id]')


def run(runner, full=True):
    errors = []
    src = read(RULES)
    ok, text = luau(runner, rules_script(src), 'wild catch rules ok')
    if not ok:
        return ['Luau rules: ' + text[-1500:]]
    ident = read(IDENTITY)
    ok, text = luau(runner, identity_script(ident), 'wild catch identity ok')
    if not ok:
        errors.append('Luau identity: ' + text[-1500:])
    ok, text = luau(runner, e2e_script(), 'wild catch settlement ok')
    if not ok:
        errors.append('Luau settlement: ' + text[-1500:])
    if errors or not full:
        return errors
    for name, old, new in MUTANTS:
        if src.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, RULES))
            continue
        ok, _ = luau(runner, rules_script(src.replace(old, new)), 'wild catch rules ok')
        if ok:
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    old, new = IDENTITY_MUTANT
    if ident.count(old) != 1:
        errors.append('identity mutant target not found once in ' + IDENTITY)
    elif luau(runner, identity_script(ident.replace(old, new)), 'wild catch identity ok')[0]:
        errors.append('identity mutant survived: reconcile without the catch origin is not caught')
    for name, old, new in E2E_MUTANTS:
        if read(EGGS).count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, EGGS))
            continue
        if luau(runner, e2e_script(old, new), 'wild catch settlement ok')[0]:
            errors.append('mutant "%s" survived' % name)
    return errors


def between(text, start, end):
    a = text.find(start)
    b = text.find(end, a + 1)
    return text[a:b] if a >= 0 and b > a else ''


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    WildCatchEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.WildCatchEnabled must ship false exactly once')
    for needle in ('_flag_off("WildCatchEnabled",', 'Rule("WildCatchEnabled", "set", True,', '("WildCatchEnabled", "BD-1395'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"WildCatchEnabled"' not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing WildCatchEnabled')
    for test in ('tests/test_rehearsal.py', 'tests/test_release.py'):
        if '"WildCatchEnabled"' not in read(test):
            errors.append(test + ' is missing WildCatchEnabled')
    rules = read(RULES)
    for bad in ('Instance.new', 'workspace', 'game:', 'require('):
        if bad in rules:
            errors.append('WildCatchRules must stay pure (found %s)' % bad)
    service = read(SERVICE)
    start = between(service, 'function WildCatchService.start()', '\nend\n')
    first = start.split('\n')[1].strip() if start else ''
    if first != 'if (Config :: any).WildCatchEnabled ~= true then return end':
        errors.append('WildCatchService.start must return at once while the flag is off (first line)')
    for needle in ('Rules.bump(p.number, w.number, #list, 0)', 'w.caught = true', 'SetNetworkOwner(nil)', 'Rules.spawnAllowed(x, z, wildPts, playerPts, curveV2)',
                   'Rules.farStep(', 'Rules.fleeStep(', 'character:SetAttribute("WildCatchCount", #list)',
                   # BD-1420 (owner "Shrink them too"): wild body AND number use the small-spawn factor, off = 1
                   'local scale = (Rules.Multiplier[word] or 1) * wildSpawnScale()', 'word, wildSpawnScale()))',
                   'radius = math.clamp(wildRadius(model, species, scale), 0.8, 14)', 'return HitRadius.of(model, species, 1) * scale',
                   'if (Config :: any).SmallSpawnEnabled ~= true then return 1 end'):
        if needle not in service:
            errors.append('WildCatchService.luau is missing ' + needle)
    if 'OnServerEvent' in service or 'RemoteEvent' in service or 'RemoteFunction' in service:
        errors.append('WildCatchService must not listen to the client (the server decides every catch)')
    client = read(CLIENT)
    if 'if (Config :: any).WildCatchEnabled ~= true then return end' not in client.split('local Rules')[0]:
        errors.append('WildTagClient must return before anything else while the flag is off')
    if 'FireServer' in client or 'InvokeServer' in client:
        errors.append('WildTagClient must never report a catch')
    for needle in ('Sfx.play("pickup_hi")', 'Sfx.play("pickup_lo")', 'Sfx.play("ui_click")', 'Guide.edgeArrow(', 'Rules.tagVisible(d, colour)', 'Rules.finderTarget('):
        if needle not in client:
            errors.append('WildTagClient is missing ' + needle)
    life = read(LIFE)
    fn = between(life, 'local function wildCatchesFor', '\nend\n')
    if 'if (Config :: any).WildCatchEnabled ~= true then return nil end' not in fn or 'pcall(function() return require(script.Parent.WildCatchService).takeForSettlement(runId, reason) end)' not in fn:
        errors.append('RunLifecycle.wildCatchesFor must be flag-gated and protected')
    if life.count('snapshot.wildCatches = wildCatchesFor(snapshot.runId,') != 2 or life.count('snapshot.nestWeather, snapshot.wildCatches)') != 2:
        errors.append('RunLifecycle must take the bag once per end (tryEnd, disconnect) and pass it to both settle calls')
    eggs = read(EGGS)
    for needle in ('maxAttempts: number?, wildCatches: any?)', 'and #catches == 0', 'entry.base += 1', 'DinosaurIdentity.catch(profileValue.dinosaurIdentity, c.speciesId, {kind = "catch", runId = runId, n = c.n}, c.sizeTag, if traitsOn then c else nil)',  # BD-1465: traits only with WildCatchTraitsEnabled
                   'nestWeather = nestWeather, wildCatches = wildCatches}'):
        if needle not in eggs:
            errors.append('ProfileEggs.luau is missing ' + needle)
    if 'pending.nestWeather, 2, pending.wildCatches)' not in read('src/server/ProfileRepository.luau'):
        errors.append('the settlement retry must carry the kept dinos')
    boot = read('src/server/Bootstrap.server.luau')
    if boot.count('nestWeather, nil, wildCatches)') != 2 or 'require(script.Parent.WildCatchService).start()' not in boot:
        errors.append('Bootstrap.server must pass wildCatches to both settlement calls and start WildCatchService')
    if 'instance.origin.kind ~= "catch"' not in read(IDENTITY):
        errors.append('DinosaurIdentity.reconcile must accept a caught dino')
    if CI_LINE not in read('.github/workflows/build-generated-place.yml'):
        errors.append('CI does not run verify_wild_catch.py')
    if CI_LINE not in read('tools/ci_shard_times.json'):
        errors.append('ci_shard_times.json has no entry for verify_wild_catch.py')
    return errors


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--runner', required=True)
    ap.add_argument('--quick', action='store_true', help='skip the mutants')
    args = ap.parse_args()
    errors = static_checks() + run(args.runner, not args.quick)
    for e in errors:
        print('FAIL:', e)
    if errors:
        sys.exit(1)
    print('Wild catch checks passed: base table = ScaleLadder, 186 x 186 numbers, owner examples, tags, bump, flee/tire, caps, far despawn, '
          'rolls, finder, kid words, identity origin catch, settlement exactly once (HOME twice, reload), defeat loses, disconnect keeps, '
          '%d mutants caught, wiring' % (len(MUTANTS) + len(E2E_MUTANTS) + 1))


if __name__ == '__main__':
    main()
