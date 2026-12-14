#!/usr/bin/env python3
"""BD-1526: the Weather window opened from the HUD weather timers (Config.KitMenusV2Enabled).
Runs the pure rules of src/shared/WeatherForecastRules.luau (the real ProgressionConfig.Weather and EventMutations) with the pinned Luau runtime:
7 events in the game's order, kid words ("+25% Growth", never "1.25x"), the mutation line ("CHARGED dinos: 4%"), the NOW card, no invented
Next rows, one even name size, the layout on desktop and phone sizes. Static checks: the flag is off in source, the HUD tap exists only with
the flag, the window is built through Shared/UiKit with no colour of its own, the icons stay the current ones. Then each defect is put back
(mutants). NOT Studio evidence (look, phone). Usage: python tools/verify_weather_forecast.py --runner luau.exe [--no-mutants]"""
from pathlib import Path
import argparse
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
RULES = 'src/shared/WeatherForecastRules.luau'
CLIENT = 'src/client/WeatherForecast.luau'
HUD = 'src/client/HudTimers.luau'


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def module(path, replacements=None):
    source = read(path)
    for old, new in (replacements or {}).get(path, []):
        assert old in source, 'mutant target missing in %s: %s' % (path, old)
        source = source.replace(old, new)
    return '(function()\n' + source + '\nend)()'


BODY = r'''
local WEATHER, MUT = P.Weather, P.EventMutations
assert(#WEATHER == 7, "seven weather events")
-- the flag gate
assert(R.enabled({KitMenusV2Enabled = true}) and not R.enabled({KitMenusV2Enabled = false}) and not R.enabled({}) and not R.enabled(nil))
-- perks: kid words, only real gains
local rain = R.find(WEATHER, "rain")
local perks = R.perks(rain)
assert(#perks == 2 and perks[1] == "+25% Growth" and perks[2] == "+10% Food", table.concat(perks, "|"))
local thunder = R.perks(R.find(WEATHER, "thunder"))
assert(#thunder == 3 and thunder[2] == "+15% Speed" and thunder[3] == "+40% Food", table.concat(thunder, "|"))
for _, e in WEATHER do
    for _, line in R.perks(e) do
        assert(string.match(line, "^%+%d+%% %a+$"), "short perk words: " .. line)
        assert(not string.find(line, "%d%.%d") and not string.find(line, "x"), "never 1.25x: " .. line)
    end
    assert(#R.perks(e) >= 1, e.id .. " gives something")
end
assert(#R.perks({growth = 1, speed = 1, loot = 1}) == 0, "a multiplier of 1 says nothing")
-- the mutation line
assert(R.mutationLine(R.find(WEATHER, "thunder"), MUT) == "CHARGED dinos: 4%", R.mutationLine(R.find(WEATHER, "thunder"), MUT))
assert(R.mutationLine(R.find(WEATHER, "bloodmoon"), MUT) == "BLOOD MOON dinos: 8%")
assert(R.mutationLine(R.find(WEATHER, "aurora"), MUT) == "AURORA dinos: 7%")
assert(R.mutationLine({id = "x"}, MUT) == nil)
assert(R.mutationLine({mutation = "charged", chance = .075}, MUT) == "CHARGED dinos: 8%", "the chance is rounded to the nearest percent")
for _, e in WEATHER do
    local line = R.mutationLine(e, MUT)
    assert(line and string.match(line, "%d+%%$"), e.id)
    local named = false
    for _, m in MUT do if m.id == e.mutation then named = true assert(string.find(line, string.upper(m.name), 1, true)) end end
    assert(named, e.id .. " mutation exists in EventMutations")
end
-- the NOW card
local n = R.now("rain", "Rain", 120, WEATHER, MUT)
assert(not n.clear and n.name == "Rain" and n.time == "2 min left" and n.icon == "rain" and #n.perks == 2 and n.mutation == "DEWDROP dinos: 2%", n.time)
assert(R.now("rain", nil, 40, WEATHER, MUT).name == "Rain" and R.now("rain", "", 40, WEATHER, MUT).name == "Rain", "empty name falls back")
assert(R.now("rain", "Rain", -5, WEATHER, MUT).time == R.now("rain", "Rain", 0, WEATHER, MUT).time, "no negative time")
local clear = R.now("clear", "Clear", 240, WEATHER, MUT)
assert(clear.clear and clear.name == "Clear sky" and clear.time == "Next weather: 4 min" and #clear.perks == 0 and clear.mutation == nil and clear.icon == "weather", clear.time)
-- Next rows: the game knows no upcoming kind, so nothing is invented
assert(#R.nextRows(nil, WEATHER) == 0 and #R.nextRows({}, WEATHER) == 0)
local known = R.nextRows({"aurora", "quake", "rain"}, WEATHER)
assert(#known == 2 and known[1].label == "Next 1" and known[2].name == "Earthquake", "at most two known rows")
assert(#R.nextRows({"nonsense"}, WEATHER) == 0)
-- the strip: 7 events, the game's order, rarity rank, one even size
local strip = R.strip(WEATHER)
assert(#strip == 7)
for i, s in strip do assert(s.order == i and s.id == WEATHER[i].id and s.icon == WEATHER[i].icon and s.rank >= 1 and s.rank <= 6, s.id) end
assert(strip[5].rank == 5 and strip[1].rank == 1, "Legendary aurora is rank 5, Common rain 1")
local size = R.stripSize(strip, 77)
assert(size >= 10 and size <= 18 and size == R.stripSize(strip, 77), "one size for all names")
assert(R.stripSize(strip, 40) >= 10 and R.stripSize(strip, 600) <= 18, "size is clamped")
assert(R.stripSize(strip, 60) <= R.stripSize(strip, 80), "wider cells never shrink the names")
-- the layout: inside the screen, nothing overlaps, phone wraps the strip
for _, s in {{1280, 720}, {1920, 1080}, {844, 390}, {390, 844}, {360, 640}} do
    local L = R.layout(s[1], s[2], 7)
    local p = L.panel
    assert(p.x >= 0 and p.y >= 0 and p.x + p.w <= s[1] and p.y + p.h <= s[2], "panel inside the screen " .. s[1])
    assert(L.now.y >= L.headerH and L.now.y + L.now.h <= L.allLabel.y, "NOW card above the label " .. s[1])
    assert(L.allLabel.y + L.allLabel.h <= L.strip.y and L.strip.y + L.strip.h <= p.h, "strip inside the panel " .. s[1] .. "x" .. s[2])
    assert(L.cols * L.cellW + (L.cols - 1) * L.gap <= L.now.w and L.cellW >= 40, "cells fit the width " .. s[1])
    assert(L.cols >= 4 and L.cols * math.ceil(7 / L.cols) >= 7)
end
assert(R.layout(1280, 720, 7).cols == 7 and R.layout(390, 844, 7).cols == 4, "wide = one row, narrow phone = two rows")
print("weather forecast ok")
'''


