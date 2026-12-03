"""BD-1346 part 1 (docs/253 s3): proof of the desert oasis drink rules (src/shared/BiomeRules.luau Oasis*) in the pinned Luau runner, plus wiring.

    python tools/verify_oasis_drink.py --runner <luau.exe>

1. The real module, run bare (with the real BiomeRotation):
   - the numbers are the owner's (2026-12-03): +15 %, 30 s, 60 s rest; all in the rules table;
   - a dino inside the water (rim margin, near the surface) in the desert starts the boost; outside, high above, or in another biome it does not;
   - the speed multiplier is exactly 1.15 while it runs and exactly 1 otherwise;
   - the boost ends after 30 s, then 60 s of rest where walking in again does nothing, then it works again;
   - standing in the water never restarts a running boost; leaving the desert ends it and the rest still follows; a death ends it too;
   - NaN positions never count as in the water;
   - the title line is "Desert! Drink at the oasis to run fast." once the flag is on, the water line before.
2. Mutants: each broken copy must fail the same checks (proves the checks bite).
3. Wiring: Config ships the flag false once, the playtest profile turns it on, OasisService is flag gated, never writes WalkSpeed, polls four
   times a second and starts from Bootstrap; ProgressionService multiplies the attribute into the existing speed path; the client cue is flag gated.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/BiomeRules.luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


BODY = r'''
local R = Rules
local O = R.Oasis
assert(O.boost == .15 and O.seconds == 30 and O.rest == 60, "owner numbers: +15 %, 30 s, 60 s rest")
assert(R.OasisBiome == "desert", "the desert only")
-- the oasis: centre (0,0), half sizes 20 x 15, surface y = -1
local function wet(x, y, z) return R.inOasis(0, 0, 20, 15, -1, x, y, z) end
assert(wet(0, -1, 0) and wet(10, 0, 5) and wet(-19, 0, 0), "inside the water")
assert(wet(20.5, 0, 0), "wading at the rim counts (edge margin)")
assert(not wet(25, 0, 0) and not wet(0, 0, 17) and not wet(15, 0, 12), "outside the water")
assert(not wet(0, 20, 0), "high above the surface (a ledge or a jump) does not drink")
assert(not wet(0/0, 0, 0) and not wet(0, 0/0, 0) and not wet(0, 0, 0/0), "NaN never counts")
assert(not R.inOasis(0, 0, 0, 15, -1, 0, 0, 0) and not R.inOasis(0, 0, 0/0, 15, -1, 0, 0, 0), "an empty oasis never counts")
-- nearOasis (lead Studio pass: the drink follows the terrain water beside the disc): wet AND within reach
assert(R.Oasis.reach >= 48 and R.Oasis.reach < 70, "reach covers the lagoon (rx 48) but not the sea beach (about 70 studs out)")
assert(R.nearOasis(0, 0, 30, 0, true) and R.nearOasis(0, 0, -20, 40, true), "in the lagoon water counts")
assert(not R.nearOasis(0, 0, 70, 0, true), "the sea beach does not count")
assert(not R.nearOasis(0, 0, 0, 0, false), "dry sand at the disc centre never counts")
assert(not R.nearOasis(0, 0, R.Oasis.reach + 1, 0, true), "far water (the sea) does not count")
assert(not R.nearOasis(0/0, 0, 0, 0, true) and not R.nearOasis(0, 0, 0/0, 0, true), "NaN never counts")
-- start, run, end, rest, again
local s = R.oasisNew()
assert(R.oasisSpeedX(s, 0) == 1 and not R.oasisBoosting(s, 0), "nothing before the first drink")
assert(R.oasisStep(s, "desert", false, 100) == nil and R.oasisStep(s, "meadow", true, 100) == nil, "not in the water or not the desert: nothing")
assert(R.oasisStep(s, "jungle", true, 100) == nil and R.oasisStep(s, "tundra", true, 100) == nil and R.oasisStep(s, "volcano", true, 100) == nil, "only the desert")
assert(R.oasisStep(s, "desert", true, 100) == "start", "walking into the oasis starts the boost")
assert(R.oasisBoosting(s, 100) and math.abs(R.oasisSpeedX(s, 100) - 1.15) < 1e-9, "+15 % while it runs")
assert(R.oasisStep(s, "desert", true, 110) == nil and s.boostUntil == 130, "standing in the water does not restart or extend it")
assert(math.abs(R.oasisSpeedX(s, 129.9) - 1.15) < 1e-9, "still boosting just before 30 s")
assert(R.oasisStep(s, "desert", true, 130) == "end" and R.oasisSpeedX(s, 130) == 1, "the boost ends after 30 s, speed back to exactly 1")
assert(R.oasisStep(s, "desert", true, 131) == nil and R.oasisStep(s, "desert", true, 189.9) == nil, "60 s rest: nothing")
assert(R.oasisSpeedX(s, 150) == 1, "no boost in the rest")
assert(R.oasisStep(s, "desert", true, 190) == "start", "works again after the rest")
-- the biome changes mid boost
local b = R.oasisNew()
assert(R.oasisStep(b, "desert", true, 0) == "start")
assert(R.oasisStep(b, "tundra", true, 10) == "end" and R.oasisSpeedX(b, 10) == 1, "leaving the desert ends the boost at once")
assert(R.oasisStep(b, "desert", true, 20) == nil and R.oasisStep(b, "desert", true, 69.9) == nil and R.oasisStep(b, "desert", true, 70) == "start", "and the full rest follows")
-- a death
local d = R.oasisNew()
assert(R.oasisStep(d, "desert", true, 5) == "start")
R.oasisCancel(d, 8)
assert(not R.oasisBoosting(d, 8) and R.oasisSpeedX(d, 8) == 1, "a death ends the boost")
assert(R.oasisStep(d, "desert", true, 20) == nil and R.oasisStep(d, "desert", true, 68) == "start", "the rest keeps counting after a death")
local e = R.oasisNew()
R.oasisCancel(e, 50)
assert(R.oasisStep(e, "desert", true, 51) == "start", "cancel with no boost running starts no rest")
-- per player states are independent
local p1, p2 = R.oasisNew(), R.oasisNew()
assert(R.oasisStep(p1, "desert", true, 1) == "start" and R.oasisStep(p2, "desert", false, 1) == nil and R.oasisSpeedX(p2, 1) == 1, "independent players")
-- title line
local ON = {WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeIdentityEnabled = true}
assert(R.titleLine("desert", ON) == "Desert! The lake is a small oasis.", "the water line before the drink exists")
local LIVE = table.clone(ON)
LIVE.BiomeOasisDrinkEnabled = true
assert(R.titleLine("desert", LIVE) == "Desert! Drink at the oasis to run fast.", "the drink line once the flag is on")
assert(R.ruleLive("desert", LIVE) and not R.ruleLive("desert", ON), "rule live only with its flag")
local words = 0
for _ in string.gmatch(R.OasisCue.title .. " " .. R.OasisCue.body, "%S+") do words += 1 end
assert(words <= 4 and not string.find(R.OasisCue.title .. R.OasisCue.body, "%d"), "the cue is short kid text without numbers")
print("oasis drink ok")
'''

# (name, old, new): each must make the Luau checks fail.
MUTANTS = [
    ('boost not 15 percent', 'boost = .15,', 'boost = .30,'),
    ('boost 60 s', 'seconds = 30,', 'seconds = 60,'),
    ('no rest', 'rest = 60,', 'rest = 0,'),
    ('not only the desert', 'if biome == BiomeRules.OasisBiome and inWater', 'if inWater'),
    ('ignores the rest', 'and inWater and now >= s.restUntil then', 'and inWater then'),
    ('restarts while running', 'if s.boostUntil > 0 then\n        if biome', 'if false then\n        if biome'),
    ('keeps running after the biome changes', 'if biome ~= BiomeRules.OasisBiome then\n            s.boostUntil', 'if false then\n            s.boostUntil'),
    ('no rim margin kept but any height', 'and y - waterY <= BiomeRules.Oasis.height', ''),
    ('speed stuck after the end', 'return if BiomeRules.oasisBoosting(s, now) then 1 + BiomeRules.Oasis.boost else 1', 'return 1 + BiomeRules.Oasis.boost'),
    ('death keeps the boost', 'if s.boostUntil > 0 then\n        s.boostUntil, s.restUntil = 0, now', 'if false then\n        s.boostUntil, s.restUntil = 0, now'),
]


def luau(runner, rules_text):
    rot = read('src/shared/BiomeRotation.luau')
    rules_text = rules_text.replace('require(script.Parent.BiomeRotation)', 'Biome')
    script = 'local Biome = ' + wrapped(rot) + '\nlocal Rules = ' + wrapped(rules_text) + '\n' + BODY
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'oasis.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'oasis drink ok' in out.stdout, (out.stdout + out.stderr).strip()


def run(runner):
    errors = []
    src = read(RULES)
    ok, text = luau(runner, src)
    if not ok:
        return ['Luau: ' + text[-1500:]]
    for name, old, new in MUTANTS:
        if src.count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, RULES))
            continue
        ok, _ = luau(runner, src.replace(old, new))
        if ok:
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    return errors


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    BiomeOasisDrinkEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.BiomeOasisDrinkEnabled must ship false exactly once')
    for needle in ('_flag_off("BiomeOasisDrinkEnabled",', 'Rule("BiomeOasisDrinkEnabled", "set", True,', '("BiomeOasisDrinkEnabled", "BD-1346'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"BiomeOasisDrinkEnabled"' not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing BiomeOasisDrinkEnabled')
    rules = read(RULES)
    if 'Instance.new' in rules or 'workspace' in rules or 'game:' in rules:
        errors.append('BiomeRules must stay pure data and functions (no Instances, no workspace)')
    service = read('src/server/OasisService.luau')
    for needle in ('if not Rules.ruleLive(Rules.OasisBiome, Config) then return end', 'local STEP = .25', 'task.wait(STEP)',
                   'Rules.nearOasis(', 'wetAt(c, p)', 'Enum.Material.Water', 'local size = mats.Size', 'for i = 1, size.X do', 'Rules.oasisStep(s, biome, inWater, now)', 'c:SetAttribute("OasisSpeedX", Rules.oasisSpeedX(s, now))',
                   'c:SetAttribute("OasisSpeedX", nil)', 'Rules.oasisCancel(s, now)', 'PlayerRemoving',
                   'c:GetAttribute("RunState") == "Active"', 'h.Health > 0'):
        if needle not in service:
            errors.append('OasisService is missing ' + needle)
    code = '\n'.join(line.split('--', 1)[0] for line in service.splitlines())
    for banned in ('WalkSpeed', 'JumpPower', 'CanCollide', 'Anchored', 'PivotTo', 'Position =', 'CFrame =', 'Food', 'food'):
        if banned in code:
            errors.append('OasisService must not touch %s (speed goes through ProgressionService; nothing moves or is lost)' % banned)
    if 'OasisService' not in read('src/server/Bootstrap.server.luau'):
        errors.append('Bootstrap does not start OasisService')
    prog = read('src/server/ProgressionService.luau')
    for needle in ('local oasisX=c:GetAttribute("OasisSpeedX")', 'oasisX>=1 and oasisX<=1.5',
                   'h.WalkSpeed=GameConfig.WalkSpeed*classX*boostWalk*(if c:GetAttribute("RunState")=="Active" then speed*oasisX else 1)'):
        if needle not in prog:
            errors.append('ProgressionService is missing ' + needle)
    cue = read('src/client/OasisCue.client.luau')
    for needle in ('if (Config :: any).BiomeOasisDrinkEnabled ~= true then return end', 'Toasts.notify(Rules.OasisCue.title',
                   'GetAttributeChangedSignal("OasisBoost")'):
        if needle not in cue:
            errors.append('OasisCue is missing ' + needle)
    return errors


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    errors = static_checks() + run(args.runner)
    for e in errors:
        print('FAIL:', e)
    if errors:
        sys.exit(1)
    print('Oasis drink checks passed: +15 %% for 30 s then a 60 s rest, desert only, water test, biome change and death end it, '
          'stacks through the existing speed path, flag gating, %d mutants caught, wiring' % len(MUTANTS))


if __name__ == '__main__':
    main()
