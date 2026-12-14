"""BD-1533 Settings v2 checks: category rail + Chat group (Config.SettingsV2Enabled).

Runs SettingsModel under the pinned Luau runner: chat defaults = today's behaviour, additive lazy storage (a profile that never
touched the Chat group keeps exactly its old shape), junk falls back, the chat filter rules (rare-spawn minimum, others' catches,
weather news) and the group list. Static checks: the flag is off in Config, the old menu path is untouched, SettingsV2 is built from
UiKit, "Player chat" is left out (no client way), HatchNewsChat asks the filter before every line, the Secret word is black with a
white outline everywhere. A mutation self-test breaks the model on purpose and the checks must notice.
"""
from pathlib import Path
import argparse
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]

BODY = r'''
local D = M.Defaults
local d = M.normalize(nil)
-- defaults = today's behaviour: every announced rarity, weather and catches on
assert(d.chatRareMin == "legendary" and d.chatWeather == true and d.chatCatches == true, "chat defaults")
assert(D.chatRareMin == "legendary" and D.chatWeather == true and D.chatCatches == true)
-- an old profile (no `chat` table) and junk read as defaults
assert(M.equal(M.fromStore({v = 1, sound = {}, effects = "lite"}), M.normalize({effects = "lite"})))
local bad = M.normalize({chat = {rareMin = "pink", weather = "no", catches = 5}})
assert(bad.chatRareMin == "legendary" and bad.chatWeather == true and bad.chatCatches == true, "bad chat values fall back")
assert(M.normalize({chat = "x"}).chatRareMin == "legendary" and M.normalize({chat = 7}).chatCatches == true)
-- additive + lazy: the stored table has no `chat` while everything is default (golden profile shape stays)
assert(M.toStore(d).chat == nil, "default settings write no chat table")
local s = M.normalize({chat = {rareMin = "mythic", weather = false, catches = false}})
assert(s.chatRareMin == "mythic" and s.chatWeather == false and s.chatCatches == false)
local store = M.toStore(s)
assert(store.chat.rareMin == "mythic" and store.chat.weather == false and store.chat.catches == false and store.v == 1, "stored under chat, same schema v")
assert(M.equal(M.fromStore(store), s) and M.equal(M.fromStore(M.toStore(M.fromStore(store))), s), "roundtrip, idempotent")
local only = M.toStore(M.normalize({chat = {weather = false}}))
assert(only.chat.weather == false and only.chat.rareMin == nil and only.chat.catches == nil, "only changed keys are stored")
-- the server path (ProfilePrefs.setSettings = toStore(fromStore(raw))) keeps the chat choices
assert(M.equal(M.fromStore(M.toStore(M.fromStore(store))), s), "server normalize keeps chat")
-- set + listeners
M.reset()
local seen = 0
M.onChange(function() seen += 1 end)
M.set("chatRareMin", "secret") assert(M.get().chatRareMin == "secret" and seen == 1)
M.set("chatRareMin", "secret") assert(seen == 1, "no change, no event")
M.set("chatRareMin", "bogus") assert(M.get().chatRareMin == "secret", "bad value ignored")
M.set("chatWeather", false) assert(M.get().chatWeather == false)
M.set("chatCatches", false) assert(M.get().chatCatches == false)
M.set("effects", "lite") assert(M.get().chatRareMin == "secret" and M.get().chatCatches == false, "another setting keeps the chat choices")
M.reset() assert(M.equal(M.get(), d))
-- chat filter: kind spawn / gone / caught (rarity) and hatch (no rarity)
local function shows(min, kind, rarity, own, catches)
    local x = M.normalize({chat = {rareMin = min, catches = catches}})
    return M.chatShows(x, kind, rarity, own)
end
for _, kind in {"spawn", "gone", "caught"} do
    for _, r in {"legendary", "mythic", "secret"} do assert(shows("legendary", kind, r, false, true), "default shows " .. kind .. " " .. r) end
end
assert(shows("legendary", "hatch", nil, false, true), "default shows hatch news")
assert(not shows("mythic", "spawn", "legendary") and shows("mythic", "spawn", "mythic") and shows("mythic", "spawn", "secret"), "minimum Mythic")
assert(not shows("secret", "spawn", "legendary") and not shows("secret", "gone", "mythic") and shows("secret", "spawn", "secret") and shows("secret", "gone", "secret"), "minimum Secret")
assert(not shows("secret", "caught", "mythic", false, true) and shows("secret", "caught", "secret", false, true), "minimum applies to catch lines")
for _, kind in {"spawn", "gone", "caught", "hatch"} do for _, r in {"legendary", "mythic", "secret"} do
    assert(not shows("off", kind, r, true, true), "Off hides everything")
end end
assert(not shows("legendary", "spawn", "epic") and not shows("legendary", "spawn", nil) and not shows("legendary", "spawn", 3), "unknown rarity is hidden")
assert(not shows("legendary", "caught", "mythic", false, false) and not shows("legendary", "hatch", nil, false, false), "Others' catches off hides other players")
assert(shows("legendary", "caught", "mythic", true, false) and shows("legendary", "hatch", nil, true, false), "...but never your own")
assert(shows("legendary", "spawn", "mythic", false, false) and shows("legendary", "gone", "secret", false, false), "spawn / ran-away lines ignore Others' catches")
assert(M.chatWeatherShows(d) == true and M.chatWeatherShows(M.normalize({chat = {weather = false}})) == false, "weather news switch")
-- the rail
assert(#M.Groups == 6 and M.Groups[1] == "sound" and M.Groups[4] == "chat" and M.Groups[5] == "help" and M.Groups[6] == "more")
for _, id in M.Groups do assert(M.GroupLabels[id], "label for " .. id) end
assert(#M.Tabs == 4, "the flag-off menu keeps its four tabs")
assert(M.SecretWord.text == "#000000" and M.SecretWord.outline == "#FFFFFF", "Secret = black with a white outline")
for _, label in {"Legendary", "Mythic", "Secret", "Off"} do local found = false for _, v in M.ChatRareLabels do if v == label then found = true end end assert(found, label) end
print("Settings v2 checks passed: defaults, lazy storage, junk, filter matrix, groups, Secret colour")
'''


