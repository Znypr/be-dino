"""BD-1344 volcano steam vents (docs/253 Volcano card): proof of the vent rules (src/shared/SteamVentRules.luau) in the pinned Luau runner, plus wiring.

    python tools/verify_steam_vents.py --runner <luau.exe>

1. The real modules, run bare (real BiomeRotation, WorldV3, BiomeRules):
   - the flag needs BiomeRotation AND BiomeIdentity AND BiomeSteamVentsEnabled; anything less = off (a flag-off build is a no-op);
   - six spots on open ground: off every path and the plaza keep-out, away from the lagoon, the landmark sites and each other, gentle ground, far inland;
   - the cycle: every vent has a 40-60 s period (not all the same), puffs at exact multiples of it, and a 2 s glow warning comes BEFORE every puff (glow rises, rest before);
     the six vents do not puff together;
   - treats: 3-5 per puff (all three counts occur) and they land on a ring round the vent; the volcano's food shift stays 0 (BiomeRules.paceOk, docs/119 -5 % / +10 %);
   - the hop: none in calm motion, only a dino close to the vent, near the ground, not already rising, not twice within the cooldown; straight up only and never lowers a
     faster rise; the vents are present only in the volcano (appear / disappear at the middle of the storm blend) and cycle only outside the storm;
   - the budget: 6 parts, 6 emitters, 6 lights, and the peak particle count a small share of WeatherLooks.Budget.concurrent.
2. Mutants: each broken copy of the module must fail the same checks.
3. Wiring: Config ships BiomeSteamVentsEnabled = false once, the playtest profile turns it on and the default pins it off; the server service returns before touching anything when the
   flag is off, makes 6 mounds that do not collide and no emitters, loads the Model once (logged once on failure) with the plain MeshPart route for BiomeArt ids; the client makes one emitter and
   one light per mound, the hop reads the calm setting and sets only the vertical speed, no camera is touched; FoodService only MOVES existing foods (no pickup is created in the lend code),
   gives them back when eaten / expired / the vents leave; Bootstrap starts the service; CI runs this check.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/SteamVentRules.luau'
SERVER = 'src/server/SteamVentService.luau'
CLIENT = 'src/client/SteamVent.client.luau'
FOOD = 'src/server/FoodService.luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def wrapped(text):
    return '(function()\n' + text + '\nend)()'


BODY = r'''
local R, B, W3, BR = Rules, Biome, World, BiomeRules
local ON = {WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeIdentityEnabled = true, BiomeSteamVentsEnabled = true}
assert(R.enabled(ON), "on with all four flags")
assert(not R.enabled({WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeIdentityEnabled = true}), "needs BiomeSteamVentsEnabled")
assert(not R.enabled({WorldV3Enabled = true, BiomeRotationEnabled = true, BiomeSteamVentsEnabled = true}), "needs BiomeIdentityEnabled (the identity base)")
assert(not R.enabled({WorldV3Enabled = true, BiomeIdentityEnabled = true, BiomeSteamVentsEnabled = true}), "needs BiomeRotationEnabled")
assert(not R.enabled({BiomeRotationEnabled = true, BiomeIdentityEnabled = true, BiomeSteamVentsEnabled = true}), "needs WorldV3Enabled")
assert(not R.enabled({}), "empty config")
assert(BR.Rules.volcano.rule == "steam_vents" and BR.Rules.volcano.flag == "BiomeSteamVentsEnabled", "the volcano card names this flag")
assert(BR.ruleLive("volcano", ON), "the title line goes live with the flag")
assert(BR.Rules.volcano.foodShift == 0 and BR.paceOk(BR.Rules.volcano.foodShift), "the volcano moves treats, it adds no food: foodShift 0 inside -5 %..+10 %")

-- spots: open ground
local spots = R.Spots
assert(#spots == 6, "six vents")
local cx, cz = W3.CenterX, W3.CenterZ
local sites = {}
for _, s in W3.Landmarks do
    local x, z = W3.polar(s.angle, s.r)
    table.insert(sites, {x = x, z = z, id = s.id})
end
local pool = W3.Pools[1]
for i, s in spots do
    local d = math.sqrt((s.x - cx) ^ 2 + (s.z - cz) ^ 2)
    assert(not W3.inPlaza(s.x, s.z) and d >= W3.PlazaRadius + 30, i .. ": well outside the plaza and its keep-out")
    assert(W3.path(s.x, s.z) < .001, i .. ": not on a path")
    for dx = -9, 9, 9 do for dz = -9, 9, 9 do -- the whole mound footprint and a walking margin stay off the paths
        assert(W3.path(s.x + dx, s.z + dz) < .05, i .. ": the footprint is clear of the path edge")
    end end
    assert(not W3.inPool(s.x, s.z, 14), i .. ": away from the lagoon")
    assert(math.sqrt((s.x - pool.x) ^ 2 + (s.z - pool.z) ^ 2) > math.max(pool.rx, pool.rz) + 40, i .. ": well away from the lagoon centre")
    for _, site in sites do
        local r = if site.id == "volcano" then 70 else 50
        assert(math.sqrt((s.x - site.x) ^ 2 + (s.z - site.z) ^ 2) > r, i .. ": away from landmark " .. site.id)
    end
    assert(W3.inland(s.x, s.z) > 120, i .. ": far from the coast (a hop can never reach the sea)")
    local gx = (W3.height(s.x + 3, s.z) - W3.height(s.x - 3, s.z)) / 6
    local gz = (W3.height(s.x, s.z + 3) - W3.height(s.x, s.z - 3)) / 6
    assert(math.deg(math.atan(math.sqrt(gx * gx + gz * gz))) < 6, i .. ": gentle ground")
    assert(W3.height(s.x, s.z) > .3, i .. ": above the water line")
    for j = i + 1, #spots do
        assert(math.sqrt((s.x - spots[j].x) ^ 2 + (s.z - spots[j].z) ^ 2) > 60, i .. "," .. j .. ": spread out")
    end
end

-- the cycle
local T = R.Timing
assert(T.warn == 2, "a 2 s warning")
local periods, phases = {}, {}
for i = 1, #spots do
    local p, off = R.period(i), R.offset(i)
    assert(p >= 40 and p <= 60 and p == math.floor(p), i .. ": period 40-60 s")
    assert(off >= 0 and off < p, i .. ": offset inside the cycle")
    periods[p] = true
    phases[math.floor((off % 10))] = true
    for k = 1, 120 do
        local tp = k * p - off -- the puff
        local s0 = R.state(i, tp)
        assert(s0.phase == "puff" and s0.cycle == k and s0.sincePuff < .001, i .. ": puff at every multiple of the period")
        local before = R.state(i, tp - .01)
        assert(before.phase == "warn" and before.cycle == k - 1 and before.glow > .99 and before.warnLeft ~= nil and before.warnLeft < .02, i .. ": the glow warning runs right up to the puff")
        local early = R.state(i, tp - 1.99)
        assert(early.phase == "warn" and early.glow < .05, i .. ": the warning starts 2 s before the puff")
        local rest = R.state(i, tp - 2.01)
        assert(rest.phase == "rest" and rest.glow == 0, i .. ": rest before the warning")
        local after = R.state(i, tp + T.rest + .01)
        assert(after.phase == "rest" and after.sincePuff > T.rest, i .. ": rest after the puff")
        -- glow rises through the warning, never falls
        local last = -1
        for step = 0, 19 do
            local g = R.state(i, tp - 2 + step * .1 + .0001).glow
            assert(g >= last - 1e-9, i .. ": glow only rises")
            last = g
        end
        -- exactly one cycle number per puff (it rises by 1 at the puff, not twice)
        assert(R.state(i, tp + 5).cycle == k, i .. ": one cycle per puff")
    end
end
local nPeriods, nPhases = 0, 0
for _ in periods do nPeriods += 1 end
for _ in phases do nPhases += 1 end
assert(nPeriods >= 3, "the vents do not all share one period")
local starts = {}
for i = 1, #spots do starts[math.floor(R.offset(i))] = true end
local nStarts = 0
for _ in starts do nStarts += 1 end
assert(nStarts >= 5, "the vents start at different points of their cycle")
-- no two vents puff together: compare the next puff times of all pairs from one moment
local nexts = {}
for i = 1, #spots do
    local p, off = R.period(i), R.offset(i)
    local t = 1000000
    table.insert(nexts, (math.floor((t + off) / p) + 1) * p - off - t)
end
table.sort(nexts)
assert(nexts[#nexts] - nexts[1] > 6, "the vents are out of step (puffs spread over more than 6 s)")
assert(R.state(1, 0/0).phase == "rest" or R.state(1, 0/0).phase == "warn" or R.state(1, 0/0).phase == "puff", "NaN time is a valid state")

-- treats
local seen, sum, cnt = {}, 0, 0
for i = 1, #spots do
    for cycle = 1, 400 do
        local n = R.treats(i, cycle)
        assert(n >= 3 and n <= 5 and n == math.floor(n), "3-5 treats")
        seen[n] = true
        sum += n
        cnt += 1
        assert(R.treats(i, cycle) == n, "deterministic")
        for k = 1, n do
            local x, z = R.ring(i, cycle, k, n)
            local d = math.sqrt((x - spots[i].x) ^ 2 + (z - spots[i].z) ^ 2)
            assert(d >= R.Treat.ring[1] - 1e-6 and d <= R.Treat.ring[2] + 1e-6, "treats land on the ring round the vent")
        end
    end
end
assert(seen[3] and seen[4] and seen[5], "all of 3, 4, 5 occur")
assert(math.abs(sum / cnt - 4) < .35, "about 4 treats on average")
assert(R.Treat.ring[2] < R.Treat.reach, "the ring lies inside the reach the foods are taken from")
-- egg pace: treats per minute, all vents together, stay a small share of the foods taken (moved, never added); a food comes home after the lifetime
local perMinute = 0
for i = 1, #spots do perMinute += 60 / R.period(i) * 5 end
assert(perMinute <= 40, "at most 40 foods moved per minute in the whole island")
assert(R.Treat.lifetime >= 10 and R.Treat.lifetime <= 40, "an uneaten treat goes home after a short while")

-- the hop
assert(not R.hops(true, 0, 5, 0, 0, 3, 0, 0, 99), "calm motion = no hop")
assert(R.hops(false, 0, 5, 0, 0, 3, 0, 0, 99), "a dino on the vent hops")
assert(R.hops(false, 3, 5, 3, 0, 3, 0, 0, 99), "inside the radius hops")
assert(not R.hops(false, 5, 5, 5, 0, 3, 0, 0, 99), "beside the vent: no hop")
assert(not R.hops(false, 0, 40, 0, 0, 3, 0, 0, 99), "high above the vent (a flyer, a jump peak): no hop")
assert(not R.hops(false, 0, 5, 0, 0, 3, 0, 40, 99), "already rising fast: no hop")
assert(not R.hops(false, 0, 5, 0, 0, 3, 0, 0, 1), "not twice within the cooldown")
assert(R.hops(false, 0, 5, 0, 0, 3, 0, 0, R.Hop.cooldown), "after the cooldown it hops again")
assert(R.hopUp(0) == R.Hop.up and R.hopUp(-30) == R.Hop.up, "a standing or falling dino gets the hop speed")
assert(R.hopUp(80) == 80, "the hop never slows a faster rise")
assert(R.Hop.up <= 40 and R.Hop.up >= 15, "a soft hop")
assert(R.Hop.radius <= 6 and R.Hop.radius >= 3, "only a dino on the vent")
assert(R.Hop.cooldown >= 4, "no hop spam")

-- the vents belong to the volcano
local len, n = B.Seconds, #B.Order
local t0 = 1700000000 - (1700000000 % len)
local volcanoSeen = 0
for cycle = 0, 2 * n - 1 do
    local start = t0 + cycle * len
    local id = B.state(start + 100).id
    for _, off in {100, 200, 300, 400} do
        local t = start + off
        local present = R.present(t)
        assert(present == (B.state(t).id == "volcano"), "present exactly in the volcano (" .. id .. ")")
        assert(R.cycling(t) == present, "cycling in the calm volcano only")
    end
    if id == "volcano" then
        volcanoSeen += 1
        assert(not R.present(start - 1), "not yet present just before the middle of the storm blend (arriving)")
        assert(R.present(start + 1), "present just after the middle of the storm blend")
        assert(R.present(start + len - 1), "still present just before the middle of the leaving blend")
        assert(not R.present(start + len + 1), "gone just after the middle of the leaving blend")
        assert(not R.cycling(start + 5), "nothing cycles inside the arriving storm")
        assert(not R.cycling(start + len - 5), "nothing cycles inside the leaving storm")
        assert(not R.cycling(start + 9) and not R.cycling(start + len - 9), "nothing cycles in the storm after the blend either")
        assert(R.cycling(start + 100) and R.cycling(start + len - 20), "cycling in the calm and the warning phase")
    else
        assert(not R.present(start + 100) and not R.cycling(start + 100), "no vents outside the volcano")
    end
end
assert(volcanoSeen >= 2, "two volcano turns seen")
assert(type(R.present(0/0)) == "boolean" and type(R.cycling(0/0)) == "boolean", "NaN time does not throw")

-- budget
local Bd = R.Budget
assert(Bd.parts == 6 and Bd.emitters == 6 and Bd.lights == 6 and #spots == 6, "+6 parts, +6 emitters, +6 lights")
assert(Bd.burstPhone < Bd.burst, "fewer particles on a phone")
assert(R.burst(true, true) <= R.burst(true, false) and R.burst(false, true) <= R.burst(false, false), "calm never adds particles")
assert(R.peakParticles() <= 400, "peak particles from all vents <= 400")
print("steam vents ok", R.peakParticles())
'''

# (name, old, new): each must make the Luau checks fail.
MUTANTS = [
    ('no warning', 'warn = 2,', 'warn = 0,'),
    ('period too long', 'maxPeriod = 60', 'maxPeriod = 90'),
    ('period too short', 'minPeriod = 40', 'minPeriod = 10'),
    ('too few treats', 'minTreats = 3', 'minTreats = 1'),
    ('too many treats', 'maxTreats = 5', 'maxTreats = 9'),
    ('hop in calm motion', '    if calm then return false end\n', ''),
    ('hop never lowers (mutated to always set)', 'return math.max(currentY, SteamVentRules.Hop.up)', 'return SteamVentRules.Hop.up'),
    ('hop too strong', 'up = 30,', 'up = 90,'),
    ('hop radius huge', 'radius = 4.5,', 'radius = 30,'),
    ('hop without cooldown', 'return sinceLastHop >= H.cooldown', 'return true'),
    ('hop while rising', '    if riseSpeed > H.maxRiseSpeed then return false end\n', ''),
    ('present ignores the blend', 'return if s < .5 then from == "volcano" else to == "volcano"', 'return to == "volcano"'),
    ('cycles inside the storm', ' and BiomeRotation.state(t).phase ~= "storm"', ''),
    ('flag ignores the identity base', 'and config.BiomeIdentityEnabled == true ', ''),
    ('flag ignores the rotation', 'BiomeRotation.enabled(config) and config.BiomeIdentityEnabled == true and config.BiomeSteamVentsEnabled == true',
     'config.BiomeIdentityEnabled == true and config.BiomeSteamVentsEnabled == true'),
    ('vent on the plaza', '{x = -20.2, z = -86.9},', '{x = 12.0, z = 40.0},'),
    ('vent in the lagoon', '{x = -118.2, z = 9.2},', '{x = -240.0, z = -110.0},'),
    ('seven vents', '    {x = 99.6, z = 113.6},\n', '    {x = 99.6, z = 113.6},\n    {x = 60.0, z = -200.0},\n'),
    ('all vents together', 'return hash(i, 2) * SteamVentRules.period(i)', 'return 0'),
    ('treat ring too wide', 'ring = {5, 7.5}', 'ring = {5, 90}'),
    ('treats forever', 'lifetime = 25,', 'lifetime = 900,'),
    ('burst too big', 'burst = 28,', 'burst = 900,'),
]


def luau(runner, rules_text):
    rot = read('src/shared/BiomeRotation.luau')
    w3 = read('src/shared/WorldV3.luau')
    brules = read('src/shared/BiomeRules.luau').replace('require(script.Parent.BiomeRotation)', 'Biome')
    rules_text = rules_text.replace('require(script.Parent.BiomeRotation)', 'Biome')
    script = ('local Biome = ' + wrapped(rot) + '\nlocal World = ' + wrapped(w3) + '\nlocal BiomeRules = ' + wrapped(brules)
              + '\nlocal Rules = ' + wrapped(rules_text) + '\n' + BODY)
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'vents.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'steam vents ok' in out.stdout, (out.stdout + out.stderr).strip()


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


def between(text, start, end):
    a = text.find(start)
    b = text.find(end)
    return text[a:b] if a >= 0 and b > a else ''


def static_checks():
    errors = []
    config, profiles = read('src/shared/Config.luau'), read('tools/release_profiles.py')
    if len(re.findall(r'^    BiomeSteamVentsEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.BiomeSteamVentsEnabled must ship false exactly once')
    for needle in ('_flag_off("BiomeSteamVentsEnabled",', 'Rule("BiomeSteamVentsEnabled", "set", True,', '("BiomeSteamVentsEnabled", "BD-1344'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"BiomeSteamVentsEnabled"' not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing BiomeSteamVentsEnabled')
    for test in ('tests/test_rehearsal.py', 'tests/test_release.py'):
        if '"BiomeSteamVentsEnabled"' not in read(test):
            errors.append(test + ' is missing BiomeSteamVentsEnabled')
    rules = read(RULES)
    if 'Instance.new' in rules or 'workspace' in rules or 'game:' in rules or 'Vector3' in rules:
        errors.append('SteamVentRules must stay pure data and functions (no Instances, no workspace, no Vector3)')

    # physics: the hop is a soft one next to the jump (Config gravity and jump power)
    gravity = float(re.search(r'^\s*Gravity = ([\d.]+),', config, re.M).group(1))
    jump = float(re.search(r'^\s*JumpPower = ([\d.]+),', config, re.M).group(1))
    up = float(re.search(r'up = ([\d.]+),', rules).group(1))
    hop_h, jump_h = up * up / (2 * gravity), jump * jump / (2 * gravity)
    if hop_h > 3 or hop_h > jump_h * .6:
        errors.append('the hop is %.2f studs high (jump %.2f): it must be soft' % (hop_h, jump_h))

    # budget: inside the weather particle budget (docs/107)
    looks = read('src/shared/WeatherLooks.luau')
    concurrent = int(re.search(r'Weather\.Budget=table\.freeze\(\{concurrent=(\d+)', looks).group(1))
    burst = int(re.search(r'burst = (\d+),', rules).group(1))
    warn_rate = float(re.search(r'warnRate = ([\d.]+),', rules).group(1))
    life = float(re.search(r'lifetime = ([\d.]+)\}', rules).group(1))
    peak = 6 * (burst + int(-(-warn_rate * life // 1)))
    if peak > concurrent * .05:
        errors.append('vent particles peak at %d, more than 5 %% of WeatherLooks.Budget.concurrent (%d)' % (peak, concurrent))

    # server service
    server = read(SERVER)
    start = server.find('function SteamVentService.start()')
    gate = server.find('if not Rules.enabled(Config) then return end')
    if start < 0 or gate < start or gate > server.find('task.spawn', start):
        errors.append('SteamVentService.start must return before touching anything when the flag is off')
    if server.count('Instance.new("Folder")') != 1 or server.count('Instance.new(') != 1:
        errors.append('SteamVentService creates exactly one Instance.new (the folder); the mounds are clones of the loaded MeshPart')
    for banned in ('ParticleEmitter', 'PointLight', 'Instance.new("Part")', 'CanCollide = true', 'Humanoid', 'TakeDamage', 'AssemblyLinearVelocity', 'ApplyImpulse'):
        if banned in server:
            errors.append('SteamVentService must not use ' + banned + ' (the effects are client side; the mounds never collide and never push)')
    for needle in ('t.Anchored, t.CanCollide, t.CanQuery, t.CanTouch, t.Massless = true, false, false, false, true',
                   'InsertService:LoadAsset(modelAsset)', 'InsertService:CreateMeshPartAsync("rbxassetid://" .. tostring(meshId)',
                   'art.VentMeshId', 'art.VentTextureId', 'if templateTried then return template end', 'ground.Y - Rules.SinkStuds + size.Y / 2',
                   'Food.lendFood(vent.top, T.reach, targets, T.lifetime, T.arc)', 'Food.returnLent()', 'Rules.present(now)', 'Rules.cycling(now)',
                   'Rules.treats(i, cycle)', 'hit.Normal.Y < .94', 'Enum.Material.Water', 'did not load', 'skippedLogged'):
        if needle not in server:
            errors.append('SteamVentService is missing ' + needle)

    # client
    client = read(CLIENT)
    gate = client.find('if not Rules.enabled(Config) then return end')
    if gate < 0 or gate > client.find('local player') or gate > client.find('Instance.new'):
        errors.append('the client script must return before any state is created when the flag is off')
    if client.count('Instance.new("ParticleEmitter")') != 1 or client.count('Instance.new("PointLight")') != 1:
        errors.append('the client makes exactly one emitter and one light per mound')
    for needle in ('Rules.hops(calm, p.X, p.Y, p.Z, at.X, base, at.Z, math.max(v.Y, 0), now - fx.lastHop)', 'local calm = Settings.calm()',
                   'root.AssemblyLinearVelocity = Vector3.new(v.X, Rules.hopUp(v.Y), v.Z)', 'humanoid.FloorMaterial == Enum.Material.Air',
                   'fx.emitter:Emit(Rules.burst(phone, calm))', 'Rules.cycling(now)', 'light.Brightness, light.Range, light.Shadows = 0, 10, false'):
        if needle not in client:
            errors.append('SteamVent.client is missing ' + needle)
    for banned in ('CurrentCamera', 'CameraShake', 'Humanoid.Health', 'TakeDamage', 'ApplyImpulse', 'BodyVelocity', 'Instance.new("LinearVelocity")', 'CFrame =', 'PivotTo', 'Instance.new("Part")'):
        if banned in client:
            errors.append('SteamVent.client must not use ' + banned + ' (no camera effect, no damage, only the vertical speed changes)')
    if len(re.findall(r'AssemblyLinearVelocity\s*=', client)) != 1:
        errors.append('the client sets the velocity in exactly one place (the hop)')

    # food: moved, never added
    food = read(FOOD)
    lend = between(food, '-- BD-1344 lend begin', '-- BD-1344 lend end')
    if not lend:
        errors.append('FoodService lend markers missing')
    for banned in ('makePickup(', 'Instance.new', 'table.insert(foods', ':Clone()', 'foods[', 'FoodCount', 'readyAt', 'hiddenFoods[', ':Destroy()'):
        if banned in lend:
            errors.append('the FoodService lend code must only MOVE foods; it uses ' + banned)
    for needle in ('PointGrid.query(grid', 'food.hidden or food.owner ~= nil or lentHome[food]', 'StarterFood', 'groundAt(target[1], target[2])',
                   'PointGrid.move(grid, food, home.part.X, home.part.Z)', 'for food in lentHome do lentRestore(food) end'):
        if needle not in lend:
            errors.append('FoodService lend code is missing ' + needle)
    for needle in ('lentRestore(food) -- BD-1344: an eaten treat respawns where the map put it',
                   'for food, home in lentHome do if now >= home.expires then lentRestore(food) end end',
                   'function FoodService.lendFood(', 'function FoodService.returnLent()'):
        if needle not in food:
            errors.append('FoodService is missing ' + needle)
    if food.count('lentRestore(food)') < 3:
        errors.append('FoodService must give a lent food back when eaten and when expired')

    boot = read('src/server/Bootstrap.server.luau')
    if 'require(script.Parent.SteamVentService).start()' not in boot:
        errors.append('Bootstrap does not start SteamVentService')
    rules_biome = read('src/shared/BiomeRules.luau')
    if 'flag = "BiomeSteamVentsEnabled"' not in rules_biome:
        errors.append('BiomeRules volcano rule must name BiomeSteamVentsEnabled')
    ci = read('.github/workflows/build-generated-place.yml')
    if 'python tools/verify_steam_vents.py --runner /tmp/luau/luau' not in ci:
        errors.append('CI does not run verify_steam_vents.py')
    if 'python tools/verify_steam_vents.py --runner /tmp/luau/luau' not in read('tools/ci_shard_times.json'):
        errors.append('ci_shard_times.json has no entry for verify_steam_vents.py')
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
    print('Steam vent checks passed: 6 vents on open ground, 40-60 s cycles with a 2 s glow before every puff, 3-5 treats moved (not added) from the food map, '
          'soft hop (none in calm motion), volcano only (storm-timed), +6 parts / +6 emitters in budget, flag gating, %d mutants caught, wiring' % len(MUTANTS))


if __name__ == '__main__':
    main()
