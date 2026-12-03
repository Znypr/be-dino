"""BD-1339: where the per-biome island luminance bands of tools/qa/luminance.py come from (offline, no Studio needed).

The island rotates five biomes (src/shared/BiomeRotation.luau). Screenshots are only measured in Studio, so the expected mean luminance of a
biome is MODELLED from the data the game really uses, then anchored on the meadow (the one biome with a measured band, 0.35-0.75, centre 0.55):

  1. Ground colour: a Luau run samples the V3 island on a 4-stud grid with the real surface rules (IslandLayout/WorldV3 height, BiomeMap.weights
     and BiomeMap.surface, WorldV3.surface for plaza, paths, beach) and counts the share of every terrain material on land. Each share is
     coloured with BiomeRotation.terrainColor (meadow = WorldToon.Palette) and the display luminance of the mix is taken
     (0.2126 R + 0.7152 G + 0.0722 B on 0..1 sRGB values, the same formula as luminance.py).
  2. Sky: luminance of the biome's Atmosphere horizon colour and sky-top colour (50/50).
  3. Plants: luminance of the biome's LeafyGrass colour (trees and bushes are tinted green/brown/grey with the ground in every biome).
  4. Light: luminance of 0.5 ambient + 0.5 sun colour, times the luminance of the colour-grade tint.
  scene = LIGHT * (W_GROUND * ground + W_SKY * sky + W_PLANTS * plants)       (W: a typical island screenshot, see below)
  expected(biome) = 0.55 * scene(biome) / scene(meadow)
The band is expected +- 36 percent (BAND_HALF 0.20 / CENTRE 0.55, the old island band's relative half width), clipped to 0.05-0.95; the meadow
comes out at exactly the old band 0.35-0.75.
Fixed assumptions (not measurable offline): the screenshot is 55 percent ground, 20 percent sky, 25 percent plants and props (W_*); fog, bloom,
contrast and saturation are not modelled (they are second order next to the colour changes). Replace the bands with measured Studio means when
the owner's screenshots exist (docs/117 s3) and keep this file as the record of the first estimate.
Usage: python tools/qa/biome_luminance_model.py --runner luau.exe
"""
from pathlib import Path
import argparse, re, subprocess, sys, tempfile
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
import release_profiles

ORDER = ['meadow', 'jungle', 'desert', 'tundra', 'volcano']
W_GROUND, W_SKY, W_PLANTS = .55, .20, .25
CENTRE, BAND_HALF = .55, .20


def wrapped(path):
    return '(function()\n' + (ROOT / path).read_text(encoding='utf-8') + '\nend)()'


LUAU = r'''
local Config=@CONFIG@
local Layout=@LAYOUT@
local BiomeMap=@MAP@
local WorldV3=@V3@
Layout.V3=true
Layout.height=WorldV3.height
BiomeMap.V3=WorldV3
BiomeMap.weights=WorldV3.weights
local seed=Config.WorldArtSeed
local o=.5+(seed*.137)%47
local function n(x,z,s,k) return math.noise(x/s,z/s,o+k) end
math.randomseed(1404)
local counts,total={},0
local step=4
for x=-416,416,step do for z=-416,416,step do
 local h=WorldV3.height(x,z)
 if h>WorldV3.SeaLevel then
  local gx=(WorldV3.height(x+3,z)-WorldV3.height(x-3,z))/6
  local gz=(WorldV3.height(x,z+3)-WorldV3.height(x,z-3))/6
  local slope=math.sqrt(gx*gx+gz*gz)
  local w=BiomeMap.weights(x,z,h,seed)
  local band=math.clamp(.5+.85*(n(x,z,15,2)*.65+n(x,z,5.3,4)*.35),0,1)
  local pick=.62*math.random()+.38*math.clamp(.5+.75*n(x,z,26,7),0,1)
  local name=BiomeMap.surface(w,h,slope,pick,band,n(x,z,21,11))
  name=WorldV3.surface(x,z,h) or name
  counts[name]=(counts[name] or 0)+1 total+=1
 end
end end
for name,c in counts do print(string.format("M\t%s\t%.5f",name,c/total)) end
'''


