"""BD-1479 / docs/268 step 0: the UI kit barrier.

1. The screens built through the kit (MIGRATED) never pick a colour, outline, corner, gradient or font of their own: no Color3 literal,
   no Instance.new("UIStroke" | "UICorner" | "UIGradient"), no Enum.Font, no TextStrokeTransparency, no pill corner UDim.new(0.5, 0),
   no Theme.decorate. Everything comes from Shared/UiKit + Shared/UiTokens.
2. The kit itself: no Theme.decorate, no gradient on text (K.Text never makes a UIGradient), every surface outlined.
3. The tokens equal the docs/267 measurements (each expected value is also checked to be written in doc 267).
4. Mutants: every banned pattern injected into a screen is caught; every token changed is caught.

Run: python tools/verify_ui_kit.py
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
KIT = ROOT / 'src' / 'shared' / 'UiKit.luau'
TOKENS = ROOT / 'src' / 'shared' / 'UiTokens.luau'
DOC = ROOT / 'docs' / '267-hud-ui-style-sheet.md'
# The screens migrated to the kit (new screens join this list; the ratchet only grows).
MIGRATED = ['src/client/HudV3.luau', 'src/client/DinosInventory.luau', 'src/client/QuestsWindow.luau', 'src/client/QuestsButton.luau']

BANNED = [
    (r'Color3\.(fromRGB|fromHex|new|fromHSV)\s*\(', 'a colour literal'),
    (r'Instance\.new\(\s*"(UIStroke|UICorner|UIGradient)"\s*\)', 'an outline / corner / gradient of its own'),
    (r'Enum\.Font\.', 'a font of its own'),
    (r'Font\.new\s*\(', 'a font of its own'),
    (r'TextStrokeTransparency', 'the old text stroke'),
    (r'UDim\.new\(\s*0\.5\s*,\s*0\s*\)', 'a pill corner'),
    (r'Theme\.decorate', 'Theme.decorate (docs/268: muddy sheen, tints text)'),
    (r'\.(BackgroundColor3|TextColor3|ImageColor3|BorderColor3)\s*=', 'a colour set by hand'),
]

# docs/267 s2-s3 (role: (top, bottom)), outlines and panel / header / income colours
EXPECTED = {
    'roles': {
        'close': ('#f86770', '#d41b1d'), 'primary': ('#6cf520', '#34d333'), 'neutral': ('#a29697', '#7c777d'),
        'egg': ('#fc525b', '#db272a'), 'paw': ('#f4b77c', '#e1782a'), 'purple': ('#bf95e5', '#a578e0'),
    },
    'values': {
        'panel = "#191622"': '#191622', 'header = "#2b1f25"': '#2b1f25', 'button = "#1f1a01"': '#1f1a01', 'card = "#5e5e5e"': '#5e5e5e',
        'text = "#070706"': '#070706', 'body = "#2d2d36"': '#2d2d36', 'bodyLow = "#25263a"': '#25263a', 'grid = "#3f4054"': '#3f4054',
        'footer = "#353736"': '#353736', 'footerEdge = "#8c8e8d"': '#8c8e8d', 'top = "#8cf42d"': '#8cf42d', 'mid = "#7ffa11"': '#7ffa11',
        'stripe = "#bbed4c"': '#bbed4c', 'text = "#58cd47"': '#58cd47', 'low = "#34bc2e"': '#34bc2e', 'pill = "#122b11"': '#122b11',
        'ring = "#0a5e13"': '#0a5e13',
    },
    'numbers': {
        'panelPx': 3, 'headerPx': 2, 'share': 0.13, 'T.PanelCorner': 4, 'T.TextStrokeShare': 0.10, 'T.GridGap': 0.06,
    },
}


def strip_comments(text):
    return '\n'.join(line.split('--', 1)[0] for line in text.splitlines())


def screen_problems(name, text):
    out = []
    code = strip_comments(text)
    for pattern, why in BANNED:
        for m in re.finditer(pattern, code):
            line = code.count('\n', 0, m.start()) + 1
            out.append(f'{name}:{line}: {why} ({m.group(0)})')
    if 'require(Shared:WaitForChild("UiKit"))' not in text:
        out.append(f'{name}: does not build through Shared/UiKit')
    return out


def kit_problems(text):
    out = []
    code = strip_comments(text)
    if 'Theme.decorate' in code:
        out.append('UiKit uses Theme.decorate')
    m = re.search(r'function K\.Text\(.*?\nend\n', code, re.S)
    if not m:
        out.append('UiKit has no K.Text')
    elif 'gradient(' in m.group(0) or 'UIGradient' in m.group(0):
        out.append('K.Text puts a gradient on text')
    for fn in ['K.surface', 'K.Panel', 'K.Header', 'K.Card', 'K.Badge', 'K.Toggle']:
        body = re.search(r'function ' + re.escape(fn) + r'\(.*?\nend\n', code, re.S)
        if not body or 'stroke(' not in body.group(0):
            out.append(f'{fn} has no dark outline')
    if re.search(r'Color3\.(fromRGB|new)\s*\(\s*\d', code):
        out.append('UiKit has a colour literal (colours come from UiTokens)')
    return out


def number_of(text, key):
    m = re.search(re.escape(key) + r'\s*=\s*([0-9.]+)', text)
    return float(m.group(1)) if m else None


def token_problems(text, doc):
    out = []
    for role, (top, bottom) in EXPECTED['roles'].items():
        if not re.search(r'\b' + role + r'\s*=\s*\{top = "' + top + r'", bottom = "' + bottom + '"', text):
            out.append(f'token role {role} is not {top} -> {bottom} (docs/267 s3)')
        for h in (top, bottom):
            if h not in doc:
                out.append(f'{h} is not in docs/267 (expected table drifted)')
    for needle, h in EXPECTED['values'].items():
        if needle not in text:
            out.append(f'token {needle} missing (docs/267)')
        if h not in doc:
            out.append(f'{h} is not in docs/267')
    for key, value in EXPECTED['numbers'].items():
        got = number_of(text, key)
        if got is None or abs(got - value) > 1e-9:
            out.append(f'token {key} = {got}, docs/267 says {value}')
    return out


def mutants(screen_text, tokens_text, doc):
    survived = []
    inject = ['local x = Color3.fromRGB(1, 2, 3)', 'local s = Instance.new("UIStroke")', 'local c = Instance.new("UICorner")',
              'local g = Instance.new("UIGradient")', 'local f = Enum.Font.GothamBold', 'local t = Font.new("x")',
              't.TextStrokeTransparency = 0', 'c.CornerRadius = UDim.new(0.5, 0)', 'Theme.decorate(b)', 'b.BackgroundColor3 = c',
              'local y = Color3.new(1, 1, 1)', 'local z = Color3.fromHex("#ffffff")']
    base = len(screen_problems('m', screen_text))
    for line in inject:
        if len(screen_problems('m', screen_text + '\n' + line + '\n')) <= base:
            survived.append('screen: ' + line)
    if not screen_problems('m', screen_text.replace('require(Shared:WaitForChild("UiKit"))', 'nil')):
        survived.append('screen without the kit')
    for old, new in [('#f86770', '#f86771'), ('panelPx = 3', 'panelPx = 1'), ('share = 0.13', 'share = 0.2'), ('#2d2d36', '#2d2d37'),
                     ('#58cd47', '#58cd48'), ('T.GridGap = 0.06', 'T.GridGap = 0.1')]:
        if old in tokens_text and not token_problems(tokens_text.replace(old, new, 1), doc):
            survived.append(f'token {old} -> {new}')
        elif old not in tokens_text:
            survived.append(f'token mutant target missing: {old}')
    return survived


def main():
    problems = []
    if not DOC.exists():
        problems.append('docs/267-hud-ui-style-sheet.md is missing')
        doc = ''
    else:
        doc = DOC.read_text(encoding='utf-8')
    for rel in MIGRATED:
        path = ROOT / rel
        if not path.exists():
            problems.append(f'{rel} is missing')
            continue
        problems += screen_problems(rel, path.read_text(encoding='utf-8'))
    kit = KIT.read_text(encoding='utf-8')
    tokens = TOKENS.read_text(encoding='utf-8')
    problems += kit_problems(kit)
    problems += token_problems(tokens, doc)
    sample = (ROOT / MIGRATED[0]).read_text(encoding='utf-8') if (ROOT / MIGRATED[0]).exists() else ''
    survived = mutants(sample, tokens, doc)
    problems += ['mutant survived: ' + s for s in survived]
    for p in problems:
        print('FAIL: ' + p)
    if problems:
        sys.exit(1)
    print(f'UI kit passed: {len(MIGRATED)} screens build only through Shared/UiKit, tokens = docs/267, 19 mutants caught')


if __name__ == '__main__':
    main()