def run_model(runner, source):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'settings_v2.luau'
        path.write_text('local M=(function()\n' + source + '\nend)()\n' + BODY, encoding='utf-8')
        result = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding='utf-8')
    return result


# each mutation must make BODY fail (proves the checks can fail)
MUTATIONS = [
    ('chat.weather ~= false', 'chat.weather == true', 'weather default flipped'),
    ('if next(chat) ~= nil then out.chat = chat end', 'out.chat = chat', 'chat table always written'),
    ('if rank == nil or rank < min then return false end', 'if rank == nil then return false end', 'rarity minimum ignored'),
    ('if min == nil then return false end -- "off"', 'if min == nil then min = 1 end', 'Off no longer hides'),
    ('and not s.chatCatches and isSelf ~= true', 'and not s.chatCatches', 'own catches hidden too'),
    ('Model.SecretWord = table.freeze({text = "#000000", outline = "#FFFFFF"})', 'Model.SecretWord = table.freeze({text = "#FF69B4", outline = "#FFFFFF"})', 'Secret pink'),
]


def static_checks():
    errors = []
    read = lambda p: (ROOT / p).read_text(encoding='utf-8')
    config = read('src/shared/Config.luau')
    if not re.search(r'^\s*SettingsV2Enabled = false,', config, re.M):
        errors.append('Config.SettingsV2Enabled must exist and be false')
    menu = read('src/client/SettingsMenu.luau')
    for needle in ('drawSound', 'drawLook', 'drawControls', 'Model.TabLabels[id]'):
        if needle not in menu:
            errors.append('flag-off SettingsMenu path lost ' + needle)
    if 'SettingsV2Enabled == true' not in menu or not re.search(r'if v2On\(\) then', menu):
        errors.append('SettingsMenu must switch to SettingsV2 only through the flag')
    v2 = read('src/client/SettingsV2.luau')
    if 'UiKit' not in v2:
        errors.append('SettingsV2 must be built from Shared/UiKit')
    if re.search(r'Color3\.(fromRGB|new|fromHSV)\s*\(', v2) or re.search(r'Color3\.fromHex\(\s*"', v2):
        errors.append('SettingsV2 must not pick colours (the Secret word reads SettingsModel.SecretWord)')
    for word in ('Rare spawns', 'Weather news', "Others' catches", 'Button_Codes', 'Button_TellUs', 'OpenCodesAt', 'OpenFeedbackAt', 'secretStyle'):
        if word not in v2:
            errors.append('SettingsV2 is missing ' + word)
    if re.search(r'(row|Row)[^\n]*"Player chat"|toggleRow\([^\n]*Player chat', v2):
        errors.append('"Player chat" has no client route (TextChatService): no row')
    for key in ('chatRareMin', 'chatWeather', 'chatCatches'):
        if key not in v2:
            errors.append('SettingsV2 does not set ' + key)
    chat = read('src/client/HatchNewsChat.luau')
    if len(re.findall(r'Settings\.chatShows\(', chat)) < 2 or 'chatWeatherShows' not in chat:
        errors.append('HatchNewsChat must ask SettingsModel before every chat line (post, postSpawn, postWeather)')
    posts = [m.start() for m in re.finditer(r'DisplaySystemMessage', chat)]
    gates = [m.start() for m in re.finditer(r'Settings\.chat(Shows|WeatherShows)\(', chat)]
    if len(posts) != 3 or len(gates) < 3:
        errors.append('every DisplaySystemMessage in HatchNewsChat needs its filter call before it')
    rules = read('src/shared/WildRareRules.luau')
    m = re.search(r'secret = "(#[0-9A-Fa-f]{6})", secretOutline = "(#[0-9A-Fa-f]{6})"', rules)
    if not m or (m.group(1).upper(), m.group(2).upper()) != ('#000000', '#FFFFFF'):
        errors.append('WildRareRules chat Secret must be black with a white outline')
    model = read('src/shared/SettingsModel.luau')
    m2 = re.search(r'SecretWord = table\.freeze\(\{text = "(#[0-9A-Fa-f]{6})", outline = "(#[0-9A-Fa-f]{6})"', model)
    if not m2 or (m2.group(1).upper(), m2.group(2).upper()) != ('#000000', '#FFFFFF'):
        errors.append('SettingsModel.SecretWord must be black with a white outline')
    prefs = read('src/server/ProfilePrefs.luau')
    if 'SettingsModel.toStore(SettingsModel.fromStore(raw))' not in prefs:
        errors.append('the server must keep normalizing settings through SettingsModel (chat keys travel with it)')
    if 'ProfileSchemaVersion = 1' not in config:
        errors.append('chat prefs are an additive field: ProfileSchemaVersion must not change')
    return errors


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    args = parser.parse_args()
    problems = static_checks()
    for problem in problems:
        print('FAIL:', problem)
    source = (ROOT / 'src/shared/SettingsModel.luau').read_text(encoding='utf-8')
    result = run_model(args.runner, source)
    print(result.stdout, end='')
    failed = bool(result.returncode) or 'passed' not in result.stdout or bool(problems)
    if failed:
        print(result.stderr)
    for old, new, what in MUTATIONS:
        if old not in source:
            print('FAIL: mutation target missing:', what)
            failed = True
            continue
        mutated = run_model(args.runner, source.replace(old, new, 1))
        if mutated.returncode == 0 and 'passed' in mutated.stdout:
            print('FAIL: mutation not caught:', what)
            failed = True
    if not failed:
        print('Settings v2 mutation self-test passed: %d broken models all caught' % len(MUTATIONS))
    raise SystemExit(1 if failed else 0)
