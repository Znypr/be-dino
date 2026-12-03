"""BD-1364 (docs/257 slice 1): proof of the scene transition kit rules (src/shared/TransitionRules.luau) in the pinned Luau runner,
plus wiring.

    python tools/verify_scene_transitions.py --runner <luau.exe>

1. The real module, run bare:
   - every recipe closes to fully covered, holds, and opens back to clear; cover never leaves 0..1; open-only starts covered and ends clear;
   - Reduce Motion (calm) always gets the short plain fade, whatever the moment;
   - the gate scrub is clear below closeFrom, fully closed at the end of the dwell, rises monotonically; calm cuts once at the end;
   - the iris radius is the half diagonal (plus margin) when open, 0 when closed, never negative; bad sizes give 0;
   - letterbox bars are 0 outside the cutscene, full in the middle, never above the fraction;
   - the swoop starts high and far, ends close, always looks at the dino, and ignores bad input;
   - the swoop plays only on the first run of a session and never with calm; a run start is only Sanctuary -> Active;
   - settle chases the target without overshoot and ignores bad dt.
2. Mutants: each broken copy must fail the same checks (proves the checks bite).
3. Wiring: Config ships the flag false once, the playtest profile turns it on, the client script and the gate hook are flag gated,
   the rules stay pure, the camera is handed back after the swoop.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/TransitionRules.luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


BODY = r'''
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
local function inRange(v) return v >= 0 and v <= 1 end

-- 1. recipes: close, hold, open; calm always wins
for name, rc in R.Recipes do
    local L = R.length(rc)
    assert(near(R.cover(rc, 0), 0), name .. ": starts clear")
    assert(near(R.cover(rc, rc.close + rc.hold * 0.5), 1), name .. ": covered in the hold")
    assert(near(R.cover(rc, L + 0.01), 0), name .. ": clear at the end")
    assert(near(R.openCover(rc, 0), 1), name .. ": open-only starts covered")
    assert(near(R.openCover(rc, rc.open + 0.01), 0), name .. ": open-only ends clear")
    local prev = 0
    for i = 0, 100 do
        local t = L * i / 100
        local c = R.cover(rc, t)
        assert(inRange(c), name .. ": cover out of range")
        if t <= rc.close then assert(c >= prev - 1e-9, name .. ": closing must not reopen") end
        prev = c
    end
end
assert(R.Recipes.iris.close + R.Recipes.iris.hold + R.Recipes.iris.open <= 1.3, "iris transition stays short")
for _, m in {"departIsland", "arriveIsland", "arriveHome", "nope", 5} do
    assert(R.recipe(m, true) == R.Recipes.calm, "calm always gets the calm fade")
end
assert(R.recipe("arriveIsland", false).kind == "iris", "island arrival is an iris")
assert(R.Recipes.calm.kind == "fade" and R.length(R.Recipes.calm) <= 0.3, "calm is a short plain fade")
assert(R.cover(R.Recipes.iris, 0/0) == 0, "NaN time is clear")

-- gate scrub
assert(R.gateCover(0, false) == 0 and R.gateCover(R.Gate.closeFrom, false) == 0, "clear until closeFrom")
assert(near(R.gateCover(1, false), 1), "closed at the end of the dwell")
assert(R.gateCover(R.Gate.closeFrom + 0.01, false) < 0.01, "the close starts gently, no jump at closeFrom")
assert(R.Gate.closeFrom >= 0.5, "most of the dwell stays clear")
local g = 0
for i = 0, 100 do local v = R.gateCover(i / 100, false) assert(v >= g - 1e-9 and inRange(v), "gate cover rises") g = v end
assert(R.gateCover(0.95, true) == 0 and R.gateCover(1, true) == 1, "calm: one cut at the end")
assert(R.gateCover(0/0, false) == 0, "NaN progress is clear")

-- settle
local s = 0
for _ = 1, 200 do local n = R.settle(s, 1, 1/60) assert(n >= s and n <= 1, "settle never overshoots") s = n end
assert(s == 1, "settle reaches the target")
assert(R.settle(0.4, 1, 0/0) == 0.4 and R.settle(0.4, 1, -1) == 0.4, "bad dt keeps the value")

-- iris radius
local half = math.sqrt(1920^2 + 1080^2) / 2
assert(R.irisRadius(0, 1920, 1080) >= half, "open iris clears the corners")
assert(R.irisRadius(1, 1920, 1080) == 0, "closed iris is 0")
assert(R.irisRadius(5, 1920, 1080) == 0 and R.irisRadius(-3, 1920, 1080) >= half, "cover is clamped")
assert(R.irisRadius(0.5, 0/0, 1080) == 0, "bad size is 0")

-- letterbox
local F = R.Letterbox.fraction
assert(R.letterbox(0, 1.6) == 0 and R.letterbox(1.6, 1.6) == 0 and R.letterbox(-1, 1.6) == 0, "no bars outside")
assert(near(R.letterbox(0.8, 1.6), F), "full bars in the middle")
assert(R.letterbox(1.6 - 0.01, 1.6) < F * 0.2 and R.letterbox(0.01, 1.6) < F * 0.2, "bars slide in and out")
local half1 = R.openCover(R.Recipes.iris, R.Recipes.iris.open * 0.25)
assert(half1 > 0.05 and half1 < 0.95 and R.openCover(R.Recipes.iris, R.Recipes.iris.open * 0.9) < half1, "opening gets clearer over time")
for i = 0, 100 do local v = R.letterbox(1.6 * i / 100, 1.6) assert(v >= 0 and v <= F + 1e-9, "bars never above the fraction") end
assert(F > 0 and F <= 0.15, "bars stay thin")

-- swoop
local root = {x = 10, y = 5, z = -20}
local e0, t0 = R.swoopCamera(0, root, {x = 0, z = -1})
local e1, t1 = R.swoopCamera(R.Swoop.seconds, root, {x = 0, z = -1})
assert(e0 and e1 and t0 and t1, "swoop gives a camera")
local function dist(a, b) return math.sqrt((a.x-b.x)^2 + (a.y-b.y)^2 + (a.z-b.z)^2) end
assert(e0.y > e1.y and dist(e0, root) > dist(e1, root) * 2, "starts high and far, ends close")
assert(e1.z > root.z, "the camera ends BEHIND a dino facing -Z")
assert(near(t0.x, root.x) and near(t0.z, root.z) and t0.y > root.y, "always looks at the dino")
local en, tn = R.swoopCamera(0.5, {x = 0/0, y = 0, z = 0}, nil)
assert(en == nil and tn == nil, "bad root gives no camera")
local ez = R.swoopCamera(0.5, root, {x = 0, z = 0})
assert(ez ~= nil, "zero facing falls back to a default")
assert(R.Swoop.seconds <= 2, "the swoop stays short")
-- the swoop ends exactly at the measured follow camera offset (Studio 2026-12-03: a fixed end snapped 5 studs)
local eF = R.swoopCamera(R.Swoop.seconds, root, {x = 0, z = -1}, {back = 11, up = 7})
assert(near(eF.z - root.z, 11, 1e-6) and near(eF.y - root.y, 7, 1e-6), "ends at the measured follow offset")
local eS = R.swoopCamera(0, root, {x = 0, z = -1}, {back = 11, up = 7})
assert(near(eS.z - root.z, R.Swoop.from.back, 1e-6), "still starts high and far with a measured end")
local cl = R.swoopEnd({back = 500, up = -9})
assert(cl.back == R.Swoop.toMax.back and cl.up == R.Swoop.toMin.up, "a crazy measured offset is clamped")
assert(R.swoopEnd(nil) == R.Swoop.to and R.swoopEnd({back = 0/0, up = 3}) == R.Swoop.to, "no measurement: the default end")
-- a hitch never skips the glide
assert(near(R.swoopStep(0, 0.9), R.Swoop.maxStep) and near(R.swoopStep(0.2, 1/60), 0.2 + 1/60), "one frame moves at most maxStep")
assert(R.swoopStep(0.3, 0/0) == 0.3 and R.swoopStep(0.3, -1) == 0.3, "bad dt does not move")
assert(R.Swoop.maxStep <= 0.1, "maxStep stays small")

-- when
assert(R.swoopWanted(false, 1) and not R.swoopWanted(false, 2) and not R.swoopWanted(true, 1), "first run only, never calm")
assert(R.isRunStart("Sanctuary", "Active") and not R.isRunStart("Active", "Ending") and not R.isRunStart(nil, "Active")
    and not R.isRunStart("Settled", "Active"), "only Sanctuary -> Active")
-- BD-1377 going home
local fade = R.recipe("arriveHome", false)
assert(fade.kind == "fade" and fade.color == "cream", "home is the cream fade (like hub travel)")
local cd = R.homeCloseDelay(2, fade)
assert(near(cd + fade.close + R.Home.lead, 2), "fully covered a little before the 2 s respawn")
assert(R.homeCloseDelay(0, fade) == 0 and R.homeCloseDelay(0/0, fade) == 0, "never a negative or NaN delay")
assert(R.closeCover(fade, 0) == 0 and R.closeCover(fade, fade.close) == 1 and R.closeCover(fade, 99) == 1, "close holds covered")
local cprev = 0
for i = 0, 50 do local v = R.closeCover(fade, fade.close * i / 50) assert(v >= cprev - 1e-9 and inRange(v), "closing only rises") cprev = v end
assert(R.closeCover(R.Recipes.calm, 0.04) > 0, "calm still fades")
assert(R.closeCover(fade, fade.close * 0.5) < 0.3, "the close starts gently (ease in)")
assert(R.isRunSettled("Ending", "Settled") and R.isRunSettled("Active", "Settled") and not R.isRunSettled("Settled", "Settled")
    and not R.isRunSettled("Active", "Ending"), "only the change to Settled sends the dino home")
assert(R.Home.timeout >= 3 and R.Home.timeout <= 10, "the cover always lets go within a few seconds")
assert(R.Moments.arriveHome.built == true, "home moment is built")
-- BD-1367 first-join intro
local I = R.Intro
assert(#I.order == 3 and I.order[1] == "volcano" and I.order[2] == "giant_tree" and I.order[3] == "lagoon_arch", "volcano, giant tree, lagoon arch")
assert(I.volcano.size > 0 and I.volcano.aim > 0 and I.volcano.aim <= 1, "volcano aim inside the cone")
assert(R.Swoop.maxStep >= 0.08, "maxStep keeps real time at 10+ fps (Studio 2026-12-03: 0.05 stretched the intro)")
assert(R.introWanted(false, 1, true, false), "a starter on the first run gets it")
assert(not R.introWanted(true, 1, true, false) and not R.introWanted(false, 2, true, false) and not R.introWanted(false, 1, false, false)
    and not R.introWanted(false, 1, true, true) and not R.introWanted(false, 1, nil, false), "never calm, a later run, a returning player or a streamed world")
assert(near(R.introLength(3), 3 * I.shotSeconds) and R.introLength(0) == 0 and R.introLength(0/0) == 0, "length")
assert(R.introLength(3) + R.Swoop.seconds <= 6.5, "the whole intro stays short")
local s1, u1 = R.introShot(0, 3) assert(s1 == 1 and u1 == 0, "starts on shot 1")
local s2, u2 = R.introShot(I.shotSeconds * 1.5, 3) assert(s2 == 2 and near(u2, 0.5), "middle of shot 2")
local s3 = R.introShot(R.introLength(3) - 1e-3, 3) assert(s3 == 3, "last shot to the end")
assert(R.introShot(R.introLength(3), 3) == nil and R.introShot(-1, 3) == nil and R.introShot(0.5, 0) == nil, "no shot outside")
assert(R.introDip(0, 3) == 0 and R.introDip(I.shotSeconds * 0.5, 3) == 0, "clear in the middle of a shot and at the start")
for k = 1, 3 do assert(near(R.introDip(k * I.shotSeconds, 3), 1), "fully covered on cut " .. k) end
assert(R.introDip(I.shotSeconds + I.dip * 0.5, 3) > 0 and R.introDip(I.shotSeconds + I.dip * 1.01, 3) == 0, "the dip is short")
assert(R.introDip(1, 0) == 0, "no intro, no dip")
local anchor = {x = 0, y = 20, z = 480, size = 40}
local ea, ta = R.shotCamera(anchor, {x = 0, z = 30}, 0.5)
assert(ea and ta and near(ta.x, 0) and near(ta.z, 480), "looks at the landmark")
assert(ea.z < anchor.z and ea.y > anchor.y, "stands on the island side, above it")
local dEye = math.sqrt((ea.x - anchor.x)^2 + (ea.z - anchor.z)^2)
assert(near(dEye, 40 * I.distK + I.distBase, 1e-6), "distance from the size")
local e0a = R.shotCamera(anchor, {x = 0, z = 30}, 0)
local e1a = R.shotCamera(anchor, {x = 0, z = 30}, 1)
assert(math.abs(e0a.x - e1a.x) > 5, "the camera drifts during a shot")
local big = R.shotCamera({x = 0, y = 0, z = 0, size = 5000}, {x = 100, z = 0}, 0.5)
assert(big.x <= I.sizeMax * I.distK + I.distBase + 1e-6, "a huge landmark never throws the camera out to sea")
assert(R.shotCamera({x = 0/0, y = 0, z = 0}, nil, 0) == nil, "bad anchor gives no camera")
assert(R.shotCamera({x = 5, y = 0, z = 5}, {x = 5, z = 5}, 0.5) ~= nil, "anchor on the centre still works")
print("scene transitions ok")
'''

MUTANTS = [
    ('calm ignored', 'if calm == true then return R.Recipes.calm end', ''),
    ('hold half covers', 'if tt < recipe.hold then return 1 end', 'if tt < recipe.hold then return 0.5 end'),
    ('open runs backwards', '    return 1 - R.easeOut(tt / recipe.open)\nend', '    return R.easeOut(tt / recipe.open)\nend'),
    ('gate jumps at closeFrom', 'local u = (p - from) / (1 - from)', 'local u = p'),
    ('gate calm slow close', 'if calm == true then return if u >= 1 then 1 else 0 end', 'if false then return 0'),
    ('iris too small', 'local half = math.sqrt((w :: number) ^ 2 + (h :: number) ^ 2) / 2 + 4', 'local half = math.min(w :: number, h :: number) / 2'),
    ('settle overshoots', 'local v = s + (g - s) * k', 'local v = s + (g - s) * k * 8'),
    ('bars never slide out', 'if left < L.outSeconds then', 'if false then'),
    ('swoop every run', 'return calm ~= true and runsThisSession == 1\nend', 'return calm ~= true\nend'),
    ('swoop in front', 'local eye = {x = root.x - fx * back, y = root.y + up, z = root.z - fz * back}', 'local eye = {x = root.x + fx * back, y = root.y + up, z = root.z + fz * back}'),
    ('measured end ignored', '    local finish = R.swoopEnd(to)\n', '    local finish = S.to\n'),
    ('measured end not clamped', 'return {back = math.clamp(measured.back, S.toMin.back, S.toMax.back), up = math.clamp(measured.up, S.toMin.up, S.toMax.up)}', 'return {back = measured.back, up = measured.up}'),
    ('hitch skips the glide', 'return base + math.min(dt :: number, R.Swoop.maxStep)', 'return base + (dt :: number)'),
    ('home covers late', 'return math.max(0, d - recipe.close - R.Home.lead)', 'return math.max(0, d)'),
    ('close is linear', '    return R.easeIn((t :: number) / recipe.close)\nend', '    return (t :: number) / recipe.close\nend'),
    ('settled repeats', 'return after == "Settled" and before ~= "Settled"', 'return after == "Settled"'),
    ('home is an iris', 'arriveHome = table.freeze({recipe = "fade"', 'arriveHome = table.freeze({recipe = "iris"'),
    ('intro for everyone', 'return calm ~= true and runsThisSession == 1 and starter == true and streaming ~= true', 'return calm ~= true and runsThisSession == 1'),
    ('no dip at cuts', 'local v = 1 - math.abs((t :: number) - cut) / R.Intro.dip', 'local v = 0'),
    ('camera on the sea side', 'local dx, dz = cx - anchor.x, cz - anchor.z', 'local dx, dz = anchor.x - cx, anchor.z - cz'),
    ('no drift', 'local a = base + math.rad(I.drift) * (clamp01(u) - 0.5)', 'local a = base'),
    ('size not clamped', 'math.min(anchor.size :: number, I.sizeMax)', '(anchor.size :: number)'),
    ('shots off by one', 'local index = math.floor((t :: number) / s) + 1', 'local index = math.floor((t :: number) / s)'),
    ('any state starts a run', 'return before == "Sanctuary" and after == "Active"', 'return after == "Active"'),
]


def luau(runner, rules_text):
    script = 'local R = (function()\n' + rules_text + '\nend)()\n' + BODY
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'scene.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'scene transitions ok' in out.stdout, (out.stdout + out.stderr).strip()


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
    if len(re.findall(r'^    SceneTransitionsEnabled = false,$', config, re.M)) != 1:
        errors.append('Config.SceneTransitionsEnabled must ship false exactly once')
    for needle in ('_flag_off("SceneTransitionsEnabled",', 'Rule("SceneTransitionsEnabled", "set", True,', '("SceneTransitionsEnabled", "BD-1364'):
        if needle not in profiles:
            errors.append('release_profiles.py is missing ' + needle)
    if '"SceneTransitionsEnabled"' not in read('tools/release_playtest.py'):
        errors.append('release_playtest.py FLAG_KEYS is missing SceneTransitionsEnabled')
    rules = read(RULES)
    for bad in ('Instance.new', 'workspace', 'game:', 'require('):
        if bad in rules:
            errors.append('TransitionRules must stay pure (found %s)' % bad)
    client = read('src/client/SceneTransitions.client.luau')
    if 'if (Config :: any).SceneTransitionsEnabled ~= true then return end' not in client:
        errors.append('SceneTransitions.client must return at once while the flag is off')
    for needle in ('if watched[character] then return end', 'R.isRunStart(last, now)', 'R.isRunSettled(last, now)',
                   'Kit.close("arriveHome", R.Home.timeout)', 'Kit.arrive("arriveHome", false)', 'if goingHome and player.Character == character then',
                   'if character ~= nil and goingHome then task.spawn(arriveHome, character) end', 'R.swoopWanted(Settings.calm(), runs)', 'Kit.arrive("arriveIsland"',
                   'R.introWanted(Settings.calm(), runs, Private.num("StarterRun") == 1, workspace.StreamingEnabled)',
                   'while not Private.isReady() and waited < 1.5 do', 'if hit and hit.Instance == workspace.Terrain then',
                   'local mesh = workspace:FindFirstChild(LandmarkMesh[id], true)'):
        if needle not in client:
            errors.append('SceneTransitions.client is missing ' + needle)
    kit = read('src/client/SceneKit.luau')
    for needle in ('local function enabled(): boolean return (Config :: any).SceneTransitionsEnabled == true end',
                   'if not enabled() then return end', 'if skip then t = total end',
                   'camera.CameraType = if prevType and prevType ~= Enum.CameraType.Scriptable then prevType else Enum.CameraType.Custom',
                   'gui.ResetOnSpawn', 'cover.Active = false', 'local finish = R.swoopEnd(follow)', 't = R.swoopStep(t, dt)',
                   'dt = RunService.RenderStepped:Wait()', 'measureFollow()',
                   'if doSwoop and playing == mine and camera and camera.CameraType == Enum.CameraType.Scriptable then',
                   'task.delay(timeout, function()', 'draw(recipe, R.closeCover(recipe, t))',
                   'local doSwoop = (swoop or shots > 0) and not calm', 'math.max(R.openCover(recipe, t), R.introDip(t, shots))',
                   'eye, target = R.shotCamera(anchors[shot], intro and intro.center, along)', 'R.swoopCamera(t - introLen,',
                   'camera:GetPropertyChangedSignal("CameraType"):Connect(function()', 'if guard then guard:Disconnect() end'):
        if needle not in kit:
            errors.append('SceneKit is missing ' + needle)
    if kit.count('if not enabled() then return end') < 2 or kit.count('if not enabled() or started then return end') != 1:
        errors.append('every SceneKit entry point must return while the flag is off')
    gate = read('src/client/HubGateClient.luau')
    if 'if (Config :: any).SceneTransitionsEnabled == true then require(script.Parent:WaitForChild("SceneKit")) else nil' not in gate:
        errors.append('HubGateClient must load SceneKit only with the flag on')
    if 'if scene then scene.gate(if show then progress else 0) end' not in gate:
        errors.append('HubGateClient must feed the gate progress (0 when the bar is hidden)')
    if 'verify_scene_transitions.py' not in read('.github/workflows/build-generated-place.yml'):
        errors.append('the CI workflow must run tools/verify_scene_transitions.py')
    return errors


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    errors = static_checks() + run(args.runner)
    if errors:
        print('verify_scene_transitions: FAIL')
        for e in errors:
            print('  - ' + e)
        return 1
    print('verify_scene_transitions: ok (%d mutants killed)' % len(MUTANTS))
    return 0


if __name__ == '__main__':
    sys.exit(main())
