"""BD-1317 landmark variants, slice 1: proof of the per-biome landmark colours (src/shared/BiomeRules.luau Landmarks) in the pinned Luau runner, plus wiring.

    python tools/verify_biome_landmarks.py --runner <luau.exe>

1. The real module, run bare (with the real BiomeRotation):
   - the meadow has no rows (today's look, untouched); tundra, desert, jungle and volcano each change the lagoon arch; tundra and volcano change the giant tree;
   - every colour is inside the soft-colour rule (0..245), every material is on the allowed list, every flat row has a real material;
   - the four changed arches differ from each other (colour distance, so volcano and desert are not confusable) and the flat ones read at 100 px: they are
     not grass green (no green-dominant flat arch) and differ clearly from the meadow white tint;
   - the meadow gives "original" (leave the mesh as built); the blend glides across every biome change (no colour jump), is the biome's own far
     from a change, a side without a row glides from white, NaN lands on the target;
   - the flag needs BiomeRotation AND BiomeLandmarksEnabled; off = disabled.
2. Mutants: each broken copy of the module must fail the same checks.
3. Wiring: Config ships BiomeLandmarksEnabled = false once, the playtest profile turns it on and the default pins it off, the client script returns before
   touching anything when the flag is off, restores the part as built, adds no parts and touches no collision.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/BiomeRules.luau'
CLIENT = 'src/client/BiomeLandmarks.client.luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


BODY = r'''
local R, B = Rules, Biome
local ARCH, TREE = R.LandmarkKeys.arch, R.LandmarkKeys.tree
local ON = {WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeLandmarksEnabled = true}
assert(R.landmarksEnabled(ON), "on with all three flags")
assert(not R.landmarksEnabled({WorldV3Enabled = true, BiomeRotationEnabled = true}), "needs BiomeLandmarksEnabled")
assert(not R.landmarksEnabled({BiomeLandmarksEnabled = true}), "needs the rotation")
assert(not R.landmarksEnabled({WorldV3Enabled = true, BiomeLandmarksEnabled = true}), "needs BiomeRotationEnabled")
assert(not R.landmarksEnabled(nil), "nil config")
assert(next(R.Landmarks.meadow) == nil, "meadow has no landmark rows: today's look")
-- every biome of the rotation has an entry; every row is soft and valid
for _, id in B.Order do
    local rows = R.Landmarks[id]
    assert(rows, id .. ": has a Landmarks entry")
    for key, row in rows do
        assert(key == ARCH or key == TREE, id .. ": unknown landmark " .. key)
        assert(#row.color == 3, id .. " " .. key .. ": colour")
        for _, v in row.color do assert(v >= 0 and v <= 245, id .. " " .. key .. ": soft colour (<= 245)") end
        assert(R.LandmarkMaterials[row.material], id .. " " .. key .. ": material " .. tostring(row.material) .. " is allowed")
        assert(type(row.flat) == "boolean", id .. " " .. key .. ": flat is a boolean")
        if row.flat then
            assert(row.material ~= "", id .. " " .. key .. ": a flat landmark needs a real material")
            assert(not (row.color[2] > row.color[1] + 10 and row.color[2] > row.color[3] + 10), id .. " " .. key .. ": a flat landmark is not grass green")
        end
    end
end
for _, id in {"tundra", "desert", "jungle", "volcano"} do
    assert(R.Landmarks[id][ARCH], id .. ": the lagoon arch changes")
end
assert(R.Landmarks.tundra[TREE] and R.Landmarks.volcano[TREE], "tundra and volcano change the giant tree")
assert(R.Landmarks.desert[ARCH].flat and R.Landmarks.tundra[ARCH].flat, "tundra and desert arches lose the green top (flat)")
-- BD-1390: the volcano arch wears the Blender variant texture (same mesh and UVs: no green top, no glow), never flat or a bare tint
local va = R.Landmarks.volcano[ARCH]
assert(not va.flat and va.material == "" and va.texture == "rbxassetid://110207433467140", "volcano arch wears the baked basalt variant texture")
for id, rows in R.Landmarks do
    for key, row in rows do
        if row.texture ~= nil then
            assert(not row.flat and string.match(row.texture, "^rbxassetid://%d+$"), id .. " " .. key .. ": a variant texture is an asset id on a textured (not flat) row")
        end
    end
end
assert(R.Landmarks.jungle[ARCH].flat, "jungle arch is flat mossy stone (a tint read the same as the meadow in Studio)")
-- the changed arches are told apart (distance in colour; desert vs volcano is the confusable pair)
local ids = {"tundra", "desert", "jungle", "volcano"}
for i = 1, #ids do
    for j = i + 1, #ids do
        local a, b = R.Landmarks[ids[i]][ARCH].color, R.Landmarks[ids[j]][ARCH].color
        local d = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
        assert(d >= 60, ids[i] .. " vs " .. ids[j] .. ": arches differ clearly (" .. d .. ")")
    end
end
local vc = R.Landmarks.volcano[ARCH].color
assert(vc[1] + vc[2] + vc[3] < 330 and vc[1] > vc[3] + 20 and R.Landmarks.tundra[ARCH].color[3] > 200, "volcano arch a dark warm rock brown, tundra arch pale blue")
assert(R.Landmarks.desert[ARCH].color[1] > R.Landmarks.desert[ARCH].color[3] + 60, "desert arch red-sandy")
-- the blend
local o = R.landmarkBlend("meadow", "meadow", .5, ARCH)
assert(o.original == true, "meadow to meadow = original")
assert(R.landmarkBlend("meadow", "tundra", 0, ARCH).original == true, "start of a change from the meadow = original")
local full = R.landmarkBlend("meadow", "tundra", 1, ARCH)
assert(full.original == false and full.flat == true and full.material == "Ice", "arrived in the tundra")
for i = 1, 3 do assert(full.color[i] == R.Landmarks.tundra[ARCH].color[i], "arrived colour is the row's") end
assert(R.landmarkBlend("tundra", "meadow", 1, ARCH).original == true, "back in the meadow = original")
assert(R.landmarkBlend("tundra", "meadow", 1, "landmark_v3_waterfall").original == true, "an unknown landmark is never touched")
local mid = R.landmarkBlend("meadow", "desert", .5, ARCH)
assert(mid.original == false and mid.flat == true and mid.material == "Sandstone", "the flat sandstone switches at the middle")
local vmid = R.landmarkBlend("meadow", "volcano", .5, ARCH)
assert(vmid.original == false and vmid.flat == false and vmid.texture == va.texture, "the volcano variant texture switches in at the middle")
assert(R.landmarkBlend("meadow", "volcano", .25, ARCH).texture == nil, "before the middle the meadow texture stays")
assert(R.landmarkBlend("volcano", "meadow", .75, ARCH).texture == nil and R.landmarkBlend("volcano", "meadow", 1, ARCH).original, "leaving the volcano drops the variant")
local early = R.landmarkBlend("meadow", "desert", .25, ARCH)
assert(early.flat == false and early.material == "", "before the middle the texture and material are still the meadow's")
local junk = R.landmarkBlend("meadow", "tundra", 0/0, ARCH)
assert(junk.flat == true and junk.color[3] == R.Landmarks.tundra[ARCH].color[3], "NaN lands on the target")
assert(R.landmarkBlend("nope", "nope", .5, ARCH).original == true, "unknown biome = meadow")
-- a side without a row glides from white
local g = R.landmarkBlend("meadow", "jungle", .5, ARCH)
assert(math.abs(g.color[1] - (255 + R.Landmarks.jungle[ARCH].color[1]) / 2) < 1e-6, "glides from white")
-- continuity across every change (colour), two loops, for both landmarks
local len, n = B.Seconds, #B.Order
local t0 = 1700000000 - (1700000000 % len)
for _, key in {ARCH, TREE} do
    for cycle = 0, 2 * n - 1 do
        local c = t0 + cycle * len
        local prev = R.landmarkAt(c - B.BlendHalf - .5, key)
        for k = 0, 400 do
            local w = R.landmarkAt(c - B.BlendHalf - .5 + k * (2 * B.BlendHalf + 1) / 400, key)
            if not (w.original or prev.original) and w.flat == prev.flat then
                for i = 1, 3 do assert(math.abs(w.color[i] - prev.color[i]) < 4, key .. ": landmark colour jumps at a change") end
            end
            prev = w
        end
        local far = R.landmarkAt(c + 200, key)
        local row = R.Landmarks[B.state(c + 200).id][key]
        if row then
            assert(far.original == false and far.flat == row.flat and far.material == row.material and far.color[1] == row.color[1], key .. ": far from a change the landmark is the biome's own")
        else
            assert(far.original == true, key .. ": far from a change a biome without a row leaves the landmark as built")
        end
    end
end
print("biome landmarks ok")
'''

# (name, old, new): each must make the Luau checks fail.
MUTANTS = [
    ('meadow gets a row', '    meadow = {},\n', '    meadow = {landmark_v3_lagoon_arch = {flat = false, color = {200, 200, 200}, material = ""}},\n'),
    ('volcano arch not dark', 'color = {96, 70, 62}', 'color = {230, 200, 180}'),
    ('volcano arch loses its variant texture', ', texture = "rbxassetid://110207433467140"}', '}'),
    ('volcano arch flat again', 'landmark_v3_lagoon_arch = {flat = false, color = {96, 70, 62}', 'landmark_v3_lagoon_arch = {flat = true, color = {96, 70, 62}'),
    ('blend drops the texture', 'texture = if pick then pick.texture else nil}', 'texture = nil}'),
    ('desert arch green', 'color = {198, 122, 88}, material = "Sandstone"', 'color = {90, 160, 80}, material = "Sandstone"'),
    ('hard colour', 'color = {200, 226, 244}', 'color = {200, 226, 255}'),
    ('unknown material', 'material = "Ice"}', 'material = "Gold"}'),
    ('tundra tree untouched', '        landmark_v3_giant_tree = {flat = false, color = {208, 226, 244}, material = ""},\n', ''),
    ('flag ignores the rotation', 'BiomeRotation.enabled(config) and config ~= nil and config.BiomeLandmarksEnabled == true', 'config ~= nil and config.BiomeLandmarksEnabled == true'),
    ('no blend (jump)', 'color = {lerp(ac[1], bc[1], s), lerp(ac[2], bc[2], s), lerp(ac[3], bc[3], s)}', 'color = {bc[1], bc[2], bc[3]}'),
    ('meadow never restored', "(b == nil and s >= 1) then", "false then"),
    ('texture never switches off', 'flat = if pick then pick.flat else false,', 'flat = false,'),
]


def luau(runner, rules_text):
    rot = read('src/shared/BiomeRotation.luau')
    rules_text = rules_text.replace('require(script.Parent.BiomeRotation)', 'Biome')
    script = 'local Biome = ' + wrapped(rot) + '\nlocal Rules = ' + wrapped(rules_text) + '\n' + BODY
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'landmarks.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'biome landmarks ok' in out.stdout, (out.stdout + out.stderr).strip()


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
    if len(re.findall(r'^    BiomeLandmarksEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.BiomeLandmarksEnabled must ship false exactly once')
    for needle in ('_flag_off("BiomeLandmarksEnabled",', 'Rule("BiomeLandmarksEnabled", "set", True,', '("BiomeLandmarksEnabled", "BD-1317'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"BiomeLandmarksEnabled"' not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing BiomeLandmarksEnabled')
    rules = read(RULES)
    if 'Instance.new' in rules or 'workspace' in rules or 'game:' in rules:
        errors.append('BiomeRules must stay pure data and functions (no Instances, no workspace)')
    client = read(CLIENT)
    for needle in ('if not Rules.landmarksEnabled(Config) then return end', 'Rules.landmarkBlend(from, to, mix, k)',
                   'Rotation.clock(workspace:GetServerTimeNow(), workspace:GetAttribute("BiomeTestOffset"), RunService:IsStudio())',
                   'part.Color, part.Material, part.TextureID = s.color, s.material, s.textureId', 'sa.Color = s.surfaceColors[i]', 'part.TextureID = look.texture or s.textureId',
                   'if look.original then'):
        if needle not in client:
            errors.append('BiomeLandmarks.client is missing ' + needle)
    # the flag gate comes before anything is touched
    gate = client.find('if not Rules.landmarksEnabled(Config) then return end')
    if gate < 0 or gate > client.find('local saved'):
        errors.append('the flag gate must come before any state is created')
    for banned in ('Instance.new', ':Clone()', 'CanCollide', 'CanQuery', 'CanTouch', 'Anchored', 'Food', 'food', 'PointLight', 'ParticleEmitter'):
        if banned in client:
            errors.append('BiomeLandmarks.client must not use %s (recolour only: no new parts, no collision, no food, no lights)' % banned)
    for key in ('landmark_v3_lagoon_arch', 'landmark_v3_giant_tree'):
        if key not in read('src/shared/WorldGeneratedMeshes.luau'):
            errors.append('landmark mesh %s is not in WorldGeneratedMeshes.Landmarks' % key)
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
    print('Biome landmark checks passed: arch recoloured per biome (tundra ice, desert sandstone, jungle moss, volcano basalt variant texture), tree tint in tundra and volcano, '
          'meadow untouched, soft colours, smooth blends, flag gating, %d mutants caught, wiring' % len(MUTANTS))


if __name__ == '__main__':
    main()
