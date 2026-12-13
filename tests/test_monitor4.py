import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import monitor4 as m  # noqa: E402


class Monitor4Tests(unittest.TestCase):
    def test_place1_is_never_ours(self):
        self.assertIsNone(m.classify("C:/x/Place1.rbxl - Roblox Studio", "RobloxStudioBeta.exe"))
        self.assertEqual(m.classify("other.rbxlx - Roblox Studio", "RobloxStudioBeta.exe"), "studio")

    def test_kinds(self):
        self.assertEqual(m.classify("Cockatoo [x] - Blender", "blender.exe"), "blender")
        self.assertIsNone(m.classify("Some page", "msedge.exe"))  # the owner's own Edge is left alone
        self.assertEqual(m.classify("Claude (MCP) - Edge", "msedge.exe", "Claude"), "edge")
        self.assertEqual(m.classify("Any page", "msedge.exe", "*"), "edge")
        self.assertIsNone(m.classify("Notepad", "notepad.exe"))

    def test_pick_virtual(self):
        mons = [{"index": 1, "rect": (0, 0, 1920, 1080), "size": (1920, 1080)}, {"index": 2, "rect": (1920, 0, 3200, 720), "size": (1280, 720)}]
        self.assertEqual(m.pick_virtual(mons)["index"], 2)
        self.assertEqual(m.pick_virtual(mons, index=1)["index"], 1)
        self.assertIsNone(m.pick_virtual(mons[:1]))

    def test_target_rect_fits_and_centres(self):
        mon = (3840, 0, 5120, 720)
        x, y, w, h = m.target_rect(mon, (0, 0, 1000, 600))
        self.assertEqual((w, h), (1000, 600))
        self.assertTrue(3840 <= x and x + w <= 5120 and 0 <= y and y + h <= 720)
        x, y, w, h = m.target_rect(mon, (0, 0, 3000, 2000))  # too big: fit to the monitor
        self.assertEqual((w, h), (1280, 720))
        x, y, w, h = m.target_rect(mon, (0, 0, 100, 100))  # tiny: made usable
        self.assertEqual((w, h), (1280, 720))

    def test_maximize_only_for_studio_and_blender(self):
        self.assertTrue(m.may_maximize("studio", "x.rbxlx - Roblox Studio"))
        self.assertTrue(m.may_maximize("blender", "Cockatoo - Blender"))
        self.assertFalse(m.may_maximize("edge", "Claude - Edge"))
        self.assertFalse(m.may_maximize(None, "Notepad"))
        self.assertFalse(m.may_maximize("studio", "C:/x/Place1.rbxl - Roblox Studio"))  # the owner's window, even if misclassified
        # classify() already hides Place1, so it can never reach may_maximize
        self.assertFalse(m.may_maximize(m.classify("Place1.rbxl - Roblox Studio", "RobloxStudioBeta.exe"), "Place1.rbxl"))

    def test_splash(self):
        self.assertTrue(m.is_splash("RobloxStudio"))
        self.assertFalse(m.is_splash("x.rbxlx - Roblox Studio"))

    def test_launch_touches_only_its_own_window(self):
        # 2026-12-14: launching live1520b maximised the owner's shop-test review window onto monitor 4
        self.assertTrue(m.is_launched_window("live1520b.rbxlx - Roblox Studio", "live1520b"))
        self.assertFalse(m.is_launched_window("shop-test.rbxlx - Roblox Studio", "live1520b"))
        self.assertTrue(m.is_launched_window("RobloxStudio", "live1520b"))  # the splash has no file name yet
        self.assertTrue(m.is_launched_window("shop-test.rbxlx - Roblox Studio", None))  # plain `place` keeps old behaviour

    def test_is_maximised_on(self):
        mon = (3840, 0, 5120, 720)
        self.assertTrue(m.is_maximised_on(mon, (3832, -8, 5128, 712)))
        self.assertFalse(m.is_maximised_on(mon, (4000, 100, 4500, 565)))

    def test_cli_flags(self):
        import argparse  # the parser lives in main(); check the constants used by launch
        self.assertEqual(m.MAXIMIZE_KINDS, ("studio", "blender"))
        self.assertEqual(m.SW_SHOWMAXIMIZED, 3)

    def test_launch_starts_nothing_without_the_virtual_monitor(self):
        # 2026-12-03: after a restart the virtual display was gone and launch started Studio on the owner's screen before checking
        import argparse
        from unittest import mock
        args = argparse.Namespace(what="studio", file=None, size=(1280, 720), index=None, edge_title="Claude", dry_run=False,
                                  force_foreground=False, no_maximize=False)
        owner_only = [{"index": 1, "size": (1920, 1080), "rect": (0, 0, 1920, 1080)}]
        with mock.patch.object(m, "monitors", return_value=owner_only), \
                mock.patch.object(m, "find_studio_exe", return_value=sys.executable), \
                mock.patch.object(m.subprocess, "Popen") as popen:
            self.assertEqual(m.launch(args), 2)
            popen.assert_not_called()

    def test_hidden_goes_past_every_monitor(self):
        import argparse
        mons = [{"index": 1, "size": (1920, 1080), "rect": (0, 0, 1920, 1080)},
                {"index": 2, "size": (1920, 1080), "rect": (-1920, 0, 0, 1080)},
                {"index": 3, "size": (1920, 1080), "rect": (1920, 0, 3840, 1080)}]
        off = m.offscreen_rect(mons)
        self.assertTrue(off["offscreen"])
        self.assertEqual(off["rect"], (3840 + m.OFFSCREEN_GAP, 0, 3840 + m.OFFSCREEN_GAP + 1280, 720))
        for mon in mons:  # no corner of the off-screen rect touches a real monitor
            for x, y in ((off["rect"][0], off["rect"][1]), (off["rect"][2] - 1, off["rect"][3] - 1)):
                self.assertFalse(m.contains(mon["rect"], x, y))
        a = argparse.Namespace(size=(1280, 720), index=None, hidden=False)
        self.assertIsNone(m.target_monitor(mons, a))
        a.hidden = True
        self.assertTrue(m.target_monitor(mons, a)["offscreen"])
        real = mons + [{"index": 4, "size": (1280, 720), "rect": (3840, 0, 5120, 720)}]
        self.assertEqual(m.target_monitor(real, a)["index"], 4)  # the real virtual monitor always wins


if __name__ == "__main__":
    unittest.main()
