"""BD-1359 lagoon basin: offline source checks (the Luau checks are tools/verify_lagoon_basin.py, in CI)."""
import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import verify_lagoon_basin  # noqa: E402


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


class LagoonBasinTests(unittest.TestCase):
    def test_source_guards(self):
        self.assertEqual(verify_lagoon_basin.source_checks(), [])

    def test_in_ci(self):
        self.assertIn('tools/verify_lagoon_basin.py --runner', read('.github/workflows/build-generated-place.yml'))

    def test_v3_world_ships_off(self):
        self.assertIn('    WorldV3Enabled = false,\n', read('src/shared/Config.luau'))


if __name__ == '__main__':
    unittest.main()
