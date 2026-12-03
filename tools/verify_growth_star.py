#!/usr/bin/env python3
"""BD-1283 slice 1 (docs/245 #2 "growth as the star"): the bigger SIZE plate with the size word now and the next one, the step-to-step bar
and the "GROWN!" call-out behind Config.GrowthStarEnabled (src/client/PhoneHud.client.luau, rules in src/shared/GrowthStarRules.luau, the
plate size in src/shared/PhoneHudLayout.luau Spec.sizePlateStar).

Runs the REAL GrowthStarRules, HudRules, ScaleLadder and PhoneHudLayout in the pinned Luau runtime and checks:
  * the size ladder: starts at scale 1, rises strictly, ends at the growth cap (HudRules.MaxSize); steps tagged with a ScaleLadder stage sit
    exactly on that stage's scale; at least two new steps inside a normal run (HudRules.BarFullGrowth); short upper-case kid words (docs/72);
  * scaleFor is HudRules.sizeFor (the bar never disagrees with the body); growthFor is its inverse; stepFor / plate words, fill 0..1 rising
    inside a step, the top step reads MAX with a full bar, bad input = the first step;
  * grown(): only a rise into a new step in a run counts (not the first reading, not a reset, not outside a run), several steps = one call-out;
  * pulseKeys: a 0.5 s pulse that overshoots and settles at 1; nothing under Reduce Motion;
  * the star plate on every phone / desktop canvas of verify_phone_hud: no layout problem, bigger than the old plate, at most 46 % wide,
    room for the track between the two word boxes.
Source guards: the flag ships false, off in the default profile, ON in playtest, the rehearsal list and the playtest manifest; PhoneHud only
reads the rules with the flag; Reduce Motion, the existing level_up cue (no new sound), Kit.stroke outline, a new character never pops,
an older call-out never hides a newer one. Mutants: each guard and each rule check must fail when broken.
Usage: python tools/verify_growth_star.py --runner luau.exe"""
from pathlib import Path
import argparse
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CLIENT = 'src/client/PhoneHud.client.luau'
RULES = 'src/shared/GrowthStarRules.luau'
CANVASES = [(1029, 444), (873, 357), (667, 339), (1013, 406), (857, 319)]  # verify_phone_hud's phone canvases
DESKTOP = [(1274, 423), (1920, 1000)]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local function near(a, b, e) return math.abs(a - b) <= (e or 1e-6) end

