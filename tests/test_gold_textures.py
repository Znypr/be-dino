"""BD-1424: the generated GoldTextures module equals tools/gold_bake_images.json; the bake ramp selftest passes."""
import json
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))


class GoldTexturesTest(unittest.TestCase):
    def test_module_equals_json(self):
        r = subprocess.run([sys.executable, str(ROOT / "tools" / "gold_textures_module.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_every_source_part_has_an_image(self):
        sources = {k: v for k, v in json.loads((ROOT / "tools" / "gold_bake_sources.json").read_text(encoding="utf-8")).items() if not k.startswith("_")}
        images = {k: v for k, v in json.loads((ROOT / "tools" / "gold_bake_images.json").read_text(encoding="utf-8")).items() if not k.startswith("_")}
        self.assertEqual(sorted(sources), sorted(images))
        for species, parts in sources.items():
            self.assertEqual(sorted(parts), sorted(images[species]), species)
            for image_id in images[species].values():
                self.assertTrue(image_id.isdigit(), species)

    def test_bake_selftest(self):
        r = subprocess.run([sys.executable, str(ROOT / "tools" / "gold_bake.py"), "--selftest"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)


if __name__ == "__main__":
    unittest.main()
