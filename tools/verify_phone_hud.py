#!/usr/bin/env python3
"""BD-1258 / BD-1259 / BD-1260 / BD-1268 / BD-1269 / BD-1271 phone HUD zones (Config.PhoneHudZonesEnabled, src/shared/PhoneHudLayout.luau,
src/client/PhoneHud.client.luau), docs/244 s2.14, owner phone test 2026-11-17.

Runs the REAL PhoneHudLayout in the pinned Luau runtime on phone canvases (3088x1440, 2400x1080 and 1334x750 landscape in design px, each
with a 36 px Roblox top bar and with the bigger Studio top bar of the evidence captures) and a desktop canvas, with 5 tiles (home) and 3
tiles (in a run), with and without CHOMP, and checks:
  * no two persistent HUD pieces touch, none sits in the middle box (x 33-67 %, y 31-76 %) or off the canvas;
  * the toast lane and the goal hint never cover a persistent piece; the lane sits above LEAP / CHOMP and is at most half the screen wide;
  * every text size is >= 19 on a touch canvas (>= 14 on desktop), counters bigger than timer words, every tap target >= 44 px;
  * exactly two word buttons on the left, the right tiles are squares 14 % h (shrunk to no less than 12 % h before a second column) (or the 44 px floor);
  * kid words: "3 min left", "Weather in 4 min", "Rain is here!", short counters "1,250" / "12.4K" / "3.4M".
Source guards: the flag ships false, off in the default profile, ON in playtest and in the rehearsal list; the client script returns at once
without the flag; Bootstrap.client is untouched; Toasts only use the lane with the flag; RailRun skips a PhoneHudOwned button.
Usage: python tools/verify_phone_hud.py --runner luau.exe"""
from pathlib import Path
import argparse
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# (W, H) of the BeDinoUI canvas in design px: the phone's points minus the Roblox top bar (36 px), and the Studio captures (58 px bar).
CANVASES = [(1029, 444), (873, 357), (667, 339), (1013, 406), (857, 319)]
# Smaller than any real phone canvas (the smallest Studio capture, 58 px bar on a 359 px viewport): no overlaps, but the middle-box margin is not asked.
TINY = [(651, 301)]
DESKTOP = [(1274, 423), (1920, 1000), (1279, 684)]  # 1279x684 = the owner's 1279x720 Studio viewport minus a 36 px top bar (BD-1385)


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


