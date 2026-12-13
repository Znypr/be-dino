"""Verify UI kit v2 (BD-1515 / BD-1516 / BD-1517, docs/271): the skin layer's pure helpers, the manifest, the text style and the motion
numbers, offline with the pinned Luau runner, plus source wiring and mutants.

    python tools/verify_ui_skin.py --runner <luau>

Why: kit v2 replaces code-drawn looks with painted 9-slice pieces. The manifest is filled by Art after an upload; a bad rect or centre
would draw a broken piece on every screen, so the manifest rules and the slice maths are checked here before any picture exists.
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


def module(name, body):
    body = re.sub(r'require\(script\.Parent\.(\w+)\)', r'MOD_\1', body)
    return 'local MOD_%s = (function()\n%s\nend)()\n' % (name, body)


TESTS = r'''
local S, U, M = MOD_UiSkin, MOD_UiText, MOD_KitMotion
local fails = {}
local function check(ok, what) if not ok then table.insert(fails, what) end end

-- a good fake manifest in Art's format (kit-v2.json, 2026-12-14): two sheets, one uploaded
local good = {version = 1, outlinePx = 6,
    sheets = {["1"] = {file = "kit-v2-sheet-1.png", size = {1024, 1024}, assetId = "rbxassetid://123"},
        ["2"] = {file = "kit-v2-sheet-2.png", size = {1024, 1024}}},
    pieces = {
        Button_green = {sheet = "1", offset = {0, 0}, size = {256, 96}, sliceCenter = {40, 36, 216, 60}, sliceScale = 0.5, stretch = "both"},
        Tile_red = {sheet = "2", offset = {256, 0}, size = {256, 256}, sliceCenter = {50, 50, 206, 206}, sliceScale = 0.5},
        Panel = {sheet = "1", offset = {0, 96}, size = {256, 256}, sliceCenter = {48, 48, 208, 208}, sliceScale = 0.5},
        Slot_selected = {sheet = "1", offset = {256, 96}, size = {128, 128}, sliceCenter = {30, 30, 98, 98}, sliceScale = 0.5},
        Slot = {sheet = "1", offset = {384, 96}, size = {128, 128}, sliceCenter = {30, 30, 98, 98}, sliceScale = 0.5},
        Toggle_on = {sheet = "1", offset = {512, 0}, size = {192, 80}, sliceScale = 0.5, stretch = "none"},
    }}
check(#S.check(good) == 0, "a good manifest passes: " .. table.concat(S.check(good), "; "))

-- resolve: the uploaded sheet resolves, the empty one does not, unknown pieces do not; assetId forms
local e = S.resolve(good, "Button", "green")
check(e ~= nil and e.id == "rbxassetid://123" and e.sheet == "1", "an uploaded piece resolves")
check(S.resolve(good, "Tile", "red") == nil, "a piece on a sheet with no assetId falls back")
check(S.resolve(good, "Button", "blue") == nil, "a piece not in the manifest falls back")
check(S.resolve(good, "Slot") ~= nil and S.key("Slot", nil) == "Slot" and S.key("Slot", "") == "Slot" and S.key("Slot", "selected") == "Slot_selected", "Slot / Slot_selected names")
check(S.imageId(456) == "rbxassetid://456" and S.imageId("789") == "rbxassetid://789", "a plain number becomes an asset id")
check(S.imageId(nil) == nil and S.imageId("") == nil and S.imageId(0) == nil and S.imageId("rbxassetid://0") == nil, "no id = not uploaded")

-- slice maths: sliceCenter is the Rect; SliceScale = Art's sliceScale (720 px screen) x the device factor, clamped
local p = S.sliceProps(e :: any, 720)
check(p.offset[1] == 0 and p.offset[2] == 0 and p.size[1] == 256 and p.size[2] == 96, "offset / size are the ImageRect")
check(p.center[1] == 40 and p.center[2] == 36 and p.center[3] == 216 and p.center[4] == 60 and p.scaleType == "Slice", "sliceCenter is the Rect")
check(math.abs(p.sliceScale - 0.5) < 1e-9, "on a 720 px screen SliceScale = Art's 0.5")
check(math.abs(S.sliceProps(e :: any, 1080).sliceScale - 0.75) < 1e-9, "a 1080 px screen draws it 1.5x")
check(math.abs(S.sliceProps(e :: any, 355).sliceScale - 0.375) < 1e-9, "a phone keeps the 0.75 device floor")
check(S.deviceFactor(5000) == S.MaxDevice and S.deviceFactor(100) == S.MinDevice, "the device factor has limits")
local t = S.sliceProps(S.resolve(good, "Toggle", "on") :: any, 720)
check(t.scaleType == "Fit" and t.center == nil, "stretch none (toggles) is not sliced")

-- batching: one sheet's pieces one after another, stable, unknown pieces last
local list = {{part = "Tile", variant = "red"}, {part = "Button", variant = "green"}, {part = "Button", variant = "blue"}, {part = "Panel"}, {part = "Slot", variant = "selected"}}
local o = S.order(good, list)
local names = {}
for _, it in o do table.insert(names, S.key(it.part, it.variant)) end
check(table.concat(names, ",") == "Button_green,Panel,Slot_selected,Tile_red,Button_blue", "order groups sheets: " .. table.concat(names, ","))

-- bad manifests are caught
local function bad(key, entry, what)
    local m = {version = 1, sheets = good.sheets, pieces = {[key] = entry}}
    check(#S.check(m) > 0, "caught: " .. what)
end
local function piece(over)
    local base = {sheet = "1", offset = {0, 0}, size = {100, 50}, sliceCenter = {10, 10, 80, 40}, sliceScale = 0.5, stretch = "both"}
    for k, v in over do base[k] = v end
    return base
end
bad("Buton_green", piece({}), "an unknown piece")
bad("Button_pink", piece({}), "an unknown colour")
bad("Panel_green", piece({}), "a variant on a piece without variants")
bad("Button", piece({}), "a Button without its colour")
bad("Button_green", piece({sheet = "9"}), "a missing sheet")
bad("Button_green", piece({offset = {900, 0}, size = {200, 50}}), "a piece off its sheet")
bad("Button_green", piece({sliceCenter = {0, 10, 80, 40}}), "a sliceCenter touching the left edge")
bad("Button_green", piece({sliceCenter = {10, 10, 100, 40}}), "a sliceCenter touching the right edge")
bad("Button_green", piece({sliceCenter = {10, 10, 10, 40}}), "a sliceCenter with no stretch")
bad("Button_green", piece({stretch = "y"}), "an unknown stretch")
bad("Button_green", piece({sliceScale = 0}), "a zero sliceScale")

-- the shipped manifest: valid, and (until the upload) every piece without an id falls back to a UiKit role
check(#S.check(S.Manifest) == 0, "the shipped manifest passes: " .. table.concat(S.check(S.Manifest), "; "))
for part, spec in S.Parts do
    for _, variant in (spec.variants or {""}) do
        local role = spec.role
        local r = if type(role) == "table" then role[variant] else role
        check(type(r) == "string" and #r > 0, part .. " " .. variant .. " has a fallback role")
    end
end
for _, part in {"Button", "Tile", "CounterPlate", "PlusButton", "TimerPill", "Slot", "Panel", "TitleStrip", "CloseButton", "Card", "Toggle", "SettingsRow", "IconCircle"} do
    check(S.Parts[part] ~= nil and type(S[part]) == "function", "component " .. part)
end

-- text: floors, a few sizes, two faces, the stroke share
check(U.size("body", 355, true) >= 19 and U.size("small", 355, true) >= 19, "phone text never under 19 px")
check(U.size("small", 300, false) >= 14, "desktop text never under 14 px")
check(U.size("title", 1080, false) > U.size("number", 1080, false) and U.size("number", 1080, false) > U.size("button", 1080, false)
    and U.size("button", 1080, false) > U.size("body", 1080, false), "title > number > button > body on a big screen")
local n = 0
for _ in U.Styles do n += 1 end
check(n <= 5, "a few text sizes (" .. n .. ")")
check(string.find(U.face("button"), "FredokaOne") ~= nil and string.find(U.face("body"), "FredokaOne") ~= nil, "FredokaOne for buttons and body")
check(string.find(U.face("number"), "LuckiestGuy") ~= nil and string.find(U.face("title"), "LuckiestGuy") ~= nil, "LuckiestGuy for numbers and titles")
check(U.stroke(20) == 2 and U.stroke(40) == 4 and U.stroke(10) == 2, "the stroke is ~10 % of the size, at least 2 px")

-- motion: the LEAD's numbers (docs/271 s4)
check(M.Spec.press.scale == 0.92 and M.Spec.press.time == 0.1 and M.Spec.press.style == "Quad", "press = Quad 0.1 s to 0.92")
check(M.Spec.release.scale == 1 and M.Spec.release.time == 0.3 and M.Spec.release.style == "Back", "release = Back 0.3 s")
check(M.Spec.pop.from == 0.8 and M.Spec.pop.to == 1 and M.Spec.pop.style == "Back" and M.Spec.pop.dir == "Out", "panel pop 0.8 to 1 Back Out")
check(M.Spec.clickSound == "ui_click" and M.Spec.openSound == "ui_open", "the kit sounds")

if #fails > 0 then
    for _, f in fails do print("FAIL: " .. f) end
    error(#fails .. " UI kit v2 checks failed")
end
print("UIKITV2 OK")
'''

SOURCE_CHECKS = [
    ("src/shared/UiSkin.luau", "Enum.ScaleType.Slice", "pieces are 9-sliced"),
    ("src/shared/UiSkin.luau", "ImageRectOffset", "pieces are regions of a sheet"),
    ("src/shared/UiSkin.luau", "SliceCenter = Rect.new", "the centre is set from the manifest"),
    ("src/shared/UiSkin.luau", "Enum.ScaleType.Fit", "stretch-none pieces are not sliced"),
    ("src/shared/UiSkinManifest.luau", "GENERATED by tools/kit_v2_manifest.py", "the manifest is generated from Art's JSON"),
    ("src/shared/UiSkin.luau", "Motion.bind(", "tappable pieces bind the kit motion"),
    ("src/shared/UiSkin.luau", "Text.apply(", "words use the kit text style"),
    ("src/shared/UiText.luau", "Enum.ApplyStrokeMode.Contextual", "the stroke is Contextual"),
    ("src/shared/UiText.luau", "Enum.LineJoinMode.Round", "round stroke joins"),
    ("src/shared/UiText.luau", "StrokeSizingMode.ScaledSize", "the stroke scales with the text where supported"),
    ("src/shared/KitMotion.luau", "ReduceMotion", "Reduce Motion skips the tweens"),
    ("src/shared/UiKit.luau", 'Config.MotionPresetsEnabled == true then require(script.Parent:WaitForChild("KitMotion")).bind(b)', "kit buttons press (flagged)"),
    ("src/shared/UiKit.luau", ".KitTextEnabled == true", "kit text follows UiText behind its flag"),
    ("src/shared/UiKit.luau", "t.FontFace = K.textFace(kind)", "kit labels take their face from K.textFace (not K.face: that sizes a button face)"),
    ("src/client/GiftsPanel.client.luau", "UiKit\")).popOnShow(panel)", "the Codes panel pops when shown"),
    ("src/client/FeedbackClient.client.luau", "UiKit\")).popOnShow(panel)", "the Tell us! panel pops when shown"),
]
FORBIDDEN = [
    ("src/shared/UiSkin.luau", "UIGradient", "no code-drawn gradient in the skin layer (the UiKit fallback owns those)"),
    ("src/shared/UiSkin.luau", "UICorner", "no code-drawn corner in the skin layer"),
]
MUTANTS = {
    "device factor not clamped": ("src/shared/UiSkin.luau", "return math.clamp(shortSide / S.ReferenceHeight, S.MinDevice, S.MaxDevice)", "return shortSide / S.ReferenceHeight"),
    "device factor ignored": ("src/shared/UiSkin.luau", "e.sliceScale * S.deviceFactor(shortSide)", "e.sliceScale"),
    "empty id resolves": ("src/shared/UiSkin.luau", 'if type(assetId) ~= "string" or assetId == "" or assetId == "rbxassetid://0" then', 'if type(assetId) ~= "string" then'),
    "toggles sliced": ("src/shared/UiSkin.luau", 'local sliced = e.stretch ~= "none"', "local sliced = true"),
    "slot name": ("src/shared/UiSkin.luau", 'if variant and variant ~= "" then', "if variant then"),
    "order not by sheet": ("src/shared/UiSkin.luau", "if a.sheet ~= b.sheet then return a.sheet < b.sheet end ", ""),
    "no edge check": ("src/shared/UiSkin.luau", "if c[1] <= 0 or c[2] <= 0 or", "if false and"),
    "phone floor gone": ("src/shared/UiText.luau", "if touch then U.PhoneFloor else U.DesktopFloor", "U.DesktopFloor"),
    "thin stroke": ("src/shared/UiText.luau", "U.StrokeShare, U.StrokeMin = 0.10, 2", "U.StrokeShare, U.StrokeMin = 0.05, 1"),
    "slow press": ("src/shared/KitMotion.luau", 'press = {scale = 0.92, time = 0.1, style = "Quad", dir = "Out"}', 'press = {scale = 0.85, time = 0.2, style = "Quad", dir = "Out"}'),
}


def bundle(overrides=None):
    overrides = overrides or {}
    parts = []
    for name in ("UiTokens", "UiSkinManifest", "UiText", "KitMotion", "UiSkin"):
        rel = "src/shared/%s.luau" % name
        parts.append(module(name, overrides.get(rel, read(rel))))
    parts.append(TESTS)
    return "".join(parts)


def run(runner, src):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "ui_skin.luau"
        path.write_text(src, encoding="utf-8")
        res = subprocess.run([runner, str(path)], capture_output=True, text=True, encoding="utf-8")
    return res.returncode == 0 and "UIKITV2 OK" in res.stdout, res.stdout + res.stderr


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--runner", required=True)
    args = ap.parse_args()
    ok, out = run(args.runner, bundle())
    if not ok:
        print(out[-3000:])
        print("FAIL: UI kit v2 checks")
        return 1
    problems = []
    for rel, needle, what in SOURCE_CHECKS:
        if needle not in read(rel):
            problems.append("%s: %s (missing %r)" % (rel, what, needle))
    for rel, needle, what in FORBIDDEN:
        if needle in read(rel):
            problems.append("%s: %s (found %r)" % (rel, what, needle))
    caught = 0
    for name, (rel, old, new) in MUTANTS.items():
        body = read(rel)
        if old not in body:
            problems.append("mutant target missing: " + name)
            continue
        survived, _ = run(args.runner, bundle({rel: body.replace(old, new, 1)}))
        if survived:
            problems.append("mutant survived: " + name)
        else:
            caught += 1
    if problems:
        for p in problems:
            print("FAIL: " + p)
        return 1
    print("UI kit v2 passed: skin helpers, manifest rules, text style, motion numbers, source wiring, %d mutants caught" % caught)
    return 0


if __name__ == "__main__":
    sys.exit(main())
