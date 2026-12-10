"""BD-1395 catch loop slice 1 (docs/261): flag, profile and source checks (the Luau proof is tools/verify_wild_catch.py, in CI)."""
import json
import os
import pathlib
import subprocess
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


class WildCatchTests(unittest.TestCase):
    def test_flag_ships_off_and_playtest_turns_it_on(self):
        import release_profiles as profiles
        text = read('src/shared/Config.luau')
        self.assertIn('    WildCatchEnabled = false,\n', text)
        self.assertIn('WildCatchEnabled = true', profiles.apply_profile(text, 'playtest')[0])
        self.assertNotIn('WildCatchEnabled = true', profiles.apply_profile(text, 'default')[0])
        self.assertIn('WildCatchEnabled', [key for key, _ in profiles.REHEARSAL_ON])

    def test_static_wiring(self):
        import verify_wild_catch
        self.assertEqual(verify_wild_catch.static_checks(), [])

    def test_phone_budget_recorded(self):
        budget = json.loads(read('tools/qa/phone_budgets.json'))['wildCatch']
        self.assertEqual(budget['wildMax']['value'], 12)
        self.assertEqual(budget['nearCap']['value'], 6)
        rules = read('src/shared/WildCatchRules.luau')
        self.assertIn('WildMax = 12,', rules)
        self.assertIn('NearCap = 6,', rules)

    def test_flag_off_paths_return_first(self):
        service = read('src/server/WildCatchService.luau')
        start = service[service.index('function WildCatchService.start()'):]
        self.assertTrue(start.split('\n')[1].strip().startswith('if (Config :: any).WildCatchEnabled ~= true then return end'))
        eggs = read('src/server/ProfileEggs.luau')
        self.assertIn('if (Config :: any).WildCatchEnabled == true and typeof(wildCatches) == "table" and #wildCatches > 0 then', eggs)

    def test_kid_words(self):
        rules = read('src/shared/WildCatchRules.luau')
        for words in ('"Bag full! Go HOME"', '"Too big! Grow first"', '"Caught a "', '"DINOS "'):
            self.assertIn(words, rules)

    @unittest.skipUnless(os.environ.get('LUAU_RUNNER'), 'needs LUAU_RUNNER')
    def test_luau_rules(self):
        out = subprocess.run([sys.executable, str(ROOT / 'tools/verify_wild_catch.py'), '--runner', os.environ['LUAU_RUNNER']],
                             capture_output=True, text=True, cwd=ROOT)
        self.assertEqual(out.returncode, 0, out.stdout + out.stderr)


if __name__ == '__main__':
    unittest.main()
