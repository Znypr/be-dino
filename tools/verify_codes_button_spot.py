"""BD-1241 (docs/240 R8, emulator pass 2026-11-17): the HUD "Codes" button keeps clear of the HUD pieces.

Runs the REAL src/shared/CodesButtonSpot.luau with the pinned Luau runner:
  * the measured Studio case (1274 x 481): the old fixed spot (right edge, y 162) sat on the timers column (weather chip); the rule moves
    it left of the column, clear of every published piece, inside the canvas;
  * a tall desktop canvas (1914 x 841) keeps the old spot (nothing there);
  * phone canvases (iPhone 844 x 390, small Android 640 x 360) with a timers column under the crystals plate get a clear spot;
  * when no spot is clear the old spot is returned and reported as not clear (never off screen);
  * BD-1454: the phone HUD's PhoneHud_<piece> rects (right tiles, SHOP / DINOS) are blockers too (Studio 844 x 390: Codes sat on the gear).
  * BD-1461: with every Rect measured at 667 x 375 after the first egg, Codes never lands on a right tile: the open Tasks list
    (ObjectivesOpenRect) is a soft blocker, dropped in a second pass; MUTANTS.
And a source scan: GiftsPanel uses the rule only inside the Config.MenusCohesionEnabled block (flag off = the old fixed spot).

    python tools/verify_codes_button_spot.py --runner <luau.exe>
"""
from pathlib import Path
import argparse
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]

