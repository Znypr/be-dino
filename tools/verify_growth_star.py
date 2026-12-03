#!/usr/bin/env python3
"""BD-1283 slice 1 (docs/245 #2 "growth as the star"): the bigger SIZE plate with the size word now and the next one, the step-to-step bar
and the ONE "GROWN!" call-out per step behind Config.GrowthStarEnabled (src/client/PhoneHud.client.luau, rules in
src/shared/GrowthStarRules.luau, the plate and call-out rects in src/shared/PhoneHudLayout.luau).

Runs the REAL GrowthStarRules, PlayCuesRules, HudRules and PhoneHudLayout in the pinned Luau runtime and checks:
  * ONE size ladder: the steps are exactly PlayCuesRules.Milestones (the BD-1231 "Bigger!" / "Big dino!" / "Huge!" / "Giant!" quarters of
    the SIZE bar) after the start word, same thresholds, same order; short upper-case plate words (docs/72); the call-out word under
    GROWN! is that milestone's own word in capitals ("GIANT!"), so the plate and the call-out never name a size differently;
  * stepFor / plate words, fill 0..1 rising inside a step (HudRules.barFill), the top step reads MAX with a full bar, bad input = the first step;
  * grown(): only a rise into a new step in a run counts (not the first reading, not a reset, not outside a run), several steps = one call-out,
    and it fires exactly where PlayCuesRules.milestone() would;
  * pulseKeys: a 0.5 s pulse that overshoots and settles at 1; nothing under Reduce Motion;
  * the star layout on every phone / desktop canvas of verify_phone_hud: no layout problem, the plate bigger than the old one and at most 46 %
    wide, room for the track between the two word boxes, and the GROWN! call-out never touches the hint line, the toast lane or any HUD piece.
Source guards: the flag ships false, off in the default profile, ON in playtest, the rehearsal list and the playtest manifest; PhoneHud only
reads the rules with the flag; GrowthPop's word banner stays quiet only with this flag (one call-out per step); Reduce Motion, the existing
level_up cue (no new sound), Kit.stroke outline, a new character never pops, an older call-out never hides a newer one.
Mutants: each guard and each rule / layout check must fail when broken.
Usage: python tools/verify_growth_star.py --runner luau.exe"""
from pathlib import Path
import argparse
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CLIENT = 'src/client/PhoneHud.client.luau'
POP = 'src/client/GrowthPop.client.luau'
RULES = 'src/shared/GrowthStarRules.luau'
CUES = 'src/shared/PlayCuesRules.luau'
CANVASES = [(1029, 444), (873, 357), (667, 339), (1013, 406), (857, 319)]  # verify_phone_hud's phone canvases
DESKTOP = [(1274, 423), (1920, 1000)]
REQUIRES = ('local Cues = require(script.Parent.PlayCuesRules)', 'local Hud = require(script.Parent.HudRules)')


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local function near(a, b, e) return math.abs(a - b) <= (e or 1e-6) end

