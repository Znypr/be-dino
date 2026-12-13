"""BD-1413 wild tag v2 (docs/264, OWNER 2026-12-13 "similar to what ride a dino does"): proof of the pure tag rules and the wiring.

Checks:
- WildCatchRules.tagMods: CAPS words, rarest first (stage, SHINY, mutation, size word), "Normal" never written, bad input ignored;
- WildCatchRules.requiredNumber: the shown number (same rounding as the tag colour);
- WildTagClient: behind Config.WildTagsV2Enabled, flag off keeps today's tag text (Rules.tagText), v2 reads Theme.RarityGradients,
  Secret = black word with a white outline;
- Config: the flag exists and is false; UITheme: the vibrant palette (docs/114 s5.2) and a gradient per rarity name;
- mutants: a broken order / a written "NORMAL" / lowercase words must fail.

Usage: python tools/verify_wild_tags_v2.py --runner <luau>
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/WildCatchRules.luau'


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


BODY = r'''
local function words(list) local t = {} for _, m in list do table.insert(t, m.text) end return table.concat(t, " ") end
local function keys(list) local t = {} for _, m in list do table.insert(t, m.key) end return table.concat(t, " ") end
assert(words(R.tagMods("gold", true, "bloodmoon", "big")) == "GOLD SHINY BLOOD MOON BIG", "order + caps: " .. words(R.tagMods("gold", true, "bloodmoon", "big")))
assert(keys(R.tagMods("gold", true, "bloodmoon", "big")) == "gold shiny bloodmoon size", "colour keys")
assert(words(R.tagMods("diamond", false, nil, "tiny")) == "DIAMOND TINY", "diamond + tiny")
assert(#R.tagMods(nil, nil, nil, "normal") == 0, "a plain Normal dino has no top row (Normal is never written)")
assert(words(R.tagMods(nil, nil, nil, "jurassic")) == "JURASSIC", "size word only")
assert(#R.tagMods("silver", "yes", "lava", "huge") == 0, "unknown stage, non-boolean shiny, unknown mutation and word are ignored")
for _, id in R.MutationIds do
    local w = words(R.tagMods(nil, nil, id, nil))
    assert(w ~= "" and w == string.upper(w), "mutation word in caps: " .. id)
end
for _, st in R.Stages do assert(words(R.tagMods(st, nil, nil, nil)) == string.upper(R.TraitNames[st]), "stage word " .. st) end
assert(R.requiredNumber(27) == tostring(R.display(27)) and R.requiredNumber(1234.6) == tostring(R.display(1234.6)), "required number = the shown number")
assert(R.RequiredWord == "Required:", "bottom line word")
print("wild tags v2 ok")
'''

MUTANTS = [
    ('shiny before the stage', 'if validStage(stage) and R.TraitNames[stage] then table.insert(out, {key = stage, text = string.upper(R.TraitNames[stage])}) end\n    if shiny == true then table.insert(out, {key = "shiny", text = string.upper(R.TraitNames.shiny)}) end',
     'if shiny == true then table.insert(out, {key = "shiny", text = string.upper(R.TraitNames.shiny)}) end\n    if validStage(stage) and R.TraitNames[stage] then table.insert(out, {key = stage, text = string.upper(R.TraitNames[stage])}) end'),
    ('Normal written', 'word ~= "normal" and R.WordNames[word]', 'R.WordNames[word]'),
    ('lowercase size word', 'text = string.upper(R.WordNames[word])', 'text = R.WordNames[word]'),
]


def run(runner, rules_text):
    script = 'local R = (function()\n' + rules_text + '\nend)()\n' + BODY
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'tags.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return out.returncode == 0 and 'wild tags v2 ok' in out.stdout, (out.stdout + out.stderr).strip()


def wiring():
    errors = []
    client = read('src/client/WildTagClient.client.luau')
    config = read('src/shared/Config.luau')
    theme = read('src/shared/UITheme.luau')
    if not re.search(r'^    WildTagsV2Enabled = false,', config, re.M):
        errors.append('Config.WildTagsV2Enabled must exist and be false')
    if 'local v2On = (Config :: any).WildTagsV2Enabled == true' not in client:
        errors.append('WildTagClient must gate v2 on Config.WildTagsV2Enabled')
    if 'if v2On then Rules.requiredNumber(theirs) else Rules.tagText(model:GetAttribute("WildWord"), theirs)' not in client:
        errors.append('flag off must keep today\'s tag text (Rules.tagText)')
    if 'Theme.RarityGradients[word]' not in client or 'rarity == "secret"' not in client:
        errors.append('v2 must fill the rarity word from Theme.RarityGradients and draw Secret black with a white outline')
    if 'AssetSlots.Images :: any).hud_growth' not in client:
        errors.append('the Required line must show the growth icon (AssetSlots.Images.hud_growth)')
    if not re.search(r'hud_growth = "rbxassetid://\d+"', read('src/shared/AssetSlots.luau')):
        errors.append('AssetSlots.Images.hud_growth must hold the uploaded growth icon')
    if 'Rules.tagMods(' not in client:
        errors.append('v2 must take the CAPS row from WildCatchRules.tagMods')
    for name in ('Common', 'Uncommon', 'Rare', 'Epic', 'Legendary', 'Mythic'):
        if not re.search(r'\b' + name + r' = \{Color3\.fromRGB', theme):
            errors.append('Theme.RarityGradients.%s missing' % name)
    if 'Color3.fromRGB(31,139,255)' not in theme or 'Color3.fromRGB(255,184,0)' not in theme:
        errors.append('Theme.RarityColors must hold the vibrant palette (Rare 31,139,255; Legendary 255,184,0; docs/114 s5.2)')
    return errors


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    rules = read(RULES)
    ok, out = run(args.runner, rules)
    if not ok:
        print('FAIL rules:\n' + out)
        return 1
    caught = 0
    for name, old, new in MUTANTS:
        if old not in rules:
            print('FAIL mutant anchor missing: ' + name)
            return 1
        ok, _ = run(args.runner, rules.replace(old, new, 1))
        if ok:
            print('FAIL mutant survived: ' + name)
            return 1
        caught += 1
    errors = wiring()
    if errors:
        print('FAIL wiring:\n- ' + '\n- '.join(errors))
        return 1
    print('Wild tags v2 checks passed: CAPS row order (stage, SHINY, mutation, size), Normal never written, bad input ignored, required number; %d mutants caught; flag + palette wiring' % caught)
    return 0


if __name__ == '__main__':
    sys.exit(main())
