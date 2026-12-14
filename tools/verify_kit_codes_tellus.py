"""BD-1525: offline checks for the Codes and Tell us! panels in the kit look (Config.KitMenusV2Enabled, owner 2026-12-14).

1. The flag exists and is off in Config; both panels are gated by it and keep their old path (the flag off leaves the old panel code, remotes and words).
2. client/CodesTellUsKit builds only through Shared/UiKit: no colour, outline, corner, gradient or font of its own (docs/267, docs/268, docs/271).
3. The pure helpers run in Luau: the 3 x 3 answers, the 140-letter clip and counter (= PlaytestFeedback.MaxTextLength), the send gate, the words.
4. Same remotes and server rules as today: the payload keys, the server results ("ok", "wait", "limit") and the code words from Shared/CodeRules.
5. Mutants: every static break below is caught.

    python tools/verify_kit_codes_tellus.py --runner /path/to/luau
"""
from pathlib import Path
import argparse, re, subprocess, sys, tempfile

ROOT = Path(__file__).resolve().parents[1]

BANNED = [
    (r'Color3\.(fromRGB|fromHex|new|fromHSV)\s*\(', 'a colour literal'),
    (r'Instance\.new\(\s*"(UIStroke|UICorner|UIGradient)"\s*\)', 'an outline / corner / gradient of its own'),
    (r'Enum\.Font\.', 'a font of its own'),
    (r'Font\.new\s*\(', 'a font of its own'),
    (r'TextStrokeTransparency', 'the old text stroke'),
    (r'UDim\.new\(\s*0\.5\s*,\s*0\s*\)', 'a pill corner'),
    (r'Theme\.decorate', 'Theme.decorate'),
    (r'\.(BackgroundColor3|TextColor3|ImageColor3|BorderColor3)\s*=', 'a colour set by hand'),
]
QUESTIONS = [('fun', 'Is it fun?', ['Not really', "It's OK", 'Love it!']),
             ('level', 'How hard?', ['Too easy', 'Just right', 'Too hard']),
             ('looks', 'Looks?', ['Not great', "It's OK", 'Awesome!'])]


def strip_comments(text):
    return '\n'.join(line.split('--', 1)[0] for line in text.splitlines())


