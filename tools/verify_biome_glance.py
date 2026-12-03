"""BD-1356 (docs/255 proposal 2): the biome GLANCE test, modelled, no screenshots. Can a player tell the five biomes apart at a glance?

    python tools/verify_biome_glance.py --runner <luau.exe> [--report]
    python tools/verify_biome_glance.py --captures docs/evidence/<folder>      (lead use only, not CI, needs Pillow)

Model (the real tables are read by the pinned Luau runner: BiomeRotation.Looks / .Terrain, meadow = WorldToon.Palette; nothing copied by hand):
  glance colour = GROUND_W * ground + SKY_W * sky + FOG_W * fog        (a mean colour of one frame: the 64 px mean of a capture)
    ground = the walking ground, weighted mean of Grass .35, LeafyGrass .20, Ground .15, Sand .10, Limestone .10, Mud .10, lit like
             tools/verify_skin_readability.py: albedo * clamp((ambient + 0.35 * sun) * tint, 0, 1)
    sky    = .7 * horizon + .3 * skyTop (Atmosphere.Color and .Decay), tint only (the sky is not lit)
    fog    = FogColor, tint only
  then the look's grade is applied to the mix: saturation (luma + (c - luma) * (1 + sat)) and contrast ((c - .5) * (1 + contrast) + .5).
  Weights are a camera that looks down at the ground (half the frame), a fifth sky and 0.3 haze: PROVISIONAL, the lead can overrule.
  Distance = CIEDE2000 (tools/colour_distinct.py), all 10 biome pairs reported.

Gate: every pair must be at least MIN_DE apart. MIN_DE is calibrated on today's looks (see THRESHOLD NOTE): 15, between "clear side by side" (10) and "other colour at a glance" (20).
Mutants (always run after the real check, each MUST fail): desert made the volcano look, volcano made the desert look, tundra made the
meadow look, jungle given the meadow light and mist, and desert only 60 percent of the way to volcano (a near pair).
ALLOW lists pairs that fail today with a kanban follow-up; a listed pair that starts passing must be removed.
"""
import argparse
import copy
import itertools
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import colour_distinct as cd  # noqa: E402
import verify_skin_readability as sr  # noqa: E402  (wrapped Luau loader, nums, light model)

BIOMES = sr.BIOMES
GROUND_W, SKY_W, FOG_W = 0.5, 0.2, 0.3
WALK_W = {'Grass': .35, 'LeafyGrass': .20, 'Ground': .15, 'Sand': .10, 'Limestone': .10, 'Mud': .10}
SKY_HORIZON_SHARE = 0.7
# THRESHOLD NOTE (measured 2026-12-03): today's pairs run 18.0 (meadow / jungle, closest) to 57.9; desert / volcano is 38.2, so nothing
# needs the allow-list. 15 sits under the weakest real pair (18.0) and above the "desert 60 percent toward volcano" mutant (14.4),
# so a look that drifts most of the way toward another biome trips it.
MIN_DE = 15.0
# Pairs that fail MIN_DE today: pair -> follow-up row. Looks stay as they are (this check measures, art owns the colours).
ALLOW = {}

LUAU = r'''
local function emit(...) print(table.concat({...}, "|")) end
for _, id in Biome.Order do
    local L = Biome.Looks[id]
    emit("B", id, table.concat(L.ambient, ","), table.concat(L.sun, ","), table.concat(L.horizon, ","), table.concat(L.skyTop, ","),
        table.concat(L.fog, ","), table.concat(L.tint, ","), L.sat, L.contrast)
    local T = if id == "meadow" then Toon.Palette else Biome.Terrain[id]
    for m, c in T do emit("T", id, m, c[1], c[2], c[3]) end
end
print("dump ok")
'''


def dump(runner):
    script = ('local Toon = ' + sr.wrapped('src/shared/WorldToon.luau') + '\n'
              + 'local Biome = ' + sr.wrapped('src/shared/BiomeRotation.luau') + '\n' + LUAU)
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / 'glance.luau'
        path.write_text(script, encoding='utf-8')
        out = subprocess.run([runner, str(path)], capture_output=True, text=True)
    if out.returncode or 'dump ok' not in out.stdout:
        raise SystemExit('Luau: ' + (out.stdout + out.stderr).strip()[-1500:])
    return out.stdout.splitlines()


def parse(lines):
    data = {'look': {}, 'terrain': {}}
    for ln in lines:
        p = ln.split('|')
        if p[0] == 'B':
            data['look'][p[1]] = {'amb': sr.nums(p[2]), 'sun': sr.nums(p[3]), 'horizon': sr.nums(p[4]), 'skyTop': sr.nums(p[5]),
                                  'fog': sr.nums(p[6]), 'tint': sr.nums(p[7]), 'sat': float(p[8]), 'contrast': float(p[9])}
        elif p[0] == 'T':
            data['terrain'].setdefault(p[1], {})[p[2]] = np.array([float(x) for x in p[3:6]])
    return data


def grade(rgb, sat, contrast):
    """ColorCorrection: saturation about the luma, then contrast about mid grey (0..255 in and out)."""
    c = np.clip(np.asarray(rgb, dtype=float), 0, 255) / 255
    luma = c @ np.array([0.2126, 0.7152, 0.0722])
    c = luma + (c - luma) * (1 + sat)
    c = (c - 0.5) * (1 + contrast) + 0.5
    return np.clip(c, 0, 1) * 255


