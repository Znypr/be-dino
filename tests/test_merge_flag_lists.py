"""BD-1360: tools/merge_flag_lists.py resolves the playtest-flag merge conflicts and refuses to guess."""
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import merge_flag_lists as m  # noqa: E402


def block(branch: str, main: str, base: str | None = None, eol: str = "\n") -> str:
    """A conflict as `git merge origin/main` writes it: branch first, main second."""
    parts = ["<<<<<<< HEAD", branch]
    if base is not None:
        parts += ["||||||| base", base]
    parts += ["=======", main, ">>>>>>> origin/main"]
    return "".join(p + eol for p in parts)


def resolve(text: str, path: str = "x.py"):
    return m.resolve_text(text, path)


class FlagListTests(unittest.TestCase):
    def test_main_line_plus_branch_extra_flags(self):
        text = "A = [\n" + block('    "One", "Two", "Branch",', '    "One", "Two", "Main",') + "]\n"
        rep = resolve(text)
        self.assertEqual(rep.left, [])
        self.assertEqual(rep.text, 'A = [\n    "One", "Two", "Main", "Branch",\n]\n')

    def test_no_duplicates_and_main_order_kept(self):
        text = block('    "A", "B", "Z", "C",', '    "A", "C", "B", "M",')
        self.assertEqual(resolve(text).text, '    "A", "C", "B", "M", "Z",\n')

    def test_prefix_and_closing_paren_kept(self):
        text = block('    ON = ("A", "B", "Branch")', '    ON = ("A", "B", "Main")')
        self.assertEqual(resolve(text).text, '    ON = ("A", "B", "Main", "Branch")\n')

    def test_crlf_preserved(self):
        text = "keep\r\n" + block('    "A", "B", "Branch",', '    "A", "B", "Main",', eol="\r\n") + "tail\r\n"
        out = resolve(text).text
        self.assertEqual(out, 'keep\r\n    "A", "B", "Main", "Branch",\r\ntail\r\n')

    def test_branch_flag_that_main_removed_is_not_resurrected_with_base(self):
        text = block('    "A", "B", "Gone",', '    "A", "B",', base='    "A", "B", "Gone",')
        self.assertEqual(resolve(text).text, '    "A", "B",\n')

    def test_two_single_flag_lines_stay_separate_lines(self):
        text = block('    "Branch",', '    "Main",')
        self.assertEqual(resolve(text).text, '    "Main",\n    "Branch",\n')

    def test_different_line_endings_punctuation_is_left(self):
        text = block('    "A", "B", "X")', '    "A", "B", "Y",')
        rep = resolve(text)
        self.assertEqual(len(rep.left), 1)
        self.assertIn("<<<<<<<", rep.text)


class CountLineTests(unittest.TestCase):
    def test_count_plus_new_notes_at_front(self):
        main = "        self.assertEqual(len(changed), 73)  # +M (BD-2), +Old (BD-1)"
        branch = "        self.assertEqual(len(changed), 73)  # +B (BD-3), +Old (BD-1)"
        rep = resolve(block(branch, main))
        self.assertEqual(rep.left, [])
        self.assertEqual(
            rep.text, "        self.assertEqual(len(changed), 74)  # +B (BD-3), +M (BD-2), +Old (BD-1)\n"
        )

    def test_two_new_notes(self):
        main = "    self.assertEqual(len(changed), 10)  # +M (BD-2)"
        branch = "    self.assertEqual(len(changed), 12)  # +B1 (BD-3), +B2 (BD-4), +Old (BD-1)"
        base = "    self.assertEqual(len(changed), 10)  # +Old (BD-1)"
        rep = resolve(block(branch, main, base))
        self.assertEqual(rep.text, "    self.assertEqual(len(changed), 12)  # +B1 (BD-3), +B2 (BD-4), +M (BD-2)\n")

    def test_count_with_base_that_disagrees_is_left(self):
        main = "    self.assertEqual(len(changed), 10)  # +M (BD-2)"
        branch = "    self.assertEqual(len(changed), 15)  # +B (BD-3), +M2 (BD-2)"
        base = "    self.assertEqual(len(changed), 10)  # +M2 (BD-2)"
        self.assertEqual(len(resolve(block(branch, main, base)).left), 1)

    def test_branch_with_other_comment_text_is_left(self):
        main = "    self.assertEqual(len(changed), 10)  # +M (BD-2)"
        branch = "    self.assertEqual(len(changed), 11)  # +B (BD-3), brand new words"
        self.assertEqual(len(resolve(block(branch, main)).left), 1)