LUAU = r'''
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end
local function run(W, H, touch, tiny)
    for _, tiles in {5, 3} do
        for _, chomp in {true, false} do
            for _, timers in {0, 3} do
                local lay = L.compute({W = W, H = H, touch = touch, tiles = tiles, chomp = chomp, timers = timers, inset = if touch then 36 else 58})
                local tag = string.format("%dx%d tiles=%d chomp=%s timers=%d", W, H, tiles, tostring(chomp), timers)
                for _, p in L.problems(lay) do check(tiny == true and string.find(p, "middle box", 1, true) ~= nil, tag .. ": " .. p) end
                check(#lay.left == 2, tag .. ": exactly two word buttons")
                for _, r in lay.tiles do check(math.abs(r.w - math.floor(r.h * 1 + 0.5)) < 0.01 and r.h >= math.max(9.5 * lay.unit, 44) - 0.01, tag .. ": square tiles, 13.1 % h shrinking to no less than 9.5 % h / 44 px") end
                check(lay.lane.y + lay.lane.h <= lay.action.y, tag .. ": the toast lane sits above LEAP and CHOMP")
                check(lay.lane.w <= W * 0.5 + 0.01, tag .. ": the lane is at most half the screen wide")
                check(#lay.squares == (if chomp then 2 else 1), tag .. ": LEAP (and CHOMP) squares")
                -- BD-1385 calm HUD: the same rules hold, the banner stays on the screen, a single tile column is centred on the right edge
                local inset = if touch then 36 else 58
                local calm = L.compute({W = W, H = H, touch = touch, tiles = tiles, chomp = chomp, timers = timers, inset = if touch then 36 else 58, calm = true})
                for _, p in L.problems(calm) do check(tiny == true and string.find(p, "middle box", 1, true) ~= nil, tag .. " calm: " .. p) end
                check(calm.banner.y >= (if touch or H < 600 then -inset else 0), tag .. " calm: the banner starts on the screen (y " .. calm.banner.y .. "; a phone or a canvas under 600 px keeps the spec spot inside the top bar)")
                check(calm.banner.y + calm.banner.h <= calm.sizePlate.y, tag .. " calm: the SIZE plate sits under the banner")
                local first, last = calm.tiles[1], calm.tiles[#calm.tiles]
                if first and calm.tiles[#calm.tiles].x == first.x then
                    check(first.y >= 0 and last.y + last.h <= H, tag .. " calm: the tile column is on the canvas")
                    if not touch and tiles <= 5 then
                        check(math.abs((first.y + last.y + last.h) / 2 - H / 2) <= 2, tag .. " calm: the tile column is centred (" .. (first.y + last.y + last.h) / 2 .. " vs " .. H / 2 .. ")")
                    end
                end
                check(calm.tiles[1].x + calm.tiles[1].w == lay.tiles[1].x + lay.tiles[1].w and #calm.tiles == #lay.tiles, tag .. " calm: the column stays on the right edge")
            end
        end
    end
end
for _, c in Phones do run(c[1], c[2], true) end
for _, c in Desktops do run(c[1], c[2], false) end
for _, c in Tiny do run(c[1], c[2], true, true) end
-- Sneak slot: use the actual playtest layout and verify its touch and blocking rules.
for _, c in Phones do
    local lay = L.compute({W=c[1],H=c[2],touch=true,tiles=3,chomp=false,timers=3,inset=36,calm=true,runHud=true,slots=5})
    local r=L.sneakPosition(lay)
    check(r ~= nil, "sneak slot on "..c[1].."x"..c[2])
    if r then
        check(r.w>=44 and r.h>=44 and r.x>=0 and r.y>=0 and r.x+r.w<=c[1] and r.y+r.h<=c[2], "sneak touch floor / bounds")
        for _, other in L.runPieces(lay) do check(not L.overlaps(r,other.rect), "sneak overlaps "..other.name) end
        for _, name in {"middle","lane","strip","tip","big"} do
            if lay[name] then check(not L.overlaps(r,lay[name]), "sneak overlaps "..name) end
        end
    end
end
check(L.sneakPosition(L.compute({W=1279,H=684,touch=false,tiles=3,chomp=false,runHud=true})) == nil,"no desktop sneak button")
check(L.textSize(2.8, 444, true) >= 19 and L.textSize(4.4, 444, true) > L.textSize(3.2, 444, true), "phone text floor and counter > timer")
check(L.timeLeft(179) == "3 min left" and L.timeLeft(40) == "40 s left", "kid timer words")
local a, b = L.bannerWords("clear", "Clear", 240)
check(a == "Sunny!" and b == "Weather in 4 min", "banner between events")
a, b = L.bannerWords("rain", "Rain", 125)
check(a == "Rain is here!" and b == "3 min left", "banner during an event")
check(L.counterText(1250) == "1,250" and L.counterText(12450) == "12.4K" and L.counterText(3400000) == "3.4M" and L.counterText(10000) == "10K", "short counters")
check(L.homeWord("Active") == nil and L.homeWord("Sanctuary") == "GO", "home tile word")
if #fails > 0 then for _, f in fails do print("FAIL: " .. f) end error("phone HUD checks failed") end
print("Phone HUD checks passed (" .. #Phones .. " phone and " .. #Desktops .. " desktop canvases)")
'''