def glance(data, biome):
    L, T = data['look'][biome], data['terrain'][biome]
    lit = sr.light(L['amb'], L['sun'], L['tint'], 0.0, True)
    ground = sum(w * np.clip(T[m] * lit, 0, 255) for m, w in WALK_W.items()) / sum(WALK_W.values())
    sky = (SKY_HORIZON_SHARE * L['horizon'] + (1 - SKY_HORIZON_SHARE) * L['skyTop']) * L['tint'] / 255
    fog = L['fog'] * L['tint'] / 255
    mix = GROUND_W * ground + SKY_W * sky + FOG_W * fog
    return grade(mix, L['sat'], L['contrast'])


def pairs(colours):
    """[(distance, a, b)] for all unordered pairs, closest first."""
    out = [(float(cd.de(colours[a], colours[b])), a, b) for a, b in itertools.combinations(colours, 2)]
    return sorted(out)


def failing(colours):
    return [(d, a, b) for d, a, b in pairs(colours) if d < MIN_DE and (a, b) not in ALLOW and (b, a) not in ALLOW]


def mutate(data, name):
    m = copy.deepcopy(data)
    if name == 'desert=volcano':
        m['look']['desert'], m['terrain']['desert'] = m['look']['volcano'], m['terrain']['volcano']
    elif name == 'volcano=desert':
        m['look']['volcano'], m['terrain']['volcano'] = m['look']['desert'], m['terrain']['desert']
    elif name == 'tundra=meadow':
        m['look']['tundra'], m['terrain']['tundra'] = m['look']['meadow'], m['terrain']['meadow']
    elif name == 'jungle=meadow look':  # same light and mist, own ground: the ground alone must not carry the identity
        m['look']['jungle'] = m['look']['meadow']
    elif name == 'desert 60% to volcano':
        for k in ('amb', 'sun', 'horizon', 'skyTop', 'fog', 'tint'):
            m['look']['desert'][k] = m['look']['desert'][k] * 0.4 + m['look']['volcano'][k] * 0.6
        m['terrain']['desert'] = {k: m['terrain']['desert'][k] * 0.4 + m['terrain']['volcano'][k] * 0.6 for k in m['terrain']['desert']}
    else:
        raise KeyError(name)
    return m


MUTANTS = ('desert=volcano', 'volcano=desert', 'tundra=meadow', 'jungle=meadow look', 'desert 60% to volcano')


def captures(folder, runner=None):
    """Lead use: mean colour of each capture at 64 px wide, and the distances between them (files named <biome>-... group by biome)."""
    from PIL import Image
    files = sorted(p for p in Path(folder).iterdir() if p.suffix.lower() in ('.jpg', '.jpeg', '.png'))
    if not files:
        raise SystemExit('no images in ' + str(folder))
    means = {}
    for f in files:
        im = Image.open(f).convert('RGB')
        im = im.resize((64, max(1, round(64 * im.height / im.width))), Image.BILINEAR)
        means[f.name] = np.asarray(im, dtype=float).reshape(-1, 3).mean(axis=0)
        print('%-28s mean RGB %s' % (f.name, tuple(int(round(v)) for v in means[f.name])))
    if len(means) > 1:
        print('-- pair distances (CIEDE2000, closest first; gate in CI is %g between biomes)' % MIN_DE)
        for d, a, b in pairs(means):
            print('  %6.1f  %s  vs  %s' % (d, a, b))


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--runner')
    ap.add_argument('--report', action='store_true')
    ap.add_argument('--captures', help='folder of Studio captures: print 64 px mean colours and distances (lead use, never fails)')
    args = ap.parse_args()
    if args.captures:
        captures(args.captures)
        return
    if not args.runner:
        ap.error('--runner is required (or --captures)')
    data = parse(dump(args.runner))
    missing = [b for b in BIOMES if b not in data['look'] or b not in data['terrain']]
    if missing:
        raise SystemExit('FAIL: biome tables missing for ' + ', '.join(missing))
    colours = {b: glance(data, b) for b in BIOMES}
    for b in BIOMES:
        print('glance %-8s RGB %s' % (b, tuple(int(round(v)) for v in colours[b])))
    allp = pairs(colours)
    print('%d biome pairs, CIEDE2000, gate >= %g:' % (len(allp), MIN_DE))
    for d, a, b in allp:
        tag = ' (allow-listed: %s)' % (ALLOW.get((a, b)) or ALLOW.get((b, a))) if ((a, b) in ALLOW or (b, a) in ALLOW) else ''
        print('  %-8s %-8s %5.1f%s' % (a, b, d, ' FAIL' if d < MIN_DE and not tag else tag))
    bad = failing(colours)
    stale = [k for k in ALLOW if cd.de(colours[k[0]], colours[k[1]]) >= MIN_DE]
    for d, a, b in bad:
        print('FAIL: %s and %s read as the same biome at a glance (distance %.1f < %g) and are not on the allow-list' % (a, b, d, MIN_DE))
    for k in stale:
        print('FAIL: allow-list entry %s / %s now passes: remove it' % k)
    # mutants: each must trip the gate, or the check is blind
    blind = []
    for name in MUTANTS:
        mc = {b: glance(mutate(data, name), b) for b in BIOMES}
        mf = failing(mc)
        if args.report or not mf:
            closest = pairs(mc)[0]
            print('mutant %-24s closest pair %s / %s = %.1f -> %s' % (name, closest[1], closest[2], closest[0], 'caught' if mf else 'MISSED'))
        if not mf:
            blind.append(name)
    for name in blind:
        print('FAIL: mutant "%s" passes the glance check: the check is blind to it' % name)
    if bad or stale or blind:
        sys.exit(1)
    if ALLOW:
        print('allow-listed: ' + '; '.join('%s/%s (%s)' % (k[0], k[1], v) for k, v in sorted(ALLOW.items())))
    print('Biome glance checks passed (%d mutants caught)' % len(MUTANTS))


if __name__ == '__main__':
    main()
