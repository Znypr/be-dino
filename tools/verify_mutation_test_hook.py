"""BD-1510: proof that the Studio-only QA mutation test hook (src/server/MutationTestHook.luau + MutationTestRules.luau, docs/270 s8)
can never act live and never saves anything.

    python tools/verify_mutation_test_hook.py --runner <luau.exe> [--quick]

1. Static: the hook's start() returns first unless RunService:IsStudio() AND Config.ArtTestHarnessEnabled (Rules.allowed); look() and
   wild() return nil until then; the switch ships false and is pinned off in every release profile (COMMON_RULES); the hook and its
   rules never name a profile, a DataStore, PrivateState or a player attribute write; the wild catch keeps the REAL rolled traits
   (saveTraits); the callers (Bootstrap, ProgressionService, Dinosaur, WildCatchService, ResourceVisuals) are wired; CI runs this check.
2. Luau (pinned runner): the real rules (allowed truth table, junk attributes ignored, layer() adds and never clears genes / shiny /
   stage / mutation, key) and the real hook module with stub services: look() / wild() stay nil with Studio off, with the switch off,
   or both, even with every attribute set, and work with both on; no signal is connected while gated.
3. Mutants: gate removed, IsStudio ignored, switch ignored, writes the profile (two ways), clears genes / shiny, wild catch saves the
   forced look. Each broken copy must fail.
"""
import argparse
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HOOK = 'src/server/MutationTestHook.luau'
RULES = 'src/server/MutationTestRules.luau'
WILD = 'src/server/WildCatchService.luau'
PROG = 'src/server/ProgressionService.luau'
DINO = 'src/server/Dinosaur.luau'
BOOT = 'src/server/Bootstrap.server.luau'
CLIENT = 'src/client/ResourceVisuals.client.luau'
CONFIG = 'src/shared/Config.luau'
PROFILES = 'tools/release_profiles.py'
CI_FILE = '.github/workflows/build-generated-place.yml'
SHARDS = 'tools/ci_shard_times.json'
FILES = [HOOK, RULES, WILD, PROG, DINO, BOOT, CLIENT, CONFIG, PROFILES, CI_FILE, SHARDS]
CI_LINE = 'python tools/verify_mutation_test_hook.py --runner /tmp/luau/luau'
GATE = 'if not Rules.allowed(RunService:IsStudio(), Config) then return end'
# Anything that could reach a save: the hook and its rules must name none of these.
FORBIDDEN = ['DataStore', 'ProfileRepository', 'PrivateState', 'profile', 'Profile', 'SetAsync', 'UpdateAsync', 'player:SetAttribute',
             'RemoteEvent', 'RemoteFunction', 'OnServerEvent']


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8').replace('\r\n', '\n')


def code_only(text):
    """The Luau text without comments (a comment may say 'profile')."""
    return '\n'.join(line.split('--', 1)[0] for line in text.split('\n'))