BODY = r'''
local function overlaps(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end
local function check(name, width, height, blockers, expectClear)
    local default = {x = width - 128, y = 162, w = 110, h = 44}
    local r, ok = Spot.place(default, blockers, width, height)
    assert(ok == expectClear, name .. ": clear=" .. tostring(ok))
    if ok then
        for _, b in blockers do assert(not overlaps(r, b), name .. ": still overlaps a HUD piece") end
        assert(r.x >= 0 and r.y >= 0 and r.x + r.w <= width and r.y + r.h <= height, name .. ": off the canvas")
        assert(r.w >= 44 and r.h >= 44, name .. ": tap target under 44 px")
    end
    return r
end
-- Rects measured in the playtest build at 1274 x 481 (BeDinoUI attributes, 2026-11-17)
local studio = {
    {x = 1049.97, y = 157.82, w = 216.03, h = 166.18}, -- TimersRect (LEAP, weather chip, potions)
    {x = 1069.61, y = 8, w = 196.39, h = 62.92},       -- WalletBlockRect
    {x = 8, y = 8, w = 158.63, h = 48.34},             -- HudRect
    {x = 8, y = 102.34, w = 201, h = 144},             -- RailRect
    {x = 517, y = 279, w = 240, h = 48},               -- ChipRect
    {x = 544.85, y = 369.68, w = 184.31, h = 45.32},   -- ActionRect
    {x = 8, y = 367, w = 120, h = 48},                 -- FeedbackRect
    {x = 136, y = 367, w = 120, h = 48},               -- AdminRect
}
local moved = check("studio 1274x481", 1274, 423, studio, true)
assert(moved.y == 162 and moved.x < 1049.97, "studio: expected the spot left of the timers column")
local desk = check("desktop 1914x841", 1914, 783, {{x = 1600, y = 600, w = 290, h = 160}, {x = 1636, y = 8, w = 260, h = 62}}, true)
assert(desk.x == 1914 - 128 and desk.y == 162, "desktop: the old spot must stay")
check("iPhone 844x390", 844, 390, {{x = 680, y = 120, w = 150, h = 200}, {x = 650, y = 8, w = 186, h = 56}, {x = 8, y = 8, w = 150, h = 46}}, true)
check("Android 640x360", 640, 360, {{x = 500, y = 110, w = 132, h = 190}, {x = 470, y = 8, w = 162, h = 52}, {x = 8, y = 8, w = 140, h = 44}}, true)
local full = check("no room", 300, 220, {{x = 0, y = 0, w = 300, h = 220}}, false)
assert(full.x == 300 - 128 and full.y == 162, "no room: the old spot is returned")
assert(Spot.fromAttribute({}) == nil and Spot.fromAttribute(nil) == nil)
-- BD-1454 (Studio QA 2026-12-11, 844 x 390 with the 58 px top bar = canvas 843 x 332): the phone HUD's pieces are published as
-- PhoneHud_<piece> (no Rect suffix). Measured: the four right tiles, SHOP / DINOS, the size plate, Goals / Objectives, the toast lane.
assert(Spot.isBlockerName("TimersRect") and Spot.isBlockerName("GoalsFoldedRect"), "...Rect names are blockers")
assert(Spot.isBlockerName("PhoneHud_tile3") and Spot.isBlockerName("PhoneHud_shop"), "PhoneHud_<piece> names are blockers")
assert(not Spot.isBlockerName("PhoneHud_codes"), "Codes' own chip spot is not a blocker")
assert(not Spot.isBlockerName("PhoneHudCodesSpot") and not Spot.isBlockerName("RailRun") and not Spot.isBlockerName(nil), "other names are not blockers")
local phone = {
    {x = 747.04, y = 10.9, w = 71, h = 71}, {x = 747.04, y = 90.64, w = 71, h = 71},   -- PhoneHud_tile1 / tile2 (Eggs, Fusion)
    {x = 747.04, y = 170.37, w = 71, h = 71}, {x = 747.04, y = 250.1, w = 71, h = 71},  -- PhoneHud_tile3 / tile4 (Potions, gear)
    {x = 22.23, y = 51.59, w = 158, h = 55}, {x = 22.23, y = 119.21, w = 158, h = 55},  -- PhoneHud_shop / dinos
    {x = 296.7, y = 24.85, w = 249.6, h = 37.05},                                        -- PhoneHud_sizePlate
    {x = 566, y = 65, w = 169, h = 44}, {x = 362, y = 72, w = 300, h = 44},              -- GoalsFoldedRect, ObjectivesRect
    {x = 230.61, y = 196.4, w = 381.78, h = 42}, {x = 616.29, y = 238.4, w = 107, h = 80.73}, -- ToastLaneRect, PhoneHud_timers
}
local onPhone = check("Studio 844x390 phone HUD", 843, 332, phone, true)
assert(onPhone.x + onPhone.w <= 747.04, "844x390: Codes must stay left of the right tiles (it covered Potions and the gear)")
-- BD-1461 (Studio QA 2026-12-11, 667 x 375 = canvas 666 x 317, after the first egg): every BeDinoUI Rect attribute as measured. The open Tasks
-- list (ObjectivesOpenRect, drawn only while tapped open) blocked every spot, so Codes fell back onto PhoneHud_tile3 (Potions).
local measured = {
    PhoneHud_tile1 = {574, 9.56, 642, 77.56}, PhoneHud_tile2 = {574, 86.19, 642, 154.19}, PhoneHud_tile3 = {574, 162.81, 642, 230.81},
    PhoneHud_tile4 = {574, 239.44, 642, 307.44}, PhoneHud_square1 = {291, 230.75, 375, 307.63}, PhoneHudAdminRect = {127, 9.38, 215, 53.38},
    GoalsRect = {489, 65.3, 658, 109.3}, PhoneHud_crystals = {21.38, 224.38, 166.38, 262.63}, PhoneHudFeedbackRect = {21.38, 9.38, 121.38, 53.38},
    ObjectivesOpenRect = {278.4, 72, 559, 261}, AdminRect = {136, 261, 256, 309}, FeedbackRect = {8, 261, 128, 309},
    WalletBlockRect = {1044.5, 8, 1259, 76.35}, TimersRect = {1023.05, 456.5, 1259, 638}, PhoneHud_timers = {446.63, 227, 547.63, 304.63},
    HudRect = {18, 589.2, 191.25, 642}, NoticeRect = {389.5, 8, 889.5, 33}, RailRect = {14, 178.61, 165.8, 481.39}, BadgeRect = {514.5, 36, 764.5, 60},
    PhoneHud_banner = {218.75, -23.38, 447.25, 17.88}, PhoneHud_sizePlate = {218.75, 21.63, 447.25, 57.25}, GoalsFoldedRect = {393, 65, 562, 109},
    PhoneHud_shop = {21.38, 47.38, 173.38, 100.25}, PhoneHud_dinos = {21.38, 112.63, 173.38, 165.5}, PhoneHud_eggs = {21.38, 269.38, 166.38, 307.63},
    ChipRect = {204.27, 173, 444.27, 221}, PhoneHud_admin = {127, 9.38, 215, 53.38}, PhoneHud_tellUs = {21.38, 9.38, 121.38, 53.38},
    ActionRect = {538.85, 588.5, 740.15, 638}, ObjectivesRect = {278.4, 72, 485, 116}, ToastLaneRect = {223.13, 187, 442.88, 227},
}
local all, hard, tiles = {}, {}, {}
for name, v in measured do
    assert(Spot.isBlockerName(name), name .. " is a blocker")
    local r = {x = v[1], y = v[2], w = v[3] - v[1], h = v[4] - v[2]}
    table.insert(all, r)
    if not Spot.isSoftBlockerName(name) then table.insert(hard, r) end
    if string.find(name, "PhoneHud_tile", 1, true) then table.insert(tiles, r) end
end
assert(Spot.isSoftBlockerName("ObjectivesOpenRect") and not Spot.isSoftBlockerName("ObjectivesRect") and not Spot.isSoftBlockerName("PhoneHud_tile3"), "only the open Tasks list is soft")
local spot = Spot.place({x = 666 - 128, y = 162, w = 110, h = 44}, all, 666, 317, hard)
for _, t in tiles do assert(not overlaps(spot, t), "667x375: Codes on a right tile (a Potions tap opened Codes)") end
for _, b in hard do assert(not overlaps(spot, b), "667x375: Codes on an always-shown HUD piece") end
assert(spot.x >= 0 and spot.y >= 0 and spot.x + spot.w <= 666 and spot.y + spot.h <= 317, "667x375: Codes on the canvas")
-- BD-1461 (Studio 848 x 423 = canvas 847 x 364, hub, no Tasks pill): the old HUD's TimersRect blocked the spot left of the tiles
local m848 = {
    ActionRect = {282.4, 265, 383.6, 309}, AdminRect = {136, 308, 256, 356}, BadgeRect = {8, 49.68, 144.6, 69.68}, ChipRect = {303.5, 220, 543.5, 268},
    FeedbackRect = {8, 308, 128, 356}, HudRect = {8, 8, 138.2, 47.68}, NoticeRect = {8, 71.68, 137.6, 91.68}, PhoneHudAdminRect = {130.38, 10.55, 218.38, 54.55},
    PhoneHudFeedbackRect = {24.05, 10.55, 124.05, 54.55}, PhoneHud_admin = {130.38, 10.55, 218.38, 54.55}, PhoneHud_banner = {227.27, -18.91, 619.73, 27.51},
    PhoneHud_crystals = {24.05, 259.77, 190.05, 302.81}, PhoneHud_dinos = {24.05, 135.26, 195.05, 194.76}, PhoneHud_eggs = {24.05, 310.41, 190.05, 353.45},
    PhoneHud_shop = {24.05, 60.58, 195.05, 120.08}, PhoneHud_sizePlate = {288.46, 31.73, 558.54, 71.82}, PhoneHud_square1 = {376.24, 266.94, 470.76, 353.45},
    PhoneHud_tellUs = {24.05, 10.55, 124.05, 54.55}, PhoneHud_tile1 = {742.99, 11.57, 819.99, 88.57}, PhoneHud_tile2 = {742.99, 99.52, 819.99, 176.52},
    PhoneHud_tile3 = {742.99, 187.48, 819.99, 264.48}, PhoneHud_tile4 = {742.99, 275.43, 819.99, 352.43}, PhoneHud_timers = {605.44, 262.72, 724.44, 350.07},
    RailRect = {146.6, 8, 480.6, 68}, TimersRect = {448.27, 76, 658, 218}, ToastLaneRect = {245.78, 214.72, 601.22, 262.72}, WalletBlockRect = {489, 8, 658, 62.7},
}
local all8, hard8, core8, tiles8 = {}, {}, {}, {}
for name, v in m848 do
    assert(Spot.isBlockerName(name), name .. " is a blocker")
    local r = {x = v[1], y = v[2], w = v[3] - v[1], h = v[4] - v[2]}
    table.insert(all8, r)
    if not Spot.isSoftBlockerName(name) then table.insert(hard8, r) end
    if Spot.isCoreBlockerName(name) then table.insert(core8, r) end
    if string.find(name, "PhoneHud_tile", 1, true) then table.insert(tiles8, r) end
end
assert(Spot.isCoreBlockerName("PhoneHud_tile2") and Spot.isCoreBlockerName("GoalsFoldedRect") and not Spot.isCoreBlockerName("TimersRect")
    and not Spot.isCoreBlockerName("PhoneHud_codes"), "core = the phone HUD pieces and the hub pills")
local spot8 = Spot.place({x = 847 - 128, y = 162, w = 110, h = 44}, all8, 847, 364, hard8, core8)
for _, t in tiles8 do assert(not overlaps(spot8, t), "848x423: Codes on a right tile (a Fusion tap opened Codes)") end
for _, b in core8 do assert(not overlaps(spot8, b), "848x423: Codes on a phone HUD piece") end
local same = Spot.place({x = 300, y = 10, w = 110, h = 44}, {{x = 0, y = 0, w = 50, h = 50}}, 666, 317, {})
assert(same.x == 300 and same.y == 10, "a clear default stays")
print("CodesButtonSpot passed")
'''


