"""BD-1476 catch loop slice 5c (docs/261): proof that an equipped caught copy plays its own event mutation's EXISTING perk
(Config.WildCatchMutationPerksEnabled), in the pinned Luau runner, plus wiring.

    python tools/verify_wild_perks.py --runner <luau.exe> [--quick]

1. Rules (src/shared/WildCatchRules.luau, run bare): ownsCaughtInstance is true only for an instance id that names a CAUGHT plain base
   copy of that species with exactly that size word; the remote shape check of the optional instance id.
2. Profile (the real ProfileRepository + ProfileCollection + ProfileEggs in the rewards harness): an Ember Compy catch equipped by its
   instance id sets EquippedEventMutation = "ember" (the hatched Ember row: growth 1.18 / speed 1.04 through today's ProgressionService);
   a plain catch of the same word gives today's value; a forged, foreign (another player's), wrong-word, Gold or fused-away (stale) id
   is refused; an id without the word is refused; any other equip clears the field; a rejoin keeps it; the caught perk wins over the
   species' hatched event-only fallback; flag off = the id is refused and a stored id is ignored; an old profile (no field) = today.
3. Mutants: each broken copy of the rules, the equip transaction or the sync must fail.
4. Wiring: flag off by default, on in the playtest profile (+ rehearsal), the remote gate, no new player attribute, CI runs this check.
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
CI_LINE = 'python tools/verify_wild_perks.py --runner /tmp/luau/luau'
FLAG = 'WildCatchMutationPerksEnabled'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8').replace('\r\n', '\n')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


RULES_BODY = r'''
local W = Rules
local inst = {
    ["u/d:1"] = {speciesId = "compy", stage = "base", sizeTag = "tiny", origin = {kind = "catch", runId = "r", n = 1}, wildTraits = {mutationId = "ember"}},
    ["u/d:2"] = {speciesId = "compy", stage = "base", sizeTag = "tiny", origin = {kind = "hatch", eggId = "e"}},
    ["u/d:3"] = {speciesId = "raptor", stage = "gold", sizeTag = "small", origin = {kind = "catch", runId = "r", n = 2}},
    ["u/d:4"] = {speciesId = "raptor", sizeTag = "small", origin = {kind = "catch", runId = "r", n = 3}},
}
assert(W.ownsCaughtInstance(inst, "compy", "tiny", "u/d:1"), "the caught Tiny Compy")
assert(W.ownsCaughtInstance(inst, "raptor", "small", "u/d:4"), "stage nil = base")
assert(not W.ownsCaughtInstance(inst, "compy", "small", "u/d:1"), "wrong word")
assert(not W.ownsCaughtInstance(inst, "raptor", "tiny", "u/d:1"), "wrong species")
assert(not W.ownsCaughtInstance(inst, "compy", "tiny", "u/d:2"), "a hatched copy is not a catch")
assert(not W.ownsCaughtInstance(inst, "raptor", "small", "u/d:3"), "a Gold copy never counts")
assert(not W.ownsCaughtInstance(inst, "compy", "tiny", "u/d:9") and not W.ownsCaughtInstance(inst, "compy", "tiny", "x/d:1"), "forged / foreign id")
assert(not W.ownsCaughtInstance(nil, "compy", "tiny", "u/d:1") and not W.ownsCaughtInstance(inst, nil, "tiny", "u/d:1")
    and not W.ownsCaughtInstance(inst, "compy", "huge", "u/d:1") and not W.ownsCaughtInstance(inst, "compy", "tiny", 1)
    and not W.ownsCaughtInstance(inst, "compy", nil, "u/d:1"), "junk")
assert(W.equipInstanceShape(nil) and W.equipInstanceShape("u/d:1") and W.equipInstanceShape(string.rep("a", 80)), "nil or a short id")
for _, junk in {"", 5, true, {}, string.rep("a", 81)} do assert(not W.equipInstanceShape(junk), "shape refuses junk") end
print("wild perks rules ok")
'''

E2E = r'''
local function settle(u, id, list) return Repository.commitRunSettlement(u, id, 0, nil, 60, nil, nil, list) end
local P = function(u) return data[key(u)] end
local function inst(u, runId, n)
    for id, d in P(u).dinosaurIdentity.instances do
        if type(d.origin) == "table" and d.origin.runId == runId and d.origin.n == n then return id, d end
    end
    return nil, nil
end
local function rejoin(who) Repository.release(who) return Repository.load(who) end
local function bag(list) return WildCatchRulesReal.settlementList(list, "ManualExit", {genesValid = function() return false end}) end
GameConfig.WildCatchEnabled = true
GameConfig.IdentityPersistentEnabled = true
GameConfig.WildCatchEquipSizeEnabled = true
GameConfig.WildCatchTraitsEnabled = true
local list = {{speciesId = "compy", sizeTag = "tiny", n = 1, mutationId = "ember"}, {speciesId = "compy", sizeTag = "tiny", n = 2},
    {speciesId = "compy", sizeTag = "small", n = 3}, {speciesId = "raptor", sizeTag = "small", n = 4, stage = "gold"},
    {speciesId = "raptor", sizeTag = "small", n = 5}}
local list2 = {{speciesId = "gallimimus", sizeTag = "big", n = 1, mutationId = "charged"}} -- a bag holds 5
-- 0. flag off: an id is refused, nothing is written; a plain word equip gives today's value
GameConfig.WildCatchMutationPerksEnabled = false
local a = user(97001) assert(Repository.load(a))
assert(settle(a, "wp-a", bag(list)))
local emberA = inst(a, "wp-a", 1)
assert(emberA, "the Ember catch has an identity")
local revA = P(a).revision
local okA, whyA = Repository.equipSpecies(a, "compy", "plain", nil, "tiny", emberA)
assert(not okA and whyA == "invalid_instance" and P(a).revision == revA and P(a).equippedWildInstance == nil, "flag off: refused, nothing written: " .. tostring(whyA))
assert(Repository.equipSpecies(a, "compy", "plain", nil, "tiny"))
local today = a.attrs.EquippedEventMutation
assert(today == "", "a plain Tiny Compy word plays no mutation today: " .. tostring(today))
-- flag on
GameConfig.WildCatchMutationPerksEnabled = true
local u = user(97002) assert(Repository.load(u))
assert(P(u).equippedWildInstance == nil, "a fresh / old profile has no field")
local okS, outS, statusS = settle(u, "wp-1", bag(list))
assert(okS and statusS == "committed", "settled: " .. tostring(statusS))
local okS2, _, statusS2 = settle(u, "wp-2", bag(list2))
assert(okS2 and statusS2 == "committed", "settled 2: " .. tostring(statusS2))
local ember, emberRec = inst(u, "wp-1", 1)
local plainTiny = inst(u, "wp-1", 2)
local small = inst(u, "wp-1", 3)
local gold, goldRec = inst(u, "wp-1", 4)
local charged = inst(u, "wp-2", 1)
assert(ember and emberRec.wildTraits and emberRec.wildTraits.mutationId == "ember", "the Ember identity")
assert(plainTiny and small and gold and goldRec.stage == "gold" and charged, "identities")
-- old profile path: the word alone = today
assert(Repository.equipSpecies(u, "compy", "plain", nil, "tiny") and u.attrs.EquippedEventMutation == today, "word only = today")
-- refusals
local function refused(species, word, id, want, label)
    local rev = P(u).revision
    local ok, why = Repository.equipSpecies(u, species, "plain", nil, word, id)
    assert(not ok and why == want and P(u).revision == rev, label .. ": " .. tostring(why))
end
refused("compy", "tiny", "nobody/d:1", "not_owned", "a forged id")
refused("compy", "tiny", (key(a) .. "/d:1"), "not_owned", "a foreign id (another player's key)")
refused("compy", "tiny", emberA, "not_owned", "another player's real Ember copy")
refused("compy", "small", ember, "not_owned", "the Ember copy under the wrong word")
refused("raptor", "small", gold, "not_owned", "a Gold copy")
refused("raptor", "tiny", ember, "not_owned", "the Ember copy under another species")
refused("compy", "tiny", "", "invalid_instance", "an empty id")
refused("compy", "tiny", string.rep("x", 81), "invalid_instance", "a long id")
do
    local rev = P(u).revision
    local ok, why = Repository.equipSpecies(u, "compy", "plain", nil, nil, ember)
    assert(not ok and why == "invalid_instance" and P(u).revision == rev, "an id without its word: " .. tostring(why))
    local okV, whyV = Repository.equipSpecies(u, "compy", nil, nil, nil, ember)
    assert(not okV and whyV == "invalid_instance", "an id with a variant / no plain: " .. tostring(whyV))
end
-- a run-time pick writes nothing
do
    local rev = P(u).revision
    local ok, why = Repository.equipSpecies(u, "compy", "plain", true, "tiny", ember)
    assert(ok and why == "next_run" and P(u).revision == rev and P(u).equippedWildInstance == nil, "next_run writes nothing: " .. tostring(why))
end
-- the Ember copy equips and plays Ember (the hatched Ember row: growth 1.18 / speed 1.04, no new numbers)
local ok, why = Repository.equipSpecies(u, "compy", "plain", nil, "tiny", ember)
assert(ok and why == "equipped", "the Ember catch equips: " .. tostring(why))
assert(P(u).equippedWildInstance == ember and P(u).equippedSizeTag == "tiny" and P(u).equippedPlain == true, "stored: plain + word + id")
assert(u.attrs.EquippedEventMutation == "ember", "EquippedEventMutation = ember: " .. tostring(u.attrs.EquippedEventMutation))
local row = nil
for _, m in ProgressionConfigReal.EventMutations do if m.id == "ember" then row = m end end
assert(row and row.growth == 1.18 and row.speed == 1.04, "the Ember row is the existing hatched perk (x1.18 / x1.04)")
assert(select(2, Repository.equipSpecies(u, "compy", "plain", nil, "tiny", ember)) == "already_equipped", "the same copy again changes nothing")
assert(rejoin(u) and u.attrs.EquippedEventMutation == "ember" and P(u).equippedWildInstance == ember, "a rejoin keeps it")
-- the plain copy of the same word: accepted, no perk (today's value)
assert(Repository.equipSpecies(u, "compy", "plain", nil, "tiny", plainTiny) and u.attrs.EquippedEventMutation == today, "a plain catch: no perk")
-- any other equip clears it
assert(Repository.equipSpecies(u, "compy", "plain", nil, "tiny", ember) and u.attrs.EquippedEventMutation == "ember")
assert(Repository.equipSpecies(u, "compy", "plain", nil, "tiny") and P(u).equippedWildInstance == nil and u.attrs.EquippedEventMutation == today, "the same word without the id clears it")
assert(Repository.equipSpecies(u, "compy", "plain", nil, "tiny", ember) and u.attrs.EquippedEventMutation == "ember")
assert(Repository.equipSpecies(u, "compy", "plain", nil, "small") and P(u).equippedWildInstance == nil and u.attrs.EquippedEventMutation == today, "another word clears it")
assert(Repository.equipSpecies(u, "compy", "plain", nil, "tiny", ember) and u.attrs.EquippedEventMutation == "ember")
assert(Repository.equipSpecies(u, "compy", "plain") and P(u).equippedWildInstance == nil, "a plain equip clears it")
assert(Repository.equipSpecies(u, "compy", "plain", nil, "tiny", ember) and u.attrs.EquippedEventMutation == "ember")
assert(Repository.equipSpecies(u, "raptor") and P(u).equippedWildInstance == nil, "another species clears it")
-- Charged on another species: speed x1.10 row
assert(Repository.equipSpecies(u, "gallimimus", "plain", nil, "big", charged) and u.attrs.EquippedEventMutation == "charged", "a Charged catch plays Charged")
-- the caught perk wins over the species' hatched event-only fallback; without the id the fallback plays as today
Repository.release(u)
P(u).collection.gallimimus.events = P(u).collection.gallimimus.events or {}
P(u).collection.gallimimus.events.frost = 1
assert(Repository.load(u))
assert(u.attrs.EquippedEventMutation == "charged", "the caught copy wins over the hatched fallback: " .. tostring(u.attrs.EquippedEventMutation))
assert(Repository.equipSpecies(u, "gallimimus", "plain", nil, "big") and u.attrs.EquippedEventMutation == "frost", "no id: today's fallback")
-- flag off: a stored id is ignored
assert(Repository.equipSpecies(u, "compy", "plain", nil, "tiny", ember) and u.attrs.EquippedEventMutation == "ember")
GameConfig.WildCatchMutationPerksEnabled = false
local loadedOff = rejoin(u)
assert(loadedOff and u.attrs.EquippedEventMutation == today and P(u).equippedWildInstance == ember, "flag off: the stored id is ignored: "
    .. tostring(loadedOff) .. " " .. tostring(u.attrs.EquippedEventMutation) .. " " .. tostring(P(u).equippedWildInstance))
GameConfig.WildCatchMutationPerksEnabled = true
assert(rejoin(u) and u.attrs.EquippedEventMutation == "ember", "flag back on: it plays again")
-- the stored id is re-checked on every sync: a record that no longer matches the word plays nothing
Repository.release(u)
P(u).dinosaurIdentity.instances[ember].sizeTag = "small"
assert(Repository.load(u) and P(u).equippedSizeTag == "tiny" and u.attrs.EquippedEventMutation == today, "re-checked: a record under another word plays nothing: " .. tostring(u.attrs.EquippedEventMutation))
Repository.release(u)
P(u).dinosaurIdentity.instances[ember].sizeTag = "tiny"
assert(Repository.load(u) and u.attrs.EquippedEventMutation == "ember", "matching again plays again")
-- a stale id (the copy was fused away / let go): the perk leaves with it, and the id is refused
Repository.release(u)
P(u).dinosaurIdentity.instances[ember] = nil
assert(Repository.load(u))
assert(u.attrs.EquippedEventMutation == today, "a fused-away copy takes its perk with it: " .. tostring(u.attrs.EquippedEventMutation))
refused("compy", "tiny", ember, "not_owned", "a stale id")
GameConfig.WildCatchMutationPerksEnabled = false
GameConfig.WildCatchTraitsEnabled = false
GameConfig.WildCatchEquipSizeEnabled = false
GameConfig.IdentityPersistentEnabled = false
GameConfig.WildCatchEnabled = false
print("wild perks profile ok")
'''


def luau(runner, script, marker):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'perks.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and marker in out.stdout, (out.stdout + out.stderr).strip()


def rules_script(rules_text):
    return 'local Rules = ' + wrapped(rules_text) + '\n' + RULES_BODY


def e2e_script(rules_text, old=None, new=None):
    import verify_rewards
    s = verify_rewards.script()
    harness = s[:s.index('------------------------------------------------------------------ RewardMath')]
    for needle in ('require(game:GetService("ReplicatedStorage").Shared.WildCatchRules)',
                   'require(ReplicatedStorage.Shared.WildCatchRules)',
                   'require(shared.ReplicatedStorage.Shared.WildCatchRules)'):
        if harness.count(needle) != 1:
            raise AssertionError('the harness copy must carry %s exactly once' % needle)
        harness = harness.replace(needle, 'WildCatchRulesReal')
    if harness.count('\nlocal Repository=') != 1:
        raise AssertionError('the harness must build Repository exactly once')
    harness = harness.replace('\nlocal Repository=', '\nGameConfig.IdentityPersistentEnabled=true\nlocal Repository=')
    if old is not None:
        if harness.count(old) != 1:
            raise AssertionError('mutant target missing in the harness copy: %s' % old)
        harness = harness.replace(old, new)
    progression = 'ProgressionConfigReal = ' + wrapped(read('src/shared/ProgressionConfig.luau')) + '\n'
    return 'WildCatchRulesReal = ' + wrapped(rules_text) + '\n' + progression + harness + E2E


RULES_MUTANTS = [
    ('any record counts', 'return typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word and (d.stage == "base" or d.stage == nil)\n        and typeof(d.origin) == "table" and d.origin.kind == "catch"',
     'return typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word and (d.stage == "base" or d.stage == nil)'),
    ('gold copies count', 'return typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word and (d.stage == "base" or d.stage == nil)',
     'return typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word'),
    ('any word counts', 'return typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word and', 'return typeof(d) == "table" and d.speciesId == speciesId and'),
    ('any species counts', 'return typeof(d) == "table" and d.speciesId == speciesId and d.sizeTag == word and', 'return typeof(d) == "table" and d.sizeTag == word and'),
    ('remote takes any id', 'return instanceId == nil or (typeof(instanceId) == "string" and #instanceId >= 1 and #instanceId <= 80)', 'return true'),
]

E2E_MUTANTS = [
    ('id with the flag off', 'if wildInstance ~= nil and ((Config :: any).WildCatchMutationPerksEnabled ~= true or not wild().equipInstanceShape(wildInstance)) then',
     'if wildInstance ~= nil and (not wild().equipInstanceShape(wildInstance)) then'),
    ('id trusted from the client', 'if not wild().ownsCaughtInstance(cached.dinosaurIdentity.instances, speciesId, sizeTag, wildInstance) then return false, "not_owned" end', ''),
    ('id without its word', 'if sizeTag == nil then return false, "invalid_instance" end', ''),
    ('id never stored', 'profileValue.equippedWildInstance = wildInstance --', 'profileValue.equippedWildInstance = nil --'),
    ('id kept by other equips', 'profileValue.equippedWildInstance = wildInstance --', 'profileValue.equippedWildInstance = wildInstance or profileValue.equippedWildInstance --'),
    ('id blocks already equipped', 'equippedSizeTag(cached) == sizeTag and cached.equippedWildInstance == wildInstance then', 'equippedSizeTag(cached) == sizeTag then'),
    ('perk with the flag off', 'if (Config :: any).WildCatchMutationPerksEnabled ~= true or type(profile.equippedWildInstance) ~= "string" then return nil end',
     'if type(profile.equippedWildInstance) ~= "string" then return nil end'),
    ('perk not re-checked', 'if not wildRules().ownsCaughtInstance(instances, profile.equippedSpeciesId, word, profile.equippedWildInstance) then return nil end',
     'if instances[profile.equippedWildInstance] == nil then return nil end'),
    ('perk never played', '(equippedWildMutation(profile) or ProgressionRules.eventMutation(collection[equippedId]))', '(ProgressionRules.eventMutation(collection[equippedId]))'),
    ('fallback beats the caught perk', '(equippedWildMutation(profile) or ProgressionRules.eventMutation(collection[equippedId]))',
     '(ProgressionRules.eventMutation(collection[equippedId]) or equippedWildMutation(profile))'),
]


def run(runner, full=True):
    errors = []
    src = read(RULES)
    for name, fn, marker in (('rules', rules_script, 'wild perks rules ok'), ('profile', e2e_script, 'wild perks profile ok')):
        ok, text = luau(runner, fn(src), marker)
        if not ok:
            errors.append('Luau %s: %s' % (name, text[-2000:]))
    if errors or not full:
        return errors
    for name, old, new in RULES_MUTANTS:
        if src.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, RULES))
            continue
        bad = src.replace(old, new)
        if luau(runner, rules_script(bad), 'wild perks rules ok')[0] and luau(runner, e2e_script(bad), 'wild perks profile ok')[0]:
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    for name, old, new in E2E_MUTANTS:
        try:
            script = e2e_script(src, old, new)
        except AssertionError as e:
            errors.append('mutant "%s": %s' % (name, e))
            continue
        if luau(runner, script, 'wild perks profile ok')[0]:
            errors.append('mutant "%s" survived: the profile checks do not catch it' % name)
    return errors


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    %s = false,$' % FLAG, config, re.M)) != 1:
        errors.append('Config.%s must ship false exactly once' % FLAG)
    for needle in ('_flag_off("%s",' % FLAG, 'Rule("%s", "set", True,' % FLAG, '("%s", "BD-1476' % FLAG):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    for rel in ('tools/release_playtest.py', 'tests/test_rehearsal.py', 'tests/test_release.py'):
        if '"%s"' % FLAG not in read(rel):
            errors.append(rel + ' is missing ' + FLAG)
    service = read('src/server/CollectionService.luau')
    for needle in ('local perksOn = (Config :: any).%s == true' % FLAG, 'if extra > (if perksOn then 1 else 0) then return end',
                   'or sizeTag == nil or variantKey ~= "plain") then', 'player:SetAttribute("LastEquipStatus", "invalid_instance")',
                   'profileRepository.equipSpecies(player, speciesId, variantKey, inRun, sizeTag, instanceId)',
                   'repository.equipSpecies(player, pick.speciesId, pick.variantKey, nil, pick.sizeTag, pick.instanceId)'):
        if needle not in service:
            errors.append('CollectionService.luau is missing: ' + needle)
    # the remote shape check runs before any profile read
    a, b = service.find('if extra > (if perksOn then 1 else 0) then return end'), service.find('profileRepository.equipSpecies(')
    if a < 0 or b < 0 or a > b:
        errors.append('CollectionService: the instance id shape check must run before the repository call')
    # no new player attribute: the perk rides the existing EquippedEventMutation (verify_private_state classifies every attribute)
    repo = read('src/server/ProfileRepository.luau')
    for needle in ('local function equippedWildMutation(profile: any): any',
                   'else (equippedWildMutation(profile) or ProgressionRules.eventMutation(collection[equippedId]))',
                   'player:SetAttribute("EquippedEventMutation",if eventMutation then eventMutation.id else "")'):
        if needle not in repo:
            errors.append('ProfileRepository.luau is missing: ' + needle)
    if 'EquippedEventMutation = "render",' not in read('src/shared/PrivateStateCore.luau'):
        errors.append('PrivateStateCore: EquippedEventMutation stays classified')
    if 'BD-1476' in read('src/client/Bootstrap.client.luau'):
        errors.append('no new code in Bootstrap.client.luau')
    if CI_LINE not in read('.github/workflows/build-generated-place.yml'):
        errors.append('CI does not run verify_wild_perks.py')
    if CI_LINE not in read('tools/ci_shard_times.json'):
        errors.append('ci_shard_times.json has no entry for verify_wild_perks.py')
    if 'Built (BD-1476)' not in read('docs/261-catch-loop.md'):
        errors.append('docs/261 does not record the slice 5c build (BD-1476)')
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
    print('Wild perks checks passed: caught-instance check, remote shape, profile equip (Ember plays ember, Charged plays charged, plain catch '
          'today, forged / foreign / wrong-word / Gold / stale / no-word ids refused, next_run writes nothing, other equips clear it, rejoin '
          'keeps it, caught perk beats the hatched fallback, flag off refused and ignored, old profile today); %d mutants caught; wiring'
          % (len(RULES_MUTANTS) + len(E2E_MUTANTS)))


if __name__ == '__main__':
    main()