-- the ladder
local steps = R.Steps
check(steps[1].scale == 1, "the ladder starts at scale 1")
check(steps[#steps].scale == H.MaxSize, "the ladder ends at the growth cap")
for i, s in steps do
    if i > 1 then check(s.scale > steps[i - 1].scale, "scales rise strictly: " .. s.word) end
    check(#s.word >= 3 and #s.word <= 5 and string.upper(s.word) == s.word and string.find(s.word, "^%u+$") ~= nil, "short upper-case kid word: " .. s.word)
    if s.stage then check(SL.stageScale(s.stage) == s.scale, "step " .. s.word .. " sits on ScaleLadder stage " .. s.stage) end
end
check(#R.TopWord <= 5 and R.GrownWord == "GROWN!", "MAX and GROWN! words")
check(R.longestWord() == 5, "longest plate word is 5 letters")
check(R.stepFor(H.BarFullGrowth) >= 3, "at least two new steps inside a normal run")
-- the body curve
for _, g in {0, 1, 10, 16, 35, 60, 65, 150, 400, 749, 750, 5000} do
    check(near(R.scaleFor(g), H.sizeFor(g)), "scaleFor = HudRules.sizeFor at " .. g)
end
for _, s in steps do check(near(R.scaleFor(R.growthFor(s.scale)), s.scale, 1e-9), "growthFor inverts scaleFor at " .. s.scale) end
-- steps and plate
check(R.stepFor(0) == 1 and R.stepFor(nil) == 1 and R.stepFor(0 / 0) == 1 and R.stepFor(-5) == 1 and R.stepFor("x") == 1 and R.stepFor(math.huge) == 1, "bad input = first step")
for i, s in steps do
    local g = R.growthFor(s.scale)
    check(R.stepFor(g) == i, "exactly on a step: " .. s.word)
    if i > 1 then check(R.stepFor(g - 0.01) == i - 1, "just below a step: " .. s.word) end
end
local a, b, f = R.plate(0)
check(a == "TINY" and b == "SMALL" and f == 0, "start: TINY -> SMALL, empty bar")
a, b, f = R.plate(1e6)
check(a == steps[#steps].word and b == R.TopWord and f == 1, "top: MEGA -> MAX, full bar")
for i = 1, #steps - 1 do
    local g0, g1 = R.growthFor(steps[i].scale), R.growthFor(steps[i + 1].scale)
    local last = -1
    for k = 0, 9 do
        local w1, w2, fill = R.plate(g0 + (g1 - g0) * k / 10)
        check(w1 == steps[i].word and w2 == steps[i + 1].word, "words inside step " .. steps[i].word)
        check(fill >= 0 and fill <= 1 and fill > last, "fill rises 0..1 inside step " .. steps[i].word)
        last = fill
    end
end
-- grown
local g2 = R.growthFor(steps[2].scale)
check(R.grown(nil, g2, true) == nil, "first reading never pops")
check(R.grown(g2 - 1, g2, false) == nil, "outside a run never pops")
check(R.grown(g2 + 5, 0, true) == nil, "a new run (reset) never pops")
check(R.grown(g2 - 1, g2 - 0.5, true) == nil, "growing inside a step: no pop")
check(R.grown(g2 - 1, g2, true) == 2, "growing into a step pops")
check(R.grown(0, 1e6, true) == #steps, "several steps at once = one call-out at the newest")
check(R.grown("x", g2, true) == nil and R.grown(0, nil, true) == nil, "bad input never pops")
-- pulse
check(#R.pulseKeys(false) == 0, "Reduce Motion: no pulse")
local keys = R.pulseKeys(true)
local total = 0
for _, k in keys do total += k.seconds end
check(#keys >= 2 and keys[1].scale > 1 and keys[#keys].scale == 1 and near(total, R.PulseSeconds), "pulse overshoots, settles at 1, lasts PulseSeconds")
check(R.PulseFrom < 1 and R.PulseSeconds == 0.5, "0.5 s pulse from small (docs/245)")
check(R.Sound == "level_up", "the existing level_up cue")
-- layout
local function run(W, Hc, touch)
    for _, tiles in {5, 3} do
        for _, chomp in {true, false} do
            local p = {W = W, H = Hc, touch = touch, tiles = tiles, chomp = chomp, timers = 3, inset = if touch then 36 else 58}
            local old = L.compute(p)
            p.star = true
            local lay = L.compute(p)
            local tag = string.format("%dx%d tiles=%d chomp=%s", W, Hc, tiles, tostring(chomp))
            for _, problem in L.problems(lay) do check(false, tag .. ": " .. problem) end
            local plate = lay.sizePlate
            check(plate.w >= old.sizePlate.w and plate.h > old.sizePlate.h, tag .. ": the star plate is bigger")
            check(plate.w <= W * 0.46 + 0.01, tag .. ": at most 46 % wide (docs/245 40-48 %)")
            check(lay.text.sizeWord >= old.text.sizeWord, tag .. ": the words are not smaller")
            local wordW = R.longestWord() * L.CharW * lay.text.sizeWord + 2 * L.Stroke.word + lay.unit
            local track = plate.w - 2 * (lay.unit * 1.5 + wordW)
            check(track >= plate.w * 0.25, tag .. ": the track keeps a quarter of the plate between the two words")
        end
    end
end
for _, c in Phones do run(c[1], c[2], true) end
for _, c in Desktops do run(c[1], c[2], false) end
if #fails > 0 then for _, x in fails do print("FAIL: " .. x) end error("growth star checks failed") end
print("growth star passed")
'''

GUARDS = [
    # (needle in PhoneHud, what it protects)
    ('local Star = if (Config :: any).GrowthStarEnabled == true then require(Shared:WaitForChild("GrowthStarRules")) else nil', 'flag off: the rules are never read'),
    ('inset = if gui.IgnoreGuiInset then 0 else GuiService:GetGuiInset().Y, star = Star ~= nil})', 'the star plate size only with the flag'),
    ('local motion = Theme.MotionEnabled', 'Reduce Motion decides the pulse'),
    ('scale.Scale = if motion then Star.PulseFrom else 1', 'Reduce Motion: the call-out shows at full size'),
    ('for _, key in Star.pulseKeys(motion) do', 'the pulse comes from the rules'),
    ('if Sfx then Sfx.playCue(Star.Sound) end', 'the existing cue, through Sfx'),
    ('line.Thickness = Kit.stroke(callout.TextSize)', 'the call-out has the Kit.stroke outline'),
    ('running and character == lastStarCharacter', 'a new character (respawn) never pops'),
    ('if seq ~= grownSeq then return end', 'an older call-out never hides a newer one'),
    ('fill = stepFill', 'the bar fills step to step'),
]


def scan(client=None, rules=None):
    sys.path.insert(0, str(ROOT / 'tools'))
    import release_profiles as profiles
    cfg = read('src/shared/Config.luau')
    assert cfg.count('    GrowthStarEnabled = false,\n') == 1, 'the flag ships false, once'
    assert 'GrowthStarEnabled = true' in profiles.apply_profile(cfg, 'playtest')[0], 'ON in the playtest profile'
    assert 'GrowthStarEnabled' in [k for k, _ in profiles.REHEARSAL_ON], 'in the rehearsal list'
    assert profiles.verify_source(cfg, 'default').errors == [], 'default profile pins it off'
    assert '"GrowthStarEnabled"' in read('tools/release_playtest.py'), 'the playtest manifest records it'
    text = read(CLIENT) if client is None else client
    for needle, what in GUARDS:
        assert needle in text, f'PhoneHud: {what}'
    assert text.count('WaitForChild("GrowthStarRules")') == 1,'PhoneHud reads the rules in one flagged place'
    rtext = read(RULES) if rules is None else rules
    for banned in ('game:GetService', 'Instance.new', 'rbxassetid', 'require('):
        assert banned not in rtext, f'GrowthStarRules: pure, no {banned}'
    sfx = read('src/shared/Sfx.luau')
    assert '    level_up = {id = "rbxassetid://' in sfx, 'the level_up cue exists (no new sound)'
    for other in ('src/client/Bootstrap.client.luau', 'src/client/HudV2.luau', 'src/client/JuicePass.client.luau'):
        assert 'GrowthStar' not in read(other), f'{other} carries no growth-star code'


def mutants():
    text = read(CLIENT)
    broken = 0
    for needle, what in GUARDS:
        try:
            scan(client=text.replace(needle, '-- removed'))
        except AssertionError:
            broken += 1
        else:
            raise SystemExit(f'mutant survived: {what}')
    try:
        scan(rules=read(RULES) + '\nlocal s = game:GetService("Players")\n')
    except AssertionError:
        broken += 1
    else:
        raise SystemExit('mutant survived: rules with a service')
    print(f'{broken} mutants caught')


def run_luau(runner, rules_text, layout_text=None):
    def table(items):
        return '{' + ','.join('{%d,%d}' % c for c in items) + '}'
    def module(name, body):
        return f'local {name}=(function()\n' + body.replace('export type', 'type') + '\nend)()\n'
    source = (module('R', rules_text) + module('H', read('src/shared/HudRules.luau')) + module('SL', read('src/shared/ScaleLadder.luau'))
              + module('L', layout_text if layout_text is not None else read('src/shared/PhoneHudLayout.luau'))
              + 'local Phones=' + table(CANVASES) + '\nlocal Desktops=' + table(DESKTOP) + '\n' + LUAU)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'growth_star.luau'
        path.write_text(source, encoding='utf-8')
        result = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
        return result.returncode == 0 and 'growth star passed' in result.stdout, result.stdout + result.stderr


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    args = parser.parse_args()
    scan()
    mutants()
    ok, out = run_luau(args.runner, read(RULES))
    print(out, end='')
    if not ok:
        sys.exit(1)
    rules = read(RULES)
    for old, new in (('{word = "HUGE", scale = 1.52, stage = "run"}', '{word = "HUGE", scale = 1.6, stage = "run"}'),
                     ('{word = "SMALL", scale = 1.15}', '{word = "SMALL", scale = 1.5}'),
                     ('return math.min(4, math.sqrt(1 + g / 50))', 'return math.min(4, math.sqrt(1 + g / 40))'),
                     ('if s + 1e-9 >= step.scale then at = i end', 'if s > step.scale then at = i end'),
                     ('if not running or typeof(previous) ~= "number"', 'if typeof(previous) ~= "number"'),
                     ('if after > before then return after end', 'if after ~= before then return after end'),
                     ('if nextStep == nil then return now.word, Rules.TopWord, 1 end', 'if nextStep == nil then return now.word, now.word, 1 end'),
                     ('if not motion then return {} end', ''),
                     ('{word = "GIANT", scale = 2, stage = "mid"}', '{word = "GIANTS", scale = 2, stage = "mid"}')):
        assert old in rules, f'rules mutant needle missing: {old}'
        good, _ = run_luau(args.runner, rules.replace(old, new))
        if good:
            raise SystemExit(f'rules mutant survived: {old}')
    layout = read('src/shared/PhoneHudLayout.luau')
    for old, new in (('if p.star then plateW = math.min(plateW, W - 2 * (chipsRight + u)) end', ''),
                     ('sizePlateStar = {h = 9.5, w = 64, gap = 1, word = 3.4, maxShare = 0.46}', 'sizePlateStar = {h = 7, w = 64, gap = 1, word = 3.4, maxShare = 0.46}'),
                     ('local SP = if p.star then S.sizePlateStar else S.sizePlate', 'local SP = S.sizePlate')):
        assert old in layout, f'layout mutant needle missing: {old}'
        good, _ = run_luau(args.runner, rules, layout.replace(old, new))
        if good:
            raise SystemExit(f'layout mutant survived: {new}')
    print('rules and layout mutants caught')
