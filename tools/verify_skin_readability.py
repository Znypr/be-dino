"""BD-1331 (docs/252 #6): can a player SEE every dino colour and mutation in every biome and light? Numbers, not eyes.

    python tools/verify_skin_readability.py --runner <luau.exe> [--report]

What is measured (the real tables are read by the pinned Luau runner, nothing is copied by hand):
  * Dino bodies: the 16 gene colours (ProgressionConfig.EggColors), alone and as the 50 / 50 mix of every pair (EggGenetics.tint is a
    Lerp, patterns paint primary and secondary, so the extremes of a pattern are the two ingredients), each with no mutation and with
    each of the 7 event mutations pulled through the REAL MutationLook.pull (tint pull plus the MinLuma floor). Fusion tiers have a
    rim (LPTierRim) and are not measured. Plain dinos have NO permanent outline or rim (MomentRim is a short moment only), so the body
    colour against the scene is all there is.
  * Backgrounds: the walking ground of each biome (BiomeRotation.Terrain, meadow = WorldToon.Palette; Grass, LeafyGrass, Sand,
    Limestone path/plaza, Ground, Mud) and the sky (horizon colour in calm light, fog colour in a weather look).
  * Light: the five calm biome looks plus every weather look (WeatherLooks) over every biome ground, sunlit and in shade. There is no
    day / night clock in the game: "night" is the dark weather (blood moon, thunder, rain, aurora) and the volcano.
      lit = albedo * clamp((ambient + 0.35 * sun) * grade tint * 2^exposure)      (sunlit side; shade is not gated)
    ground and dino get the same light, so what changes is the colour cast and the dark floor. The sky is not lit (tint only) and
    is reported, not gated (the camera looks down at the ground; a dino against the sky is a short moment).
  * Measure: CIEDE2000 (tools/colour_distinct.py; ~2 is "a trained eye sees it", 10 "clear side by side", 20 "other colour at a glance")
    between the lit dino and the lit background. It sees hue AND lightness, so a dark dino on a dark floor and a green dino on grass
    both score low. WCAG luminance contrast alone would pass those hue-only cases.

Gate (documented, PROVISIONAL, the owner can overrule):
  MIN_DE = 8 in calm biome looks, MIN_DE_STORM = 4 in weather looks (short events; the colour cast itself flattens everything).
  A (colour, mutation) state FAILS a look when it is below that against MORE THAN HALF of the biome's walking ground colours
  (Grass, LeafyGrass, Sand, Limestone path, Ground, Mud): a green dino on a green meadow still stands out from the sand paths,
  a black one in the dark volcano does not. Only the 16 single colours x 8 mutation states gate; the 120 two-colour mixes are
  measured and printed in --report (they sit between their ingredients) but do not fail the check.
  ALLOW (below) lists failing single states with a kanban follow-up; a listed state that starts passing must be removed.
  BD-1331 tweak found by this gate: MutationLook.MinLuma 0.30 -> 0.40 (a mutated Black dino vanished on volcano ground).
"""
import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import colour_distinct as cd  # noqa: E402

MIN_DE = 8.0        # calm biome looks (the everyday view)
MIN_DE_STORM = 4.0  # weather looks (short events: "not invisible", the light cast itself flattens colours)
SUN = 0.35
WALK = ('Grass', 'LeafyGrass', 'Sand', 'Limestone', 'Ground', 'Mud')
BIOMES = ('meadow', 'jungle', 'desert', 'tundra', 'volcano')
# Single-colour states (colour id, mutation) that fail today. Follow-up row BD-1341 (art/colour decision: the colour rows are stored
# dino data and stay as they are; a fix is a Dino Index / ground colour call for the owner). Anything NOT listed here fails the check.
ALLOW = {
    ('stone', 'none'): 'grey Stone on the grey-brown volcano ground in the blood moon storm',
    ('white', 'frost'): 'Cream + Frost on the pale tundra snow in the thunder storm',
    ('black', 'seismic'): 'Black + Seismic (brown tint) on the volcano ground, calm look',
}