class IndependentLineTests(unittest.TestCase):
    def test_two_flag_off_calls_stay_two_calls(self):
        main = '    _flag_off("MainFlag", "BD-2 main reason"),'
        branch = '    _flag_off("BranchFlag", "BD-3 branch reason"),'
        self.assertEqual(resolve(block(branch, main)).text, main + "\n" + branch + "\n")

    def test_two_rehearsal_tuples_stay_two_tuples(self):
        main = '    ("MainFlag", "BD-2 main, with comma"),'
        branch = '    ("BranchFlag", "BD-3 branch"),'
        self.assertEqual(resolve(block(branch, main)).text, main + "\n" + branch + "\n")

    def test_rule_lines(self):
        main = '        Rule("M", "set", True, reason="x (a, b)"),'
        branch = '        Rule("B", "set", True, reason="y"),'
        self.assertEqual(resolve(block(branch, main)).text, main + "\n" + branch + "\n")

    def test_require_lines_luau(self):
        main = "require(script.Parent.MainService).start() -- BD-2"
        branch = "require(script.Parent.BranchService).start() -- BD-3"
        rep = resolve(block(branch, main), "Bootstrap.server.luau")
        self.assertEqual(rep.text, main + "\n" + branch + "\n")

    def test_config_flag_blocks_with_comments(self):
        main = "    -- BD-2 main (a, b)\r\n    MainFlag = false,\r\n"
        branch = "    -- BD-3 branch\r\n    BranchFlag = false,\r\n"
        text = "<<<<<<< HEAD\r\n" + branch + "=======\r\n" + main + ">>>>>>> origin/main\r\n"
        rep = resolve(text, "Config.luau")
        self.assertEqual(rep.text, main + branch)

    def test_yaml_verify_lines(self):
        main = "          python tools/verify_main.py --runner /tmp/luau/luau"
        branch = "          python tools/verify_branch.py --runner /tmp/luau/luau"
        rep = resolve(block(branch, main), "build.yml")
        self.assertEqual(rep.text, main + "\n" + branch + "\n")

    def test_dict_entries(self):
        main = "    'MainService.luau': ('world build', 'BD-2'),"
        branch = "    'BranchService.luau': ('world build', 'BD-3'),"
        self.assertEqual(resolve(block(branch, main)).text, main + "\n" + branch + "\n")

    def test_json_entries_middle(self):
        main = ' "python tools/main.py": 1.0,'
        branch = ' "python tools/branch.py": 2.0,'
        self.assertEqual(resolve(block(branch, main), "t.json").text, main + "\n" + branch + "\n")

    def test_json_entries_at_end_get_comma_fixed(self):
        text = '{\n "a": 0.1,\n' + block(' "branch": 2.0', ' "main": 1.0') + "}\n"
        rep = resolve(text, "t.json")
        self.assertEqual(rep.text, '{\n "a": 0.1,\n "main": 1.0,\n "branch": 2.0\n}\n')
        self.assertEqual(m.validate(Path(tempfile.gettempdir()), [rep]), [])

    def test_same_entry_on_both_sides_is_left(self):
        main = '    _flag_off("Same", "main reason"),'
        branch = '    _flag_off("Same", "branch reason"),'
        rep = resolve(block(branch, main))
        self.assertEqual(len(rep.left), 1)
        self.assertIn("<<<<<<<", rep.text)

    def test_open_bracket_is_left(self):
        main = '    Rule("M", "set", True,'
        branch = '    Rule("B", "set", True,'
        self.assertEqual(len(resolve(block(branch, main)).left), 1)

    def test_empty_side_is_left(self):
        text = block("", '    "A", "B",')
        self.assertEqual(len(resolve(text).left), 1)

    def test_base_with_text_is_left(self):
        text = block('    _flag_off("B", "b"),', '    _flag_off("M", "m"),', base='    _flag_off("Old", "o"),')
        self.assertEqual(len(resolve(text).left), 1)

    def test_flag_list_next_to_other_lines_is_left(self):
        text = block('    "A", "B", "X",\n    "C", "D",', '    _flag_off("M", "m"),')
        self.assertEqual(len(resolve(text).left), 1)

    def test_mixed_resolved_and_left_keeps_untouched_lines(self):
        ok = block('    "A", "B", "Br",', '    "A", "B", "Ma",')
        bad = block('    _flag_off("S", "x"),', '    _flag_off("S", "y"),')
        text = "head\r\n".replace("\r\n", "\n") + ok + "mid\n" + bad + "end\n"
        rep = resolve(text)
        self.assertEqual(len(rep.resolved), 1)
        self.assertEqual(len(rep.left), 1)
        self.assertTrue(rep.text.startswith('head\n    "A", "B", "Ma", "Br",\nmid\n<<<<<<<'))

    def test_unterminated_conflict_is_left(self):
        rep = resolve("<<<<<<< HEAD\nx\n=======\ny\n")
        self.assertEqual(len(rep.left), 1)


class CliTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)
        self.lines: list[str] = []

    def write(self, rel: str, text: str) -> None:
        p = self.root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(text.encode("utf-8"))

    def run_cli(self, files, **kw) -> int:
        return m.run(self.root, files, kw.get("dry_run", False), False, False, out=self.lines.append)

    def test_writes_resolved_file_and_returns_zero(self):
        self.write("tests/t.txt", block('    "A", "B", "Br",', '    "A", "B", "Ma",', eol="\r\n"))
        self.assertEqual(self.run_cli(["tests/t.txt"]), 0)
        self.assertEqual((self.root / "tests/t.txt").read_bytes(), b'    "A", "B", "Ma", "Br",\r\n')

    def test_dry_run_writes_nothing(self):
        original = block('    "A", "B", "Br",', '    "A", "B", "Ma",')
        self.write("t.txt", original)
        self.assertEqual(self.run_cli(["t.txt"], dry_run=True), 0)
        self.assertEqual((self.root / "t.txt").read_text(encoding="utf-8"), original)
        self.assertTrue(any("would resolve" in l for l in self.lines))

    def test_unresolved_block_gives_exit_one(self):
        self.write("t.txt", block('    _flag_off("S", "x"),', '    _flag_off("S", "y"),'))
        self.assertEqual(self.run_cli(["t.txt"]), 1)

    def test_broken_release_profiles_import_is_caught(self):
        self.write("tools/release_profiles.py", "def _flag_off(key, reason):\n    return key\n_flag_off('A', 'b', 'c')\n")
        self.write("t.txt", block('    "A", "B", "Br",', '    "A", "B", "Ma",'))
        self.assertEqual(self.run_cli(["t.txt"]), 1)
        self.assertTrue(any("import release_profiles failed" in l for l in self.lines))

    def test_good_release_profiles_import_passes(self):
        self.write("tools/release_profiles.py", "X = 1\n")
        self.write("t.txt", block('    "A", "B", "Br",', '    "A", "B", "Ma",'))
        self.assertEqual(self.run_cli(["t.txt"]), 0)

    def test_file_without_markers_is_skipped(self):
        self.write("t.txt", "x = 1\n")
        self.assertEqual(self.run_cli(["t.txt"]), 0)


if __name__ == "__main__":
    unittest.main()
