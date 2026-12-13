"""BD-1465 catch loop slice 5a (docs/261): proof of the wild traits, featured spawns and weather boost (src/shared/WildCatchRules.luau,
Config.WildCatchTraitsEnabled) in the pinned Luau runner, plus wiring.

    python tools/verify_wild_traits.py --runner <luau.exe> [--quick]

1. Rules, the real WildCatchRules next to the real WildRareRules, EggGenetics, ProgressionConfig, BiomeRotation and MutationLook:
   - trait odds exact over stratified rolls (Shiny 0.6 %, Gold 1 %, Emerald 0.25 %, Diamond 0.05 %, biome mutation 3 %, every weather's
     own mutation chance) and within 1 % (percentage point) over 100,000 seeded combined rolls; a stage dino has no mutation;
   - per-biome word odds within 1 % over 100,000 rolls for every 2.4 row and every rotation biome (the documented mapping);
   - featured x2 inside the rarity tier within 1 % over 100,000 rolls for every rotation biome x tier;
   - the weather boost: Rare-and-up exactly doubled, Common/Uncommon shrink, 100 % kept, both weight tables; clear = unchanged;
   - the tag word priority Diamond > Emerald > Gold > Shiny > mutation, names, icons; genes rolled like an egg (always valid, never Cracked);
   - settlement shapes: flag off = exactly the slice 1 fields; forged traits dropped (never trust shapes).
2. Identity: a Gold catch sits in the gold bucket and reconciles; shiny / mutation / genes only in the additive wildTraits field.
3. Settlement, the real ProfileRepository + ProfileEggs in the rewards harness: a stage catch credits gold/emerald/diamond exactly once
   (HOME twice, reload), base untouched; flag off = slice 1 byte for byte (the same stored collection and identities as a plain bag).
4. Mutants: each broken copy of the rules or the settlement must fail.
5. Wiring: flag off by default, on in the playtest profile, every glue file gated, icons uploaded, CI runs this check.
6. BD-1471 (slice 5a leftovers), My Dinos:
   - the stage look: the real LowPolyDinos (stubbed instances) per stage, GoldBakedTexturesEnabled on / off: Gold + on = the baked gold
     texture on every part that has one (SmoothPlastic, no Metal), Gold + off = today's Metal tier look on the part's own texture,
     Emerald / Diamond = their Glass tier look, never a gold texture; base stays matte. The My Dinos hero and cards reach that path
     through DinosaurPreview (wiring);
   - the copy list (ProfileFusion.listDinosaurs in the settlement harness) carries wildShiny / wildMutationId from wildTraits only with
     the flag on (flag off = no such field); a plain catch has none; the record's own shiny / mutation fields are untouched;
   - the card chips (the real MyDinos.ribbons): SHINY and the mutation word from those fields, one chip each, plain = none.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
RULES = 'src/shared/WildCatchRules.luau'
RARE = 'src/shared/WildRareRules.luau'
SERVICE = 'src/server/WildCatchService.luau'
CLIENT = 'src/client/WildTagClient.client.luau'
EGGS = 'src/server/ProfileEggs.luau'
IDENTITY = 'src/server/DinosaurIdentity.luau'
FLAG = 'WildCatchTraitsEnabled'
CI_LINE = 'python tools/verify_wild_traits.py --runner /tmp/luau/luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8').replace('\r\n', '\n')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


def config_block(name):
    config = read('src/shared/Config.luau')
    a = config.index('    ' + name + ' = {')
    b = config.index('}', a)
    return config[a + len('    ' + name + ' = '):b + 1]


HEAD = r'''
local PC = @@PC@@
local Genetics = (function()
    local script = {Parent = {ProgressionConfig = 0}}
    local require = function() return PC end
    return @@GENETICS@@
end)()
local Rotation = @@ROTATION@@
local Look = @@LOOK@@
local Rare = @@RARE@@
local Rules = @@RULES@@
local ORDER = @@ORDER@@
local RARITIES = @@RARITIES@@
local NAMES = @@NAMES@@
local NOTE = @@NOTE_PATTERN@@
local function lcg(seed)
    local s = seed
    return {NextNumber = function(_, lo, hi)
        s = (s * 48271) % 2147483647
        local v = (s - 1) / 2147483646
        if lo then return lo + v * (hi - lo) end
        return v
    end}
end
'''

RULES_BODY = r'''
local R, C = Rules, Rules.TraitChance
local function near(a, b, tol, what) assert(math.abs(a - b) <= tol, what .. ": " .. tostring(a) .. " vs " .. tostring(b)) end
-- 1. the trait chances (PROVISIONAL numbers from docs/261 s3.3 / slice 5a)
assert(C.shiny == 0.006 and C.gold == 0.01 and C.emerald == 0.0025 and C.diamond == 0.0005 and C.biomeMutation == 0.03, "trait chances")
assert(R.BiomeMutation.volcanic == "ember" and R.BiomeMutation.conifer == "frost" and R.BiomeMutation.marsh == "dewdrop" and R.BiomeMutation.badlands == "seismic", "biome mutations")
assert(R.BiomeMutation.meadow == nil and R.BiomeMutation.fern == nil, "meadow and fern have no biome mutation")
assert(#R.MutationIds == #Look.Order, "mutation ids = MutationLook.Order")
for i, id in Look.Order do assert(R.MutationIds[i] == id, "mutation id " .. id) end
-- stage: exact over stratified rolls
local N = 1000000
local stages = {}
for i = 1, N do local s = R.rollStage((i - 0.5) / N) or "base" stages[s] = (stages[s] or 0) + 1 end
near(stages.diamond, 0.0005 * N, 1, "Diamond 0.05 %")
near(stages.emerald, 0.0025 * N, 1, "Emerald 0.25 %")
near(stages.gold, 0.01 * N, 1, "Gold 1 %")
assert(R.rollStage(nil) == nil and R.rollStage(0 / 0) == nil and R.rollStage(0.5) == nil, "junk / high roll = plain")
-- shiny, weather mutation, biome mutation: exact over stratified single-dimension rolls
local shiny, biomeHits = 0, 0
for i = 1, N do
    local u = (i - 0.5) / N
    if R.rollTraits({stage = 0.9, shiny = u, weather = 0.9, biome = 0.9}, {}).shiny then shiny += 1 end
    if R.rollMutation(0.99, u, nil, 0, "volcanic") == "ember" then biomeHits += 1 end
end
near(shiny, 0.006 * N, 1, "Shiny 0.6 %")
near(biomeHits, 0.03 * N, 1, "biome mutation 3 %")
for _, row in PC.Weather do
    local m, chance = R.weatherMutation(row.id, PC.Weather)
    assert(m == row.mutation and chance == row.chance, "weather " .. row.id .. " gives its own mutation and chance")
    local hits = 0
    for i = 1, 100000 do if R.rollMutation((i - 0.5) / 100000, 0.99, m, chance, "fern") == m then hits += 1 end end
    near(hits, row.chance * 100000, 1, "weather " .. row.id .. " mutation chance")
end
assert(R.weatherMutation("clear", PC.Weather) == nil and R.weatherMutation(nil, PC.Weather) == nil and R.weatherMutation("zzz", PC.Weather) == nil, "clear / unknown = no weather mutation")
assert(R.rollMutation(0, 0, "ember", 0.07, "conifer") == "ember", "the weather's mutation comes first")
assert(R.rollMutation(0.5, 0, "ember", 0.07, "conifer") == "frost", "else the biome's")
assert(R.rollMutation(0.5, 0.5, "ember", 0.07, "conifer") == nil, "else none")
assert(R.rollMutation(0, 0, "fire", 1, "fern") == nil, "an unknown mutation never rolls")
-- a stage dino never has a mutation
for _, u in {0.0001, 0.001, 0.005} do
    local t = R.rollTraits({stage = u, shiny = 0.9, weather = 0, biome = 0}, {row = "volcanic", weatherMutation = "ember", weatherChance = 1})
    assert(t.stage ~= nil and t.mutationId == nil, "a Gold / Emerald / Diamond has no mutation")
end
-- combined: 100,000 seeded rolls within 1 percentage point (the spawn path: four uniforms per spawn)
local rng = lcg(1465)
local M = 100000
local got = {gold = 0, emerald = 0, diamond = 0, shiny = 0, ember = 0}
for _ = 1, M do
    local t = R.rollTraits({stage = rng:NextNumber(), shiny = rng:NextNumber(), weather = rng:NextNumber(), biome = rng:NextNumber()},
        {row = "volcanic", weatherMutation = nil, weatherChance = 0})
    if t.stage then got[t.stage] += 1 end
    if t.shiny then got.shiny += 1 end
    if t.mutationId == "ember" then got.ember += 1 end
end
near(got.gold / M, 0.01, 0.01, "Gold over 100k") near(got.emerald / M, 0.0025, 0.01, "Emerald over 100k")
near(got.diamond / M, 0.0005, 0.01, "Diamond over 100k") near(got.shiny / M, 0.006, 0.01, "Shiny over 100k")
near(got.ember / M, 0.03 * (1 - 0.0130), 0.01, "volcanic Ember over 100k")
-- genes like an egg: valid, never Cracked
local grng = lcg(7)
for _ = 1, 2000 do
    local g = Genetics.roll(0, grng, true)
    assert(Genetics.valid(g) and g.conditionId ~= "cracked" and g.hatchSuccess == true, "wild genes are a valid hatched egg's")
end
-- 2. word rows (s2.4) and the rotation mapping
assert(R.wordBiome("volcanic", nil, true) == "meadow" and R.wordBiome("fern", "volcano", true) == "meadow", "the start meadow keeps its row")
assert(R.RotationRow.meadow == "fern" and R.RotationRow.jungle == "marsh" and R.RotationRow.desert == "badlands" and R.RotationRow.tundra == "conifer" and R.RotationRow.volcano == "volcanic", "rotation map")
for _, b in Rotation.Order do assert(R.RotationRow[b] ~= nil and R.BiomeWords[R.RotationRow[b]] ~= nil, "every rotation biome maps onto a 2.4 row: " .. b) end
assert(R.wordBiome("badlands", "tundra", false) == "conifer" and R.wordBiome("badlands", nil, false) == "badlands" and R.wordBiome(nil, nil, false) == "fern" and R.wordBiome("zzz", "zzz", false) == "fern", "row choice")
local rows = {"meadow", "fern", "conifer", "marsh", "badlands", "volcanic"}
for _, b in Rotation.Order do table.insert(rows, R.wordBiome("fern", b, false)) end
for _, row in rows do
    local w = R.BiomeWords[row]
    local total = 0
    for _, x in w do total += x end
    local counts = {}
    local wr = lcg(#row * 31 + 5)
    for _ = 1, M do local word = R.rollWord(row, 1, wr:NextNumber()) counts[word] = (counts[word] or 0) + 1 end
    for i, word in R.Words do near((counts[word] or 0) / M, w[i] / total, 0.01, row .. " " .. word .. " share") end
end
-- 3. featured x2 inside the tier
assert(R.FeaturedWeight == 2, "featured x2")
local byTier = {}
for t = 1, 5 do byTier[t] = {} end
for _, id in ORDER do local t = RARITIES[id] if t and byTier[t] then table.insert(byTier[t], id) end end
for _, b in Rotation.Order do
    local list = Rotation.Featured[b]
    for t = 1, 5 do
        local pool = byTier[t]
        local k = 0
        for _, id in pool do if table.find(list, id) then k += 1 end end
        local counts = {}
        local fr = lcg(t * 1000 + #b)
        for _ = 1, M do local id = R.pickSpecies(pool, list, fr:NextNumber()) counts[id] = (counts[id] or 0) + 1 end
        local denom = #pool + k
        for _, id in pool do
            local want = (if table.find(list, id) then 2 else 1) / denom
            near((counts[id] or 0) / M, want, 0.01, b .. " tier " .. t .. " " .. id)
        end
        if k > 0 and k < #pool then -- the x2 ratio itself, to 1 %
            local fsum, osum = 0, 0
            for _, id in pool do if table.find(list, id) then fsum += counts[id] or 0 else osum += counts[id] or 0 end end
            near((fsum / k) / (osum / (#pool - k)), 2, 0.06, b .. " tier " .. t .. " featured ratio")
        end
    end
end
local plain = {}
local pr = lcg(99)
for _ = 1, M do local id = R.pickSpecies(byTier[1], nil, pr:NextNumber()) plain[id] = (plain[id] or 0) + 1 end
for _, id in byTier[1] do near(plain[id] / M, 1 / #byTier[1], 0.01, "no featured list = uniform " .. id) end
assert(R.pickSpecies({}, nil, 0.5) == nil, "empty pool")
-- 4. weather boost
assert(R.weatherActive("rain") and R.weatherActive("bloodmoon") and not R.weatherActive("clear") and not R.weatherActive(nil) and not R.weatherActive(""), "weather active")
for _, base in {Rare.Weights, R.TierWeights} do
    local b = R.boostWeights(base, true)
    local tb, tw = 0, 0
    for i, w in base do
        tw += w tb += b[i]
        if i >= 3 then near(b[i], w * 2, 1e-9, "Rare and up doubled (" .. i .. ")") else assert(b[i] < w, "Common / Uncommon shrink") end
    end
    near(tb, tw, 1e-9, "100 % kept")
    near(b[1] / b[2], base[1] / base[2], 1e-9, "Common : Uncommon kept")
    local same = R.boostWeights(base, false)
    for i, w in base do assert(same[i] == w, "no weather = unchanged") end
    assert(same ~= base, "a copy, the table itself is never changed")
end
local boosted = R.boostWeights(Rare.Weights, true)
local counts = {}
for i = 1, N do local r = Rare.roll((i - 0.5) / N, true, boosted) counts[r] = (counts[r] or 0) + 1 end
for i, id in Rare.Rarities do near(counts[id] or 0, boosted[i] / 100 * N, 1, "boosted " .. id) end
near((counts.rare + counts.epic + counts.legendary + counts.mythic + counts.secret) / N, 0.20, 1e-5, "Rare and up 10 % -> 20 % in weather")
local tiers = {}
for i = 1, N do local t = R.rollTier((i - 0.5) / N, R.boostWeights(R.TierWeights, true)) tiers[t] = (tiers[t] or 0) + 1 end
local tierSum = 0
for _, w in R.TierWeights do tierSum += w end
near(tiers[3] / N, 14 / tierSum, 1e-5, "tier roll: Rare 7 -> 14 (of 99.9, slice 1 has no Mythic/Secret)")
assert(R.rollTier(0.5) == R.rollTier(0.5, nil) and Rare.roll(0.95, true) == Rare.roll(0.95, true, nil), "no weights = the slice weights")
-- 5. the tag word
assert(R.tagTrait({stage = "diamond", shiny = true, mutationId = "ember"}) == "diamond", "Diamond first")
assert(R.tagTrait({stage = "emerald", shiny = true}) == "emerald" and R.tagTrait({stage = "gold", shiny = true}) == "gold", "Emerald, Gold")
assert(R.tagTrait({shiny = true, mutationId = "ember"}) == "shiny", "Shiny beats a mutation")
assert(R.tagTrait({mutationId = "ember"}) == "ember" and R.tagTrait({}) == nil and R.tagTrait(nil) == nil and R.tagTrait({stage = "platinum"}) == nil, "mutation last; plain = none")
for _, id in {"diamond", "emerald", "gold", "shiny", "dewdrop", "charged", "frost", "seismic", "ember", "aurora", "bloodmoon"} do
    assert(typeof(R.TraitNames[id]) == "string" and #R.TraitNames[id] <= 10 and typeof(R.TraitIcons[id]) == "string", "name and icon for " .. id)
end
for _, id in Look.Order do assert(R.TraitNames[id] == Look.Entries[id].name, "mutation word = MutationLook name " .. id) end
-- 6. settlement shapes
local g = Genetics.roll(0, lcg(3), true)
local bag = {{speciesId = "raptor", sizeTag = "small", n = 1, stage = "gold", shiny = true, mutationId = "ember", genes = g}}
local off = R.settlementList(bag, "ManualExit")
local keys = 0
for _ in off[1] do keys += 1 end
assert(keys == 3 and off[1].speciesId == "raptor" and off[1].sizeTag == "small" and off[1].n == 1, "flag off: exactly the slice 1 fields")
local on = R.settlementList(bag, "ManualExit", {genesValid = Genetics.valid})
assert(on[1].stage == "gold" and on[1].shiny == true and on[1].mutationId == nil and on[1].genes ~= g, "flag on: checked traits, a stage drops the mutation, genes copied")
for k, v in g do assert(on[1].genes[k] == v, "genes kept: " .. k) end
assert(#R.settlementList(bag, "Defeated", {genesValid = Genetics.valid}) == 0, "a defeat still loses them")
local forged = R.cleanTraits({stage = "platinum", shiny = "yes", mutationId = "fire", genes = {primaryColorId = "nope", secondaryColorId = "white", hatchSuccess = true, blend = 50}}, Genetics.valid)
assert(forged.stage == nil and forged.shiny == nil and forged.mutationId == nil and forged.genes == nil, "forged traits dropped")
local extra = table.clone(g) extra.evil = string.rep("x", 999)
assert(R.cleanTraits({genes = extra}, Genetics.valid).genes.evil == nil, "only the known gene keys are copied")
local long = table.clone(g) long.patternId = string.rep("x", 60)
assert(R.cleanTraits({genes = long}, Genetics.valid).genes == nil, "an over-long gene string drops the genes")
assert(R.cleanTraits({genes = setmetatable({}, {__index = function() error("boom") end})}, Genetics.valid).genes == nil, "a hostile genes table is dropped")
assert(R.cleanTraits({mutationId = "frost"}, nil).mutationId == "frost" and R.cleanTraits("x", nil).stage == nil, "plain shapes")
-- OWNER 2026-12-13 (docs/115): a mutation ADDS, it never removes. A mutated copy keeps its Shiny and its gene colours / pattern.
local stacked = R.cleanTraits({shiny = true, mutationId = "frost", genes = g}, Genetics.valid)
assert(stacked.mutationId == "frost" and stacked.shiny == true and stacked.genes ~= nil, "a mutation keeps Shiny and the genes")
for k, v in g do assert(stacked.genes[k] == v, "a mutation keeps gene " .. k) end
local rolled = R.rollTraits({stage = 0.9, shiny = 0, weather = 0, biome = 0}, {row = "volcanic", weatherMutation = "ember", weatherChance = 1})
assert(rolled.mutationId == "ember" and rolled.shiny == true, "a rolled mutation keeps the rolled Shiny")
-- 7. BD-1471: the special catch toast (Gold / Emerald / Diamond / Shiny only, highest first, <= 30 characters, kid words)
assert(R.CatchToastMax == 30, "toast length cap")
assert(R.catchTrait({stage = "diamond", shiny = true}) == "diamond" and R.catchTrait({stage = "emerald", shiny = true}) == "emerald", "Diamond, Emerald first")
assert(R.catchTrait({stage = "gold", shiny = true, mutationId = "ember"}) == "gold" and R.catchTrait({shiny = true, mutationId = "ember"}) == "shiny", "Gold, then Shiny")
assert(R.catchTrait({mutationId = "ember"}) == nil and R.catchTrait({}) == nil and R.catchTrait(nil) == nil and R.catchTrait({stage = "platinum", shiny = "yes"}) == nil, "a mutation or a plain catch: no special toast")
assert(R.traitCaughtText("gold", "Raptor") == "Caught a Gold Raptor!" and R.traitCaughtText("shiny", "Compy") == "Caught a Shiny Compy!", "Gold / Shiny words")
assert(R.traitCaughtText("emerald", "Compy") == "Caught an Emerald Compy!" and R.traitCaughtText("diamond", "T-Rex") == "Caught a Diamond T-Rex!", "an Emerald")
assert(R.traitCaughtText("gold", "Pachycephalosaurus") == "Caught a Gold dino!", "too long: the fallback")
assert(R.traitCaughtText("ember", "Compy") == nil and R.traitCaughtText(nil, "Compy") == nil and R.traitCaughtText("base", "Compy") == nil, "only the four special traits")
local names = 0
for _, trait in R.CatchToastTraits do
    for id, name in NAMES do
        local text = R.traitCaughtText(trait, name) :: string
        assert(#text <= R.CatchToastMax, "toast too long: " .. text)
        assert(text == "Caught " .. (if trait == "emerald" then "an " else "a ") .. R.TraitNames[trait] .. " " .. name .. "!" or
            (#("Caught a " .. R.TraitNames[trait] .. " " .. name .. "!") > R.CatchToastMax - (if trait == "emerald" then 1 else 0)), "the species name whenever it fits: " .. id)
        names += 1
    end
end
assert(names >= 4 * 20, "every species x every special trait checked")
-- the client's note pattern (NOTE, read from WildTagClient): the plain note still parses, the 4th field is the trait
local k, w, s, t = string.match("caught|big|compy", NOTE)
assert(k == "caught" and w == "big" and s == "compy" and t == "", "a plain note: no trait")
k, w, s, t = string.match("caught|small|pachycephalosaurus|gold", NOTE)
assert(k == "caught" and w == "small" and s == "pachycephalosaurus" and t == "gold", "a Gold note: the trait")
assert(string.match("caught|small|tyrannosaurus|shiny", NOTE) == "caught" and select(4, string.match("caught|small|tyrannosaurus|shiny", NOTE)) == "shiny", "a Shiny note")
assert(R.traitCaughtText("", "Compy") == nil, "an empty trait = the plain toast")
print("wild traits rules ok")
'''

IDENTITY_BODY = r'''
local collection = {raptor = {base = 0, gold = 0, diamond = 0}, compy = {base = 1, gold = 0, diamond = 0}}
local state = assert(Identity.reconcile(collection, nil, "u1"))
local g = Genetics.roll(0, lcg(11), true)
collection.raptor.gold += 1
local id = Identity.catch(state, "raptor", {kind = "catch", runId = "r1", n = 1}, "big", {stage = "gold", shiny = true, genes = g})
collection.compy.base += 1
local id2 = Identity.catch(state, "compy", {kind = "catch", runId = "r1", n = 2}, "small", {mutationId = "ember", genes = g})
collection.raptor.emerald = 1
local id3 = Identity.catch(state, "raptor", {kind = "catch", runId = "r1", n = 3}, "tiny", {stage = "emerald"})
local after, reason = Identity.reconcile(collection, state, "u1")
assert(after, "stage and trait catches reconcile (" .. tostring(reason) .. ")")
local a, b, c = after.instances[id], after.instances[id2], after.instances[id3]
assert(a.bucketKey == "raptor/gold" and a.stage == "gold" and a.shiny == false and a.genes == nil and a.mutationId == "", "a Gold catch: the plain gold bucket, own trait fields untouched")
assert(a.wildTraits.shiny == true and a.wildTraits.genes.primaryColorId == g.primaryColorId and a.wildTraits.genes ~= g and a.sizeTag == "big", "shiny + genes in wildTraits (a copy)")
assert(b.bucketKey == "compy/base" and b.wildTraits.mutationId == "ember" and b.wildTraits.shiny == nil and b.mutationId == "", "a mutation catch: base bucket, mutation in wildTraits")
assert(c.bucketKey == "raptor/emerald" and c.wildTraits == nil, "an Emerald catch with no extra trait has no wildTraits")
local plain = Identity.catch(after, "compy", {kind = "catch", runId = "r2", n = 1}, "tiny")
assert(after.instances[plain].wildTraits == nil and after.instances[plain].bucketKey == "compy/base", "no traits = slice 1")
collection.compy.base += 1
local again = assert(Identity.reconcile(collection, after, "u1"))
assert(again.instances[id].wildTraits.shiny == true, "reconcile again keeps wildTraits")
print("wild traits identity ok")
'''

E2E = r'''
local function settle(u, id, list) return Repository.commitRunSettlement(u, id, 0, nil, 60, nil, nil, list) end
local function P(u) return data[key(u)] end
local function canon(v, owner)
    if type(v) == "string" then local s = string.gsub(v, owner, "OWNER") return string.format("%q", s) end
    if type(v) ~= "table" then return tostring(v) end
    local ks = {}
    for k in v do table.insert(ks, tostring(k)) end
    table.sort(ks)
    local parts = {}
    for _, k in ks do
        local val = v[k]
        if val == nil then val = v[tonumber(k)] end
        table.insert(parts, (string.gsub(k, owner, "OWNER")) .. "=" .. canon(val, owner))
    end
    return "{" .. table.concat(parts, ",") .. "}"
end
local function stored(u)
    local p = P(u)
    local owner = string.gsub(key(u), "%p", "%%%0")
    local ident = p.dinosaurIdentity
    return canon(p.collection, owner) .. "|" .. canon(if ident then ident.instances else "none", owner)
end
local function inst(u, runId, n)
    for _, d in P(u).dinosaurIdentity.instances do
        if type(d.origin) == "table" and d.origin.runId == runId and d.origin.n == n then return d end
    end
    return nil
end
local genes = Genetics.roll(0, Random.new(), true)
local traitBag = {{speciesId = "raptor", sizeTag = "small", n = 1, stage = "gold", shiny = true, genes = genes},
    {speciesId = "compy", sizeTag = "tiny", n = 2, mutationId = "ember", shiny = true, genes = genes}}
local plainBag = {{speciesId = "raptor", sizeTag = "small", n = 1}, {speciesId = "compy", sizeTag = "tiny", n = 2}}
GameConfig.WildCatchEnabled = true
GameConfig.IdentityPersistentEnabled = true
-- 1. flag off = slice 1 byte for byte, even when the carried list holds trait fields
GameConfig.WildCatchTraitsEnabled = false
local a, b = user(96001), user(96002)
assert(Repository.load(a) and Repository.load(b))
assert(P(a).dinosaurIdentity ~= nil, "the harness runs with the identity sidecar")
assert(settle(a, "t-off", traitBag) and settle(b, "t-off", plainBag))
assert(stored(a) == stored(b), "flag off: a bag with trait fields stores exactly what a plain slice-1 bag stores")
assert(P(a).collection.raptor.gold == 0 and P(a).collection.raptor.base == 1, "flag off: no stage credit")
-- 2. flag on: a Gold catch credits gold exactly once, base untouched
GameConfig.WildCatchTraitsEnabled = true
local u = user(96010)
assert(Repository.load(u))
local r0, g0, c0 = P(u).collection.raptor.base, P(u).collection.raptor.gold, P(u).collection.compy.base
local ok, out, status = settle(u, "t-1", WildCatchRulesReal.settlementList(traitBag, "ManualExit", {genesValid = Genetics.valid}))
assert(ok and status == "committed" and out.wildCatches == 2, "committed (" .. tostring(status) .. ")")
assert(P(u).collection.raptor.gold == g0 + 1 and P(u).collection.raptor.base == r0 and P(u).collection.compy.base == c0 + 1, "Gold -> gold counter, plain -> base")
local d1, d2 = inst(u, "t-1", 1), inst(u, "t-1", 2)
assert(d1 and d1.stage == "gold" and d1.bucketKey == "raptor/gold" and d1.wildTraits.shiny == true and d1.wildTraits.genes.patternId == genes.patternId and d1.sizeTag == "small", "the Gold identity")
assert(d2 and d2.stage == "base" and d2.wildTraits.mutationId == "ember" and d2.wildTraits.shiny == true, "the Ember identity")
local ok2, _, status2 = settle(u, "t-1", WildCatchRulesReal.settlementList(traitBag, "ManualExit", {genesValid = Genetics.valid}))
assert(ok2 and status2 == "duplicate" and P(u).collection.raptor.gold == g0 + 1, "HOME twice: exactly once")
assert(Repository.load(u))
local ok3, _, status3 = settle(u, "t-1", traitBag)
assert(ok3 and status3 == "duplicate" and P(u).collection.raptor.gold == g0 + 1 and P(u).collection.compy.base == c0 + 1, "after a reload: still exactly once")
-- 3. Emerald (the additive optional counter) and Diamond
local e0 = P(u).collection.raptor.emerald
assert(settle(u, "t-2", {{speciesId = "raptor", sizeTag = "big", n = 1, stage = "emerald"}, {speciesId = "raptor", sizeTag = "big", n = 2, stage = "diamond"}}))
assert(P(u).collection.raptor.emerald == (e0 or 0) + 1 and P(u).collection.raptor.diamond == 1, "Emerald and Diamond counters")
-- 4. forged traits: settlement checks them again (the raw list, as a retry would carry it)
local rb = P(u).collection.gallimimus.base
assert(settle(u, "t-3", {{speciesId = "gallimimus", sizeTag = "small", n = 1, stage = "platinum", mutationId = "fire", shiny = 1, genes = {blend = "x"}}}))
local d3 = inst(u, "t-3", 1)
assert(P(u).collection.gallimimus.base == rb + 1 and d3.stage == "base" and d3.wildTraits == nil, "forged traits: a plain copy, nothing stored")
-- 5. BD-1471: the My Dinos copy list carries the caught copy's Shiny / mutation (from wildTraits) only with the flag on
GameConfig.IdentityFusionPreviewEnabled = true
local function listed(who, runId, n)
    local page, why = Repository.listDinosaurs(who, 0, 200)
    assert(page, "listDinosaurs: " .. tostring(why))
    local want = inst(who, runId, n)
    for _, d in page.dinosaurs do if want and d.instanceId == want.instanceId then return d end end
    return nil
end
local l1, l2, l3 = listed(u, "t-1", 1), listed(u, "t-1", 2), listed(u, "t-3", 1)
assert(l1 and l1.stage == "gold" and l1.wildShiny == true and l1.wildMutationId == nil and l1.shiny == false, "the Gold copy: Shiny from wildTraits, its own shiny untouched")
assert(l2 and l2.stage == "base" and l2.wildShiny == true and l2.wildMutationId == "ember" and l2.mutationId == "", "the Ember copy: Shiny + Ember from wildTraits")
assert(l3 and l3.wildShiny == nil and l3.wildMutationId == nil, "a plain catch: no chip field")
GameConfig.WildCatchTraitsEnabled = false
local o1, o2 = listed(u, "t-1", 1), listed(u, "t-1", 2)
assert(o1 and o2 and o1.wildShiny == nil and o1.wildMutationId == nil and o2.wildShiny == nil and o2.wildMutationId == nil, "flag off: no wild field at all")
GameConfig.IdentityFusionPreviewEnabled = false
GameConfig.WildCatchTraitsEnabled = false
GameConfig.WildCatchEnabled = false
print("wild traits settlement ok")
'''

# BD-1471: the real LowPolyDinos stage look on stubbed instances (no Roblox runtime). Gold / Emerald / Diamond / base x GoldBaked on / off.
LOOK_HEAD = r'''
local Enum = {Material = setmetatable({}, {__index = function(_, k) return k end}),
    ParticleFlipbookLayout = {Grid4x4 = "Grid4x4"}, ParticleFlipbookMode = {OneShot = "OneShot"}}
local Color3 = {new = function(r, g, b) return {r = r, g = g, b = b} end, fromRGB = function(r, g, b) return {r = r / 255, g = g / 255, b = b / 255} end}
local function anyNew() return {} end
local ColorSequence, NumberSequence, NumberSequenceKeypoint, NumberRange = {new = anyNew}, {new = anyNew}, {new = anyNew}, {new = anyNew}
local Vector2, Vector3 = {new = anyNew}, {new = anyNew}
local Instance = {new = function(className) return {ClassName = className} end}
local workspace = {CurrentCamera = nil}
local task = {spawn = function() end, wait = function() end}
local game = {GetService = function() return {IsClient = function() return false end} end}
local MOD_Config = {GoldBakedTexturesEnabled = false}
local MOD_LowPolyDinoAssets, MOD_LowPolyPose, MOD_LowPolyRecolor, MOD_LowPolyReady = {}, {}, {}, {}
local MOD_EggGenetics = {valid = function() return false end}
local MOD_LowPolyTexture = {release = function() end, key = function() return "k" end}
local MOD_MutationLook = {get = function() return nil end}
local MOD_EffectAssets = {resolve = function() return "" end, isSheet = function() return false end}
local MOD_LowPolyTier = @@TIER@@
local MOD_GoldTextures = @@GOLD@@
local LowPoly = @@LOWPOLY@@
'''

LOOK_BODY = r'''
local Gold = MOD_GoldTextures
local function fake(className, name, attrs)
    local o = {ClassName = className, Name = name, attrs = attrs or {}, children = {}, TextureID = (attrs or {}).LPTexture or "", Material = "Plastic", Reflectance = 0}
    function o:IsA(c) return c == self.ClassName or (c == "BasePart" and self.ClassName == "MeshPart") end
    function o:GetAttribute(k) return self.attrs[k] end
    function o:SetAttribute(k, v) self.attrs[k] = v end
    function o:GetDescendants()
        local out = {}
        local function walk(x) for _, c in x.children do table.insert(out, c) walk(c) end end
        walk(self)
        return out
    end
    function o:FindFirstChild(n) for _, d in self:GetDescendants() do if d.Name == n then return d end end return nil end
    function o:IsDescendantOf() return false end
    return o
end
local SPECIES = "ankylosaurus"
local function model()
    local m = fake("Folder", SPECIES, {LPSpecies = SPECIES})
    m.children = {fake("MeshPart", "Body", {LPTexture = "rbxassetid://11", LPRole = "body"}), fake("MeshPart", "Head", {LPTexture = "rbxassetid://12", LPRole = "head"}),
        fake("MeshPart", "Eyes", {LPRole = "head"})}
    return m, m.children[1], m.children[2], m.children[3]
end
assert(Gold.get(SPECIES, "Body") ~= nil and Gold.get(SPECIES, "Head") ~= nil and Gold.get(SPECIES, "Eyes") == nil, "test species has baked gold body + head")
-- Gold, baked textures ON: every part with a bake wears it, SmoothPlastic, no Metal; the eye part keeps nothing baked
MOD_Config.GoldBakedTexturesEnabled = true
local m, body, head, eyes = model()
LowPoly.applyTier(m, "gold")
assert(m:GetAttribute("LPTier") == "gold", "Gold tier set")
assert(body.TextureID == Gold.get(SPECIES, "Body") and head.TextureID == Gold.get(SPECIES, "Head"), "Gold + baked on: the baked gold textures")
assert(body.Material == "SmoothPlastic" and body:GetAttribute("LPGoldBaked") == true and body.Reflectance > 0, "Gold + baked on: SmoothPlastic, a little gloss")
assert(eyes.TextureID == "" and eyes:GetAttribute("LPGoldBaked") == nil, "eyes never get a gold texture")
-- leaving the flag (or the tier) gives the parts their own texture back
MOD_Config.GoldBakedTexturesEnabled = false
LowPoly.applyTier(m, "gold")
assert(body.TextureID == "rbxassetid://11" and body:GetAttribute("LPGoldBaked") == nil and body.Material == "Metal", "baked off again: own texture, today's Metal tier look")
-- Gold, baked textures OFF: today's tier look on the part's own texture
m, body, head, eyes = model()
LowPoly.applyTier(m, "gold")
assert(body.TextureID == "rbxassetid://11" and head.TextureID == "rbxassetid://12" and body.Material == "Metal" and body:GetAttribute("LPGoldBaked") == nil, "Gold + baked off: today's look")
-- Emerald / Diamond: their own Glass tier look, never a gold texture, flag on or off
for _, flag in {true, false} do
    MOD_Config.GoldBakedTexturesEnabled = flag
    for _, stage in {"emerald", "diamond"} do
        m, body, head, eyes = model()
        LowPoly.applyTier(m, stage)
        assert(m:GetAttribute("LPTier") == stage and body.TextureID == "rbxassetid://11" and body.Material == "Glass" and body:GetAttribute("LPGoldBaked") == nil,
            stage .. " keeps its own tier look (baked " .. tostring(flag) .. ")")
    end
    m, body = model()
    LowPoly.applyTier(m, "base")
    assert(m:GetAttribute("LPTier") == nil and body.TextureID == "rbxassetid://11" and body.Material == "Plastic", "base stays matte")
end
-- a Gold copy turned back to base drops the bake
MOD_Config.GoldBakedTexturesEnabled = true
m, body = model()
LowPoly.applyTier(m, "gold")
LowPoly.applyTier(m, "base")
assert(body.TextureID == "rbxassetid://11" and body:GetAttribute("LPGoldBaked") == nil, "base again: own texture back")
print("wild traits look ok")
'''

MYDINOS_BODY = r'''
local M, Sel, Look = MOD_MyDinos, MOD_FusionSelection, MOD_MutationLook
local cat = Sel.buildCatalog(MOD_Config, MOD_ProgressionConfig, MOD_EggGenetics.Patterns)
local function copy(over)
    local d = {instanceId = "u/d:1", speciesId = "raptor", stage = "base", big = false, shiny = false, mutationId = "", originKind = "catch"}
    for k, v in over do d[k] = v end
    return d
end
local function same(a, b) return table.concat(a, "|") == table.concat(b, "|") end
local function word(id) return string.upper(Sel.name(cat, "mutations", id)) end
assert(#M.ribbons(copy({}), cat) == 0 and M.mutationOf(copy({})) == nil and not M.shinyOf(copy({})), "a plain caught copy: no chip")
assert(same(M.ribbons(copy({stage = "gold", wildShiny = true}), cat), {"SHINY"}), "a Gold Shiny catch: the SHINY chip")
assert(same(M.ribbons(copy({wildShiny = true, wildMutationId = "ember"}), cat), {"SHINY", word("ember")}), "Shiny + Ember chips")
assert(same(M.ribbons(copy({wildMutationId = "frost"}), cat), {word("frost")}), "a mutation chip alone")
assert(same(M.ribbons(copy({shiny = true, wildShiny = true, mutationId = "frost", wildMutationId = "ember"}), cat), {"SHINY", word("frost")}), "own fields win, one chip each")
assert(M.mutationOf(copy({wildMutationId = ""})) == nil and not M.shinyOf(copy({wildShiny = "yes"})) and not M.shinyOf(copy({wildShiny = 1})), "junk = no chip")
-- every mutation word maps back to its MutationLook entry (the card turns the word into the coloured badge)
for _, id in Look.Order do
    local found = nil
    for _, entry in Look.Entries do if string.upper(entry.name) == word(id) then found = entry.id end end
    assert(found == id, "the chip word for " .. id .. " finds its coloured badge")
end
-- pills never run past the card edge (Studio 2026-12-11: SHINY + "Tiny 20" overflowed a Toybox card)
assert(M.pillsThatFit({54, 40}, 120) == 2, "an egg copy's SHINY + BIG still fit the 120 px card")
assert(M.pillsThatFit({54, 68}, 120) == 1 and M.pillsThatFit({54, 68}, 134) == 2 and M.pillsThatFit({54, 68}, 133) == 1, "SHINY + a size word: only what fits")
assert(M.pillsThatFit({}, 120) == 0 and M.pillsThatFit({200}, 120) == 0 and M.pillsThatFit({112}, 120) == 1, "edges")
-- an egg copy is unchanged
assert(same(M.ribbons(copy({shiny = true, big = true, mutationId = "ember"}), cat), {"SHINY", "BIG", word("ember")}), "egg copies as before")
print("wild traits chips ok")
'''


def look_script(lowpoly_text=None):
    lp = lowpoly_text if lowpoly_text is not None else read('src/shared/LowPolyDinos.luau')
    lp = re.sub(r'require\(script\.Parent\.(\w+)\)', r'MOD_\1', lp)
    s = LOOK_HEAD.replace('@@TIER@@', wrapped(read('src/shared/LowPolyTier.luau'))).replace('@@GOLD@@', wrapped(read('src/shared/GoldTextures.luau')))
    return s.replace('@@LOWPOLY@@', wrapped(lp)) + LOOK_BODY


def mydinos_script(mydinos_text=None):
    import verify_inspect
    out = ''
    for name in ('Config', 'ProgressionConfig', 'EggGenetics', 'EggTraits', 'FusionSelection', 'WildCatchRules', 'MutationLook'):
        out += 'local MOD_%s=%s\n' % (name, verify_inspect.module('src/shared/%s.luau' % name))
    text = mydinos_text if mydinos_text is not None else read('src/shared/MyDinos.luau')
    out += 'local MOD_MyDinos=(function()\n' + re.sub(r'require\(script\.Parent\.(\w+)\)', r'MOD_\1', text) + '\nend)()\n'
    return out + MYDINOS_BODY


def luau(runner, script, marker):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'traits.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and marker in out.stdout, (out.stdout + out.stderr).strip()


def note_pattern():
    m = re.search(r'local kind, word, species, trait = string\.match\(text, ("[^"]+")\)', read(CLIENT))
    return m.group(1) if m else '"MISSING NOTE PATTERN"'


def head(rules_text=None, rare_text=None):
    s = HEAD
    for token, text in [('@@PC@@', wrapped(read('src/shared/ProgressionConfig.luau'))),
                        ('@@GENETICS@@', wrapped(read('src/shared/EggGenetics.luau'))),
                        ('@@ROTATION@@', wrapped(read('src/shared/BiomeRotation.luau'))),
                        ('@@LOOK@@', wrapped(read('src/shared/MutationLook.luau'))),
                        ('@@RARE@@', wrapped(rare_text if rare_text is not None else read(RARE))),
                        ('@@RULES@@', wrapped(rules_text if rules_text is not None else read(RULES))),
                        ('@@ORDER@@', config_block('SpeciesOrder')),
                        ('@@RARITIES@@', config_block('SpeciesRarities')),
                        ('@@NAMES@@', config_block('SpeciesDisplayNames')),
                        ('@@NOTE_PATTERN@@', note_pattern())]:
        s = s.replace(token, text)
    return s


def identity_script(identity_text=None):
    return head() + '\nlocal Identity = ' + wrapped(identity_text if identity_text is not None else read(IDENTITY)) + '\n' + IDENTITY_BODY


def e2e_script(eggs_old=None, eggs_new=None):
    import verify_rewards
    s = verify_rewards.script()
    h = s[:s.index('------------------------------------------------------------------ RewardMath')]
    needle = 'require(game:GetService("ReplicatedStorage").Shared.WildCatchRules)'
    assert h.count(needle) == 1, 'the harness copy of ProfileEggs must carry the WildCatchRules require once'
    h = h.replace(needle, 'WildCatchRulesReal')
    # the persistent identity sidecar wraps the store when ProfileRepository loads, so the flag must be on before it (as verify_wild_equip)
    assert h.count('\nlocal Repository=') == 1, 'the harness must create the repository once'
    h = h.replace('\nlocal Repository=', '\nGameConfig.IdentityPersistentEnabled=true\nlocal Repository=')
    if eggs_old is not None:
        assert h.count(eggs_old) == 1, 'mutant target missing in the harness copy: %s' % eggs_old
        h = h.replace(eggs_old, eggs_new)
    return 'WildCatchRulesReal = ' + wrapped(read(RULES)) + '\n' + h + E2E


MUTANTS = [
    ('Gold 2 %', 'gold = 0.01, emerald = 0.0025, diamond = 0.0005,', 'gold = 0.02, emerald = 0.0025, diamond = 0.0005,'),
    ('Diamond 0.5 %', 'gold = 0.01, emerald = 0.0025, diamond = 0.0005,', 'gold = 0.01, emerald = 0.0025, diamond = 0.005,'),
    ('Shiny 1 %', 'shiny = 0.006, --', 'shiny = 0.01, --'),
    ('biome mutation 5 %', 'biomeMutation = 0.03,', 'biomeMutation = 0.05,'),
    ('volcanic Frost', 'R.BiomeMutation = {volcanic = "ember",', 'R.BiomeMutation = {volcanic = "frost",'),
    ('weather chance ignored', 'return row.mutation, math.clamp(row.chance, 0, 1)', 'return row.mutation, 1'),
    ('biome before weather', 'if validMutation(weatherMutation) and finite(uWeather)', 'if false and validMutation(weatherMutation) and finite(uWeather)'),
    ('Gold with a mutation', 'local mutation = if stage then nil else R.rollMutation(', 'local mutation = R.rollMutation('),
    ('tundra on the meadow row', 'tundra = "conifer", volcano = "volcanic"}', 'tundra = "meadow", volcano = "volcanic"}'),
    ('safe zone ignored', 'if inSafe == true then return "meadow" end', ''),
    ('featured x3', 'R.FeaturedWeight = 2', 'R.FeaturedWeight = 3'),
    ('featured ignored', 'weights[i] = if typeof(featured) == "table" and table.find(featured, id) ~= nil then R.FeaturedWeight else 1', 'weights[i] = 1'),
    ('boost x3', 'R.WeatherBoost = 2', 'R.WeatherBoost = 3'),
    ('Uncommon boosted', 'R.RareFrom = 3', 'R.RareFrom = 2'),
    ('boost breaks 100 %', 'out[i] = if i >= R.RareFrom then w * R.WeatherBoost else w * lowLeft / low', 'out[i] = if i >= R.RareFrom then w * R.WeatherBoost else w'),
    ('clear counts as weather', 'return typeof(weatherId) == "string" and weatherId ~= "" and weatherId ~= "clear"', 'return typeof(weatherId) == "string"'),
    ('Shiny beats Gold', 'function R.tagTrait(traits: any): string?\n    if typeof(traits) ~= "table" then return nil end\n    if validStage(traits.stage) then return traits.stage end\n    if traits.shiny == true then return "shiny" end',
     'function R.tagTrait(traits: any): string?\n    if typeof(traits) ~= "table" then return nil end\n    if traits.shiny == true then return "shiny" end\n    if validStage(traits.stage) then return traits.stage end'),
    ('forged stage kept', 'if validStage(c.stage) then out.stage = c.stage end', 'out.stage = c.stage'),
    ('truthy shiny', 'if c.shiny == true then out.shiny = true end', 'if c.shiny then out.shiny = true end'),
    ('genes unchecked', 'if valid and ok then out.genes = copy end', 'out.genes = g'),
    ('toast 40 characters', 'R.CatchToastMax = 30', 'R.CatchToastMax = 40'),
    ('toast never falls back', 'if #text > R.CatchToastMax then text = ', 'if false then text = '),
    ('a Emerald', 'then "an" else "a"', 'then "a" else "a"'),
    ('mutation toast', 'R.CatchToastTraits = {"diamond", "emerald", "gold", "shiny"}', 'R.CatchToastTraits = {"diamond", "emerald", "gold", "shiny", "ember"}'),
    ('toast Shiny beats Gold', 'function R.catchTrait(traits: any): string?\n    if typeof(traits) ~= "table" then return nil end\n    if validStage(traits.stage) then return traits.stage end\n    if traits.shiny == true then return "shiny" end',
     'function R.catchTrait(traits: any): string?\n    if typeof(traits) ~= "table" then return nil end\n    if traits.shiny == true then return "shiny" end\n    if validStage(traits.stage) then return traits.stage end'),
    ('toast for a mutation catch', 'if traits.shiny == true then return "shiny" end\n    return nil\nend\nfunction R.traitCaughtText', 'if traits.shiny == true then return "shiny" end\n    return traits.mutationId\nend\nfunction R.traitCaughtText'),
    ('a mutation clears Shiny', 'if c.shiny == true then out.shiny = true end', 'if c.shiny == true and not validMutation(c.mutationId) then out.shiny = true end'),
    ('a mutation clears the genes', 'if valid and ok then out.genes = copy end', 'if valid and ok and out.mutationId == nil then out.genes = copy end'),
    ('a rolled mutation clears Shiny', 'return {stage = stage, shiny = shiny, mutationId = mutation}', 'return {stage = stage, shiny = shiny and mutation == nil, mutationId = mutation}'),
    ('traits leak with the flag off','if typeof(traits) == "table" then\n                local t = R.cleanTraits', 'if true then\n                local t = R.cleanTraits'),
]

RARE_MUTANTS = [
    ('rare roll ignores the weights', 'local list: {number} = if typeof(weights) == "table" and #weights == #R.Weights then weights else R.Weights', 'local list: {number} = R.Weights'),
]

IDENTITY_MUTANTS = [
    ('shiny in the record itself', 'local instance = record(id, speciesId .. "/" .. stage, {speciesId = speciesId, stage = stage}, origin)',
     'local instance = record(id, speciesId .. "/" .. stage, {speciesId = speciesId, stage = stage, shiny = type(traits) == "table" and traits.shiny == true}, origin)'),
    ('Gold in the base bucket', 'local instance = record(id, speciesId .. "/" .. stage, {speciesId = speciesId, stage = stage}, origin)',
     'local instance = record(id, speciesId .. "/base", {speciesId = speciesId, stage = "base"}, origin)'),
]

E2E_MUTANTS = [
    ('stage ignored', 'local stage = if traitsOn then c.stage else nil', 'local stage = nil'),
    ('stage credits base too', 'entry[stage] = (if typeof(have) == "number" then have else 0) + 1', 'entry[stage] = (if typeof(have) == "number" then have else 0) + 1 entry.base += 1'),
    ('traits unchecked', 'local kept = W.settlementList(wildCatches, "ManualExit", if traitsOn then {genesValid = EggGenetics.valid} else nil, if slice6On then true else nil)',
     'local kept = wildCatches'),
]

# BD-1471
LOWPOLY = 'src/shared/LowPolyDinos.luau'
MYDINOS = 'src/shared/MyDinos.luau'
FUSION = 'src/server/ProfileFusion.luau'
LOOK_MUTANTS = [
    ('baked gold ignores the flag', 'entry.id == "gold" and (Config :: any).GoldBakedTexturesEnabled == true', 'entry.id == "gold"'),
    ('baked gold on Emerald too', 'entry.id == "gold" and (Config :: any).GoldBakedTexturesEnabled == true', 'entry.id ~= "base" and (Config :: any).GoldBakedTexturesEnabled == true'),
    ('baked gold never restored', 'if not goldBaked then\n        for _, part in container:GetDescendants() do', 'if false then\n        for _, part in container:GetDescendants() do'),
]
MYDINOS_MUTANTS = [
    ('wild Shiny ignored', 'return d.shiny == true or d.wildShiny == true', 'return d.shiny == true'),
    ('truthy wild Shiny', 'return d.shiny == true or d.wildShiny == true', 'return d.shiny == true or d.wildShiny ~= nil'),
    ('pills overflow the card', 'if x + w > cardW - 4 then break end', 'if x + w > cardW + 40 then break end'),
    ('wild mutation ignored','if type(d.wildMutationId) == "string" and d.wildMutationId ~= "" then return d.wildMutationId end', ''),
    ('wild mutation beats own', 'if type(d.mutationId) == "string" and d.mutationId ~= "" then return d.mutationId end\n    if type(d.wildMutationId) == "string" and d.wildMutationId ~= "" then return d.wildMutationId end',
     'if type(d.wildMutationId) == "string" and d.wildMutationId ~= "" then return d.wildMutationId end\n    if type(d.mutationId) == "string" and d.mutationId ~= "" then return d.mutationId end'),
]
FUSION_MUTANTS = [
    ('chips with the flag off', 'local wild = if (Config :: any).WildCatchTraitsEnabled == true and type(d.wildTraits) == "table" then d.wildTraits else nil',
     'local wild = if type(d.wildTraits) == "table" then d.wildTraits else nil'),
    ('every copy Shiny', 'wildShiny = if wild and wild.shiny == true then true else nil', 'wildShiny = true'),
    ('wild mutation not sent', 'wildMutationId = wildMutation})', 'wildMutationId = nil})'),
]


def run(runner, full=True):
    errors = []
    ok, text = luau(runner, head() + RULES_BODY, 'wild traits rules ok')
    if not ok:
        return ['Luau rules: ' + text[-1500:]]
    ok, text = luau(runner, identity_script(), 'wild traits identity ok')
    if not ok:
        errors.append('Luau identity: ' + text[-1500:])
    ok, text = luau(runner, e2e_script(), 'wild traits settlement ok')
    if not ok:
        errors.append('Luau settlement: ' + text[-1500:])
    ok, text = luau(runner, look_script(), 'wild traits look ok')
    if not ok:
        errors.append('Luau stage look: ' + text[-1500:])
    ok, text = luau(runner, mydinos_script(), 'wild traits chips ok')
    if not ok:
        errors.append('Luau My Dinos chips: ' + text[-1500:])
    if errors or not full:
        return errors
    src, rare, ident, eggs = read(RULES), read(RARE), read(IDENTITY), read(EGGS)
    for name, old, new in MUTANTS:
        if src.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, RULES))
        elif luau(runner, head(src.replace(old, new)) + RULES_BODY, 'wild traits rules ok')[0]:
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    for name, old, new in RARE_MUTANTS:
        if rare.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, RARE))
        elif luau(runner, head(None, rare.replace(old, new)) + RULES_BODY, 'wild traits rules ok')[0]:
            errors.append('mutant "%s" survived' % name)
    for name, old, new in IDENTITY_MUTANTS:
        if ident.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, IDENTITY))
        elif luau(runner, identity_script(ident.replace(old, new)), 'wild traits identity ok')[0]:
            errors.append('mutant "%s" survived' % name)
    for name, old, new in E2E_MUTANTS:
        if eggs.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, EGGS))
        elif luau(runner, e2e_script(old, new), 'wild traits settlement ok')[0]:
            errors.append('mutant "%s" survived' % name)
    lowpoly, mydinos, fusion = read(LOWPOLY), read(MYDINOS), read(FUSION)
    for name, old, new in LOOK_MUTANTS:
        if lowpoly.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, LOWPOLY))
        elif luau(runner, look_script(lowpoly.replace(old, new)), 'wild traits look ok')[0]:
            errors.append('mutant "%s" survived' % name)
    for name, old, new in MYDINOS_MUTANTS:
        if mydinos.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, MYDINOS))
        elif luau(runner, mydinos_script(mydinos.replace(old, new)), 'wild traits chips ok')[0]:
            errors.append('mutant "%s" survived' % name)
    for name, old, new in FUSION_MUTANTS:
        if fusion.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, FUSION))
        elif luau(runner, e2e_script(old, new), 'wild traits settlement ok')[0]:
            errors.append('mutant "%s" survived' % name)
    return errors


def mutant_count():
    return (len(MUTANTS) + len(RARE_MUTANTS) + len(IDENTITY_MUTANTS) + len(E2E_MUTANTS) + len(LOOK_MUTANTS) + len(MYDINOS_MUTANTS)
            + len(FUSION_MUTANTS))


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    %s = false,$' % FLAG, config, re.M)) != 1:
        errors.append('Config.%s must ship false exactly once' % FLAG)
    for needle in ('_flag_off("%s",' % FLAG, 'Rule("%s", "set", True,' % FLAG, '("%s", "BD-1465' % FLAG):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"%s"' % FLAG not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing ' + FLAG)
    for test in ('tests/test_rehearsal.py', 'tests/test_release.py'):
        if '"%s"' % FLAG not in read(test):
            errors.append(test + ' is missing ' + FLAG)
    rules = read(RULES)
    for bad in ('Instance.new', 'workspace', 'game:', 'require('):
        if bad in rules:
            errors.append('WildCatchRules must stay pure (found %s)' % bad)
    look = read('src/shared/MutationLook.luau')
    order = re.search(r'Look\.Order = \{([^}]*)\}', look).group(1)
    ids = re.search(r'R\.MutationIds = \{([^}]*)\}', rules).group(1)
    if order.replace(' ', '') != ids.replace(' ', ''):
        errors.append('WildCatchRules.MutationIds must equal MutationLook.Order')
    slots = read('src/shared/AssetSlots.luau')
    for icon in re.findall(r'= "([a-z_]+)"', re.search(r'R\.TraitIcons = \{(.*?)\}', rules, re.S).group(1)):
        if not re.search(r'^\s*%s = "rbxassetid://\d+",' % icon, slots, re.M):
            errors.append('trait icon %s is not an uploaded AssetSlots image' % icon)
    service = read(SERVICE)
    for needle in ('local traitsOn = (Config :: any).%s == true' % FLAG,
                   'if not traitsOn then return pool[rng:NextInteger(1, #pool)] end',
                   'if not traitsOn then return nil end',
                   'Rules.rollTraits({stage = rng:NextNumber(), shiny = rng:NextNumber(), weather = rng:NextNumber(), biome = rng:NextNumber()},',
                   'traits.genes = Genetics.roll(0, rng, true)',
                   'model:SetAttribute("WildTrait", Rules.tagTrait(traits))',
                   'Rare.roll(rng:NextNumber(), #secretReady > 0, boosted(Rare.Weights))',
                   'Rules.rollTier(rng:NextNumber(), boosted(Rules.TierWeights))',
                   'if traitsOn and w.saveTraits then',  # BD-1510: the real rolled traits (the Studio-only QA hook only layers the look)
                   'local special = if traitsOn then Rules.catchTrait(w.traits) else nil',  # BD-1471: the special toast's 4th note field
                   'note(p, "caught|" .. w.word .. "|" .. w.species .. (if special then "|" .. special else ""), true)',
                   'Rules.wordBiome(Npc.biomeAt(terrain, x, z), if rotationOn then rotationBiome() else nil, false)',
                   'local traits = if (Config :: any).%s == true then {genesValid = require(ReplicatedStorage.Shared.EggGenetics).valid} else nil' % FLAG,
                   'workspace:GetAttribute("WeatherId")', 'workspace:GetAttribute("CurrentBiome")'):
        if needle not in service:
            errors.append('WildCatchService.luau is missing ' + needle)
    client = read(CLIENT)
    for needle in ('local traitsOn = (Config :: any).%s == true' % FLAG, 'if not traitsOn or looked[model] then return end',
                   'LowPoly.tint(visual, genes)', 'Effects.create(root, nil, nil, nil, true)', 'Rules.TraitNames[trait]', 'Theme.ImageIds[Rules.TraitIcons[trait]]',
                   'local TRAIT_PX = 18',
                   # BD-1471: one special toast instead of the plain one, its own key and the trait's icon, the lane fallback
                   'string.match(text, "^(%a+)|(%a+)|([%w_]+)|?(%a*)$")',
                   'local special = if traitsOn then Rules.traitCaughtText(trait, name) else nil',
                   'if fits and not fits(special) then special = Rules.traitCaughtText(trait, "dino") end',
                   '"_" .. trait, Rules.TraitIcons[trait])'):
        if needle not in client:
            errors.append('WildTagClient is missing ' + needle)
    if 'FireServer' in client or 'InvokeServer' in client:
        errors.append('WildTagClient must never report a catch')
    eggs = read(EGGS)
    for needle in ('local traitsOn = (Config :: any).%s == true' % FLAG, 'local stage = if traitsOn then c.stage else nil',
                   'c.sizeTag, if traitsOn then c else nil)'):
        if needle not in eggs:
            errors.append('ProfileEggs.luau is missing ' + needle)
    # BD-1471: My Dinos shows a stage copy through the one tier path (DinosaurPreview -> LowPoly.applyTier -> baked gold when on)
    panels = read('src/client/DinoIndexPanels.luau')
    for needle, n in (('Preview.add(stage, speciesId, if stageName == nil then "base" else stageName)', 2),
                      ('Preview.add(button, speciesId, if d.stage == "base" then "base" else d.stage)', 1),
                      ('{shiny = MyDinos.shinyOf(d), big = d.big, mutationId = if d.stage == "base" then MyDinos.mutationOf(d) else nil', 2),
                      ('local ribbons = MyDinos.ribbons(d, catalog)', 1), ('local mutation = MyDinos.mutationOf(d)', 1),
                      ('if MyDinos.shinyOf(d) then table.insert(special, "Shiny") end', 1),
                      ('local fit = MyDinos.pillsThatFit(widths, if TB then gridCellW else MyDinos.Card.w)', 1),
                      ('while #pills > fit do table.remove(pills) end', 1)):
        if panels.count(needle) != n:
            errors.append('DinoIndexPanels.luau must carry %s exactly %d time(s)' % (needle, n))
    if 'string.match(note, "^(%a+)|(%a+)|([%w_]+)|?%a*$")' not in read('src/shared/RunHudRules.luau'):
        errors.append('RunHudRules.parseCatch must accept the 4th trait field (else a Gold / Shiny catch never fills its hotbar slot)')
    preview = read('src/shared/DinosaurPreview.luau')
    for needle in ('if lowPoly and fused then model:SetAttribute("LPTier",if gold==true then "gold" else gold) end',
                   'elseif lowPoly and fused then LowPoly.applyTier(model,gold) end'):
        if needle not in preview:
            errors.append('DinosaurPreview.luau is missing ' + needle)
    if '.wildTraits' in panels or '.wildTraits' in read(MYDINOS):
        errors.append('the client reads only the server-gated wildShiny / wildMutationId, never wildTraits itself')
    if CI_LINE not in read('.github/workflows/build-generated-place.yml'):
        errors.append('CI does not run verify_wild_traits.py')
    if CI_LINE not in read('tools/ci_shard_times.json'):
        errors.append('ci_shard_times.json has no entry for verify_wild_traits.py')
    for word in ('Robux', 'MarketplaceService', 'ProductId'):
        if word in rules[rules.find('BD-1465'):] or word in service[service.find('BD-1465'):]:
            errors.append('no Robux in the catch loop (found %s)' % word)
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
    print('Wild traits checks passed: trait odds (stratified 1,000,000 + seeded 100,000), weather and biome mutations, per-biome word odds '
          'and featured x2 within 1 %% over 100,000 rolls, weather boost (both tables), tag word priority, genes like an egg, settlement shapes, '
          'identity (gold bucket, wildTraits), stage catch credited exactly once (HOME twice, reload), flag off = slice 1 byte for byte; '
          'My Dinos stage look per stage x baked gold on/off, copy list chips from wildTraits (flag off = none), card chips; '
          '%d mutants caught; wiring' % mutant_count())


if __name__ == '__main__':
    main()