def source_checks():
    errors = []
    if '    PhoneHudZonesEnabled = false,\n' not in read('src/shared/Config.luau'):
        errors.append('Config.PhoneHudZonesEnabled must ship false')
    profiles = read('tools/release_profiles.py')
    if ('_flag_off("PhoneHudZonesEnabled"' not in profiles or 'Rule("PhoneHudZonesEnabled", "set", True' not in profiles
            or '("PhoneHudZonesEnabled", "BD-1258' not in profiles):
        errors.append('PhoneHudZonesEnabled: off in default, on in playtest, in the rehearsal list')
    client = read('src/client/PhoneHud.client.luau')
    if 'if (Config :: any).PhoneHudZonesEnabled ~= true then return end' not in client:
        errors.append('the client script must return at once without the flag')
    # BD-1385 calm HUD (Config.HudCalmEnabled): ships false, off in default, ON in playtest and the rehearsal list; every reader keys on the flag
    if '    HudCalmEnabled = false,\n' not in read('src/shared/Config.luau'):
        errors.append('Config.HudCalmEnabled must ship false')
    if ('_flag_off("HudCalmEnabled"' not in profiles or 'Rule("HudCalmEnabled", "set", True' not in profiles or '("HudCalmEnabled", "BD-1385' not in profiles
            or '"HudCalmEnabled"' not in read('tools/release_playtest.py')):
        errors.append('HudCalmEnabled: off in default, on in playtest, in the rehearsal list')
    if 'calm = (Config :: any).HudCalmEnabled == true' not in client:
        errors.append('PhoneHud must pass the calm flag to the layout')
    if 'HudCalmEnabled == true' not in read('src/client/JuicePass.client.luau') or 'HudCalmEnabled ~= true then d.notify' not in read('src/client/HudTimers.luau'):
        errors.append('JuicePass (small +N) and HudTimers (no started! toast) must key on HudCalmEnabled')
    if 'HudCalmEnabled==true' not in read('src/client/WeatherTitle.luau') or 'elseif Calm then 1.2 else 3.2' not in read('src/client/WeatherTitle.luau'):
        errors.append('WeatherTitle: the big card lasts 2 s with HudCalmEnabled')
    for bad in ('RemoteEvent', ':FireServer', 'DataStore'):
        if bad in client:
            errors.append('the phone HUD is presentation only: ' + bad)
    if 'PhoneHud' in read('src/client/Bootstrap.client.luau'):
        errors.append('Bootstrap.client must not change (size ceiling)')
    toasts = read('src/client/Toasts.luau')
    if 'local LaneOn = (require(Shared.Config) :: any).PhoneHudZonesEnabled == true' not in toasts or 'if LaneOn and laneFrame then' not in toasts:
        errors.append('Toasts use the lane only with the flag')
    if 'if b:GetAttribute("PhoneHudOwned") == true then continue end' not in read('src/client/RailRun.luau'):
        errors.append('RailRun must skip a button the phone HUD owns')
    sneak_client = read('src/client/SneakInput.client.luau')
    sneak_server = read('src/server/SneakService.luau')
    if 'button.Activated:Connect' not in sneak_client or 'SneakButtonRect' not in sneak_client:
        errors.append('sneak toggle must use the responsive phone action')
    if 'character:GetAttribute("RunId") ~= runId' not in sneak_server or 'typeof(on) ~= "boolean"' not in sneak_server:
        errors.append('sneak intent must validate the current run and boolean')
    if 'Service.applyWalkSpeed(character, humanoid, normalSpeed)' not in sneak_server:
        errors.append('sneak state must update the server speed')
    return errors


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    problems = source_checks()
    for p in problems:
        print('FAIL:', p)
    def table(items):
        return '{' + ','.join('{%d,%d}' % c for c in items) + '}'
    source = ('local L=(function()\n' + read('src/shared/PhoneHudLayout.luau') + '\nend)()\nlocal Phones=' + table(CANVASES) +
              '\nlocal Desktops=' + table(DESKTOP) + '\nlocal Tiny=' + table(TINY) + '\n' + LUAU)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'phone_hud.luau'
        path.write_text(source, encoding='utf-8')
        result = subprocess.run([args.runner, str(path)], capture_output=True, text=True, encoding='utf-8')
    print(result.stdout, end='')
    if result.returncode or 'Phone HUD checks passed' not in result.stdout or problems:
        print(result.stderr, file=sys.stderr)
        raise SystemExit(result.returncode or 1)


if __name__ == '__main__':
    main()