def static_checks(t):
    errors = []
    hook, rules = t[HOOK], t[RULES]
    start = hook.find('function Hook.start(')
    body = hook[start:]
    first = next((ln.strip() for ln in body.split('\n')[1:] if ln.strip()), '')
    if start < 0 or first != GATE:
        errors.append('Hook.start must begin with: ' + GATE)
    if hook.count('active = true') != 1 or hook.find('active = true') < hook.find(GATE):
        errors.append('the hook may turn active only once, after the gate')
    for fn in ('function Hook.look()', 'function Hook.wild()'):
        i = hook.find(fn)
        if i < 0 or 'if not active then return nil end' not in hook[i:i + 200]:
            errors.append(fn + ' must return nil while the hook is not active')
    if 'R.Switch = "ArtTestHarnessEnabled"' not in rules:
        errors.append('the switch must be ArtTestHarnessEnabled')
    if 'return isStudio == true and type(config) == "table" and config[R.Switch] == true' not in rules:
        errors.append('Rules.allowed must need Studio AND the switch')
    if len(re.findall(r'^    ArtTestHarnessEnabled = false,$', t[CONFIG], re.M)) != 1:
        errors.append('Config.ArtTestHarnessEnabled must ship false exactly once')
    profiles = t[PROFILES]
    common = profiles[profiles.find('COMMON_RULES = ['):]
    common = common[:common.find(']\n')]
    if '_flag_off("ArtTestHarnessEnabled"' not in common:
        errors.append('release_profiles.py COMMON_RULES must pin ArtTestHarnessEnabled off')
    for rel in (HOOK, RULES):
        code = code_only(t[rel])
        for word in FORBIDDEN:
            if word in code:
                errors.append('%s must never touch a save: found %r' % (rel, word))
    wild = t[WILD]
    if 'kept.stage, kept.shiny, kept.mutationId, kept.genes = w.saveTraits.stage, w.saveTraits.shiny, w.saveTraits.mutationId, w.saveTraits.genes' not in wild:
        errors.append('a wild catch must keep the real rolled traits (w.saveTraits), never the forced look')
    a, b = wild.find('saveTraits = traits\n'), wild.find('local forced = require(script.Parent.MutationTestHook).wild()')
    if a < 0 or b < 0 or a > b or 'traits = require(script.Parent.MutationTestRules).layer(traits, forced)' not in wild:
        errors.append('WildCatchService must keep saveTraits before layering the forced look')
    if 'saveTraits = saveTraits}' not in wild:
        errors.append('the wild record must carry saveTraits')
    wiring = [
        (BOOT, 'require(script.Parent.MutationTestHook).start(Dinosaur)'),
        (PROG, 'local TestHook = require(script.Parent.MutationTestHook)'),
        (PROG, 'if testLook and testLook.mutationId then testLook.mutationId elseif mutation then mutation.id else ""'),
        (PROG, '(testLook~=nil and testLook.shiny==true) or player:GetAttribute("EquippedShiny")==true'),
        (DINO, 'if testLook and testLook.stage then mutation = testLook.stage end'),
        (CLIENT, 'character:GetAttributeChangedSignal("BeDinoTestLookSeq"):Connect(function()'),
        (CI_FILE, CI_LINE),
    ]
    for rel, needle in wiring:
        if needle not in t[rel]:
            errors.append('%s is missing: %s' % (rel, needle))
    # the multipliers keep the real mutation: the forced look must not reach Rules.multipliers
    if 'Rules.multipliers(p,player:GetAttribute("EquippedSpeciesId") or "compy",current,os.time(),mutation)' not in t[PROG]:
        errors.append('ProgressionService multipliers must keep the real mutation (look only)')
    try:
        if CI_LINE not in json.loads(t[SHARDS]):
            errors.append('ci_shard_times.json has no entry for this check')
    except ValueError:
        errors.append('ci_shard_times.json is not JSON')
    return errors


