"""BD-1355 (docs/255 proposal 1): proof of the biome skyboxes (src/shared/BiomeSkies.luau + src/client/BiomeSky.luau) in the pinned Luau
runner, plus their wiring.

    python tools/verify_biome_sky.py --runner <luau.exe>

1. The real data module, run bare (with the real BiomeRotation):
   - the flag needs BiomeRotation (WorldV3 + BiomeRotationEnabled) AND BiomeSkyEnabled;
   - every biome of the rotation has six uploaded face ids (Bk Dn Ft Lf Rt Up), whole numbers, all 30 different;
   - image ids (BiomeSkies.Images) are either not filled in yet (then ready() is false) or six valid, distinct ids per biome that are not
     the Decal ids; ids() gives six "rbxassetid://N" strings or nil (a partial or junk set is never used);
   - swapTo: the first call sets the current biome; over two whole loops the faces change exactly once per biome change, and only inside
     the storm, at or after its midpoint (the change moment) and before the storm ends; a time jump catches up at once.
2. The real client module, run with a fake engine (Instance, Lighting, RunService, workspace):
   - flag off (or rotation off, or image ids missing): start() creates no Sky and connects nothing;
   - flag on: one Sky named BiomeSky in Lighting, all six faces set BEFORE it is parented (no default-sky flash), the faces follow the
     biome, swapped inside the storm window when the clock runs across a change.
3. Mutants: each broken copy must fail the same checks (proves the checks bite).
4. Wiring: Config ships BiomeSkyEnabled = false once, the playtest profile and REHEARSAL_ON turn it on, WeatherVisuals starts the module
   (one line, before its Sky lookup), BiomeSkies stays pure, the client module never touches Clouds or Atmosphere.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKIES = 'src/shared/BiomeSkies.luau'
CLIENT = 'src/client/BiomeSky.luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


BODY = r'''
local S, B = Skies, Biome
local ON = {WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeSkyEnabled = true}
assert(S.enabled(ON), "on with all three flags")
assert(not S.enabled({WorldV3Enabled = true, BiomeRotationEnabled = true}), "needs BiomeSkyEnabled")
assert(not S.enabled({BiomeSkyEnabled = true}), "needs the rotation")
assert(not S.enabled({WorldV3Enabled = true, BiomeSkyEnabled = true}), "needs BiomeRotationEnabled")
assert(not S.enabled(nil), "nil config")
assert(#S.Faces == 6, "six faces")
local FACES = {Bk = true, Dn = true, Ft = true, Lf = true, Rt = true, Up = true}
for _, f in S.Faces do assert(FACES[f], "face name " .. f) end
-- uploaded ids: six whole, positive, distinct numbers per biome
local seen = {}
for _, id in B.Order do
    local set = S.Decals[id]
    assert(type(set) == "table", id .. ": uploaded faces")
    for _, f in S.Faces do
        local v = set[f]
        assert(type(v) == "number" and v >= 1e6 and v % 1 == 0, id .. " " .. f .. ": a valid asset id")
        assert(not seen[v], id .. " " .. f .. ": every face is its own upload")
        seen[v] = true
    end
end
-- image ids: empty (ready false) or complete, valid and not the Decal ids
local filled = 0
for _, id in B.Order do
    local set = S.Images[id]
    if set ~= nil then
        filled += 1
        local ids = S.ids(id)
        assert(ids, id .. ": image ids are complete and valid")
        for _, f in S.Faces do
            assert(not seen[set[f]], id .. " " .. f .. ": an image id, not a Decal id (docs/169)")
            seen[set[f]] = true
        end
    end
end
assert(S.ready() == (filled == #B.Order), "ready() only with every biome's six image ids")
-- ids(): all or nothing
local real = S.Images
local fake = {}
local n = 0
for _, id in B.Order do
    fake[id] = {}
    for _, f in S.Faces do n += 1 fake[id][f] = 9000000 + n end
end
S.Images = fake
assert(S.ready(), "ready with a full set")
local got = S.ids("desert")
assert(got, "full set gives ids")
for _, f in S.Faces do assert(string.match(got[f], "^rbxassetid://%d+$"), "face string " .. tostring(got[f])) end
assert(got.Up == "rbxassetid://" .. string.format("%d", fake.desert.Up), "the right id per face")
local partial = table.clone(fake.jungle) partial.Up = nil
S.Images = table.clone(fake) S.Images.jungle = partial
assert(S.ids("jungle") == nil and not S.ready(), "a partial set is never used")
local junk = table.clone(fake.jungle) junk.Dn = 0
S.Images.jungle = junk
assert(S.ids("jungle") == nil, "a zero id is never used")
junk = table.clone(fake.jungle) junk.Dn = 12.5
S.Images.jungle = junk
assert(S.ids("jungle") == nil, "a fractional id is never used")
assert(S.ids("swamp") == nil, "unknown biome has no sky")
S.Images = fake
-- swapTo over two loops
local len, nb = B.Seconds, #B.Order
local t0 = 1700000000 - (1700000000 % len) + 100
assert(S.swapTo(nil, t0) == B.state(t0).id, "joining sets the current biome")
local shown = S.swapTo(nil, t0)
local swaps = 0
local dt = .25
local t = t0
while t < t0 + 2 * nb * len do
    t += dt
    local to = S.swapTo(shown, t)
    if to then
        local st = B.state(t)
        local since = len - st.left
        assert(st.phase == "storm", "faces change only inside the storm (t=" .. t .. ", phase " .. st.phase .. ")")
        assert(since >= 0 and since < B.StormHalf, "faces change at or after the storm's midpoint, before it ends")
        assert(to == st.id and to ~= shown, "faces change to the new biome")
        swaps += 1
        shown = to
    end
end
assert(swaps == 2 * nb, "exactly one face change per biome change (" .. swaps .. ")")
-- a time jump (Studio offset, frozen window) catches up at once
local calm = t0 + 2 * len
assert(B.state(calm).phase == "calm")
assert(S.swapTo("meadow", calm) == B.state(calm).id or B.state(calm).id == "meadow", "a jump catches up")
assert(S.swapTo(B.state(calm).id, calm) == nil, "no change when the right faces are up")
S.Images = real
print("biome sky data ok")

-- ---------------------------------------------------------------- the client module with a fake engine
local function engine(config, images, startT)
    local env = {made = {}, conns = {}, now = startT, attrs = {}}
    local lighting = {children = {}}
    function lighting:FindFirstChildOfClass(c) for _, ch in self.children do if ch.ClassName == c then return ch end end return nil end
    local function newSky()
        local raw = {ClassName = "Sky", Name = "Sky", facesAtParent = nil}
        return setmetatable({}, {
            __index = raw,
            __newindex = function(_, k, v)
                if k == "Parent" then
                    local all = true
                    for _, f in S.Faces do if raw["Skybox" .. f] == nil then all = false end end
                    raw.facesAtParent = all
                    if v == lighting then table.insert(lighting.children, raw) end
                elseif k ~= "Name" and string.sub(k, 1, 6) ~= "Skybox" then
                    error("BiomeSky set an unexpected Sky property: " .. tostring(k))
                end
                raw[k] = v
            end,
        }), raw
    end
    env.Instance = {new = function(c)
        assert(c == "Sky", "BiomeSky only creates a Sky, not " .. tostring(c))
        local proxy, raw = newSky()
        table.insert(env.made, raw)
        return proxy
    end}
    local run = {Heartbeat = {Connect = function(_, fn) table.insert(env.conns, fn) return {} end}}
    function run:IsStudio() return false end
    env.workspace = {GetServerTimeNow = function() return env.now end, GetAttribute = function(_, k) return env.attrs[k] end}
    local shared = {BiomeRotation = B, BiomeSkies = S, Config = config}
    env.game = {GetService = function(_, name)
        if name == "Lighting" then return lighting end
        if name == "RunService" then return run end
        if name == "ReplicatedStorage" then return {Shared = shared} end
        error("unexpected service " .. name)
    end}
    env.lighting = lighting
    S.Images = images
    return env
end

local function runClient(env)
    local mod = ClientFactory(env.game, env.workspace, env.Instance, function(x) return x end)
    return mod.start()
end

-- flag off, rotation off, ids missing: nothing at all
for _, case in {{cfg = {WorldV3Enabled = true, BiomeRotationEnabled = true}, img = fake, why = "flag off"},
                {cfg = {BiomeSkyEnabled = true}, img = fake, why = "rotation off"},
                {cfg = ON, img = {}, why = "image ids missing"}} do
    local env = engine(case.cfg, case.img, t0)
    assert(runClient(env) == nil, case.why .. ": start() returns nil")
    assert(#env.made == 0 and #env.lighting.children == 0, case.why .. ": no Sky is created")
    assert(#env.conns == 0, case.why .. ": nothing is connected")
end
-- flag on: one Sky, faces before parent, swap inside the storm
local change = t0 - 100 + len -- the first change after t0
local env = engine(ON, fake, change - 30)
local sky = runClient(env)
assert(sky ~= nil and #env.made == 1 and #env.lighting.children == 1, "one Sky in Lighting")
local raw = env.made[1]
assert(raw.Name == "BiomeSky", "named BiomeSky")
assert(raw.facesAtParent == true, "all six faces are set before the Sky is parented (no default-sky flash)")
local before = B.state(change - 30).id
assert(raw.SkyboxUp == "rbxassetid://" .. string.format("%d", fake[before].Up), "joining shows the current biome")
assert(#env.conns == 1, "one Heartbeat connection")
local swappedAt = nil
local tt = change - 30
while tt < change + 30 do
    tt += .5
    env.now = tt
    env.conns[1](1 / 60)
    if swappedAt == nil and raw.SkyboxUp ~= "rbxassetid://" .. string.format("%d", fake[before].Up) then swappedAt = tt end
end
assert(swappedAt, "the faces change across a biome change")
assert(swappedAt >= change and swappedAt < change + B.StormHalf, "the client swaps inside the storm, at or after its midpoint")
local after = B.state(change + 30).id
for _, f in S.Faces do assert(raw["Skybox" .. f] == "rbxassetid://" .. string.format("%d", fake[after][f]), "every face shows the new biome: " .. f) end
S.Images = real
print("biome sky client ok")
'''

# (file, name, old, new): each must make the Luau checks fail.
MUTANTS = [
    (SKIES, 'flag ignores BiomeSkyEnabled', 'BiomeRotation.enabled(config) and config.BiomeSkyEnabled == true', 'BiomeRotation.enabled(config)'),
    (SKIES, 'swap at storm start (arriving biome)', 'local id = BiomeRotation.state(t).id', 'local id = BiomeRotation.state(t).arriving'),
    (SKIES, 'swap ahead of the change (next biome)', 'local id = BiomeRotation.state(t).id', 'local id = BiomeRotation.state(t).next'),
    (SKIES, 'partial or junk id set used', 'if type(id) ~= "number" or id < 1 or id % 1 ~= 0 then return nil end', 'if type(id) ~= "number" then continue end'),
    (SKIES, 'ready with one biome missing', 'if not BiomeSkies.ids(biome) then return false end', 'if not BiomeSkies.ids(biome) then continue end'),
    (CLIENT, 'Sky created with the flag off', 'if not Skies.enabled(require(Shared.Config)) or not Skies.ready() then return nil end',
     'if not Skies.ready() then return nil end'),
    (CLIENT, 'Sky parented before its faces', '    apply() -- the faces', '    sky.Parent = Lighting apply() -- the faces'),
    (CLIENT, 'faces never follow the biome', '    RunService.Heartbeat:Connect(apply)\n', '\n'),
]


def client_factory(client_text):
    # the client module as a function of the fake engine: game, workspace, Instance and require are parameters (shadowing the globals)
    return '(function(game, workspace, Instance, require)\n' + client_text + '\nend)'


def luau(runner, skies_text, client_text):
    rot = read('src/shared/BiomeRotation.luau')
    skies_text = skies_text.replace('require(script.Parent.BiomeRotation)', 'Biome')
    script = ('local Biome = ' + wrapped(rot) + '\nlocal Skies = ' + wrapped(skies_text) +
              '\nlocal ClientFactory = ' + client_factory(client_text) + '\n' + BODY)
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'sky.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    text = (out.stdout + out.stderr).strip()
    return out.returncode == 0 and 'biome sky data ok' in out.stdout and 'biome sky client ok' in out.stdout, text


def run(runner):
    errors = []
    src = {SKIES: read(SKIES), CLIENT: read(CLIENT)}
    ok, text = luau(runner, src[SKIES], src[CLIENT])
    if not ok:
        return ['Luau: ' + text[-1500:]]
    for rel, name, old, new in MUTANTS:
        if src[rel].count(old) != 1:
            errors.append('mutant "%s": its target is not found exactly once in %s' % (name, rel))
            continue
        broken = dict(src)
        broken[rel] = src[rel].replace(old, new)
        ok, _ = luau(runner, broken[SKIES], broken[CLIENT])
        if ok:
            errors.append('mutant "%s" survived: the checks do not catch it' % name)
    return errors


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    BiomeSkyEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.BiomeSkyEnabled must ship false exactly once')
    for needle in ('_flag_off("BiomeSkyEnabled",', 'Rule("BiomeSkyEnabled", "set", True,', '("BiomeSkyEnabled", "BD-1355'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    skies = read(SKIES)
    if 'Instance.new' in skies or 'workspace' in skies or 'game:' in skies:
        errors.append('BiomeSkies must stay pure data and functions (no Instances, no workspace)')
    client = re.sub(r'--[^\n]*', '', read(CLIENT))  # code only, comments may name what it leaves alone
    for banned in ('Clouds', 'Atmosphere', 'FogColor', 'FogEnd'):
        if banned in client:
            errors.append('BiomeSky must not touch %s (Clouds and Atmosphere stay with WeatherVisuals)' % banned)
    wv = read('src/client/WeatherVisuals.client.luau')
    hook = 'if biomeOn then require(script.Parent.BiomeSky).start() end'
    lookup = 'local sky:Sky?=Lighting:FindFirstChildOfClass("Sky")'
    if wv.count(hook) != 1:
        errors.append('WeatherVisuals must start BiomeSky exactly once: ' + hook)
    elif lookup in wv and wv.index(hook) > wv.index(lookup):
        errors.append('WeatherVisuals must start BiomeSky before its Sky lookup (so sun/moon and stars act on the biome Sky)')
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
    print('Biome sky checks passed: flag gating, 30 uploaded face ids, image ids all-or-nothing, faces swap once per change inside the storm '
          '(at or after its midpoint), no Sky with the flag off, faces before parent, %d mutants caught, wiring' % len(MUTANTS))


if __name__ == '__main__':
    main()