def scan():
    src = (ROOT / "src/client/GiftsPanel.client.luau").read_text(encoding="utf-8")
    assert src.count("CodesButtonSpot") == 1, "GiftsPanel must require CodesButtonSpot exactly once"
    block = src[src.index("Config.MenusCohesionEnabled == true then\n        local Spot"):]
    assert block.index("CodesButtonSpot") < block.index("\n    end\nend)"), "the rule must sit inside the MenusCohesionEnabled block"
    assert 'UDim2.new(1, -128, 0, 162)' in src, "flag off keeps the old fixed spot"
    # BD-1454: the blocker list and the re-place trigger both take the PhoneHud_<piece> rects (the Studio bug: only "...Rect" names counted)
    assert src.count("Spot.isBlockerName(name)") == 2, "GiftsPanel must use Spot.isBlockerName for the blockers AND the AttributeChanged re-place"
    assert 'if string.sub(name, -4) == "Rect" then' not in block, "the old Rect-only blocker filter is back (Codes sits on the right tiles)"
    # BD-1461: the hard list (no soft blockers) goes to Spot.place
    assert 'if not Spot.isSoftBlockerName(name) then table.insert(hard, r) end' in block and 'size.X, size.Y, hard, core)' in block \
        and 'if Spot.isCoreBlockerName(name) then table.insert(core, r) end' in block, \
        "GiftsPanel must pass the hard blockers (Codes fell onto the Potions tile at 667 x 375)"


