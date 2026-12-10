"""BD-1421 catch loop slice 2 (docs/261): flag, profile and source checks (the Luau proof is tools/verify_wild_rare.py, in CI)."""
import os
import pathlib
import subprocess
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


class WildRareTests(unittest.TestCase):
    def test_flag_ships_off_and_playtest_turns_it_on(self):
        import release_profiles as profiles
        text = read('src/shared/Config.luau')
        self.assertIn('    WildRareSpawnsEnabled = false,\n', text)
        self.assertIn('WildRareSpawnsEnabled = true', profiles.apply_profile(text, 'playtest')[0])
        self.assertNotIn('WildRareSpawnsEnabled = true', profiles.apply_profile(text, 'default')[0])
        self.assertIn('WildRareSpawnsEnabled', [key for key, _ in profiles.REHEARSAL_ON])
        # slice 2 needs slice 1: the playtest profile turns both on
        self.assertIn('WildCatchEnabled = true', profiles.apply_profile(text, 'playtest')[0])

    def test_static_wiring(self):
        import verify_wild_rare
        self.assertEqual(verify_wild_rare.static_checks(), [])

    def test_kid_words(self):
        rules = read('src/shared/WildRareRules.luau')
        for words in ('" has spawned!"', '" caught the "', '" ran away!"', '"Too slow!"'):
            self.assertIn(words, rules)

    @unittest.skipUnless(os.environ.get('LUAU_RUNNER'), 'needs LUAU_RUNNER')
    def test_luau_rules(self):
        out = subprocess.run([sys.executable, str(ROOT / 'tools/verify_wild_rare.py'), '--runner', os.environ['LUAU_RUNNER']],
                             capture_output=True, text=True, cwd=ROOT)
        self.assertEqual(out.returncode, 0, out.stdout + out.stderr)


if __name__ == '__main__':
    unittest.main()