def material_shares(runner):
    cfg = release_profiles.apply_profile((ROOT / 'src/shared/Config.luau').read_text(encoding='utf-8'), 'playtest')[0]
    src = (LUAU.replace('@CONFIG@', '(function()\n' + cfg + '\nend)()').replace('@LAYOUT@', wrapped('src/shared/IslandLayout.luau'))
           .replace('@MAP@', wrapped('src/shared/BiomeMap.luau')).replace('@V3@', wrapped('src/shared/WorldV3.luau')))
    with tempfile.TemporaryDirectory() as t:
        p = Path(t) / 'lum.luau'
        p.write_text(src, encoding='utf-8')
        out = subprocess.run([runner, str(p)], capture_output=True, text=True)
    if out.returncode:
        raise SystemExit(out.stdout[-1500:] + out.stderr[-1500:])
    shares = {f[1]: float(f[2]) for f in (l.split('\t') for l in out.stdout.splitlines()) if f[0] == 'M'}
    if 'CrackedLava' in shares:  # not a palette material (never recoloured, 0.3 percent): counted as Basalt
        shares['Basalt'] = shares.get('Basalt', 0) + shares.pop('CrackedLava')
    return shares


def tables():
    """BiomeRotation Looks, Terrain and the WorldToon palette, read from the Luau source text (numbers only)."""
    br = (ROOT / 'src/shared/BiomeRotation.luau').read_text(encoding='utf-8')
    toon = (ROOT / 'src/shared/WorldToon.luau').read_text(encoding='utf-8')
    rgb = lambda s: tuple(float(v) for v in s.split(','))
    looks = {}
    for m in re.finditer(r'^    (\w+) = \{sun = \{([\d, ]+)\}, horizon = \{([\d, ]+)\}, skyTop = \{([\d, ]+)\}, ambient = \{([\d, ]+)\}.*?tint = \{([\d, ]+)\}',
                         br, re.S | re.M):
        looks[m.group(1)] = dict(sun=rgb(m.group(2)), horizon=rgb(m.group(3)), skyTop=rgb(m.group(4)), ambient=rgb(m.group(5)), tint=rgb(m.group(6)))
    terrain = {}
    for m in re.finditer(r'^    (\w+) = \{(Grass = .*?)\},?\n(?=    \w+ = \{Grass|\})', br.split('BiomeRotation.Terrain = {')[1], re.S | re.M):
        terrain[m.group(1)] = {k: rgb(v) for k, v in re.findall(r'(\w+) = \{([\d, ]+)\}', m.group(2))}
    pal = toon.split('WorldToon.Palette = {')[1].split('}\n')[0]
    terrain['meadow'] = {k: rgb(v) for k, v in re.findall(r'(\w+) = \{([\d, ]+)\}', pal + '}')}
    assert set(looks) == set(ORDER) and set(terrain) == set(ORDER), (sorted(looks), sorted(terrain))
    return looks, terrain


def lum(c):
    return (.2126 * c[0] + .7152 * c[1] + .0722 * c[2]) / 255.0


def mix(a, b):
    return tuple((x + y) / 2 for x, y in zip(a, b))


def model(shares):
    looks, terrain = tables()
    scene = {}
    parts = {}
    for b in ORDER:
        ground = sum(s * lum(terrain[b][m]) for m, s in shares.items())
        sky = lum(mix(looks[b]['horizon'], looks[b]['skyTop']))
        plants = lum(terrain[b]['LeafyGrass'])
        light = lum(mix(looks[b]['ambient'], looks[b]['sun'])) * lum(looks[b]['tint'])
        scene[b] = light * (W_GROUND * ground + W_SKY * sky + W_PLANTS * plants)
        parts[b] = (ground, sky, plants, light)
    out = {}
    for b in ORDER:
        e = CENTRE * scene[b] / scene['meadow']
        half = BAND_HALF * e / CENTRE  # the old band's relative width (+-36 percent), so a dark biome gets a narrow band, not 0.05-0.36
        lo, hi = round(max(.05, e - half), 2), round(min(.95, e + half), 2)
        out[b] = (e, lo, hi, parts[b])
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runner', required=True)
    args = ap.parse_args()
    shares = material_shares(args.runner)
    print('land material shares (V3 island, 4-stud grid):', ', '.join('%s %.1f%%' % (m, 100 * s) for m, s in sorted(shares.items(), key=lambda kv: -kv[1])))
    print('%-8s %6s  %-11s  ground   sky plants  light' % ('biome', 'mean', 'band'))
    for b, (e, lo, hi, (g, s, p, l)) in model(shares).items():
        print('%-8s %.3f  %.2f - %.2f  %.3f %.3f  %.3f %.3f' % (b, e, lo, hi, g, s, p, l))


if __name__ == '__main__':
    main()