def script(replacements=None):
    s = 'local UIFormatMod=' + module('src/shared/UIFormat.luau', replacements) + '\n'
    s += 'script={Parent={UIFormat="U"}}\nrequire=function(_) return UIFormatMod end\n'
    s += 'local P=' + module('src/shared/ProgressionConfig.luau', replacements) + '\n'
    s += 'local R=' + module(RULES, replacements) + '\n'
    return s + BODY


def mut(old, new):
    return {RULES: [(old, new)]}


MUTANTS = {
    'perks say 1.25x': mut('string.format("+%d%% %s", percent(m), p[2])', 'string.format("%.2fx %s", m, p[2])'),
    'a multiplier of 1 still shows a perk': mut('percent(m) > 0 then', 'percent(m) >= 0 then'),
    'the mutation chance is rounded down': mut('math.floor(event.chance * 100 + 0.5)', 'math.floor(event.chance * 100)'),
    'the mutation name is not upper case': mut('string.upper(name), math.floor', 'name, math.floor'),
    'clear sky shows an event': mut('if event == nil then', 'if event == nil and false then'),
    'the strip loses an event': mut('for i, e in weather do\n        table.insert(out, {order', 'for i, e in weather do if i == 7 then break end\n        table.insert(out, {order'),
    'the strip is not in the game order': mut('order = i, id = e.id', 'order = 8 - i, id = e.id'),
    'an invented Next schedule': mut('if known == nil then return out end', 'if known == nil then known = {"rain", "thunder"} end'),
    'more than two Next rows': mut('R.MaxNext = 2', 'R.MaxNext = 4'),
    'the flag gate is open': mut('config.KitMenusV2Enabled == true', 'true'),
    'name size is not clamped': mut('return math.clamp(math.floor((cellW - 6) / (longest * 0.62)), 10, 18)', 'return math.floor((cellW - 6) / (longest * 0.62))'),
    'the panel can leave the screen': mut('local pw = math.clamp(math.floor(sw - 24), 260, 600)', 'local pw = 600'),
    'the phone strip does not wrap': mut('local cols = if innerW >= 430 then count else math.min(count, 4)', 'local cols = count'),
}