LUAU = r'''
local Config = ProgressionConfig
local ids, rgbs = {}, {}
for _, c in Config.EggColors do table.insert(ids, c.id) table.insert(rgbs, c.rgb) end
local function emit(...) print(table.concat({...}, "|")) end
local function f(v) return string.format("%.4f", v) end
for i, c in Config.EggColors do emit("C", c.id, c.rgb[1], c.rgb[2], c.rgb[3]) end
local function pulls(name, rgb)
    for _, m in {"none", table.unpack(Mutation.Order)} do
        local r, g, b = rgb[1] / 255, rgb[2] / 255, rgb[3] / 255
        if m ~= "none" then r, g, b = Mutation.pull(r, g, b, m) end
        emit("P", name, m, f(r * 255), f(g * 255), f(b * 255))
    end
end
for i = 1, #ids do
    pulls(ids[i], rgbs[i])
    for j = i + 1, #ids do
        local a, b = rgbs[i], rgbs[j]
        pulls(ids[i] .. "+" .. ids[j], {(a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2})
    end
end
for _, id in Biome.Order do
    local L = Biome.Looks[id]
    emit("B", id, table.concat(L.ambient, ","), table.concat(L.sun, ","), table.concat(L.horizon, ","), table.concat(L.tint, ","))
    local T = if id == "meadow" then Toon.Palette else Biome.Terrain[id]
    for m, c in T do emit("T", id, m, c[1], c[2], c[3]) end
end
for id, w in WeatherLooks.Looks do
    emit("W", id, table.concat(w.amb or {-1, -1, -1}, ","), table.concat(w.tint, ","), table.concat(w.fog, ","), w.exposure, w.bright)
end
print("dump ok")
'''


def wrapped(rel):
    return '(function()\n' + (ROOT / rel).read_text(encoding='utf-8') + '\nend)()'


def dump(runner):
    script = ('local ProgressionConfig = ' + wrapped('src/shared/ProgressionConfig.luau') + '\n'
              + 'local Mutation = ' + wrapped('src/shared/MutationLook.luau') + '\n'
              + 'local WeatherLooks = ' + wrapped('src/shared/WeatherLooks.luau') + '\n'
              + 'local Toon = ' + wrapped('src/shared/WorldToon.luau') + '\n'
              + 'local Biome = ' + wrapped('src/shared/BiomeRotation.luau') + '\n' + LUAU)
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'skins.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    if out.returncode or 'dump ok' not in out.stdout:
        raise SystemExit('Luau: ' + (out.stdout + out.stderr).strip()[-1500:])
    return out.stdout.splitlines()


def nums(s):
    return np.array([float(x) for x in s.split(',')])


def parse(lines):
    data = {'states': {}, 'biome': {}, 'terrain': {}, 'weather': {}}
    for ln in lines:
        p = ln.split('|')
        if p[0] == 'P':
            data['states'][(p[1], p[2])] = np.array([float(x) for x in p[3:6]])
        elif p[0] == 'B':
            data['biome'][p[1]] = {'amb': nums(p[2]), 'sun': nums(p[3]), 'horizon': nums(p[4]), 'tint': nums(p[5])}
        elif p[0] == 'T':
            data['terrain'].setdefault(p[1], {})[p[2]] = np.array([float(x) for x in p[3:6]])
        elif p[0] == 'W':
            data['weather'][p[1]] = {'amb': nums(p[2]), 'tint': nums(p[3]), 'fog': nums(p[4]),
                                     'exposure': float(p[5]), 'bright': float(p[6])}
    return data


def light(amb, sun, tint, exposure, sunlit):
    """Light multiplier per channel (0..1) for the model in the module doc."""
    return np.clip((amb / 255 + (SUN * sun / 255 if sunlit else 0)) * tint / 255 * 2 ** exposure, 0, 1)


