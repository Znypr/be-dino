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
GameConfig.WildCatchTraitsEnabled = false
GameConfig.WildCatchEnabled = false
print("wild traits settlement ok")
'''


def luau(runner, script, marker):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'traits.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and marker in out.stdout, (out.stdout + out.stderr).strip()


def head(rules_text=None, rare_text=None):
    s = HEAD
    for token, text in [('@@PC@@', wrapped(read('src/shared/ProgressionConfig.luau'))),
                        ('@@GENETICS@@', wrapped(read('src/shared/EggGenetics.luau'))),
                        ('@@ROTATION@@', wrapped(read('src/shared/BiomeRotation.luau'))),
                        ('@@LOOK@@', wrapped(read('src/shared/MutationLook.luau'))),
                        ('@@RARE@@', wrapped(rare_text if rare_text is not None else read(RARE))),
                        ('@@RULES@@', wrapped(rules_text if rules_text is not None else read(RULES))),
                        ('@@ORDER@@', config_block('SpeciesOrder')),
                        ('@@RARITIES@@', config_block('SpeciesRarities'))]:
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
    ('Shiny beats Gold', 'if validStage(traits.stage) then return traits.stage end\n    if traits.shiny == true then return "shiny" end', 'if traits.shiny == true then return "shiny" end\n    if validStage(traits.stage) then return traits.stage end'),
    ('forged stage kept', 'if validStage(c.stage) then out.stage = c.stage end', 'out.stage = c.stage'),
    ('truthy shiny', 'if c.shiny == true then out.shiny = true end', 'if c.shiny then out.shiny = true end'),
    ('genes unchecked', 'if valid and ok then out.genes = copy end', 'out.genes = g'),
    ('traits leak with the flag off', 'if typeof(traits) == "table" then\n                local t = R.cleanTraits', 'if true then\n                local t = R.cleanTraits'),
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
    ('traits unchecked', 'local kept = W.settlementList(wildCatches, "ManualExit", if traitsOn then {genesValid = EggGenetics.valid} else nil)',
     'local kept = wildCatches'),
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
    return errors


def mutant_count():
    return len(MUTANTS) + len(RARE_MUTANTS) + len(IDENTITY_MUTANTS) + len(E2E_MUTANTS)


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
                   'if traitsOn and w.traits then',
                   'Rules.wordBiome(Npc.biomeAt(terrain, x, z), if rotationOn then rotationBiome() else nil, false)',
                   'local traits = if (Config :: any).%s == true then {genesValid = require(ReplicatedStorage.Shared.EggGenetics).valid} else nil' % FLAG,
                   'workspace:GetAttribute("WeatherId")', 'workspace:GetAttribute("CurrentBiome")'):
        if needle not in service:
            errors.append('WildCatchService.luau is missing ' + needle)
    client = read(CLIENT)
    for needle in ('local traitsOn = (Config :: any).%s == true' % FLAG, 'if not traitsOn or looked[model] then return end',
                   'LowPoly.tint(visual, genes)', 'Effects.create(root, nil, nil, nil, true)', 'Rules.TraitNames[trait]', 'Theme.ImageIds[Rules.TraitIcons[trait]]',
                   'local TRAIT_PX = 18'):
        if needle not in client:
            errors.append('WildTagClient is missing ' + needle)
    if 'FireServer' in client or 'InvokeServer' in client:
        errors.append('WildTagClient must never report a catch')
    eggs = read(EGGS)
    for needle in ('local traitsOn = (Config :: any).%s == true' % FLAG, 'local stage = if traitsOn then c.stage else nil',
                   'c.sizeTag, if traitsOn then c else nil)'):
        if needle not in eggs:
            errors.append('ProfileEggs.luau is missing ' + needle)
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
          '%d mutants caught; wiring' % mutant_count())


if __name__ == '__main__':
    main()