def check_sources(overrides=None):
    def src(path):
        if overrides and path in overrides:
            return overrides[path]
        return read(path)
    if 'KitMenusV2Enabled = false,' not in src('src/shared/Config.luau'):
        return 'KitMenusV2Enabled must be false in source'
    hud = src(HUD)
    if 'if Config.KitMenusV2Enabled == true then' not in hud or 'WeatherForecast")).toggle()' not in hud:
        return 'HudTimers: the weather tap exists only with Config.KitMenusV2Enabled and opens WeatherForecast'
    if hud.index('if Config.KitMenusV2Enabled == true then') > hud.index('WeatherTap'):
        return 'HudTimers: the tap is built outside the flag'
    if 'return Config.TimerChipsEnabled == true' not in hud or 'Words.weather(id, workspace:GetAttribute("WeatherName")' not in hud:
        return 'HudTimers lost the timer words'
    win = src(CLIENT)
    code = '\n'.join(line.split('--', 1)[0] for line in win.splitlines())
    if 'require(Shared:WaitForChild("UiKit"))' not in win:
        return 'the window does not build through Shared/UiKit'
    for pattern, why in [(r'Color3\.', 'a colour literal'), (r'Instance\.new\(\s*"(UIStroke|UICorner|UIGradient)"', 'an outline/corner/gradient of its own'),
                         (r'Font\.new|Enum\.Font', 'a font of its own'), (r'TextStrokeTransparency', 'the old text stroke'),
                         (r'\.(BackgroundColor3|TextColor3|ImageColor3)\s*=', 'a colour set by hand'), (r'Theme\.decorate', 'Theme.decorate')]:
        if re.search(pattern, code):
            return 'WeatherForecast has ' + why
    for needle in ('Rules.enabled(Config)', 'MenuManager.acquire(beDino)', 'Theme.icon(card, m.icon)', 'Theme.icon(cell, e.icon)',
                   'Rules.strip(ProgressionConfig.Weather)', 'K.recolour(header, "blue")', 'cell.Active, cell.LayoutOrder = false, e.order'):
        if needle not in win:
            return 'WeatherForecast lost: ' + needle
    if 'FireServer' in win or 'SetAttribute' in win or 'DataStore' in win:
        return 'the window must send and store nothing'
    if 'nextRows' in win:
        return 'Next rows must stay off until the game knows the upcoming kinds'
    return None


SOURCE_MUTANTS = {
    'the flag is on in the source': ('src/shared/Config.luau', 'KitMenusV2Enabled = false,', 'KitMenusV2Enabled = true,'),
    'the HUD tap ignores the flag': (HUD, 'if Config.KitMenusV2Enabled == true then', 'if true then'),
    'the window sends a request': (CLIENT, 'local M = {}', 'local M = {}\nlocal x = game:GetService("ReplicatedStorage").R:FireServer(1)'),
    'the window draws its own colour': (CLIENT, 'local M = {}', 'local M = {}\nlocal c = Color3.fromRGB(1, 2, 3)'),
    'the icons are not the current ones': (CLIENT, 'Theme.icon(cell, e.icon)', 'nil'),
    'the strip is not from the game list': (CLIENT, 'Rules.strip(ProgressionConfig.Weather)', 'Rules.strip({})'),
}


def run(runner, replacements=None):
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'weather_forecast.luau'
        path.write_text(script(replacements), encoding='utf-8')
        result = subprocess.run([runner, str(path)], capture_output=True, text=True)
    return result.returncode == 0 and 'weather forecast ok' in result.stdout, result.stdout + result.stderr


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runner', required=True)
    parser.add_argument('--no-mutants', action='store_true')
    args = parser.parse_args()
    problem = check_sources()
    if problem:
        print('FAIL', problem)
        sys.exit(1)
    ok, out = run(args.runner)
    print(out, end='')
    if not ok:
        sys.exit(1)
    if not args.no_mutants:
        for name, replacements in MUTANTS.items():
            passed, _ = run(args.runner, replacements)
            assert not passed, 'MUTANT SURVIVED: ' + name
            print('  mutant caught: ' + name)
        for name, (path, old, new) in SOURCE_MUTANTS.items():
            source = read(path)
            assert old in source, 'mutant target missing in %s: %s' % (path, old)
            assert check_sources({path: source.replace(old, new, 1)}) is not None, 'SOURCE MUTANT SURVIVED: ' + name
            print('  source mutant caught: ' + name)
    print('Weather forecast passed: 7 events, kid words, mutation line, NOW card, no invented Next rows, even strip, layouts, wiring, %d mutants caught'
          % (0 if args.no_mutants else len(MUTANTS) + len(SOURCE_MUTANTS)))


if __name__ == '__main__':
    main()
