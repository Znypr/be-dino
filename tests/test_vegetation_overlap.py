"""BD-1549: the vegetation overlap gate judges crowns the same way BiomePlacement.thinCrowns drops them."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import verify_vegetation_overlap as vo  # noqa: E402


def tree(x, z, crown, height):
    return {'id': 't', 'x': x, 'z': z, 'crown': crown, 'height': height}


class VegetationOverlapTests(unittest.TestCase):
    def kinds(self, a, b):
        return [f[2] for f in vo.clashes([a, b])]

    def test_crowns_may_overlap_but_not_grow_through(self):
        self.assertEqual(self.kinds(tree(0, 0, 10, 20), tree(10, 0, 10, 20)), [])          # 10 >= .45 x 20: a grove
        self.assertEqual(self.kinds(tree(0, 0, 10, 20), tree(8, 0, 10, 20)), ['crown'])    # 8 < 9: through the middle

    def test_short_tree_may_stand_under_a_canopy_but_not_in_the_trunk(self):
        self.assertEqual(self.kinds(tree(0, 0, 10, 20), tree(8, 0, 3, 8)), [])             # 8 / 20 < .6: under the canopy
        self.assertEqual(self.kinds(tree(0, 0, 10, 20), tree(3, 0, 3, 8)), ['trunk'])      # inside .3 x 10 + .15 x 3

    def test_rule_matches_biome_placement(self):
        src = (ROOT / 'src/shared/BiomePlacement.luau').read_text(encoding='utf-8')
        m = re.search(r'BiomePlacement\.CrownRule = \{share = ([\d.]+), trunk = ([\d.]+), under = ([\d.]+), jungleShare = ([\d.]+)\}', src)
        self.assertIsNotNone(m, 'BiomePlacement.CrownRule not found')
        self.assertEqual(tuple(float(v) for v in m.groups()), (vo.CROWN_SHARE, vo.TRUNK_SHARE, vo.UNDER_SHARE, vo.JUNGLE_SHARE))

    def test_jungle_crowns_interlock_closer(self):
        a, b = tree(0, 0, 10, 20), tree(8, 0, 10, 20)
        self.assertEqual(self.kinds(a, b), ['crown'])
        b['jungle'] = True
        self.assertEqual(self.kinds(a, b), [])  # 8 >= .3 x 20


if __name__ == '__main__':
    unittest.main()
