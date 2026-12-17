"""Biome vegetation palette (owner 2026-12-14/16): per-biome leaf and bark colours, texture pick per plant, BiomeKits wiring."""
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


def hue_sat(rgb):
    import colorsys
    h, s, _ = colorsys.rgb_to_hsv(*(c / 255 for c in rgb))
    return h * 360, s


class VegPaletteTests(unittest.TestCase):
    def test_every_biome_parses(self):
        import veg_palette_bake
        pals = veg_palette_bake.palettes()
        self.assertEqual(set(pals), {'meadow', 'jungle', 'desert', 'tundra', 'volcano'})
        for biome, pal in pals.items():
            self.assertEqual(len(pal['leaves']), 8, biome)
            self.assertEqual(len(pal['bark']), 6, biome)

    def test_leaves_green_bark_brown(self):
        # owner 2026-12-16: "tree trunks should not be red, and trees leaves not blue"
        import veg_palette_bake
        for biome, pal in veg_palette_bake.palettes().items():
            for rgb in pal['leaves']:
                h, _ = hue_sat(rgb)
                self.assertTrue(40 <= h <= 150,f'{biome} leaf {rgb} hue {h:.0f} is not green')
            for rgb in pal['bark']:
                h, s = hue_sat(rgb)
                self.assertTrue(s < .16 or 18 <= h <= 50, f'{biome} bark {rgb} hue {h:.0f} is red or off-brown')

    def test_biome_kits_paints_both_paths(self):
        kits = read('src/client/BiomeKits.client.luau')
        self.assertIn('paint(mesh, key, biome, slot.pos)', kits)
        self.assertIn('paint(part, own, "meadow", slot.pos)', kits)

    @unittest.skipUnless(os.environ.get('LUAU_RUNNER'), 'needs LUAU_RUNNER')
    def test_texture_pick(self):
        src = read('src/shared/VegPalette.luau')
        body = 'local VegPalette = (function()\n' + src + '\nend)()\n' + '''
local tex = {tree = {jungle = {"1", "2", "3", "4", "5", "6"}}}
assert(VegPalette.textureFor(tex, "tree", "meadow", 0, 0) == nil, "no ids = own texture")
assert(VegPalette.textureFor(tex, "bush", "jungle", 0, 0) == nil, "unknown key = own texture")
assert(VegPalette.textureFor(tex, "tree", "swamp", 10, 20) ~= nil, "swamp uses jungle")
local seen = {}
for i = 1, 400 do
    local t = VegPalette.textureFor(tex, "tree", "jungle", i * 13.7, i * -9.1) :: string
    assert(t:match("^rbxassetid://%d$"), t)
    seen[t] = (seen[t] or 0) + 1
    assert(VegPalette.textureFor(tex, "tree", "jungle", i * 13.7, i * -9.1) == t, "same spot, same pick")
end
local kinds = 0
for _, n in seen do kinds += 1; assert(n < 200, "one variant dominates") end
assert(kinds >= 5, "too few variants used: " .. kinds)
print("ok")
'''
        with tempfile.TemporaryDirectory() as tmp:
            path = pathlib.Path(tmp) / 'veg_palette_check.luau'
            path.write_text(body, encoding='utf-8')
            out = subprocess.run([os.environ['LUAU_RUNNER'], str(path)], capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stdout + out.stderr)
        self.assertIn('ok', out.stdout)


if __name__ == '__main__':
    unittest.main()
