"""tools/checks_for.py: which CI checks (flag variants included) a changed-file list pulls in. No Luau needed."""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import checks_for  # noqa: E402

LINES = [
    "python tools/verify_alpha.py --runner /tmp/luau/luau",
    "python tools/verify_food_hosts.py --runner /tmp/luau/luau",
    "python tools/verify_food_hosts.py --runner /tmp/luau/luau --veg2",
    "python tools/verify_beta.py --compiler /tmp/luau/luau-compile",
]


class ChecksForTests(unittest.TestCase):
    def test_variants_of_a_changed_verifier_are_all_listed(self):
        got = [c for c, _ in checks_for.select(["tools/verify_food_hosts.py"], LINES)]
        self.assertEqual(got, LINES[1:3])

    def test_unrelated_file_selects_nothing(self):
        self.assertEqual(checks_for.select(["docs/nothing-here.md"], LINES), [])

    def test_workflow_change_selects_everything(self):
        self.assertEqual(len(checks_for.select([".github/workflows/build-generated-place.yml"], LINES)), len(LINES))

    def test_workflow_adding_one_list_line_selects_only_that_line(self):
        wf = checks_for.WORKFLOW
        got = checks_for.select([wf], LINES, edits=["+" + LINES[3]])
        self.assertEqual([c for c, _ in got], [LINES[3]])

    def test_workflow_added_line_plus_changed_verifier_keeps_ci_order(self):
        wf = checks_for.WORKFLOW
        got = [c for c, _ in checks_for.select([wf, "tools/verify_alpha.py"], LINES, edits=["+" + LINES[3]])]
        self.assertEqual(got, [LINES[0], LINES[3]])

    def test_workflow_other_edit_selects_everything(self):
        wf = checks_for.WORKFLOW
        got = checks_for.select([wf], LINES, edits=["+" + LINES[3], "+runs-on: windows-latest"])
        self.assertEqual(len(got), len(LINES))
        got = checks_for.select([wf], LINES, edits=["-timeout-minutes: 30"])
        self.assertEqual(len(got), len(LINES))

    def test_sharder_change_still_selects_everything(self):
        self.assertEqual(len(checks_for.select(["tools/ci_shard.py"], LINES, edits=[])), len(LINES))

    def test_plan_always_has_fast_checks_first(self):
        cmds = [c for c, _ in checks_for.plan(["README.md"], LINES)]
        self.assertEqual(cmds[:len(checks_for.FAST)], checks_for.FAST)

    def test_luau_source_adds_verify_sources_and_pr_build(self):
        cmds = [c for c, _ in checks_for.plan(["src/shared/Nope.luau"], LINES)]
        self.assertTrue(any(c.startswith("python tools/verify_sources.py") for c in cmds))
        self.assertIn("python tools/build.py", cmds)

    def test_localize_placeholders_and_paths(self):
        none = {checks_for.RUNNER_CI: None, checks_for.COMPILE_CI: None, checks_for.AST_CI: None}
        self.assertEqual(checks_for.localize("x --runner /tmp/luau/luau", none), ("x --runner <luau>", False))
        self.assertEqual(checks_for.localize("x --compiler /tmp/luau/luau-compile", none), ("x --compiler <luau-compile>", False))
        full = {checks_for.RUNNER_CI: "C:/l/luau.exe", checks_for.COMPILE_CI: "C:/l/luau-compile.exe", checks_for.AST_CI: "C:/l/luau-ast.exe"}
        self.assertEqual(checks_for.localize("x /tmp/luau/luau-compile y /tmp/luau/luau", full),
                         ("x C:/l/luau-compile.exe y C:/l/luau.exe", True))

    def test_real_workflow_biome_rotation(self):
        got = {c.split()[1] for c, _ in checks_for.select(["src/shared/BiomeRotation.luau"])}
        for name in ("tools/verify_biome_rotation.py", "tools/verify_skin_readability.py", "tools/verify_env_polish.py"):
            self.assertIn(name, got)

    def test_real_workflow_lists_the_veg2_variant(self):
        got = [c for c, _ in checks_for.select(["tools/verify_food_hosts.py"])]
        self.assertTrue(any("--veg2" in c for c in got) and any("--veg2" not in c for c in got))

    def test_norm_strips_dot_and_backslashes(self):
        self.assertEqual(checks_for.norm("./src\\shared\\X.luau"), "src/shared/X.luau")


if __name__ == "__main__":
    unittest.main()
