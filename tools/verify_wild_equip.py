"""BD-1448 catch loop slice 3 (docs/261): proof that an equipped caught dino starts the run at its own size word
(Config.WildCatchEquipSizeEnabled), in the pinned Luau runner, plus wiring.

    python tools/verify_wild_equip.py --runner <luau.exe> [--quick]

1. Rules (src/shared/WildCatchRules.luau, run bare): the word in play (a caught word wins, else Normal / BIG = Big, junk = today's word),
   the start numbers of docs/261 s2.2 (Big Raptor 78, Small T-Rex 74, Jurassic T-Rex 210, ...), the T-Rex is the biggest number at every
   word, the server's caught-word check (only a CAUGHT plain copy of that species with exactly that word counts), the remote shape check,
   the "Big 78" card text, and the body (word x drawn growth, BIG word = today's BIG body, capped at today's largest size 4.8).
2. My Dinos (src/shared/MyDinos.luau with the real FusionSelection): a caught copy sends its word, shows "Big 78", is the one tagged
   EQUIPPED for that word, the Size filter lists only owned words; a dino without a word behaves exactly as before.
3. Profile (the real ProfileRepository + ProfileCollection + ProfileEggs in the rewards harness): flag off = a word is refused and nothing is
   written; flag on = a kept Big Raptor catch can be equipped by its word (field equippedSizeTag, attribute EquippedSizeTag = "big"), a word
   or species the player did not catch is refused, a variant key with a word is refused, a run-time pick writes nothing (next_run), any
   other equip removes the word, the word survives a rejoin, and an old profile (no field) loads with no word.
4. Mutants: each broken copy of the rules or of the equip transaction must fail.
5. Wiring: flag off by default, on in the playtest profile, every glue file gated, CI runs this check.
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
COLLECTION = 'src/server/ProfileCollection.luau'
CI_LINE = 'python tools/verify_wild_equip.py --runner /tmp/luau/luau'
FLAG = 'WildCatchEquipSizeEnabled'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8').replace('\r\n', '\n')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


def config_block(name):
    config = read('src/shared/Config.luau')
    a = config.index('    ' + name + ' = {')
    b = config.index('}', a)
    return config[a + len('    ' + name + ' = '):b + 1]


RULES_BODY = r'''
local W = Rules
-- 1. the word in play
assert(W.playerWord(false, nil) == "normal" and W.playerWord(true, nil) == "big", "no word: today's Normal / BIG = Big")
assert(W.playerWord(false) == "normal" and W.playerWord(true) == "big", "old one-argument calls unchanged")
for _, word in W.Words do
    assert(W.playerWord(false, word) == word and W.playerWord(true, word) == word, "a caught word wins: " .. word)
end
for _, junk in {"huge", "", "Big", 7, true, {}} do
    assert(W.playerWord(false, junk) == "normal" and W.playerWord(true, junk) == "big", "junk word = today's word")
end
-- 2. start numbers (docs/261 s2.2, growth 1)
local function start(species, word) return W.display(W.sizeNumber(W.baseNumber(species, RARITIES), word, 1)) end
assert(start("raptor", "big") == 78, "a Big Raptor catch starts at 78")
assert(start("compy", "normal") == 65 and start("compy", "big") == 78 and start("compy", "tiny") == 33, "Compy 65 / 78 / 33")
assert(start("triceratops", "small") == 56 and start("triceratops", "big") == 96, "Triceratops 56 / 96")
assert(start("tyrannosaurus", "small") == 74 and start("tyrannosaurus", "big") == 126 and start("tyrannosaurus", "jurassic") == 210, "T-Rex 74 / 126 / 210")
assert(start("raptor", W.playerWord(false, nil)) == 65 and start("raptor", W.playerWord(true, nil)) == 78, "old dinos keep today's number")
-- the T-Rex is the biggest number at every word
for _, word in W.Words do
    local king = start("tyrannosaurus", word)
    for _, species in ORDER do
        if species ~= "tyrannosaurus" then assert(start(species, word) < king, "T-Rex biggest at " .. word .. " vs " .. species) end
    end
    for _, species in SECRETS do assert(start(species, word) < king, "T-Rex biggest at " .. word .. " vs secret " .. species) end
end
-- 3. the server's caught-word check
local inst = {
    a = {speciesId = "raptor", stage = "base", sizeTag = "big", origin = {kind = "catch", runId = "r", n = 1}},
    b = {speciesId = "compy", stage = "base", sizeTag = "small", origin = {kind = "hatch", eggId = "e"}},
    c = {speciesId = "triceratops", stage = "gold", sizeTag = "big", origin = {kind = "catch", runId = "r", n = 2}},
    d = {speciesId = "gallimimus", stage = "base", origin = {kind = "catch", runId = "r", n = 3}},
}
assert(W.ownsCaughtWord(inst, "raptor", "big"), "a caught Big Raptor")
assert(not W.ownsCaughtWord(inst, "raptor", "gigantic"), "not a word it caught")
assert(not W.ownsCaughtWord(inst, "compy", "big"), "not a species it caught with that word")
assert(not W.ownsCaughtWord(inst, "compy", "small"), "only a CATCH carries a word")
assert(not W.ownsCaughtWord(inst, "triceratops", "big"), "only a plain base copy")
assert(not W.ownsCaughtWord(inst, "gallimimus", "normal") and not W.ownsCaughtWord(inst, "gallimimus", nil), "a catch with no word gives none")
assert(not W.ownsCaughtWord(nil, "raptor", "big") and not W.ownsCaughtWord(inst, nil, "big") and not W.ownsCaughtWord(inst, "raptor", "huge"), "junk")
-- 4. remote shape
assert(W.equipWordShape(nil) and W.equipWordShape("big") and W.equipWordShape("jurassic"), "nil or a word")
for _, junk in {"huge", "", 5, true, {}, string.rep("b", 13)} do assert(not W.equipWordShape(junk), "shape refuses junk") end
-- 5. BD-1452: ONE number helper (catch step, tags and card) = base x word x DRAWN growth; the card shows the run's real start
local OFF = {SpeciesRarities = RARITIES, SmallSpawnEnabled = false, SmallSpawnScale = 0.6}
local ON = {SpeciesRarities = RARITIES, SmallSpawnEnabled = true, SmallSpawnScale = 0.6}
assert(W.playerNumber("raptor", "big", 0, OFF, HUB) == 78 and W.playerNumber("raptor", "big", 0, ON, HUB) == 47, "Big Raptor starts at 78, with small spawn at 47")
assert(W.playerNumber("raptor", "normal", 0, ON, HUB) == 39 and W.playerNumber("tyrannosaurus", "jurassic", 0, ON, HUB) == 126, "Normal Raptor 39, Jurassic T-Rex 126 at a small spawn")
for _, score in {0, 10, 250, 1000, 5000, 1e9} do
    for _, cfg in {OFF, ON} do
        for _, word in W.Words do
            local want = W.display(W.sizeNumber(W.baseNumber("compy", RARITIES), word, HUB.drawnGrowthScale(score, cfg.SmallSpawnEnabled, cfg.SmallSpawnScale)))
            assert(W.playerNumber("compy", word, score, cfg, HUB) == want, "playerNumber = base x word x drawn growth at " .. score .. " " .. word)
        end
    end
end
assert(W.startLabel("raptor", "big", ON, HUB) == "Big 47" and W.startLabel("raptor", "big", OFF, HUB) == "Big 78", "card text = the run's start")
assert(W.startLabel("tyrannosaurus", "small", OFF, HUB) == "Small 74" and W.startLabel("tyrannosaurus", "jurassic", OFF, HUB) == "Jurassic 210", "card text words")
assert(W.startLabel("raptor", nil, ON, HUB) == nil and W.startLabel("raptor", "huge", ON, HUB) == nil, "no word, no text")
for _, word in W.Words do assert(#(W.startLabel("tyrannosaurus", word, OFF, HUB) :: string) <= 12, "short card text") end
-- the size word of a listed copy: caught word, else BIG trait = Big, else Normal
assert(W.copyWord({sizeTag = "tiny"}) == "tiny" and W.copyWord({sizeTag = "small", big = true}) == "small", "a caught word wins")
assert(W.copyWord({big = true}) == "big" and W.copyWord({}) == "normal" and W.copyWord(nil) == "normal", "BIG trait = Big, else Normal")
-- 6. the body follows the number
assert(W.MaxBodyScale == 4.8, "today's largest drawn size (growth 4 x BIG 1.2)")
for _, g in {0.6, 1, 1.5, 2, 3, 4} do
    assert(math.abs(W.bodyScale("big", g) - math.min(4.8, g * 1.2)) < 1e-9, "Big body = today's BIG body at " .. g)
    assert(math.abs(W.bodyScale("normal", g) - g) < 1e-9, "Normal body = today's body at " .. g)
    for _, word in W.Words do
        local s = W.bodyScale(word, g)
        assert(s <= 4.8 + 1e-9 and math.abs(s - math.min(4.8, g * W.Multiplier[word])) < 1e-9, "word x growth, capped: " .. word .. " " .. g)
    end
end
assert(W.bodyScale("huge", 2) == 2 and W.bodyScale("big", nil) == 1.2, "junk word = x1, junk growth = 1")
print("wild equip rules ok")
'''

MYDINOS_BODY = r'''
local M = MOD_MyDinos
local caught = {instanceId = "u/d:3", speciesId = "raptor", stage = "base", sizeTag = "big", originKind = "catch"}
local caughtSmall = {instanceId = "u/d:4", speciesId = "raptor", stage = "base", sizeTag = "small", originKind = "catch"}
local hatched = {instanceId = "u/d:1", speciesId = "raptor", stage = "base", originKind = "hatch"}
local fancy = {instanceId = "u/d:2", speciesId = "raptor", stage = "base", big = true, genes = {conditionId = "normal", hatchSuccess = true, primaryColorId = "white", secondaryColorId = "blue", blend = 80}, originKind = "hatch"}
local r = M.equipRequest(caught)
assert(r.speciesId == "raptor" and r.variantKey == M.PlainKey and r.sizeTag == "big", "a caught copy sends plain + its word")
local h = M.equipRequest(hatched)
assert(h.variantKey == M.PlainKey and h.sizeTag == nil, "a hatched plain copy sends no word (as before)")
assert(M.equipRequest(fancy).sizeTag == nil and M.equipRequest(fancy).variantKey ~= M.PlainKey, "a variant never sends a word")
local OFF = {SpeciesRarities = RARITIES, SmallSpawnEnabled = false, SmallSpawnScale = 0.6}
local ON = {SpeciesRarities = RARITIES, SmallSpawnEnabled = true, SmallSpawnScale = 0.6}
assert(M.sizeLabel(caught, ON, HUB) == "Big 47" and M.sizeLabel(caughtSmall, ON, HUB) == "Small 27", "card text = the run's real start (small spawn)")
assert(M.sizeLabel(caught, OFF, HUB) == "Big 78" and M.sizeLabel(caughtSmall, OFF, HUB) == "Small 46" and M.sizeLabel(hatched, ON, HUB) == nil, "card text without small spawn")
local list = {hatched, caught, caughtSmall}
assert(M.equippedId(list, {speciesId = "raptor"}) == "u/d:1", "no word: the copy without a word is tagged")
assert(M.equippedId(list, {speciesId = "raptor", sizeTag = "big"}) == "u/d:3", "Big word: the Big catch is tagged")
assert(M.equippedId(list, {speciesId = "raptor", sizeTag = "small"}) == "u/d:4", "Small word: the Small catch is tagged")
assert(M.equippedId({caught}, {speciesId = "raptor"}) == "u/d:3", "only catches held, no word equipped: the first plain copy as before")
assert(M.equippedId({hatched}, {speciesId = "raptor"}) == "u/d:1", "old list unchanged")
-- BD-1452: ONE Size filter; the BIG trait counts as Big, no separate BIG chip
assert(not table.find(M.FilterGroups, "big") and M.GroupLabels.big == nil, "no separate BIG chip")
local sizeRows = 0
for _, group in M.FilterGroups do if M.GroupLabels[group] == "Size" then sizeRows += 1 end end
assert(sizeRows == 1 and table.find(M.FilterGroups, "size"), "exactly one Size row")
local tiny = {instanceId = "u/d:5", speciesId = "raptor", stage = "base", sizeTag = "tiny", originKind = "catch"}
local all = {hatched, caught, caughtSmall, fancy, tiny}
local o = M.options(all, nil)
assert(table.concat(o.size, ",") == "tiny,small,normal,big", "Size filter: Tiny / Small / Normal / Big, smallest first: " .. table.concat(o.size, ","))
assert(table.concat(M.options({hatched}, nil).size, ",") == "normal" and table.concat(M.options({fancy}, nil).size, ",") == "big", "owned words only")
assert(M.GroupLabels.size == "Size" and M.valueName("size", "big") == "Big" and M.valueName("size", "normal") == "Normal" and M.valueName("size", "tiny") == "Tiny", "Size words")
local function ids(v) local r = {} for _, d in v do table.insert(r, d.instanceId) end table.sort(r) return table.concat(r, ",") end
assert(ids(M.view(all, {size = "big"}, "rarest", nil)) == "u/d:2,u/d:3", "Size Big = the Big catch AND the egg copy with the BIG trait")
assert(ids(M.view(all, {size = "normal"}, "rarest", nil)) == "u/d:1", "Size Normal = a copy with no word and no BIG trait")
assert(ids(M.view(all, {size = "small"}, "rarest", nil)) == "u/d:4" and ids(M.view(all, {size = "tiny"}, "rarest", nil)) == "u/d:5", "Small / Tiny")
local chips = M.activeChips({size = "big"}, nil)
assert(#chips == 1 and chips[1].text == "Big", "the active chip says Big")
-- the filter and the rules agree on every copy's word
for _, d in all do assert(MOD_FusionSelection.sizeWord(d) == Rules.copyWord(d), "Sel.sizeWord = WildCatchRules.copyWord for " .. d.instanceId) end
print("wild equip my dinos ok")
'''

E2E = r'''
local function settle(u, id, list) return Repository.commitRunSettlement(u, id, 0, nil, 60, nil, nil, list) end
local P = function(u) return data[key(u)] end
GameConfig.WildCatchEnabled = true
GameConfig.IdentityPersistentEnabled = true
-- flag off: a word is refused, nothing is written, no attribute appears
GameConfig.WildCatchEquipSizeEnabled = false
local a = user(96001) assert(Repository.load(a))
assert(settle(a, "we-a", {{speciesId = "raptor", sizeTag = "big", n = 1}}))
local revA = P(a).revision
local okA, whyA = Repository.equipSpecies(a, "raptor", "plain", nil, "big")
assert(not okA and whyA == "invalid_size" and P(a).revision == revA and P(a).equippedSizeTag == nil, "flag off: refused, nothing written")
assert(Repository.equipSpecies(a, "raptor", "plain") and a.attrs.EquippedSizeTag == nil and P(a).equippedSizeTag == nil, "flag off: plain equip as before")
-- flag on
GameConfig.WildCatchEquipSizeEnabled = true
local u = user(96002) assert(Repository.load(u))
assert(u.attrs.EquippedSizeTag == nil and P(u).equippedSizeTag == nil, "a fresh / old profile has no word")
assert(settle(u, "we-1", {{speciesId = "raptor", sizeTag = "big", n = 1}, {speciesId = "compy", sizeTag = "tiny", n = 2}}))
local okN, whyN = Repository.equipSpecies(u, "raptor", "plain", nil, "gigantic")
assert(not okN and whyN == "not_owned", "a word it did not catch: " .. tostring(whyN))
local okC, whyC = Repository.equipSpecies(u, "compy", "plain", nil, "big")
assert(not okC and whyC == "not_owned", "a species it did not catch with that word")
local okK, whyK = Repository.equipSpecies(u, "raptor", nil, nil, "big")
assert(not okK and whyK == "invalid_size", "a word needs the plain copy")
local okJ, whyJ = Repository.equipSpecies(u, "raptor", "plain", nil, "huge")
assert(not okJ and whyJ == "invalid_size", "junk word")
local rev = P(u).revision
local okD, whyD = Repository.equipSpecies(u, "raptor", "plain", true, "big")
assert(okD and whyD == "next_run" and P(u).revision == rev and P(u).equippedSizeTag == nil, "a pick during a run writes nothing: " .. tostring(whyD))
local ok, why = Repository.equipSpecies(u, "raptor", "plain", nil, "big")
assert(ok and why == "equipped", "the Big Raptor catch equips: " .. tostring(why))
assert(P(u).equippedSizeTag == "big" and P(u).equippedPlain == true and P(u).equippedSpeciesId == "raptor" and P(u).equippedVariantKey == nil, "stored: plain + word")
assert(u.attrs.EquippedSizeTag == "big" and u.attrs.EquippedBig == false and u.attrs.EquippedSpeciesId == "raptor", "attributes: the word, not the BIG trait")
assert(select(2, Repository.equipSpecies(u, "raptor", "plain", nil, "big")) == "already_equipped", "the same word again changes nothing")
assert(Repository.load(u) and u.attrs.EquippedSizeTag == "big", "the word survives a rejoin")
local ok2 = Repository.equipSpecies(u, "raptor", "plain")
assert(ok2 and P(u).equippedSizeTag == nil and u.attrs.EquippedSizeTag == nil and P(u).equippedPlain == true, "a plain equip removes the word")
assert(Repository.equipSpecies(u, "compy", "plain", nil, "tiny") and u.attrs.EquippedSizeTag == "tiny", "a Tiny catch equips too")
assert(Repository.equipSpecies(u, "raptor") and P(u).equippedSizeTag == nil and u.attrs.EquippedSizeTag == nil, "any other equip removes the word")
GameConfig.WildCatchEquipSizeEnabled = false
GameConfig.IdentityPersistentEnabled = false
GameConfig.WildCatchEnabled = false
print("wild equip profile ok")
'''


def luau(runner, script, marker):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'equip.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and marker in out.stdout, (out.stdout + out.stderr).strip()


def secret_ids():
    m = re.search(r'Secret\.Order = table\.freeze\(\{([^}]*)\}\)', read('src/shared/SecretSpeciesConfig.luau'))
    return re.findall(r'"(\w+)"', m.group(1))


def head(rules_text):
    secrets = secret_ids()
    return ('local ORDER = ' + config_block('SpeciesOrder') + '\nlocal RARITIES = ' + config_block('SpeciesRarities')
            + '\nlocal SECRETS = {' + ', '.join('"%s"' % s for s in secrets) + '}'
            + '\nlocal HUB = ' + wrapped(read('src/shared/HubScaleRules.luau'))
            + '\nlocal Rules = ' + wrapped(rules_text) + '\n')


def rules_script(rules_text):
    return head(rules_text) + RULES_BODY


def mydinos_module(path, text=None):
    text = text if text is not None else read(path)
    text = re.sub(r'require\(script\.Parent\.(\w+)\)', r'MOD_\1', text)
    return wrapped(text)


def mydinos_script(rules_text, overrides=None):
    overrides = overrides or {}
    out = head(rules_text)
    for name in ('Config', 'ProgressionConfig', 'EggGenetics', 'EggTraits', 'FusionSelection'):
        rel = 'src/shared/%s.luau' % name
        out += 'local MOD_%s = %s\n' % (name, mydinos_module(rel, overrides.get(rel)))
    out += 'local MOD_WildCatchRules = Rules\n'
    out += 'local MOD_MyDinos = %s\n' % mydinos_module('src/shared/MyDinos.luau', overrides.get('src/shared/MyDinos.luau'))
    return out + MYDINOS_BODY


def e2e_script(rules_text, collection_old=None, collection_new=None):
    import verify_rewards
    s = verify_rewards.script()
    harness = s[:s.index('------------------------------------------------------------------ RewardMath')]
    for needle in ('require(game:GetService("ReplicatedStorage").Shared.WildCatchRules)',
                   'require(ReplicatedStorage.Shared.WildCatchRules)',
                   'require(shared.ReplicatedStorage.Shared.WildCatchRules)'):
        if harness.count(needle) != 1:
            raise AssertionError('the harness copy must carry %s exactly once' % needle)
        harness = harness.replace(needle, 'WildCatchRulesReal')
    # the caught word lives in the identity sidecar: build this Repository with the persistent sidecar on (decided when the module loads)
    if harness.count('\nlocal Repository=') != 1:
        raise AssertionError('the harness must build Repository exactly once')
    harness = harness.replace('\nlocal Repository=', '\nGameConfig.IdentityPersistentEnabled=true\nlocal Repository=')
    if collection_old is not None:
        if harness.count(collection_old) != 1:
            raise AssertionError('mutant target missing in the harness copy: %s' % collection_old)
        harness = harness.replace(collection_old, collection_new)
    return 'WildCatchRulesReal = ' + wrapped(rules_text) + '\n' + harness + E2E


MUTANTS = [
    ('caught word ignored', 'if R.validWord(sizeTag) then return sizeTag :: string end', ''),
    ('BIG trait beats the word', 'if R.validWord(sizeTag) then return sizeTag :: string end', 'if big == true then return "big" end if R.validWord(sizeTag) then return sizeTag :: string end'),
    ('any record counts', 'and typeof(d.origin) == "table" and d.origin.kind == "catch" then', 'then'),
    ('any species counts', 'if typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word', 'if typeof(d) == "table" and d.sizeTag == word'),
    ('any word counts', 'if typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word', 'if typeof(d) == "table" and d.speciesId == speciesId'),
    ('gold copies count', '(d.stage == nil or d.stage == "base")', 'true'),
    ('remote takes any text', 'return word == nil or (typeof(word) == "string" and #word <= 12 and R.validWord(word))', 'return word == nil or typeof(word) == "string"'),
    ('body not capped', 'return math.min(R.MaxBodyScale, m * g)', 'return m * g'),
    ('body ignores the word', 'return math.min(R.MaxBodyScale, m * g)', 'return math.min(R.MaxBodyScale, g)'),
    ('Big word smaller', 'big = 1.2,', 'big = 1.15,'),
    ('T-Rex not biggest', 'R.KingBase = 105', 'R.KingBase = 95'),
    ('card at growth 1 (the BD-1448 bug)', 'return R.tagText(word, R.playerNumber(speciesId, word, 0, cfg, hub))',
     'return R.tagText(word, R.display(R.sizeNumber(R.baseNumber(speciesId, cfg.SpeciesRarities), word, 1)))'),
    ('number ignores small spawn', 'hub.drawnGrowthScale(growthScore, c.SmallSpawnEnabled == true, c.SmallSpawnScale)', 'hub.growthScale(growthScore)'),
    ('number ignores the word', 'return R.display(R.sizeNumber(R.baseNumber(speciesId, c.SpeciesRarities), word, drawn))',
     'return R.display(R.sizeNumber(R.baseNumber(speciesId, c.SpeciesRarities), "normal", drawn))'),
    ('BIG trait beats a caught word on the list', 'return R.playerWord(d.big == true, d.sizeTag)', 'return if d.big == true then "big" else R.playerWord(false, d.sizeTag)'),
]

# BD-1452: the My Dinos card text and the one Size filter (MyDinos / FusionSelection)
MYDINOS_MUTANTS = [
    ('src/shared/MyDinos.luau', 'card skips the shared helper', 'return Wild.startLabel(d.speciesId, d.sizeTag, cfg, hub)',
     'return Wild.tagText(d.sizeTag, Wild.display(Wild.sizeNumber(Wild.baseNumber(d.speciesId, cfg.SpeciesRarities), d.sizeTag, 1)))'),
    ('src/shared/MyDinos.luau', 'the BIG chip is back', 'M.FilterGroups = {"colorId", "patternId", "mutationId", "shiny", "size", "stageId"}',
     'M.FilterGroups = {"colorId", "patternId", "mutationId", "shiny", "big", "size", "stageId"}'),
    ('src/shared/MyDinos.luau', 'Size filters the raw caught tag', 'local FIELD = {stageId = "stage", size = "sizeWord"}', 'local FIELD = {stageId = "stage", size = "sizeTag"}'),
    ('src/shared/MyDinos.luau', 'Size row in alphabet order', 'for _, word in Wild.Words do if table.find(o.sizeWord or {}, word) then table.insert(result.size, word) end end',
     'result.size = o.sizeWord or {}'),
    ('src/shared/FusionSelection.luau', 'BIG trait not Big', 'return if d.big == true then "big" else "normal"', 'return "normal"'),
    ('src/shared/FusionSelection.luau', 'caught word ignored by the filter', 'if type(d.sizeTag) == "string" and d.sizeTag ~= "" then return d.sizeTag end', ''),
]

COLLECTION_MUTANTS = [
    ('word stored with the flag off', 'if (Config :: any).WildCatchEquipSizeEnabled ~= true or not plain or not wild().equipWordShape(sizeTag) then return false, "invalid_size" end',
     'if not plain or not wild().equipWordShape(sizeTag) then return false, "invalid_size" end'),
    ('word with a variant', 'if (Config :: any).WildCatchEquipSizeEnabled ~= true or not plain or not wild().equipWordShape(sizeTag) then return false, "invalid_size" end',
     'if (Config :: any).WildCatchEquipSizeEnabled ~= true or not wild().equipWordShape(sizeTag) then return false, "invalid_size" end'),
    ('word trusted from the client', 'if not identityAvailable(identity) or not wild().ownsCaughtWord(identity.instances, speciesId, sizeTag) then return false, "not_owned" end', ''),
    ('word never stored', 'profileValue.equippedSizeTag = sizeTag --', 'profileValue.equippedSizeTag = nil --'),
    ('word kept by other equips', 'profileValue.equippedSizeTag = sizeTag --', 'profileValue.equippedSizeTag = sizeTag or profileValue.equippedSizeTag --'),
    ('word blocks already equipped', 'and equippedPlain(cached) == plain and equippedSizeTag(cached) == sizeTag and', 'and equippedPlain(cached) == plain and'),
]


def run(runner, full=True):
    errors = []
    src = read(RULES)
    for name, fn, marker in (('rules', rules_script, 'wild equip rules ok'), ('my dinos', mydinos_script, 'wild equip my dinos ok'),
                             ('profile', e2e_script, 'wild equip profile ok')):
        ok, text = luau(runner, fn(src), marker)
        if not ok:
            errors.append('Luau %s: %s' % (name, text[-1500:]))
    if errors or not full:
        return errors
    for name, old, new in MUTANTS:
        if src.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, RULES))
            continue
        bad = src.replace(old, new)
        if all(luau(runner, fn(bad), marker)[0] for fn, marker in ((rules_script, 'wild equip rules ok'), (mydinos_script, 'wild equip my dinos ok'),
                                                                 (e2e_script, 'wild equip profile ok'))):
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    for rel, name, old, new in MYDINOS_MUTANTS:
        text = read(rel)
        if text.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, rel))
            continue
        if luau(runner, mydinos_script(src, {rel: text.replace(old, new)}), 'wild equip my dinos ok')[0]:
            errors.append('mutant "%s" survived: the My Dinos checks do not catch it' % name)
    for name, old, new in COLLECTION_MUTANTS:
        try:
            script = e2e_script(src, old, new)
        except AssertionError as e:
            errors.append('mutant "%s": %s' % (name, e))
            continue
        if luau(runner, script, 'wild equip profile ok')[0]:
            errors.append('mutant "%s" survived: the profile checks do not catch it' % name)
    return errors


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    %s = false,$' % FLAG, config, re.M)) != 1:
        errors.append('Config.%s must ship false exactly once' % FLAG)
    for needle in ('_flag_off("%s",' % FLAG, 'Rule("%s", "set", True,' % FLAG, '("%s", "BD-1448' % FLAG):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    for rel in ('tools/release_playtest.py', 'tests/test_rehearsal.py', 'tests/test_release.py'):
        if '"%s"' % FLAG not in read(rel):
            errors.append(rel + ' is missing ' + FLAG)
    rules = read(RULES)
    for bad in ('Instance.new', 'workspace', 'game:', 'require('):
        if bad in rules:
            errors.append('WildCatchRules must stay pure (found %s)' % bad)
    gate = '(Config :: any).%s == true' % FLAG
    wants = {
        'src/server/Dinosaur.luau': [
            'local WildRules: any = if ' + gate + ' then require(ReplicatedStorage.Shared.WildCatchRules) else nil',
            'if ' + gate + ' then -- BD-1448',
            'character:SetAttribute("SizeTag", WildRules.playerWord(player:GetAttribute("EquippedBig") == true, player:GetAttribute("EquippedSizeTag")))',
            'if ' + gate + ' and WildRules.validWord(word) and not (state.caveHub and state.inHub) then',
            'return WildRules.bodyScale(word, HubScale.drawnGrowthScale(state.score, state.smallSpawn, state.spawnScale))'],
        # BD-1452: the catch step and the tags use the ONE shared number helper (the card uses it through MyDinos.sizeLabel)
        'src/server/WildCatchService.luau': ['Rules.playerNumber(character:GetAttribute("SpeciesId"), Rules.playerWord(character:GetAttribute("BigDinosaur"),\n                    character:GetAttribute("SizeTag")), character:GetAttribute("GrowthScore"), Config, HubScale)'],
        'src/client/WildTagClient.client.luau': ['Rules.playerNumber(character:GetAttribute("SpeciesId"), Rules.playerWord(character:GetAttribute("BigDinosaur"),\n        character:GetAttribute("SizeTag")), character:GetAttribute("GrowthScore"), Config, HubScale)'],
        'src/server/ProfileRepository.luau': [
            'if ' + gate + ' then player:SetAttribute("EquippedSizeTag", equippedSizeTag(profile)) end',
            'if (Config :: any).%s ~= true or profile.equippedSizeTag == nil or not equippedPlain(profile) then return nil end' % FLAG,
            'equippedSizeTag = equippedSizeTag,'],
        COLLECTION: ['profileValue.equippedSizeTag = sizeTag --', 'wild().ownsCaughtWord(profileValue.dinosaurIdentity.instances, speciesId, sizeTag)'],
        'src/server/CollectionService.luau': [
            'equipSpecies.OnServerEvent:Connect(function(player: Player, speciesId, requestToken, variantKey, sizeTag, ...)',
            'if sizeTag ~= nil and ((Config :: any).%s ~= true or typeof(sizeTag) ~= "string" or #sizeTag > 12) then' % FLAG,
            'profileRepository.equipSpecies(player, speciesId, variantKey, inRun, sizeTag, instanceId)',  # BD-1476 adds the caught instance id
            '{speciesId = speciesId, variantKey = variantKey, sizeTag = sizeTag, instanceId = instanceId}',
            'repository.equipSpecies(player, pick.speciesId, pick.variantKey, nil, pick.sizeTag, pick.instanceId)'],
        # BD-1465: a caught Gold / Emerald / Diamond copy (slice 5a) lists no word: only a plain copy is equippable by its word
        'src/server/ProfileFusion.luau': ['sizeTag = if ' + gate + ' and type(d.sizeTag) == "string" and (d.stage == nil or d.stage == "base") then d.sizeTag else nil'],
        'src/shared/PrivateStateCore.luau': ['EquippedSizeTag = "render",'],
        'src/client/DinoIndexScreens.luau': ['sizeTag=player:GetAttribute("EquippedSizeTag")', 'equip:FireServer(speciesId,Http:GenerateGUID(false),variantKey,sizeTag)'],
        'src/client/DinoIndexPanels.luau': ['local HubScale = require(Shared.HubScaleRules)', 'ctx.equip(request.speciesId, request.variantKey, request.sizeTag)', '"EquippedSizeTag"',
            # BD-1452 (QA: no gold ring on the picked card): a Toybox card's stroke is a BORDER stroke (a new UIStroke is Contextual and
            # strokes the empty button text), one painter for build and select
            'stroke = Instance.new("UIStroke") stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border stroke.Parent = button',
            'stroke.Color, stroke.Thickness = if on then C.gold else C.outline, if on then 5 else 3',
            'for key, entry in cards do paintStroke(entry.stroke, key == id) end', 'paintStroke(stroke, d.instanceId == st.selected)'],
    }
    for rel, needles in wants.items():
        text = read(rel)
        for needle in needles:
            if needle not in text:
                errors.append('%s is missing: %s' % (rel, needle))
    panels = read('src/client/DinoIndexPanels.luau')
    if panels.count('MyDinos.sizeLabel(d, Config, HubScale)') != 2:
        errors.append('DinoIndexPanels: the card pill and the detail row both use MyDinos.sizeLabel(d, Config, HubScale) (BD-1452)')
    for rel in ('src/client/DinoIndexPanels.luau', 'src/shared/MyDinos.luau'):  # (WildCatchService / WildTagClient number WILD dinos with it too)
        code = re.sub(r'--[^\n]*', '', read(rel))
        if re.search(r'sizeNumber\(', code):
            errors.append(rel + ': build the size number with WildCatchRules.playerNumber / startLabel, not sizeNumber (BD-1452: no drift)')
    if 'BD-1448' in read('src/client/Bootstrap.client.luau'):
        errors.append('no new code in Bootstrap.client.luau (size ratchet): keep it in modules')
    if CI_LINE not in read('.github/workflows/build-generated-place.yml'):
        errors.append('CI does not run verify_wild_equip.py')
    if CI_LINE not in read('tools/ci_shard_times.json'):
        errors.append('ci_shard_times.json has no entry for verify_wild_equip.py')
    if 'BD-1448' not in read('docs/261-catch-loop.md'):
        errors.append('docs/261 does not record slice 3 (BD-1448)')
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
    print('Wild equip checks passed: the word in play, start numbers (Big Raptor 78), T-Rex biggest at every word, caught-word check, '
          'remote shape, card text, body = word x growth (capped 4.8), My Dinos request / tag / Size filter, profile equip (flag off refused, '
          'word stored and cleared, not-owned refused, next_run writes nothing, rejoin keeps it, old profile no word); %d mutants caught; wiring'
          % (len(MUTANTS) + len(MYDINOS_MUTANTS) + len(COLLECTION_MUTANTS)))


if __name__ == '__main__':
    main()
