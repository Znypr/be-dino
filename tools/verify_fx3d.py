"""BD-1378 (docs/259): offline audit of the 3D anime FX shells (src/shared/FxRecipes3D.luau, src/client/Fx3D.luau).
Every aura / trail / mutation resolves within the per-device shell budget, Reduce Motion and the lite look get none, more rarity
never means fewer shells, colours stay in range, every looping swell fades fully before it restarts, every mesh has a bound slot,
the FBX files exist, and FxRig only builds 3D shells behind Config.Fx3DEnabled (off by default)."""
from pathlib import Path
import argparse
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def module(path):
    return '(function()\n' + (ROOT / path).read_text(encoding='utf-8') + '\nend)()'


BODY = r'''
local count = 0
local function check(layers, label, dev)
    assert(#layers <= R.Budget[dev], label .. " over the " .. dev .. " budget")
    for _, l in layers do
        local w = label .. "." .. l.mesh
        assert(R.Slot[l.mesh], w .. " has a slot")
        for i = 1, 3 do assert(l.color[i] >= 0 and l.color[i] <= 255, w .. " rgb") assert(l.mul[i] > 0 and l.mul[i] <= 1.6, w .. " size") end
        assert(l.alpha >= 0 and l.alpha < 1, w .. " alpha")
        assert(math.abs(l.spin) <= 8, w .. " spin is fast but readable")
        for t = 0, 3, 0.05 do
            if l.trail then
                local m, a = R.trailFrame(l, t * l.trail.life / 3)
                if m then assert(a >= l.alpha - 1e-6 and a <= 1, w .. " trail alpha") end
            else
                local m, a = R.frame(l, t)
                assert(a >= l.alpha - 1e-6 and a <= 1 + 1e-6, w .. " alpha range")
                for i = 1, 3 do assert(m[i] > 0 and m[i] <= 2.2, w .. " frame size") end
            end
        end
        if l.cycle then
            -- the swell is invisible just before it restarts small, so the loop never pops
            local _, a = R.frame(l, (1 - l.cycle.phase - 1e-4) * l.cycle.period)
            assert(a > 0.97, w .. " fades out before the loop restarts (" .. a .. ")")
        end
        if l.trail then local m = R.trailFrame(l, l.trail.life + 0.01) assert(m == nil, w .. " trail shell ends") end
    end
end
for _, dev in {"phone", "tablet", "desktop"} do
    for _, a in Config.Auras do
        local L = R.layers("aura", a, {device = dev}) check(L, "aura " .. a.id, dev) assert(#L >= 1, "every aura has a 3D look") count += 1
        assert(#R.layers("aura", a, {device = dev, reduce = true}) == 0, "Reduce Motion: no 3D shells")
        assert(#R.layers("aura", a, {device = dev, detail = "lite"}) == 0, "lite look: no 3D shells")
    end
    for _, t in Config.Trails do
        check(R.layers("trail", t, {device = dev}), "trail " .. t.id, dev) count += 1
        assert(#R.layers("trail", t, {device = dev, reduce = true}) == 0)
    end
    for _, id in Look.Order do
        local L = R.layers("mutation", Look.get(id), {device = dev}) check(L, "mutation " .. id, dev) assert(#L >= 1) count += 1
    end
    local last = 0
    for _, rar in {"Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic"} do
        local n = #R.layers("aura", {id = "x", rarity = rar, color = {80, 214, 255}}, {device = dev})
        assert(n >= last, "more rarity never means fewer shells (" .. rar .. ")") last = n
    end
end
assert(#R.layers("aura", {id = "x", rarity = "Legendary", color = {1, 2, 3}}, {device = "desktop"}) == 5, "Legendary aura wears 5 shells on desktop")
assert(#R.layers("aura", nil, {}) == 0 and #R.layers("mutation", {id = "x"}, {}) == 0, "bad items give no shells")
print(string.format("FxRecipes3D passed: %d resolutions x budgets, Reduce Motion / lite none, loops fade before restart", count))
'''


def script():
    s = 'local Config = ' + module('src/shared/ProgressionConfig.luau') + '\n'
    s += 'local Look = ' + module('src/shared/MutationLook.luau') + '\n'
    s += 'local R = ' + module('src/shared/FxRecipes3D.luau') + '\n' + BODY
    return s


def scan():
    rec = (ROOT / 'src/shared/FxRecipes3D.luau').read_text(encoding='utf-8')
    slots = (ROOT / 'src/shared/AssetSlots.luau').read_text(encoding='utf-8')
    registry = (ROOT / 'docs/77-asset-registry.md').read_text(encoding='utf-8')
    files = {'swirl': 'swirl', 'flame': 'flame-crown', 'spikes': 'spike-crown', 'slash': 'slash', 'tornado': 'tornado', 'ring': 'shock-ring', 'burst': 'burst'}
    for mesh, fname in files.items():
        slot = f'fx3d_{mesh}_mesh'
        assert f'{mesh} = "{slot}"' in rec, slot + ' must be the slot of ' + mesh
        m = re.search(slot + r' = "rbxassetid://(\d+)"', slots)
        assert m, slot + ' must be bound in AssetSlots.Meshes'
        assert m.group(1) in registry, slot + ' id must have a docs/77 row (no invented ids)'
        assert (ROOT / f'assets/blender/fx3d/{fname}.fbx').is_file(), fname + '.fbx missing (tools/blender/build_fx_meshes_3d.py)'
    for path in ['src/shared/FxRecipes3D.luau', 'src/client/Fx3D.luau']:
        assert not re.search(r'rbxassetid://\d+', (ROOT / path).read_text(encoding='utf-8')), path + ' must not contain asset ids'
    rig = (ROOT / 'src/client/FxRig.luau').read_text(encoding='utf-8')
    assert '(FxConfig :: any).Fx3DEnabled == true' in rig and 'Fx3D.attach(root, kind, item, {device = device, reduce = opts.reduce, detail = opts.detail})' in rig
    assert 'self.fx3d:destroy()' in rig and 'self.fx3d:update(scale, moving)' in rig
    assert re.search(r'^\s*Fx3DEnabled = false,', (ROOT / 'src/shared/Config.luau').read_text(encoding='utf-8'), re.M), 'Fx3DEnabled stays off by default'
    fx = (ROOT / 'src/client/Fx3D.luau').read_text(encoding='utf-8')
    assert 'CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false' in fx, 'shells never collide, query, touch or cast shadows'
    print('Source scan passed: 7 shells bound and registered, FBX present, FxRig builds them only behind Fx3DEnabled')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    args = parser.parse_args()
    scan()
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'fx3d.luau'
        path.write_text(script(), encoding='utf-8')
        result = subprocess.run([args.runner, str(path)], capture_output=True, text=True)
        print(result.stdout, end='')
        print(result.stderr, end='')
        raise SystemExit(result.returncode)