-- one ladder: the PlayCuesRules milestones, read not copied
local steps = R.Steps
check(#steps == #C.Milestones + 1 and steps[1].fill == 0 and steps[1].word == R.StartWord, "start word, then one step per milestone")
for i, m in C.Milestones do
    local s = steps[i + 1]
    check(s.fill == m.fill and s.banner == m.word and s.word == m.plate, "step " .. i .. " is milestone " .. m.word)
    check(R.calloutWord(i + 1) == string.upper(m.word), "the call-out word is the milestone word: " .. m.word)
end
check(R.calloutWord(1) == "" and R.calloutWord(99) == "", "no call-out word for the start or a bad step")
for i, s in steps do
    if i > 1 then check(s.fill > steps[i - 1].fill, "fills rise strictly: " .. s.word) end
    check(#s.word >= 3 and #s.word <= 6 and string.find(s.word, "^%u+$") ~= nil, "short upper-case plate word: " .. s.word)
end
check(#R.TopWord <= 5 and R.GrownWord == "GROWN!", "MAX and GROWN! words")
check(R.longestWord() == 6, "longest plate word is 6 letters")
local function growthAt(fill) -- inverse of HudRules.barFill
    local s = 1 + fill * (H.sizeFor(H.BarFullGrowth) - 1)
    return 50 * (s * s - 1)
end
-- steps and plate
check(R.stepFor(0) == 1 and R.stepFor(nil) == 1 and R.stepFor(0 / 0) == 1 and R.stepFor(-5) == 1 and R.stepFor("x") == 1 and R.stepFor(math.huge) == 1, "bad input = first step")
for i, s in steps do
    local g = growthAt(s.fill)
    check(R.stepFor(g + 1e-6) == i, "exactly on a step: " .. s.word)
    if i > 1 then check(R.stepFor(g - 0.05) == i - 1, "just below a step: " .. s.word) end
end
local a, b, f = R.plate(0)
check(a == R.StartWord and b == steps[2].word and f == 0, "start: SMALL -> BIGGER, empty bar")
a, b, f = R.plate(1e6)
check(a == steps[#steps].word and b == R.TopWord and f == 1, "top: GIANT -> MAX, full bar")
for i = 1, #steps - 1 do
    local g0, g1 = growthAt(steps[i].fill), growthAt(steps[i + 1].fill)
    local last = -1
    for k = 0, 9 do
        local w1, w2, fill = R.plate(g0 + 1e-6 + (g1 - g0) * k / 10)
        check(w1 == steps[i].word and w2 == steps[i + 1].word, "words inside step " .. steps[i].word)
        check(fill >= 0 and fill <= 1 and fill > last, "fill rises 0..1 inside step " .. steps[i].word)
        last = fill
    end
end
-- grown: the same moments as the BD-1231 milestone banner
local g2 = growthAt(steps[2].fill)
check(R.grown(nil, g2, true) == nil, "first reading never pops")
check(R.grown(g2 - 1, g2 + 0.01, false) == nil, "outside a run never pops")
check(R.grown(g2 + 5, 0, true) == nil, "a new run (reset) never pops")
check(R.grown(g2 - 1, g2 - 0.5, true) == nil, "growing inside a step: no pop")
check(R.grown(g2 - 1, g2 + 0.01, true) == 2, "growing into a step pops")
check(R.grown(0, 1e6, true) == #steps, "several steps at once = one call-out at the newest")
check(R.grown("x", g2, true) == nil and R.grown(0, nil, true) == nil, "bad input never pops")
for g = 0, 70, 0.5 do
    local mine = R.grown(g, g + 0.5, true)
    local theirs = C.milestone(H.barFill(g), H.barFill(g + 0.5))
    check((mine ~= nil) == (theirs ~= nil), "same step moments as PlayCuesRules.milestone at " .. g)
    if mine and theirs then check(R.calloutWord(mine) == string.upper(theirs), "same word as the milestone banner at " .. g) end
end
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
            for _, timers in {0, 3} do
                local p = {W = W, H = Hc, touch = touch, tiles = tiles, chomp = chomp, timers = timers, inset = if touch then 36 else 58}
                local old = L.compute(p)
                check(old.grown == nil, "flag off: no call-out rect")
                p.star = true
                local lay = L.compute(p)
                local tag = string.format("%dx%d tiles=%d chomp=%s timers=%d", W, Hc, tiles, tostring(chomp), timers)
                for _, problem in L.problems(lay) do check(false, tag .. ": " .. problem) end
                local plate = lay.sizePlate
                check(plate.w >= old.sizePlate.w and plate.h > old.sizePlate.h, tag .. ": the star plate is bigger")
                check(plate.w <= W * 0.46 + 0.01, tag .. ": at most 46 % wide (docs/245 40-48 %)")
                check(lay.text.sizeWord >= old.text.sizeWord, tag .. ": the words are not smaller")
                local wordW = R.longestWord() * L.CharW * lay.text.sizeWord + 2 * L.Stroke.word + lay.unit
                local track = plate.w - 2 * (lay.unit * 1.5 + wordW)
                check(track >= plate.w * 0.2, tag .. ": the track keeps a fifth of the plate between the two words")
                local g = lay.grown
                check(g ~= nil and not L.overlaps(g, lay.hint) and not L.overlaps(g, lay.sizePlate), tag .. ": GROWN! never on the hint line or the plate")
                check(g ~= nil and not L.overlaps(g, lay.lane), tag .. ": GROWN! never on the toast lane")
                for _, piece in L.persistent(lay) do check(g ~= nil and not L.overlaps(g, piece.rect), tag .. ": GROWN! never on " .. piece.name) end
                check(g ~= nil and g.h >= math.ceil(lay.text.grown * 1.15) + math.ceil(lay.text.grownSize * 1.15), tag .. ": both call-out lines fit")
            end
        end
    end
end
for _, c in Phones do run(c[1], c[2], true) end
for _, c in Desktops do run(c[1], c[2], false) end
if #fails > 0 then for _, x in fails do print("FAIL: " .. x) end error("growth star checks failed") end
print("growth star passed")
'''

GUARDS = [
    # (file, needle, what it protects)
    (CLIENT, 'local Star = if (Config :: any).GrowthStarEnabled == true then require(Shared:WaitForChild("GrowthStarRules")) else nil', 'flag off: the rules are never read'),
    (CLIENT, 'inset = if gui.IgnoreGuiInset then 0 else GuiService:GetGuiInset().Y, star = Star ~= nil})', 'the star layout only with the flag'),
    (CLIENT, 'local motion = Theme.MotionEnabled', 'Reduce Motion decides the pulse'),
    (CLIENT, 'scale.Scale = if motion then Star.PulseFrom else 1', 'Reduce Motion: the call-out shows at full size'),
    (CLIENT, 'for _, key in Star.pulseKeys(motion) do', 'the pulse comes from the rules'),
    (CLIENT, 'if Sfx then Sfx.playCue(Star.Sound) end', 'the existing cue, through Sfx'),
    (CLIENT, 'if line then line.Thickness = Kit.stroke(size) end', 'the call-out has the Kit.stroke outline'),
    (CLIENT, 'running and character == lastStarCharacter', 'a new character (respawn) never pops'),
    (CLIENT, 'if seq ~= grownSeq then return end', 'an older call-out never hides a newer one'),
    (CLIENT, 'fill = stepFill', 'the bar fills step to step'),
    (CLIENT, 'place(grownBox :: Frame, g)', 'the call-out sits on the layout rect (under the hint)'),
    (CLIENT, ';(grownSize :: TextLabel).Text = Star.calloutWord(step)', 'the call-out names the size with the milestone word'),
    (POP, 'local starOwnsSteps = (Config :: any).GrowthStarEnabled == true and (Config :: any).PhoneHudZonesEnabled == true', 'GrowthPop knows the star plate owns the step call-out'),
    (POP, 'if milestone and not starOwnsSteps and not shownWords[milestone] and not menuOpen() then', 'one call-out per step: the word banner stays quiet with the flag'),
]


def scan(texts=None, rules=None):
    texts = texts or {}
    sys.path.insert(0, str(ROOT / 'tools'))
    import release_profiles as profiles
    cfg = read('src/shared/Config.luau')
    assert cfg.count('    GrowthStarEnabled = false,\n') == 1, 'the flag ships false, once'
    assert 'GrowthStarEnabled = true' in profiles.apply_profile(cfg, 'playtest')[0], 'ON in the playtest profile'
    assert 'GrowthStarEnabled' in [k for k, _ in profiles.REHEARSAL_ON], 'in the rehearsal list'
    assert profiles.verify_source(cfg, 'default').errors == [], 'default profile pins it off'
    assert '"GrowthStarEnabled"' in read('tools/release_playtest.py'), 'the playtest manifest records it'
    for path, needle, what in GUARDS:
        text = texts.get(path, read(path))
        assert needle in text, f'{path}: {what}'
    assert texts.get(CLIENT, read(CLIENT)).count('WaitForChild("GrowthStarRules")') == 1, 'PhoneHud reads the rules in one flagged place'
    rtext = read(RULES) if rules is None else rules
    for banned in ('game:GetService', 'Instance.new', 'rbxassetid'):
        assert banned not in rtext, f'GrowthStarRules: pure, no {banned}'
    assert rtext.count('require(') == len(REQUIRES) and all(r in rtext for r in REQUIRES), 'GrowthStarRules reads only PlayCuesRules and HudRules'
    assert 'GIANT' not in rtext and 'HUGE' not in rtext, 'GrowthStarRules holds no size words of its own (PlayCuesRules owns the ladder)'
    sfx = read('src/shared/Sfx.luau')
    assert '    level_up = {id = "rbxassetid://' in sfx, 'the level_up cue exists (no new sound)'
    for other in ('src/client/Bootstrap.client.luau', 'src/client/HudV2.luau', 'src/client/JuicePass.client.luau'):
        assert 'GrowthStar' not in read(other), f'{other} carries no growth-star code'


def mutants():
    broken = 0
    for path, needle, what in GUARDS:
        try:
            scan(texts={path: read(path).replace(needle, '-- removed')})
        except AssertionError:
            broken += 1
        else:
            raise SystemExit(f'mutant survived: {what}')
    for name, mutated in (('rules with a service', read(RULES) + '\nlocal s = game:GetService("Players")\n'),
                          ('rules with their own word', read(RULES).replace('Rules.StartWord = "SMALL"', 'Rules.StartWord = "SMALL" -- GIANT'))):
        try:
            scan(rules=mutated)
        except AssertionError:
            broken += 1
        else:
            raise SystemExit(f'mutant survived: {name}')
    print(f'{broken} mutants caught')


def run_luau(runner, rules_text, layout_text=None, cues_text=None):
    def table(items):
        return '{' + ','.join('{%d,%d}' % c for c in items) + '}'
    def module(name, body):
        return f'local {name}=(function()\n' + body.replace('export type', 'type') + '\nend)()\n'
    rules = rules_text.replace(REQUIRES[0], 'local Cues = C').replace(REQUIRES[1], 'local Hud = H')
    source = (module('C', cues_text if cues_text is not None else read(CUES)) + module('H', read('src/shared/HudRules.luau'))
              + module('R', rules) + module('L', layout_text if layout_text is not None else read('src/shared/PhoneHudLayout.luau'))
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
    for old, new in (('for _, m in Cues.Milestones do table.insert(steps, {word = m.plate, fill = m.fill, banner = m.word}) end',
                      'for _, m in Cues.Milestones do table.insert(steps, {word = m.plate, fill = m.fill * 0.9, banner = m.word}) end'),
                     ('if fill + 1e-9 >= step.fill then at = i end', 'if fill > step.fill + 0.05 then at = i end'),
                     ('if not running or typeof(previous) ~= "number"', 'if typeof(previous) ~= "number"'),
                     ('if after > before then return after end', 'if after ~= before then return after end'),
                     ('if nextStep == nil then return now.word, Rules.TopWord, 1 end', 'if nextStep == nil then return now.word, now.word, 1 end'),
                     ('return if s and s.banner then string.upper(s.banner) else ""', 'return if s then s.word else ""'),
                     ('if not motion then return {} end', '')):
        assert old in rules, f'rules mutant needle missing: {old}'
        good, _ = run_luau(args.runner, rules.replace(old, new))
        if good:
            raise SystemExit(f'rules mutant survived: {old}')
    layout = read('src/shared/PhoneHudLayout.luau')
    for old, new in (('if p.star then plateW = math.min(plateW, W - 2 * (chipsRight + u)) end', ''),
                     ('sizePlateStar = {h = 9.5, w = 64, gap = 1, word = 3.4, maxShare = 0.46}', 'sizePlateStar = {h = 7, w = 64, gap = 1, word = 3.4, maxShare = 0.46}'),
                     ('local SP = if p.star then S.sizePlateStar else S.sizePlate', 'local SP = S.sizePlate'),
                     ('out.grown = {x = (W - plateW) / 2, y = out.hint.y + out.hint.h + S.hint.gap * u, w = plateW, h = grownH}',
                      'out.grown = {x = (W - plateW) / 2, y = out.hint.y, w = plateW, h = grownH}')):
        assert old in layout, f'layout mutant needle missing: {old}'
        good, _ = run_luau(args.runner, rules, layout.replace(old, new))
        if good:
            raise SystemExit(f'layout mutant survived: {new}')
    cues = read(CUES)
    good, _ = run_luau(args.runner, rules, cues_text=cues.replace('{fill = 0.75, word = "Huge!", plate = "HUGE"}', '{fill = 0.75, word = "Huge!", plate = "HUGEST"}'))
    if not good:  # a renamed plate word must still pass: the rules read the table, they do not copy it
        raise SystemExit('the ladder is not read from PlayCuesRules')
    print('rules and layout mutants caught; the ladder follows PlayCuesRules')
