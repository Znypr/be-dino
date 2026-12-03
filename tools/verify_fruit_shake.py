"""BD-1345 (docs/253 Jungle, rank 3): proof of the jungle fruit shake rules (src/shared/FruitShakeRules.luau + BiomeRules.FruitShake) in the pinned Luau runner, plus wiring.

    python tools/verify_fruit_shake.py --runner <luau.exe>

1. The real modules, run bare (with the real BiomeRotation and BiomeRules):
   - the numbers: 3 fruits, 30 s rest, all in the data table; only big canopy trees (m, l) shake, never the small satellites or other families;
   - the bump test: at the trunk yes, far or far above no, NaN never; a bigger dino reaches a little further;
   - a bump starts only in the jungle, only at the trunk, only when that tree is not resting, never on a hidden tree (BD-1321 kitHidden);
     the rest is exactly 30 s per tree and trees are independent;
   - the food budget: the pick returns only fruit (then berries), nearest first, never egg, amber or special food, never more than 3 and never
     more than the zone has; moving them keeps the number of foods and the total food points of the zone exactly (repeated shakes too);
   - the drop ring spots; the title line says "Bump big trees for fruit." only once the flag is on, the flag needs the rotation and the identity base.
2. Mutants: each broken copy must fail the same checks (proves the checks bite).
3. Wiring: Config ships the flag false once, the playtest profile turns it on, FruitShakeService is flag gated, polls four times a second, takes the
   fruits through FoodService.shakeDown, uses no Touched; FoodService.shakeDown only MOVES food (no new pickup, no table insert) and sends moved
   food home; the client script is flag gated, honours Reduce Motion, adds no parts; Bootstrap starts the service.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/BiomeRules.luau'
SHAKE = 'src/shared/FruitShakeRules.luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


BODY = r'''
local R, S = Rules, Shake
local F = R.FruitShake
assert(F.fruits == 3 and F.rest == 30 and F.biome == "jungle", "numbers: 3 fruits, 30 s rest, the jungle")
assert(F.radius > 0 and F.drop > 0 and F.zone > F.drop and F.back > F.rest and F.height > 0, "sane distances and times")
-- which trees shake
assert(S.isShakeTree("world_tree_canopy_m") and S.isShakeTree("world_tree_canopy_l"), "big canopy trees shake")
assert(not S.isShakeTree("world_tree_canopy_s"), "the small satellites do not")
assert(not S.isShakeTree("world_tree_conifer_l") and not S.isShakeTree("world_tree_cycad_m") and not S.isShakeTree("world_tree_dead_m") and not S.isShakeTree("rock_big"), "other families never shake")
assert(not S.isShakeTree("world_tree_canopy_m_extra") and not S.isShakeTree(""), "exact ids only")
-- the bump test: foot at (10, 5, 20)
local function hit(x, y, z, scale) return S.inBump(10, 5, 20, x, y, z, scale or 1) end
assert(hit(10, 5, 20) and hit(12, 5, 21) and hit(10 + F.radius, 5, 20), "at the trunk")
assert(not hit(10 + F.radius + 3, 5, 20) and not hit(40, 5, 20) and not hit(10, 5, 60), "away from the trunk")
assert(not hit(10, 5 + F.height + 5, 20) and not hit(10, 5 - F.height - 5, 20), "far above or below (a ledge, a jump) is no bump")
assert(not hit(10 + F.radius + 1.2, 5, 20, 1) and hit(10 + F.radius + 1.2, 5, 20, 4), "a bigger dino reaches a little further")
assert(not hit(0/0, 5, 20) and not hit(10, 0/0, 20) and not hit(10, 5, 0/0) and not S.inBump(0/0, 5, 20, 10, 5, 20, 1) and not S.inBump(10, 5, 20, 0/0, 5, 20, 1), "NaN never counts")
assert(hit(10, 5, 20, 0/0) and hit(10, 5, 20, -3), "a broken scale falls back to 1")
assert(not hit(math.huge, 5, 20), "infinity never counts")
-- one tree: start, rest, again
local t = S.newTree()
assert(S.bump(t, "jungle", false, false, 100) == false, "not at the trunk: nothing")
for _, b in {"meadow", "desert", "tundra", "volcano", ""} do assert(S.bump(t, b, true, false, 100) == false, "only the jungle: " .. b) end
assert(S.bump(t, "jungle", true, true, 100) == false, "a hidden tree never shakes")
assert(t.restUntil == 0, "no bump = no rest")
assert(S.bump(t, "jungle", true, false, 100) == true and t.restUntil == 130, "a bump shakes and starts 30 s of rest")
assert(S.bump(t, "jungle", true, false, 100.5) == false and S.bump(t, "jungle", true, false, 129.9) == false, "resting: nothing")
assert(t.restUntil == 130, "bumping a resting tree does not extend the rest")
assert(S.bump(t, "jungle", true, false, 130) == true and t.restUntil == 160, "shakes again after the rest")
local a, b = S.newTree(), S.newTree()
assert(S.bump(a, "jungle", true, false, 5) == true and S.bump(b, "jungle", true, false, 6) == true, "trees rest on their own")
-- the pick: only fruit then berries, nearest first, at most 3, never more than exist
local function cand(kind, d, ref) return {kind = kind, d = d, ref = ref or (kind .. d)} end
local zone = {cand("berry", 1), cand("fruit", 30), cand("egg", 2), cand("fruit", 5), cand("amber", 3), cand("golden_drumstick", 4),
    cand("berry", 9), cand("fruit", 12), cand("fruit", 8), cand("berry", 2)}
local p = S.pick(zone, F.fruits)
assert(#p == 3, "three drop")
assert(p[1].kind == "fruit" and p[2].kind == "fruit" and p[3].kind == "fruit", "fruit first")
assert(p[1].d == 5 and p[2].d == 8 and p[3].d == 12, "nearest first")
local p2 = S.pick({cand("fruit", 7), cand("berry", 3), cand("berry", 1), cand("egg", 0)}, 3)
assert(#p2 == 3 and p2[1].kind == "fruit" and p2[2].d == 1 and p2[3].d == 3, "berries fill up after the fruit")
local p3 = S.pick({cand("egg", 1), cand("amber", 2), cand("golden_drumstick", 3)}, 3)
assert(#p3 == 0, "egg, amber and special food never drop")
assert(#S.pick({}, 3) == 0 and #S.pick({cand("fruit", 1)}, 3) == 1, "never more than the zone has")
assert(#S.pick(zone, 0) == 0 and #S.pick(zone, -2) == 0, "no negative drops")
assert(#S.pick({cand("fruit", 0/0), cand("fruit", 2)}, 3) == 1, "a NaN distance is skipped")
local seen = {}
for _, c in S.pick(zone, 10) do assert(not seen[c.ref], "no pickup twice") seen[c.ref] = true end
-- the food budget of a zone: a fake zone of 40 foods; every shake only moves, so the count and the points never change
local points = {berry = 1, fruit = 4, egg = 15, amber = 50}
local kinds = {"berry", "berry", "berry", "fruit", "egg", "berry", "fruit", "amber"}
local foods, total = {}, 0
for i = 1, 40 do
    local k = kinds[(i % #kinds) + 1]
    foods[i] = {kind = k, d = (i * 7) % 41, x = i, z = 0}
    total += points[k]
end
local before = #foods
for round = 1, 25 do
    local cs = {}
    for i, f in foods do table.insert(cs, {kind = f.kind, d = (f.d + round) % 43, ref = i}) end
    for _, c in S.pick(cs, F.fruits) do
        local spot = S.ringSpots(0, 0, 3, F.drop, round)[1]
        foods[c.ref].x, foods[c.ref].z = spot.x, spot.z -- moved, not added or removed
    end
    local sum = 0
    for _, f in foods do sum += points[f.kind] end
    assert(#foods == before and sum == total, "the zone's food count and points never change (round " .. round .. ")")
end
-- the ring
local ring = S.ringSpots(100, 50, 3, 5.5, 0.3)
assert(#ring == 3, "three spots")
for _, s in ring do assert(math.abs(math.sqrt((s.x - 100) ^ 2 + (s.z - 50) ^ 2) - 5.5) < 1e-6, "on the ring") end
assert(math.abs(ring[1].x - ring[2].x) > .1 or math.abs(ring[1].z - ring[2].z) > .1, "spread out")
assert(#S.ringSpots(0, 0, 0, 5, 0) == 0, "no spots for no fruit")
-- title line and flag
local ON = {WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeIdentityEnabled = true}
assert(R.titleLine("jungle", ON) == "Jungle! Warm rain and a full lake.", "the water line before the shake exists")
local LIVE = table.clone(ON)
LIVE.BiomeFruitShakeEnabled = true
assert(R.titleLine("jungle", LIVE) == "Jungle! Bump big trees for fruit.", "the shake line once the flag is on")
assert(R.ruleLive("jungle", LIVE) and not R.ruleLive("jungle", ON), "rule live only with its flag")
local noRot = table.clone(LIVE)
noRot.BiomeRotationEnabled = false
local noId = table.clone(LIVE)
noId.BiomeIdentityEnabled = false
assert(not R.ruleLive("jungle", noRot) and not R.ruleLive("jungle", noId), "the flag needs the rotation and the identity base")
assert(R.paceOk(R.Rules.jungle.foodShift) and R.Rules.jungle.foodShift == 0, "the jungle adds no food")
print("fruit shake ok")
'''

# (name, file, old, new): each must make the Luau checks fail.
MUTANTS = [
    ('three fruits become five', RULES, 'fruits = 3,', 'fruits = 5,'),
    ('rest 10 s', RULES, 'rest = 30,', 'rest = 10,'),
    ('small trees shake too', RULES, 'sizes = {m = true, l = true}', 'sizes = {s = true, m = true, l = true}'),
    ('eggs may drop', RULES, 'kinds = {"fruit", "berry"}', 'kinds = {"fruit", "berry", "egg"}'),
    ('not only the jungle', SHAKE, 'if biome ~= BiomeRules.FruitShake.biome or not near', 'if not near'),
    ('hidden trees shake', SHAKE, 'or not near or hidden or now < tree.restUntil', 'or not near or now < tree.restUntil'),
    ('no rest check', SHAKE, 'or hidden or now < tree.restUntil then', 'or hidden then'),
    ('rest never starts', SHAKE, 'tree.restUntil = now + BiomeRules.FruitShake.rest', 'tree.restUntil = tree.restUntil'),
    ('bump extends the rest', SHAKE, 'if biome ~= BiomeRules.FruitShake.biome or not near or hidden or now < tree.restUntil then return false end',
     'if biome ~= BiomeRules.FruitShake.biome or not near or hidden then tree.restUntil = now + BiomeRules.FruitShake.rest return false end'),
    ('no height limit', SHAKE, 'and math.abs(y - ty) <= F.height + s', ''),
    ('pick ignores the count', SHAKE, 'for i = 1, math.min(math.max(0, math.floor(count)), #pool) do', 'for i = 1, #pool do'),
    ('pick takes any kind', SHAKE, 'if rank[c.kind] ~= nil and finite(c.d) then', 'if finite(c.d) then rank[c.kind] = rank[c.kind] or 9'),
    ('farthest first', SHAKE, 'return a.d < b.d', 'return a.d > b.d'),
    ('berries before fruit', SHAKE, 'return rank[a.kind] < rank[b.kind]', 'return rank[a.kind] > rank[b.kind]'),
    ('pick adds food', SHAKE, 'for i = 1, math.min(math.max(0, math.floor(count)), #pool) do out[i] = pool[i] end',
     'for i = 1, math.max(0, math.floor(count)) do out[i] = pool[i] or {kind = "fruit", d = 0, ref = "new" .. i} end'),
    ('spots off the ring', SHAKE, 'z = z + math.sin(a) * radius', 'z = z + math.sin(a) * radius * 2'),
    ('rule live without flag', RULES, 'BiomeRules.enabled(config) and config[r.flag] == true', 'BiomeRules.enabled(config)'),
]


def luau(runner, files):
    rot = read('src/shared/BiomeRotation.luau')
    rules_text = files[RULES].replace('require(script.Parent.BiomeRotation)', 'Biome')
    shake_text = files[SHAKE].replace('require(script.Parent.BiomeRules)', 'Rules')
    script = ('local Biome = ' + wrapped(rot) + '\nlocal Rules = ' + wrapped(rules_text) + '\nlocal Shake = ' + wrapped(shake_text) + '\n' + BODY)
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'fruitshake.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'fruit shake ok' in out.stdout, (out.stdout + out.stderr).strip()


def run(runner):
    errors = []
    files = {RULES: read(RULES), SHAKE: read(SHAKE)}
    ok, text = luau(runner, files)
    if not ok:
        return ['Luau: ' + text[-1500:]]
    for name, rel, old, new in MUTANTS:
        if files[rel].count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, rel))
            continue
        mutated = dict(files)
        mutated[rel] = files[rel].replace(old, new)
        ok, _ = luau(runner, mutated)
        if ok:
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    return errors


def code_of(text):
    return '\n'.join(line.split('--', 1)[0] for line in text.splitlines())


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    BiomeFruitShakeEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.BiomeFruitShakeEnabled must ship false exactly once')
    for needle in ('_flag_off("BiomeFruitShakeEnabled",', 'Rule("BiomeFruitShakeEnabled", "set", True,', '("BiomeFruitShakeEnabled", "BD-1345'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"BiomeFruitShakeEnabled"' not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing BiomeFruitShakeEnabled')
    for rel in (RULES, SHAKE):
        text = code_of(read(rel))
        if 'Instance.new' in text or 'workspace' in text or 'game:' in text:
            errors.append('%s must stay pure data and functions (no Instances, no workspace)' % rel)
    service = read('src/server/FruitShakeService.luau')
    for needle in ('if not Rules.ruleLive(Rules.FruitShake.biome, Config) then return end', 'local STEP = .25', 'task.wait(STEP)',
                   'if biome ~= F.biome then continue end', 'Shake.inBump(', 'Shake.bump(e.state, F.biome, near, hidden, now)',
                   'Veg.kitHidden(F.biome, e.id, e.roll, "tree")', 'FoodService.shakeDown(e.x, e.z, F.fruits, F.zone, F.drop, F.back)',
                   'remote:FireAllClients(', 'PointGrid.query(grid', 'c:GetAttribute("RunState") == "Active"', 'h.Health > 0',
                   'm:GetAttribute("KitLayer") == "tree"', 'Shake.isShakeTree(m.Name)'):
        if needle not in service:
            errors.append('FruitShakeService is missing ' + needle)
    scode = code_of(service)
    for banned in ('.Touched', 'GetDescendants', 'WalkSpeed', 'Humanoid.Health =', 'AddGrowth', 'addGrowth', 'CatchScore', 'Instance.new("Part")'):
        if banned in scode:
            errors.append('FruitShakeService must not use %s (a cheap proximity pass; no growth or economy writes)' % banned)
    if 'FruitShakeService' not in read('src/server/Bootstrap.server.luau'):
        errors.append('Bootstrap does not start FruitShakeService')
    food = read('src/server/FoodService.luau')
    start = food.find('shakeFn = function(')
    end = food.find('Players.PlayerRemoving:Connect(function(player) previous[player]', start)
    if start < 0 or end < 0:
        errors.append('FoodService.shakeDown body not found')
    else:
        body = code_of(food[start:end])
        for needle in ('FruitShakeRules.pick(cands, count)', 'groundAt(', 'PointGrid.query(grid, x, z, zone', 'if food.hidden or food.owner ~= nil or shaken[food] then return end',
                       'shaken[food] = {home'):
            if needle not in body:
                errors.append('FoodService.shakeDown is missing ' + needle)
        for banned in ('Instance.new', 'makePickup', 'table.insert(foods', 'foods[', 'Clone(', ':Destroy', 'SetAttribute("FoodCount"'):
            if banned in body:
                errors.append('FoodService.shakeDown must only MOVE food (found %s): fruits are moved from the zone, never added or removed' % banned)
    if 'if food.hidden or now >= info.returnAt then' not in food or 'setAt(food, info.home)' not in food:
        errors.append('FoodService does not send dropped fruit home when eaten or after the wait')
    client = read('src/client/FruitShake.client.luau')
    for needle in ('if (Config :: any).BiomeFruitShakeEnabled ~= true then return end', 'ReducedMotionEnabled ~= true', 'ReduceMotion', 'tree:PivotTo(base)',
                   'remote.OnClientEvent:Connect', 'Shake.isShakeTree(m.Name)'):
        if needle not in client:
            errors.append('FruitShake.client is missing ' + needle)
    gate = client.find('if (Config :: any).BiomeFruitShakeEnabled ~= true then return end')
    if gate < 0 or gate > client.find('local active'):
        errors.append('the flag gate must come before any state is created')
    ccode = code_of(client)
    for banned in ('Instance.new', ':Clone()', 'CanCollide', 'CanQuery', 'CanTouch', 'Anchored', 'Sound', 'FireServer'):
        if banned in ccode:
            errors.append('FruitShake.client must not use %s (a look only: no parts, no collision, no sound, nothing sent back)' % banned)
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
    print('Fruit shake checks passed: 3 fruits per bump, 30 s tree rest, jungle only, hidden trees never, food moved not added '
          '(count and points of the zone unchanged), flag gating, %d mutants caught, wiring' % len(MUTANTS))


if __name__ == '__main__':
    main()