MUTANTS = {  # BD-1461, applied to src/shared/CodesButtonSpot.luau
    'no fallback passes: Codes back on the tile': ('        local next = search(default, tier, width, height)\n        if next then return next, false end\n', ''),
    'no core pass (848: on the Fusion tile)': ('for _, tier in {hard, core} do', 'for _, tier in {hard} do'),
    'stale desktop rects are core': ('    return string.sub(name, 1, 9) == "PhoneHud_" and name ~= "PhoneHud_codes"', '    return true'),
    'the open Tasks list is hard again': ('Spot.SoftBlockers = {ObjectivesOpenRect = true}', 'Spot.SoftBlockers = {}'),
    'every piece is soft': ('return typeof(name) == "string" and Spot.SoftBlockers[name] == true', 'return typeof(name) == "string"'),
}


def run(runner, module):
    script = "local Spot = (function()\n" + module + "\nend)()\n" + BODY
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / "codes_button_spot.luau"
        path.write_text(script, encoding="utf-8")
        return subprocess.run([runner, str(path)], capture_output=True, text=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--runner", required=True)
    args = parser.parse_args()
    scan()
    module = (ROOT / "src/shared/CodesButtonSpot.luau").read_text(encoding="utf-8")
    result = run(args.runner, module)
    print(result.stdout, end="")
    print(result.stderr, end="")
    if result.returncode:
        raise SystemExit(result.returncode)
    for name, (old, new) in MUTANTS.items():
        assert old in module, "mutant target missing: " + name
        if run(args.runner, module.replace(old, new, 1)).returncode == 0:
            raise SystemExit("MUTANT SURVIVED: " + name)
    print("CodesButtonSpot: %d mutants caught" % len(MUTANTS))