def static_problems(kit, gifts, feedback, cfg, pf, rules):
    out = []
    # 1. the flag
    if '    KitMenusV2Enabled = false,' not in cfg:
        out.append('Config.KitMenusV2Enabled must exist and be false')
    for name, text in (('GiftsPanel', gifts), ('FeedbackClient', feedback)):
        if 'KitMenusV2Enabled == true' not in text:
            out.append(f'{name} is not gated by Config.KitMenusV2Enabled')
        if 'CodesTellUsKit' not in text:
            out.append(f'{name} does not use CodesTellUsKit')
    # the old path stays (flag off = today's panel)
    for needle in ('Chip.apply(panel, CREAM, LINE)', '"GiftsPanel"', 'Config.CodesEnabled ~= true then return end', 'action = "code"', 'action = "group"'):
        if needle not in gifts:
            out.append(f'GiftsPanel lost its old path: {needle}')
    for needle in ('PlaytestFeedbackEnabled', 'round(panel, 14)', 'Pick a face first!', 'UDim2.fromOffset(120, 48)', 'Rules.showButton'):
        if needle not in feedback:
            out.append(f'FeedbackClient lost its old path: {needle}')
    # 4. same remotes and rules
    if 'WaitForChild("CodeAction"' not in gifts or 'InvokeServer(request)' not in gifts:
        out.append('GiftsPanel must keep the CodeAction remote')
    if 'FireServer({fun = choice.fun, level = choice.level, looks = choice.looks, text = string.sub(box.Text, 1, Rules.MaxTextLength * 4)})' not in feedback:
        out.append('FeedbackClient must keep the same payload (fun, level, looks, text)')
    for word in ('"ok"', '"wait"', '"limit"'):
        if word not in feedback:
            out.append(f'FeedbackClient lost the server result {word}')
    for needle in ('"Thank you!"',):
        if needle not in feedback:
            out.append(f'FeedbackClient lost {needle}')
    if 'show(ask({action = "code"' not in gifts or 'tryCode' not in gifts:
        out.append('GiftsPanel must still send the typed code to the server')
    # 2. only through the kit
    code = strip_comments(kit)
    if 'require(Shared:WaitForChild("UiKit"))' not in kit:
        out.append('CodesTellUsKit does not build through Shared/UiKit')
    for pattern, why in BANNED:
        for m in re.finditer(pattern, code):
            out.append(f'CodesTellUsKit:{code.count(chr(10), 0, m.start()) + 1}: {why} ({m.group(0)})')
    for role in ('"blue"', '"purple"'):
        if role not in code:
            out.append(f'CodesTellUsKit lost the header colour {role}')
    for q, label, opts in QUESTIONS:
        for w in [label] + opts:
            if f'"{w}"' not in kit:
                out.append(f'CodesTellUsKit lost the word {w}')
    for w in ('Redeem!', 'Send!', 'Tell us more! (optional)', 'Got a code? Type it here!', 'New codes come with updates!'):
        if w not in kit:
            out.append(f'CodesTellUsKit lost the word {w}')
    m = re.search(r'MaxChars = (\d+)', kit)
    n = re.search(r'MaxTextLength = (\d+)', pf)
    if not m or not n or m.group(1) != n.group(1) or m.group(1) != '140':
        out.append('the kit box limit must be PlaytestFeedback.MaxTextLength (140)')
    # sizes: every tap target >= 44 px high, text >= 14 px
    buttons = re.findall(r'M\.button\(.*?, (\d+), [^,]+, [^,]+, (\d+), (\d+)\)\s*$', kit, re.M)
    if len(buttons) != 4:
        out.append(f'expected the 4 kit button calls (Redeem, Open, the answers, Send), found {len(buttons)}')
    for size, w, h in buttons:
        if int(h) < 44 or int(w) < 44 or int(size) < 14:
            out.append(f'a kit button is too small: {size}px words, {w} x {h}')
    for size in re.findall(r'M\.line\([^\n]*?, (\d+), "[a-z]+", ', kit):
        if int(size) < 14:
            out.append(f'kit text under 14 px: {size}')
    # the words the code box answers with come from the server / CodeRules, never from here
    if '"That code is not right."' in kit or 'C.Words' in kit:
        out.append('CodesTellUsKit must not carry answer words of its own (the server answers)')
    for key in ('applied', 'already', 'wrong', 'expired', 'slow'):
        if key + ' =' not in rules:
            out.append(f'CodeRules lost the answer {key}')
    return out


MUTANTS = [
    ('flag removed from GiftsPanel', 'gifts', 'KitMenusV2Enabled == true', 'KitMenusV2Enabled == false'),
    ('flag removed from FeedbackClient', 'feedback', 'KitMenusV2Enabled == true', 'KitMenusV2Enabled == false'),
    ('flag on in Config', 'cfg', '    KitMenusV2Enabled = false,', '    KitMenusV2Enabled = true,'),
    ('old Gifts panel dropped', 'gifts', 'Chip.apply(panel, CREAM, LINE)', 'nil'),
    ('old Tell us panel dropped', 'feedback', 'round(panel, 14)', 'nil'),
    ('payload changed', 'feedback', 'looks = choice.looks, text', 'looks = choice.looks, extra = 1, text'),
    ('colour literal', 'kit', 'return M\n', 'local c = Color3.fromRGB(1, 2, 3)\nreturn M\n'),
    ('own stroke', 'kit', 'return M\n', 'local s = Instance.new("UIStroke")\nreturn M\n'),
    ('own font', 'kit', 'return M\n', 'local f = Enum.Font.GothamBold\nreturn M\n'),
    ('colour by hand', 'kit', 'return M\n', 'panel.BackgroundColor3 = x\nreturn M\n'),
    ('limit changed', 'kit', 'MaxChars = 140', 'MaxChars = 200'),
    ('word lost', 'kit', '"Just right"', '"Okay"'),
    ('header colour lost', 'kit', '"purple", 460', '"green", 460'),
    ('own answer words', 'kit', 'return M\n', 'local x = "That code is not right."\nreturn M\n'),
    ('kit not required', 'kit', 'require(Shared:WaitForChild("UiKit"))', 'nil'),
    ('tiny button', 'kit', '"primary", M.Words.redeem, 20, 110, 98, 160, 44)', '"primary", M.Words.redeem, 20, 110, 98, 160, 30)'),
]