LUAU = r'''
local RULES_SRC = function() @@RULES@@ end
local Rules = RULES_SRC()
local IDS = {"dewdrop", "charged", "frost", "ember"}
-- 1. rules
assert(Rules.allowed(true, {ArtTestHarnessEnabled = true}) == true, "studio + switch")
assert(Rules.allowed(false, {ArtTestHarnessEnabled = true}) == false, "live server")
assert(Rules.allowed(true, {ArtTestHarnessEnabled = false}) == false, "switch off")
assert(Rules.allowed(true, {}) == false and Rules.allowed(true, nil) == false and Rules.allowed("true", {ArtTestHarnessEnabled = true}) == false, "junk")
assert(Rules.allowed(true, {ArtTestHarnessEnabled = "true"}) == false, "a string is not the switch")
local function getter(t) return function(n) return t[n] end end
assert(Rules.read(getter({}), "look", IDS) == nil, "nothing set = real look")
assert(Rules.read(getter({BeDinoTest_Mutation = "nope", BeDinoTest_Stage = "silver", BeDinoTest_Shiny = "yes"}), "look", IDS) == nil, "junk ignored")
local o = Rules.read(getter({BeDinoTest_Mutation = "ember", BeDinoTest_Stage = "gold", BeDinoTest_Shiny = true}), "look", IDS)
assert(o and o.mutationId == "ember" and o.stage == "gold" and o.shiny == true, "look read")
assert(Rules.read(getter({BeDinoTest_Mutation = "ember"}), "wild", IDS) == nil, "look attributes never drive wild spawns")
local w = Rules.read(getter({BeDinoTest_WildMutation = "frost", BeDinoTest_WildShiny = true}), "wild", IDS)
assert(w and w.mutationId == "frost" and w.shiny == true and w.stage == nil, "wild read")
assert(Rules.read(getter({BeDinoTest_Mutation = "ember"}), "other", IDS) == nil, "unknown kind")
-- layer: adds, never clears (OWNER 2026-12-13 mutations stack)
local genes = {primaryColorId = "blue", patternId = "03_dots"}
local real = {stage = "emerald", shiny = true, mutationId = "dewdrop", genes = genes}
local l = Rules.layer(real, {mutationId = "ember"})
assert(l.genes == genes and l.shiny == true and l.stage == "emerald" and l.mutationId == "ember", "mutation layered on top")
assert(real.mutationId == "dewdrop", "the real traits are never changed")
local l2 = Rules.layer(real, {stage = "gold"})
assert(l2.shiny == true and l2.mutationId == "dewdrop" and l2.genes == genes and l2.stage == "gold", "stage only")
local l3 = Rules.layer({genes = genes}, {shiny = true})
assert(l3.shiny == true and l3.genes == genes and l3.stage == nil and l3.mutationId == nil, "shiny only")
local l4 = Rules.layer(real, {})
for k, v in real do assert(l4[k] == v, "empty override keeps " .. k) end
local l5 = Rules.layer(nil, {mutationId = "frost"})
assert(l5.mutationId == "frost", "no traits")
assert(Rules.key(nil) == "" and Rules.key({mutationId = "ember", shiny = true}) == "ember||shiny", "key")
-- 2. the real hook module, stub services
local function load(isStudio, flag)
    local attrs = {BeDinoTest_Mutation = "ember", BeDinoTest_Stage = "gold", BeDinoTest_Shiny = true,
        BeDinoTest_WildMutation = "frost", BeDinoTest_WildStage = "diamond", BeDinoTest_WildShiny = true}
    local connected = 0
    local sig = {Connect = function() connected += 1 return {} end}
    local workspace = {GetAttribute = function(_, n) return attrs[n] end, GetAttributeChangedSignal = function() return sig end}
    local Players = {GetPlayers = function() return {} end, PlayerAdded = sig}
    local RunService = {IsStudio = function() return isStudio end}
    local RS = {Shared = {Config = "C", ProgressionConfig = "PC"}}
    local game = {GetService = function(_, n) if n == "Players" then return Players elseif n == "RunService" then return RunService elseif n == "ReplicatedStorage" then return RS end error("service " .. n) end}
    local Config = {ArtTestHarnessEnabled = flag}
    local PC = {EventMutations = {{id = "ember"}, {id = "frost"}}}
    local script = {Parent = {MutationTestRules = "R"}}
    local function require(x) if x == "C" then return Config elseif x == "PC" then return PC elseif x == "R" then return RULES_SRC() end error("require " .. tostring(x)) end
    local warn = function() end
    local task = {spawn = function() end, delay = function() end}
    local Hook = (function() @@HOOK@@ end)()
    assert(Hook.look() == nil and Hook.wild() == nil, "nil before start")
    Hook.start({refreshForPlayer = function() end})
    return Hook, connected
end
for _, case in {{false, true}, {true, false}, {false, false}, {true, nil}} do
    local Hook, connected = load(case[1], case[2])
    assert(Hook.look() == nil and Hook.wild() == nil, "gated: studio=" .. tostring(case[1]) .. " switch=" .. tostring(case[2]))
    assert(connected == 0, "gated: no signal connected")
end
local Hook, connected = load(true, true)
local look, wild = Hook.look(), Hook.wild()
assert(look and look.mutationId == "ember" and look.stage == "gold" and look.shiny == true, "studio + switch: look")
assert(wild and wild.mutationId == "frost" and wild.stage == "diamond" and wild.shiny == true, "studio + switch: wild")
assert(connected > 0, "studio + switch: listens")
print("mutation test hook ok")
'''


