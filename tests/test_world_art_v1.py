"""BD-1512: World Art v1 swap table stays consistent with VegetationV2 and its own published assets."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WA = (ROOT / "src/shared/WorldArtV1.luau").read_text(encoding="utf-8")
VEG = (ROOT / "src/shared/VegetationV2.luau").read_text(encoding="utf-8")
CONFIG = (ROOT / "src/shared/Config.luau").read_text(encoding="utf-8")


def wa_assets():
    return dict(re.findall(r'^\s+(wa1_[a-z0-9_]+)\s*=\s*\{\s*assetId\s*=\s*"(\d*)"', WA, re.M))


def mix_block():
    return WA[:WA.index("function WorldArtV1.swap")]


class WorldArtV1Test(unittest.TestCase):
    def test_every_asset_is_published(self):
        assets = wa_assets()
        self.assertEqual(len(assets), 11)
        for key, asset_id in assets.items():
            self.assertRegex(asset_id, r"^[1-9]\d{8,17}$", key)

    def test_mix_replaces_real_veg2_keys_with_real_wa1_keys(self):
        block = mix_block()
        assets = wa_assets()
        veg_keys = set(re.findall(r"^\s+(veg2_[a-z0-9_]+)\s*=\s*\{", VEG, re.M))
        replaced = re.findall(r"(veg2_[a-z0-9_]+)\s*=", block[block.index("WorldArtV1.Mix"):])
        self.assertTrue(replaced)
        for key in replaced:
            self.assertIn(key, veg_keys, f"{key} is not a VegetationV2 asset key")
        for key in set(re.findall(r'"(wa1_[a-z0-9_]+)"', block)):
            self.assertIn(key, assets, f"{key} is not a WorldArtV1 asset")
        used = set(re.findall(r'"(wa1_[a-z0-9_]+)"', block[block.index("local TREES_SMALL"):]))
        rejected = set(re.findall(r"^\s+(wa1_[a-z0-9_]+)\s*=\s*\"owner", WA, re.M))
        self.assertIn("wa1_meadow_bush_e", rejected)
        self.assertFalse(used & rejected, "a rejected model is still placed")
        self.assertEqual(used | rejected, set(assets), "every published wa1 model is placed or rejected")

    def test_rejected_veg2_pieces_are_gone(self):
        for key in ("veg2_bush_blue", "veg2_pine_bonsai", "veg2_tree_flower", "veg2_tree_fruit", "veg2_tree_oak", "veg2_volcano_red_tree"):
            self.assertNotRegex(VEG, rf'"{key}"', key)
            self.assertNotRegex(VEG, rf"^\s+{key}\s*=\s*\{{", key)
            self.assertNotIn(key, WA)

    def test_flag_is_off_by_default(self):
        self.assertRegex(CONFIG, r"\n\s+WorldArtV1Enabled = false,")


if __name__ == "__main__":
    unittest.main()