BODY = r'''
local K = KIT
-- the three questions, three answers each, in the mock's words
assert(#K.Questions == 3, "3 questions")
local want = {fun = {"Not really", "It's OK", "Love it!"}, level = {"Too easy", "Just right", "Too hard"}, looks = {"Not great", "It's OK", "Awesome!"}}
for _, q in K.Questions do
    assert(#q.options == 3, "3 answers for " .. q.key)
    for i, w in want[q.key] do assert(q.options[i] == w, q.key .. " answer " .. i) end
end
-- the keys are the server's payload keys
assert(K.Questions[1].key == "fun" and K.Questions[2].key == "level" and K.Questions[3].key == "looks", "payload keys")
-- clip + counter: 140 letters, whole letters
assert(K.MaxChars == 140 and K.MaxChars == PF.MaxTextLength, "limit = PlaytestFeedback.MaxTextLength")
assert(K.clip("hello") == "hello" and K.clip(string.rep("a", 500)) == string.rep("a", 140), "clip ascii")
local emoji = string.rep("\u{1F600}", 200)
local cut = K.clip(emoji)
assert(utf8.len(cut) == 140 and #cut == 560, "clip keeps whole letters")
assert(K.clip(string.rep("b", 10), 5) == string.rep("b", 5), "clip with a limit")
assert(K.counter("") == "0/140" and K.counter("abc") == "3/140" and K.counter(cut) == "140/140", "counter")
-- the send gate (same rule as PlaytestFeedback.sanitize: one answer or some words)
assert(not K.canSend({}, "") and not K.canSend({fun = 0, level = 0, looks = 0}, ""), "empty is no send")
assert(K.canSend({fun = 2}, "") and K.canSend({looks = 3}, "") and K.canSend({}, "nice"), "an answer or words send")
assert(not K.canSend({fun = 4}, "") and not K.canSend({fun = -1}, ""), "out of range is no send")
local payload = {fun = 3, level = 0, looks = 0, text = ""}
assert(PF.sanitize(payload) ~= nil and PF.sanitize({fun = 0, level = 0, looks = 0, text = ""}) == nil, "the server rule agrees")
-- the words
assert(K.Words.redeem == "Redeem!" and K.Words.send == "Send!" and K.Words.codesHeader == "Codes" and K.Words.tellHeader == "Tell us!", "words")
assert(K.Words.pickFirst == "Tap an answer first!" and K.Words.codesHint == "New codes come with updates!", "hint words")
print("Kit codes + tell us passed")
'''


def run_luau(runner, kit, pf):
    # The kit file only needs `game:GetService(...):WaitForChild(...)` and `require(...)` at its top level; the builders run in Studio.
    stub = ('local node = {}\nnode.WaitForChild = function() return node end\n'
            'local game = {GetService = function() return node end}\n'
            'local function require(_) return {} end\n')
    with tempfile.TemporaryDirectory() as d:
        p = Path(d) / 't.luau'
        p.write_text(f'local PF = (function()\n{pf}\nend)()\nlocal KIT = (function()\n{stub}{kit}\nend)()\n{BODY}', encoding='utf-8')
        r = subprocess.run([runner, str(p)], capture_output=True, text=True)
    print(r.stdout, end='')
    print(r.stderr, end='')
    if r.returncode:
        raise SystemExit(r.returncode)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    a = ap.parse_args()
    read = lambda rel: (ROOT / rel).read_text(encoding='utf-8')
    files = {'kit': read('src/client/CodesTellUsKit.luau'), 'gifts': read('src/client/GiftsPanel.client.luau'),
             'feedback': read('src/client/FeedbackClient.client.luau'), 'cfg': read('src/shared/Config.luau'),
             'pf': read('src/shared/PlaytestFeedback.luau'), 'rules': read('src/shared/CodeRules.luau')}
    problems = static_problems(files['kit'], files['gifts'], files['feedback'], files['cfg'], files['pf'], files['rules'])
    for p in problems:
        print('FAIL: ' + p)
    if problems:
        sys.exit(1)
    survived = []
    for name, key, old, new in MUTANTS:
        if old not in files[key]:
            survived.append(f'{name}: target missing')
            continue
        mutated = dict(files)
        mutated[key] = files[key].replace(old, new, 1)
        if not static_problems(mutated['kit'], mutated['gifts'], mutated['feedback'], mutated['cfg'], mutated['pf'], mutated['rules']):
            survived.append(name)
    for s in survived:
        print('FAIL: mutant survived: ' + s)
    if survived:
        sys.exit(1)
    run_luau(a.runner, files['kit'], files['pf'])
    print(f'Kit Codes + Tell us! static checks passed, {len(MUTANTS)} mutants caught')


main()
