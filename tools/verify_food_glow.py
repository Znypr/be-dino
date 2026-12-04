"""BD-1382 food glow guard (owner 2026-12-04: "i dont like the food glowing across the entire map, maybe a hint of close by food only when the
player didint eat anything in a bit like 30 seconds. and slight glow for near by food.").

Source checks (no Studio): client outlines and sparkles only on near food (faint), a strong hint on the few nearest foods only after about 30 s
without eating, server special-food glows never drawn through the world and switched on by the client only near or as the hint.

    python tools/verify_food_glow.py
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLIENT = (ROOT / "src/client/FoodGlow.client.luau").read_text(encoding="utf-8")
SERVER = (ROOT / "src/server/FoodService.luau").read_text(encoding="utf-8")
errors = []

m = re.search(r"local NEAR, NEAR_T, NEAR_FILL_T = ([\d.]+), ([\d.]+), ([\d.]+)", CLIENT)
if not m:
    errors.append("FoodGlow: NEAR, NEAR_T, NEAR_FILL_T line missing")
else:
    near, near_t, near_fill = map(float, m.groups())
    if not 15 <= near <= 40:
        errors.append(f"NEAR {near} must stay a close range (15-40 studs), never map-wide")
    if near_t < .4:
        errors.append(f"NEAR_T {near_t}: the near outline must stay faint (outline transparency >= .4)")
    if near_fill < .95:
        errors.append(f"NEAR_FILL_T {near_fill}: near fill must stay almost invisible (>= .95)")

m = re.search(r"local HINT_AFTER, HINT_RADIUS, HINT_COUNT = ([\d.]+), ([\d.]+), ([\d.]+)", CLIENT)
if not m:
    errors.append("FoodGlow: HINT_AFTER, HINT_RADIUS, HINT_COUNT line missing")
else:
    after, radius, count = map(float, m.groups())
    if not 20 <= after <= 45:
        errors.append(f"HINT_AFTER {after}: the hungry hint starts after about 30 s without eating (20-45)")
    if radius > 90:
        errors.append(f"HINT_RADIUS {radius}: the hint is for close-by food only (<= 90)")
    if not 1 <= count <= 5:
        errors.append(f"HINT_COUNT {count}: only a few foods get the hint (1-5)")

NEEDLES = {
    "outline gate": "if food and (strong or food.d < NEAR) then",
    "strong only while hungry": "local strong = food ~= nil and hungry and i <= HINT_COUNT and food.d < HINT_RADIUS",
    "server glow gated near/hint": "glow.Enabled = food.d < NEAR or (hungry and food.d < HINT_RADIUS)",
    "far server glow off": "if glow then glow.Enabled = false end",
    "sparkle gated": "local lit = food.d < NEAR or (hinting() and food.d < HINT_RADIUS)",
    "eating resets the hint": 'character:GetAttributeChangedSignal("GrowthScore")',
}
for what, needle in NEEDLES.items():
    if needle not in CLIENT:
        errors.append(f"FoodGlow: {what} missing ({needle})")
if "glow.DepthMode = Enum.HighlightDepthMode.Occluded" not in SERVER:
    errors.append("FoodService.addGlow: the special-food Highlight must be Occluded (never drawn through trees and hills)")

if errors:
    print("\n".join("FAIL: " + e for e in errors))
    sys.exit(1)
print("food glow ok: faint outline near only, hungry hint after ~30 s on the nearest few, server glows occluded and near-only")
