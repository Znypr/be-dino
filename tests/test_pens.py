"""BD-1430 crystal pens slice 1 (docs/266): flag, profile, income table and source checks (the Luau proof is tools/verify_pens.py, in CI)."""
import os
import pathlib
import subprocess
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))


def read(path):
    return (ROOT / path).read_text(encoding='utf-8').replace('\r\n', '\n')


class PenTests(unittest.TestCase):
    def test_flag_off_by_default_on_in_playtest(self):
        import release_profiles as profiles
        text = read('src/shared/Config.luau')
        self.assertIn('    CrystalPensEnabled = false,\n', text)
        self.assertNotIn('CrystalPensEnabled = true', profiles.apply_profile(text, 'default')[0])
        # OWNER 2026-12-11 "Yes, turn pens on": the playtest and the all-on rehearsal carry the pens
        for name in ('playtest', 'all-on-rehearsal'):
            self.assertIn('CrystalPensEnabled = true', profiles.apply_profile(text, name)[0], name)

    def test_source_guards(self):
        import verify_pens
        texts = {k: verify_pens.read(v) for k, v in verify_pens.FILES.items()}
        self.assertEqual(verify_pens.guards(texts), [])

    def test_income_table_matches_spec(self):
        import verify_pens
        rows = verify_pens.expected_table()
        # docs/266 s5.6 feel check and a few hand-computed rows
        self.assertIn('{1,"normal",false,"","base",1}', rows)
        self.assertIn('{3,"big",false,"","base",6}', rows)  # Rare Big 5 x 1.25 = 6.25 -> 6
        self.assertIn('{5,"jurassic",true,"storm","diamond",540}', rows)  # 30 x 2 x 2 x 1.5 x 3
        self.assertIn('{1,"tiny",false,"","base",1}', rows)  # at least 1
        rules = read('src/shared/PenRules.luau')
        self.assertIn('R.BaseIncome = {1, 2, 5, 12, 30, 75, 150}', rules)
        self.assertIn('R.MaxAccrueSeconds = 4 * 3600', rules)

    def test_fields_are_additive(self):
        part = read('src/server/ProfilePens.luau')
        self.assertIn('profile.pens = table.clone(s.best)', part)
        self.assertIn('profile.penClaimAt = claimAt', part)
        self.assertNotIn('profile.collection =', part)

    @unittest.skipUnless(os.environ.get('LUAU_RUNNER'), 'needs the pinned Luau runner (LUAU_RUNNER)')
    def test_luau_proof(self):
        out = subprocess.run([sys.executable, str(ROOT / 'tools' / 'verify_pens.py'), '--runner', os.environ['LUAU_RUNNER'], '--no-golden'],
                             capture_output=True, text=True, timeout=600)
        self.assertEqual(out.returncode, 0, out.stdout + out.stderr)


if __name__ == '__main__':
    unittest.main()
