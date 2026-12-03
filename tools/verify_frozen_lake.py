"""BD-1343 frozen tundra lake: proof of the ice rules (src/shared/FrozenLakeRules.luau) in the pinned Luau runner, plus wiring.

    python tools/verify_frozen_lake.py --runner <luau.exe>

1. The real modules, run bare (with the real BiomeRotation and BiomeRules):
   - the flag needs the rotation, the identity base AND BiomeFrozenLakeEnabled; off = disabled;
   - the floor is solid exactly when the lagoon water material is Ice (tundra, and only after the middle of the storm into it); never in the other biomes;
     it follows the water material across every biome change for two loops (no gap where the water is ice but the floor is not, and the reverse);
   - the slab is flush with the disc top (no lip), as wide as the disc plus the margin on every side (its rim is buried in the shore);
   - a root in the water under the top inside the footprint is "under" (lifted), a root standing on the ice, outside the footprint, or fallen out of
     the world is not; the lift lands above the top; NaN never counts;
   - the ice is slidy (friction below a normal floor) and a calm player's grip wins the friction mix against it (normal grip), Calm motion or
     the Reduce Motion attribute switches it on; numbers stay in sane ranges.
2. Mutants: each broken copy of the module must fail the same checks.
3. Wiring: Config ships BiomeFrozenLakeEnabled = false once, the playtest profile turns it on and the default pins it off, the service returns before
   touching anything when the flag is off, makes at most one part, keeps it invisible, switches only CanCollide (never destroys), lifts swimmers before
   it collides and resets the movement guard, reads calm from the settings, restores the character's own physics, and Bootstrap starts it.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/FrozenLakeRules.luau'
SERVICE = 'src/server/FrozenLakeService.luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


BODY = r'''
local R, B = Rules, Biome
local I = Ice.Ice
local ON = {WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeIdentityEnabled = true, BiomeFrozenLakeEnabled = true}
assert(Ice.enabled(ON), "on with all four flags")
for _, k in {"WorldV3Enabled", "BiomeRotationEnabled", "BiomeIdentityEnabled", "BiomeFrozenLakeEnabled"} do
    local c = table.clone(ON)
    c[k] = false
    assert(not Ice.enabled(c), "needs " .. k)
end
assert(not Ice.enabled(nil), "nil config")
assert(R.Rules.tundra.flag == "BiomeFrozenLakeEnabled" and R.Rules.tundra.row == "BD-1343", "the tundra rule names this flag and row")
-- numbers
assert(I.thickness >= 3 and I.thickness <= 12, "slab thick enough not to be tunnelled, thin enough to be cheap")
assert(I.margin >= 1 and I.margin <= 4, "margin buries the rim in the shore without a wall")
assert(I.friction > 0 and I.friction < .2, "the ice is slidy but not frictionless-zero (keeps a stop)")
assert(I.calmFriction >= .5 and I.calmFriction <= 1, "calm grip is a normal floor")
assert(I.calmWeight > I.frictionWeight and I.frictionWeight >= 10, "calm parts out-weigh the slab; the slab out-weighs a default part (weight about 1)")
assert(I.liftAbove >= 3 and I.maxDepth >= 10 and I.tickSeconds > 0 and I.tickSeconds <= 1, "lift, depth and tick")
-- the grip mix: ice alone is slidy against a default part, calm wins
local slidy = Ice.mix(I.friction, I.frictionWeight, .3, 1)
assert(slidy < .1, "a normal dino on the ice has a slidy grip (" .. slidy .. ")")
local g = Ice.grip(false)
assert(g.friction == I.friction and g.weight == I.frictionWeight, "grip(false) = the slab")
local cg = Ice.grip(true)
local calmMix = Ice.mix(I.friction, I.frictionWeight, cg.friction, cg.weight)
assert(calmMix > .5, "a calm dino on the ice has a normal grip (" .. calmMix .. ")")
-- calm detection
assert(Ice.calm({calm = true}, nil) == true and Ice.calm({calm = false}, nil) == false, "calm setting")
assert(Ice.calm({calm = false}, true) == true, "Reduce Motion attribute counts")
assert(Ice.calm(nil, nil) == false and Ice.calm("x", nil) == false and Ice.calm({}, nil) == false, "junk = not calm")
-- solid follows the water material, in every biome and across every change
for _, id in B.Order do
    assert(Ice.solid(id, id, 0) == (R.Water[id].material == "Ice"), id .. ": solid only where the water is ice")
end
assert(Ice.solid("tundra", "tundra", .5) == true, "tundra solid")
assert(Ice.solid("meadow", "meadow", .5) == false and Ice.solid("volcano", "volcano", 0) == false, "other biomes never solid")
assert(Ice.solid("meadow", "tundra", .4) == false and Ice.solid("meadow", "tundra", .5) == true, "ice arrives at the middle of the storm")
assert(Ice.solid("tundra", "meadow", .4) == true and Ice.solid("tundra", "meadow", .5) == false, "ice leaves at the middle of the storm")
assert(Ice.solid("meadow", "tundra", 0/0) == true, "NaN lands on the target")
local len, n = B.Seconds, #B.Order
local t0 = 1700000000 - (1700000000 % len)
local sawSolid, sawOpen = false, false
for cycle = 0, 2 * n - 1 do
    local c = t0 + cycle * len
    for k = 0, 400 do
        local t = c - B.BlendHalf - .5 + k * (2 * B.BlendHalf + 1) / 400
        local from, to, s = B.mix(t)
        assert(Ice.solidAt(t) == (R.waterBlend(from, to, s).material == "Ice"), "floor and water material agree at " .. t)
    end
    local far = c + 200
    assert(Ice.solidAt(far) == (B.state(far).id == "tundra"), "far from a change the floor is there exactly in the tundra")
    if Ice.solidAt(far) then sawSolid = true else sawOpen = true end
end
assert(sawSolid and sawOpen, "both states occur in two loops")
-- the slab
local disc = {x = 100, y = -.6, z = 50, thick = .3, sy = 72, sz = 96}
local s = Ice.slab(disc)
assert(math.abs(s.top - (-.6 + .15)) < 1e-9, "slab top is flush with the disc top")
assert(math.abs(s.bottom - (s.top - I.thickness)) < 1e-9 and math.abs(s.y - (s.top - I.thickness / 2)) < 1e-9 and s.height == I.thickness, "slab body")
assert(s.dy == 72 + I.margin * 2 and s.dz == 96 + I.margin * 2, "slab wider than the disc on every side")
assert(s.x == 100 and s.z == 50, "slab centred on the disc")
-- under / lift
local top = s.top
assert(Ice.under(s, 100, top - 3, 50) == true, "a swimmer in the middle is under")
assert(Ice.under(s, 100 + 35.9, top - 1, 50) == true, "a swimmer near the rim (Size.Y runs along X) is under")
assert(Ice.under(s, 100 + 45, top - 1, 50) == false, "outside the footprint along X is not")
assert(Ice.under(s, 100, top - 1, 50 + 47) == true, "the long axis is Z")
assert(Ice.under(s, 100, top - 1, 50 + 52) == false, "outside the footprint along Z is not")
assert(Ice.under(s, 100, top + .2, 50) == false and Ice.under(s, 100, top + 3, 50) == false, "a root on or above the ice is never lifted")
assert(Ice.under(s, 100, top - I.maxDepth - 1, 50) == false, "fallen out of the world is FallRecovery's job")
assert(Ice.under(s, 0/0, top - 2, 50) == false and Ice.under(s, 100, 0/0, 50) == false, "NaN never counts")
assert(Ice.liftTo(s) == top + I.liftAbove and Ice.liftTo(s) > top + 2, "the lift lands clearly above the top")
print("frozen lake ok")
'''

# (name, old, new): each must make the Luau checks fail.
MUTANTS = [
    ('flag ignores the identity base', 'BiomeRules.ruleLive("tundra", config)', 'config.BiomeFrozenLakeEnabled == true'),
    ('slab sunk below the disc', 'local top = disc.y + disc.thick / 2', 'local top = disc.y - 1'),
    ('slab with no margin', 'dy = disc.sy + I.margin * 2, dz = disc.sz + I.margin * 2', 'dy = disc.sy, dz = disc.sz'),
    ('ice that does not slide', 'friction = .04,', 'friction = .6,'),
    ('calm weight too weak', 'calmWeight = 500', 'calmWeight = 50'),
    ('calm ignores Reduce Motion', 'if reduceAttribute == true then return true end', ''),
    ('floor in every biome', 'return w.material == "Ice"', 'return true'),
    ('floor never leaves', 'return w.material == "Ice"', 'return w.material == "Ice" or s < 2'),
    ('x and z swapped', 'local hx, hz = slab.dy / 2, slab.dz / 2', 'local hx, hz = slab.dz / 2, slab.dy / 2'),
    ('lifts what stands on the ice', 'if py >= slab.top or', 'if py >= slab.top + 5 or'),
    ('lifts the fallen', 'or py < slab.top - I.maxDepth then', 'then'),
    ('lift too small', 'return slab.top + FrozenLakeRules.Ice.liftAbove', 'return slab.top'),
]


def luau(runner, rules_text):
    def mod(rel):
        return read(rel)
    rot = mod('src/shared/BiomeRotation.luau')
    br = mod('src/shared/BiomeRules.luau').replace('require(script.Parent.BiomeRotation)', 'Biome')
    ice = rules_text.replace('require(script.Parent.BiomeRotation)', 'Biome').replace('require(script.Parent.BiomeRules)', 'Rules')
    script = ('local Biome = ' + wrapped(rot) + '\nlocal Rules = ' + wrapped(br) + '\nlocal Ice = ' + wrapped(ice) + '\n' + BODY)
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'frozen.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'frozen lake ok' in out.stdout, (out.stdout + out.stderr).strip()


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
    if len(re.findall(r'^    BiomeFrozenLakeEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.BiomeFrozenLakeEnabled must ship false exactly once')
    for needle in ('_flag_off("BiomeFrozenLakeEnabled",', 'Rule("BiomeFrozenLakeEnabled", "set", True,', '("BiomeFrozenLakeEnabled", "BD-1343'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"BiomeFrozenLakeEnabled"' not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing BiomeFrozenLakeEnabled')
    rules = read(RULES)
    if 'Instance.new' in rules or 'workspace' in rules or 'game:' in rules:
        errors.append('FrozenLakeRules must stay pure data and functions (no Instances, no workspace)')
    svc = read(SERVICE)
    for needle in ('if not Ice.enabled(Config) then return end', 'Ice.solidAt(now)', 'Ice.slab(', 'Ice.under(g,', 'resetGuard(player)',
                   'Ice.liftTo(g)', 'FallRecovery.teleport(player, character,','Ice.calm(settings, player:GetAttribute("ReduceMotion"))', 'PrivateState.get(player, "SettingsJson")',
                   'part.CustomPhysicalProperties = nil', 'Biome.clock(workspace:GetServerTimeNow(), workspace:GetAttribute("BiomeTestOffset"), RunService:IsStudio())'):
        if needle not in svc:
            errors.append('FrozenLakeService is missing ' + needle)
    gate = svc.find('if not Ice.enabled(Config) then return end')
    if gate < 0 or gate > svc.find('task.spawn'):
        errors.append('the flag gate must come before anything is created or started')
    if svc.count('Instance.new') != 1:
        errors.append('FrozenLakeService may create exactly one part (the slab); found %d Instance.new' % svc.count('Instance.new'))
    if ':Destroy()' in svc or ':Clone()' in svc:
        errors.append('FrozenLakeService must not destroy or clone anything (the slab stays, only CanCollide switches)')
    if 'p.Transparency, p.CastShadow = 1, false' not in svc:
        errors.append('the slab must be invisible (Transparency 1, no shadow)')
    # the lift comes before the slab collides
    lift, collide = svc.find('resetGuard(player)'), svc.find('s.CanCollide, s.CanQuery = true, true')
    if lift < 0 or collide < 0 or lift > collide:
        errors.append('swimmers must be lifted before the slab collides')
    boot = read('src/server/Bootstrap.server.luau')
    if 'require(script.Parent.FrozenLakeService).start(MovementGuard.reset)' not in boot:
        errors.append('Bootstrap must start FrozenLakeService with MovementGuard.reset')
    # no other system is touched: BiomeService / BiomeRules stay as they are for the water; the food, shop and economy files never mention the lake
    for banned in ('Food', 'food', 'Crystal', 'Robux', 'DataStore', 'ProfileRepository'):
        if banned in svc:
            errors.append('FrozenLakeService must not touch %s (collision and friction only)' % banned)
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
    print('Frozen lake checks passed: floor solid exactly while the water is ice, flush slab with margin, swimmers lifted, slidy ice and calm grip, '
          'flag gating, %d mutants caught, wiring' % len(MUTANTS))


if __name__ == '__main__':
    main()
