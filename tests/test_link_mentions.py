import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import link_mentions as lm  # noqa: E402


class LinkMentionsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.addCleanup(self.tmp.cleanup)
        for rel, text in {
            "docs/72-aura-fx.md": "# 72 Aura\n",
            "docs/73-twin.md": "# 73\n",
            "docs/73-other.md": "# 73 again\n",
            "docs/kanban/rows/BD-0226.md": "| BD-226 | Done | P1 | **Aura cards** See docs/72 and BD-227, BD-226, BD-9999. |  BD-227 |\n",
            "docs/kanban/rows/BD-0227.md": "| BD-227 | Done | P1 | **Other row** | None |\n",
        }.items():
            self.write(rel, text)

    def write(self, rel, text):
        p = self.root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(text.encode("utf-8"))

    def read(self, rel):
        return (self.root / rel).read_bytes().decode("utf-8")

    def test_row_links_are_relative_to_docs_and_skip_first_cell_title_self_and_missing(self):
        lm.run(self.root, write=True)
        row = self.read("docs/kanban/rows/BD-0226.md")
        self.assertTrue(row.startswith("| BD-226 | Done | P1 | **Aura cards** See "))
        self.assertIn("[docs/72](72-aura-fx.md)", row)
        self.assertIn("[BD-227](kanban/rows/BD-0227.md)", row)
        self.assertEqual(row.count("](kanban/rows/BD-0227.md)"), 1)  # first mention only
        self.assertNotIn("](kanban/rows/BD-0226.md)", row)  # own id stays plain
        self.assertIn("BD-9999", row)
        self.assertNotIn("](kanban/rows/BD-9999", row)  # no such row

    def test_other_files_use_paths_relative_to_the_file(self):
        self.write("docs/notes/a.md", "See BD-227 and doc 72 and docs/73.\n")
        self.write("AGENTS.md", "Read docs/72-aura-fx.md and BD-226.\n")
        lm.run(self.root, write=True)
        a = self.read("docs/notes/a.md")
        self.assertIn("[BD-227](../kanban/rows/BD-0227.md)", a)
        self.assertIn("[doc 72](../72-aura-fx.md)", a)
        self.assertIn("docs/73.", a)  # two files start with 73: ambiguous, left alone
        self.assertNotIn("](../73", a)
        top = self.read("AGENTS.md")
        self.assertIn("[docs/72-aura-fx.md](docs/72-aura-fx.md)", top)
        self.assertIn("[BD-226](docs/kanban/rows/BD-0226.md)", top)

    def test_idempotent(self):
        self.write("docs/notes/a.md", "BD-227 once, BD-227 twice, docs/72 and doc 72.\n")
        first = lm.run(self.root, write=True)
        self.assertTrue(first)
        snapshot = {f: self.read(f) for f in lm.md_files(self.root)}
        self.assertEqual(lm.run(self.root, write=True), [])
        self.assertEqual({f: self.read(f) for f in lm.md_files(self.root)}, snapshot)
        self.assertEqual(self.read("docs/notes/a.md").count("]("), 2)  # one link per target

    def test_untouched_places(self):
        src = (
            "---\nrelated: BD-227\n---\n"
            "# BD-227 heading\n"
            "```\nBD-227 in a fence\n```\n"
            "`BD-227 inline` and [BD-227 text](x.md) and https://example.com/BD-227 and <BD-227>\n"
        )
        self.write("docs/notes/b.md", src)
        lm.run(self.root, write=True)
        b = self.read("docs/notes/b.md")
        self.assertNotIn("kanban/rows", b)

    def test_generated_blocks_are_skipped(self):
        src = "<!-- t:begin -->\nBD-227 generated\n<!-- t:end -->\nBD-227 after\n"
        self.write("docs/notes/g.md", src)
        lm.run(self.root, write=True)
        self.assertEqual(self.read("docs/notes/g.md"),
                         "<!-- t:begin -->\nBD-227 generated\n<!-- t:end -->\n[BD-227](../kanban/rows/BD-0227.md) after\n")

    def test_existing_link_counts_as_the_first_mention(self):
        self.write("docs/notes/c.md", "[the row](../kanban/rows/BD-0227.md) and later BD-227.\n")
        lm.run(self.root, write=True)
        self.assertEqual(self.read("docs/notes/c.md").count("kanban/rows/BD-0227.md"), 1)

    def test_skipped_folders_and_check_mode(self):
        self.write("docs/evidence/e.md", "BD-227\n")
        self.write("docs/catalog/Home.md", "BD-227\n")
        self.assertEqual(lm.run(self.root, write=False), ["docs/kanban/rows/BD-0226.md"])
        self.assertEqual(lm.main(["--check", "--root", str(self.root)]), 1)
        self.assertEqual(self.read("docs/evidence/e.md"), "BD-227\n")
        lm.run(self.root, write=True)
        self.assertEqual(lm.main(["--check", "--root", str(self.root)]), 0)
        self.assertEqual(self.read("docs/catalog/Home.md"), "BD-227\n")

    def test_orphans_drop_after_linking(self):
        before = lm.orphans(self.root)[0]
        lm.run(self.root, write=True)
        self.assertLess(lm.orphans(self.root)[0], before)


if __name__ == "__main__":
    unittest.main()