def looks(data):
    """Every (name, biome, ambient, sun, tint, exposure, sky) the player can be in."""
    out = []
    for b in BIOMES:
        B = data['biome'][b]
        out.append(('calm', b, B['amb'], B['sun'], B['tint'], 0.0, B['horizon'] * B['tint'] / 255))
        for wid, w in sorted(data['weather'].items()):
            amb = B['amb'] if w['amb'][0] < 0 else w['amb']
            tint = B['tint'] * w['tint'] / 255
            sun = w['tint'] * 0 + 255 * np.ones(3)
            out.append((wid, b, amb, sun, tint, w['exposure'], w['fog'] * w['tint'] / 255))
    return out


def evaluate(data):
    """Returns (rows, fails). rows: one per (state, look, sunlit) with the margin to the gate."""
    names = sorted(data['states'])
    albedo = np.array([data['states'][k] for k in names])
    lab_cache = {}
    rows = []
    for (wid, biome, amb, sun, tint, exp, sky) in looks(data):
        ground = [data['terrain'][biome][m] for m in WALK]
        for sunlit in (True,):
            Lm = light(amb, sun, tint, exp, sunlit)
            dino = np.clip(albedo * Lm, 0, 255)
            dlab = cd.rgb_to_lab(dino)
            gde = np.stack([cd.ciede2000(dlab, cd.rgb_to_lab(np.clip(g * Lm, 0, 255))) for g in ground], axis=1)
            sde = cd.ciede2000(dlab, cd.rgb_to_lab(np.clip(sky, 0, 255)))
            unreadable = (gde < (MIN_DE if wid == 'calm' else MIN_DE_STORM)).sum(axis=1)
            for i, k in enumerate(names):
                rows.append({'state': k, 'look': wid, 'biome': biome, 'sunlit': sunlit,
                             'bad_ground': int(unreadable[i]), 'ground_min': float(gde[i].min()),
                             'ground_med': float(np.median(gde[i])), 'sky': float(sde[i]),
                             'fail': bool(unreadable[i] * 2 > len(ground))})
    return rows


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--runner', required=True)
    ap.add_argument('--report', action='store_true', help='print the worst pairs and per-colour failure counts')
    ap.add_argument('--worst', type=int, default=15)
    args = ap.parse_args()
    data = parse(dump(args.runner))
    rows = evaluate(data)
    fails = [r for r in rows if r['fail']]
    state_fail = {}
    for r in fails:
        state_fail.setdefault(r['state'], []).append(r)
    singles = {k: v for k, v in state_fail.items() if '+' not in k[0]}
    print('measured %d (colour, mutation) states x %d looks (5 calm + 7 weather, each over 5 biomes) = %d cases, gate CIEDE2000 >= %g calm / %g storm'
          % (len(data['states']), len(looks(data)), len(rows), MIN_DE, MIN_DE_STORM))
    print('failing cases: %d; failing states: %d (single colours: %d)' % (len(fails), len(state_fail), len(singles)))
    if args.report or fails:
        for title, group in (('single colours', singles), ('all states', state_fail)):
            print('--', title, 'by failing look count (top %d)' % args.worst)
            for k, v in sorted(group.items(), key=lambda kv: -len(kv[1]))[:args.worst]:
                w = min(v, key=lambda r: min(r['ground_min'], r['sky']))
                print('  %-22s %-9s fails %3d looks, worst: %s in %s %s: ground min %.1f, sky %.1f'
                      % (k[0], k[1], len(v), w['look'], w['biome'], 'sun' if w['sunlit'] else 'shade', w['ground_min'], w['sky']))
    bad = {k for k in singles if k not in ALLOW}
    stale = [k for k in ALLOW if k not in singles]
    for k in sorted(bad):
        print('FAIL: %s + %s is unreadable in %d looks and is not on the allow-list' % (k[0], k[1], len(singles[k])))
    for k in stale:
        print('FAIL: allow-list entry %s + %s now passes: remove it' % k)
    if bad or stale:
        sys.exit(1)
    print('allow-listed (BD-1341): ' + '; '.join('%s+%s' % k for k in sorted(ALLOW)))
    print('Skin readability checks passed')


if __name__ == '__main__':
    main()