def luau_script(t):
    return LUAU.replace('@@RULES@@', t[RULES]).replace('@@HOOK@@', t[HOOK])


def luau(runner, script):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'hook.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'mutation test hook ok' in out.stdout, (out.stdout + out.stderr).strip()


def check(t, runner):
    errors = static_checks(t)
    ok, text = luau(runner, luau_script(t))
    if not ok:
        errors.append('Luau: ' + text[-1200:])
    return errors


MUTANTS = [
    ('gate removed', HOOK, GATE, ''),
    ('IsStudio ignored', HOOK, 'Rules.allowed(RunService:IsStudio(), Config)', 'Rules.allowed(true, Config)'),
    ('switch ignored', RULES, ' and config[R.Switch] == true', ''),
    ('look() ungated', HOOK, 'function Hook.look(): {[string]: any}?\n    if not active then return nil end', 'function Hook.look(): {[string]: any}?'),
    ('writes the profile (player attribute)', HOOK, '        pcall(dinosaur.refreshForPlayer',
     '        player:SetAttribute("EquippedEventMutation", look and look.mutationId)\n        pcall(dinosaur.refreshForPlayer'),
    ('writes the profile (repository)', HOOK, 'local Hook = {}', 'local Hook = {}\nlocal Repo = require(script.Parent.ProfileRepository)'),
    ('clears genes', RULES, '    if type(override) ~= "table" then return out end', '    out.genes = nil\n    if type(override) ~= "table" then return out end'),
    ('clears shiny', RULES, '    if override.shiny == true then out.shiny = true end', '    out.shiny = override.shiny == true'),
    ('clears stage', RULES, '    if override.stage ~= nil then out.stage = override.stage end', '    out.stage = override.stage'),
    ('wild catch saves the forced look', WILD, 'w.saveTraits.stage, w.saveTraits.shiny, w.saveTraits.mutationId, w.saveTraits.genes',
     'w.traits.stage, w.traits.shiny, w.traits.mutationId, w.traits.genes'),
    ('switch shipped on', CONFIG, '    ArtTestHarnessEnabled = false,', '    ArtTestHarnessEnabled = true,'),
]


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--runner', required=True)
    ap.add_argument('--quick', action='store_true', help='skip the mutants')
    args = ap.parse_args()
    texts = {rel: read(rel) for rel in FILES}
    errors = check(texts, args.runner)
    killed = 0
    if not errors and not args.quick:
        for name, rel, old, new in MUTANTS:
            if old not in texts[rel]:
                errors.append('mutant %r: anchor not found in %s' % (name, rel))
                continue
            broken = dict(texts)
            broken[rel] = texts[rel].replace(old, new, 1)
            if check(broken, args.runner):
                killed += 1
            else:
                errors.append('mutant %r survived' % name)
    for e in errors:
        print('FAIL:', e)
    if errors:
        sys.exit(1)
    print('Mutation test hook checks passed: gate (Studio AND ArtTestHarnessEnabled, pinned off in every profile), no save path '
          '(%d forbidden words), wild catch keeps the real traits, wiring of 5 files + CI; Luau rules + hook gated in 4 off cases and '
          'live in Studio + switch; %d/%d mutants killed.' % (len(FORBIDDEN), killed, 0 if args.quick else len(MUTANTS)))


if __name__ == '__main__':
    main()
