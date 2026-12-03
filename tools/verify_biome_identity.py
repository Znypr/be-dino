"""BD-1342 (docs/253 base slice): proof of the biome identity rules (src/shared/BiomeRules.luau) in the pinned Luau runner, plus its wiring.

    python tools/verify_biome_identity.py --runner <luau.exe>

1. The real module, run bare (with the real BiomeRotation):
   - every biome of the rotation has a water rule, a play-rule entry and a short kid title line;
   - the water rule is the one docs/253 describes: meadow as built, jungle about 1 stud higher, desert a small oasis (lower, smaller disc),
     tundra Ice, volcano a warmer hot spring; colours inside the soft-colour rule (0..245), materials from the allowed list;
   - the water glides across every biome change (no jump in level, size or colour) and is one biome far from a change;
   - egg pace (docs/119, docs/253 s2): every foodShift is 0 in this slice and inside FoodPace (-5 % .. +10 %);
   - the flag needs BiomeRotation (WorldV3 + BiomeRotationEnabled) AND BiomeIdentityEnabled;
   - a rule's hint shows only once its own slice flag is on; until then the base (water) line;
   - every title line is short kid text: at most 8 words, no digits, no "x" multipliers.
2. Mutants: each broken copy of the module must fail the same checks (proves the checks bite).
3. Wiring: Config ships BiomeIdentityEnabled = false once, the playtest profile turns it on, Arena tags the lagoon, BiomeService writes the
   water only behind the flag and never makes the disc collide or touches food, WeatherVisuals gates the line, WeatherTitle uses ToyboxKit.stroke.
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
local R, B = Rules, Biome
local ON = {WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeIdentityEnabled = true}
assert(R.enabled(ON), "on with all three flags")
assert(not R.enabled({WorldV3Enabled = true, BiomeRotationEnabled = true}), "needs BiomeIdentityEnabled")
assert(not R.enabled({BiomeIdentityEnabled = true}), "needs the rotation")
assert(not R.enabled({WorldV3Enabled = true, BiomeIdentityEnabled = true}), "needs BiomeRotationEnabled")
assert(not R.enabled(nil), "nil config")
for _, id in B.Order do
    local w, r = R.Water[id], R.Rules[id]
    assert(w and r and R.Short[id], id .. ": water, rule and short name")
    assert(R.Materials[w.material], id .. ": material " .. tostring(w.material) .. " is allowed")
    assert(#w.color == 3, id .. " colour")
    for _, v in w.color do assert(v >= 0 and v <= 245, id .. ": water colour inside the soft-colour rule") end
    assert(w.transparency >= 0 and w.transparency <= .6, id .. ": water stays visible")
    assert(w.scale >= .4 and w.scale <= 1.2 and math.abs(w.rise) <= 1.5, id .. ": the disc stays near the basin")
    assert(r.foodShift == 0, id .. ": no food added or moved in the base slice (docs/119 egg pace)")
    assert(R.paceOk(r.foodShift), id .. ": food shift inside the egg-pace band")
    for _, line in {r.base, r.hint, R.titleLine(id, ON)} do
        local words = 0
        for _ in string.gmatch(line, "%S+") do words += 1 end
        assert(words >= 2 and words <= 8, id .. ": title line is short (" .. line .. ")")
        assert(not string.find(line, "%d") and not string.find(line, "%f[%w]x%d"), id .. ": no numbers in kid text (" .. line .. ")")
    end
    assert(string.sub(R.titleLine(id, ON), 1, #R.Short[id] + 2) == R.Short[id] .. "! ", id .. ": the title line starts with the biome")
end
assert(R.paceOk(-.05) and R.paceOk(.1) and not R.paceOk(-.06) and not R.paceOk(.11) and not R.paceOk(0/0), "egg-pace band -5 % .. +10 %")
-- the water rule per biome (docs/253 s3)
local M, J, D, T, V = R.Water.meadow, R.Water.jungle, R.Water.desert, R.Water.tundra, R.Water.volcano
assert(M.rise == 0 and M.scale == 1 and M.material == "Glass", "meadow = the lagoon as built")
assert(J.rise >= .8 and J.rise <= 1.2 and J.scale == 1, "jungle: the lagoon about 1 stud higher")
assert(D.rise < 0 and D.scale <= .7, "desert: a small oasis (lower, smaller disc)")
assert(T.material == "Ice", "tundra: the lagoon frozen")
assert(V.material == "Glass" and V.color[1] > M.color[1], "volcano: a warm hot spring (warmer tint)")
-- terrain water (sea + the visible lagoon surface): meadow keeps IslandTerrain's built water, every biome has its own, soft colours
assert(M.sea[1] == 64 and M.sea[2] == 182 and M.sea[3] == 214 and M.seaClear == .35, "meadow sea = IslandTerrain's built water (64,182,214 / .35)")
for _, id in B.Order do
    local w = R.Water[id]
    assert(#w.sea == 3 and w.seaClear >= .2 and w.seaClear <= .6, id .. ": sea colour and clearness")
    for _, ch in w.sea do assert(ch >= 0 and ch <= 245, id .. ": sea colour soft (<= 245)") end
    if id ~= "meadow" then assert(w.sea[1] ~= M.sea[1] or w.sea[2] ~= M.sea[2] or w.sea[3] ~= M.sea[3], id .. ": its own sea colour") end
end
local half = R.waterBlend("meadow", "volcano", .5)
assert(math.abs(half.sea[1] - (M.sea[1] + V.sea[1]) / 2) < 1e-6 and math.abs(half.seaClear - (M.seaClear + V.seaClear) / 2) < 1e-6, "the sea glides inside the storm")
-- play rules: named, not live until their own flag
for _, id in B.Order do
    local r = R.Rules[id]
    assert(R.hint(id, ON) == r.base or r.flag == nil, id .. ": no rule line before its slice flag")
    if r.flag then
        local live = table.clone(ON)
        live[r.flag] = true
        assert(R.ruleLive(id, live) and R.hint(id, live) == r.hint, id .. ": the rule line shows once its flag is on")
        local noBase = table.clone(live)
        noBase.BiomeIdentityEnabled = false
        assert(not R.ruleLive(id, noBase), id .. ": a rule needs the identity base")
        assert(r.row and string.match(r.row, "^BD%-134[3-6]$"), id .. ": rule row is one of BD-1343..1346")
    end
end
assert(R.Rules.meadow.rule == nil, "meadow has no rule (calm home biome)")
-- the disc
local pool = {level = -.6, rx = 48, rz = 36}
local y, dx, dz = R.disc(pool, D)
assert(math.abs(y - (-.6 + D.rise)) < 1e-9 and math.abs(dx - 96 * D.scale) < 1e-9 and math.abs(dz - 72 * D.scale) < 1e-9, "disc maths")
local y2, dx2, dz2 = R.disc(pool, M)
assert(y2 == -.6 and dx2 == 96 and dz2 == 72, "meadow disc = Arena's disc")
-- continuity across every change, two loops
local len, n = B.Seconds, #B.Order
local t0 = 1700000000 - (1700000000 % len)
for cycle = 0, 2 * n - 1 do
    local c = t0 + cycle * len
    local prev = R.waterAt(c - B.BlendHalf - .5)
    for k = 0, 400 do
        local w = R.waterAt(c - B.BlendHalf - .5 + k * (2 * B.BlendHalf + 1) / 400)
        assert(math.abs(w.rise - prev.rise) < .05 and math.abs(w.scale - prev.scale) < .02, "water level or size jumps at a change")
        for i = 1, 3 do assert(math.abs(w.color[i] - prev.color[i]) < 2, "water colour jumps at a change") end
        prev = w
    end
    local far = R.waterAt(c + 200)
    local id = B.state(c + 200).id
    assert(far.rise == R.Water[id].rise and far.scale == R.Water[id].scale and far.material == R.Water[id].material, "far from a change the water is the biome's own")
    assert(R.waterAt(c - .01).material == R.Water[B.state(c - .01).id].material or R.waterAt(c - .01).material == R.Water[B.state(c + .01).id].material, "material is one of the two")
end
local junk = R.waterBlend("meadow", "jungle", 0/0)
assert(junk.rise == J.rise, "NaN blend lands on the target")
assert(R.waterBlend("nope", "nope", .5).material == "Glass", "unknown biome = meadow water")
print("biome identity ok")
'''

# (name, old, new): each must make the Luau checks fail.
MUTANTS = [
    ('jungle not higher', 'jungle = {rise = 1,', 'jungle = {rise = 0,'),
    ('desert not a small oasis', 'scale = .55,', 'scale = 1,'),
    ('tundra not frozen', 'material = "Ice", color', 'material = "Glass", color'),
    ('extra food in the volcano', 'base = "The lake is a hot spring.", foodShift = 0', 'base = "The lake is a hot spring.", foodShift = .2'),
    ('flag ignores BiomeIdentityEnabled', 'BiomeRotation.enabled(config) and config.BiomeIdentityEnabled == true', 'BiomeRotation.enabled(config)'),
    ('rule line before its slice', 'if BiomeRules.ruleLive(id, config) then r.hint else r.base', 'r.hint'),
    ('water jumps (no blend)', 'rise = lerp(a.rise, b.rise, s)', 'rise = b.rise'),
    ('egg-pace band too wide', 'max = .10}', 'max = .5}'),
]


def luau(runner, rules_text):
    rot = read('src/shared/BiomeRotation.luau')
    rules_text = rules_text.replace('require(script.Parent.BiomeRotation)', 'Biome')
    script = 'local Biome = ' + wrapped(rot) + '\nlocal Rules = ' + wrapped(rules_text) + '\n' + BODY
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'identity.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'biome identity ok' in out.stdout, (out.stdout + out.stderr).strip()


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
    if len(re.findall(r'^    BiomeIdentityEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.BiomeIdentityEnabled must ship false exactly once')
    for needle in ('_flag_off("BiomeIdentityEnabled",', 'Rule("BiomeIdentityEnabled", "set", True,', '("BiomeIdentityEnabled", "BD-1342'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    rules = read(RULES)
    if 'Instance.new' in rules or 'workspace' in rules or 'game:' in rules:
        errors.append('BiomeRules must stay pure data and functions (no Instances, no workspace)')
    arena = read('src/server/Arena.luau')
    if 'if (Layout :: any).V3 and i == 1 then disc:SetAttribute("Lagoon", true) end' not in arena:
        errors.append('Arena does not tag the V3 lagoon disc')
    service = read('src/server/BiomeService.luau')
    for needle in ('local identity = Rules.enabled(Config)', 'if identity and key ~= lastWater and setWater(now) then lastWater = key end',
                   'local w = Rules.waterAt(now)', 'd:GetAttribute("Lagoon") == true',
                   'terrain.WaterColor = Color3.fromRGB(w.sea[1], w.sea[2], w.sea[3])', 'terrain.WaterTransparency = w.seaClear'):
        if needle not in service:
            errors.append('BiomeService is missing ' + needle)
    water = service.split('local function setWater(', 1)[1].split('\nend\n', 1)[0] if 'local function setWater(' in service else ''
    for banned in ('CanCollide', 'CanQuery', 'Food', 'food'):
        if banned in water:
            errors.append('setWater must not touch %s (look only; the ice floor is BD-1343; no food in this slice)' % banned)
    wv = read('src/client/WeatherVisuals.client.luau')
    for needle in ('local identity=if require(Shared.BiomeRules).enabled(require(Shared.Config)) then require(Shared.BiomeRules) else nil',
                   'if identity then identity.hint(bs.id,require(Shared.Config)) else "New biome!",identity~=nil'):
        if needle not in wv:
            errors.append('WeatherVisuals is missing ' + needle)
    title = read('src/client/WeatherTitle.luau')
    for needle in ('local Kit=require(Shared.ToyboxKit)', 'subStroke.Thickness=if toybox then Kit.stroke(', 'showTitle(id,name,soft or inHall(),line,toybox)'):
        if needle not in title:
            errors.append('WeatherTitle is missing ' + needle)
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
    print('Biome identity checks passed: water per biome (meadow, jungle higher, desert oasis, tundra ice, volcano hot spring), smooth blends, '
          'no extra food, flag and rule-line gating, short kid lines, %d mutants caught, wiring' % len(MUTANTS))


if __name__ == '__main__':
    main()
