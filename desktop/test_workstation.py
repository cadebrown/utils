"""Cross-check the compiled profile and rendered guide without a running desktop."""
import json
import os
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class Workstation(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        def evaluate(options):
            raw = subprocess.check_output([
                "nix", "eval", "--impure", "--json", "--expr",
                f"import ./desktop/render.nix {{ workstation = true; {options} }}",
            ], cwd=ROOT)
            return json.loads(raw)
        cls.desktop = evaluate('clipboardHistory = true; outputs = [{ name = "DP-3"; scale = 1.25; vrr = true; }];')
        cls.no_history = evaluate('screenCount = 2;')
        cls.rows = json.loads(cls.desktop["guide"])["bindings"]

    def test_same_guide_for_cli_and_nix(self):
        cli = subprocess.check_output([
            "cargo", "run", "--quiet", "--locked", "--", "keys", "--workstation", "--json",
        ], cwd=ROOT)
        self.assertEqual(json.loads(cli), json.loads(self.desktop["guide"]))
        for platform in ("linux","macos"):
            chords = [key for row in self.rows for key in row[platform]]
            self.assertEqual(len(chords),len(set(chords)))
            self.assertEqual(chords.count("F12"),1)
        self.assertFalse(any(row['action'] == 'Search clipboard history'
                             for row in json.loads(self.no_history['guide'])['bindings']))

    def test_owner_and_topology(self):
        wm = self.desktop["omniwm"]
        for key in ("F12", "Right Option+Return", "Right Option+B", "Right Option+Page Down",
                    "Right Option+P", "Command+Space", "Option+Tab"):
            self.assertNotIn(f'binding = "{key}"', wm)
        self.assertIn('binding = "Right Option+Shift+Return"', wm)
        for role in ('main', 'secondary', 'tertiary'):
            self.assertEqual(wm.count(f'type = "{role}"'),3)
        self.assertEqual(self.no_history["omniwm"].count('type = "secondary"'),6)
        self.assertIn('reserveLayoutSpace = true',wm)
        self.assertIn('historyEnabled = false',wm)
        linux = self.desktop["niri"]
        for n in range(1,10):
            self.assertIn(f'focus-workspace "{n}"',linux)
            self.assertIn(f'move-column-to-workspace "{n}"',linux)
        for expected in ('variable-refresh-rate on-demand=true', 'focus-window-down-or-column-left',
                         'focus-window-up-or-column-right','"ghostty" "+toggle-quick-terminal"',
                         '"google-chrome-stable" "--new-window"','"workstation-clipboard" "toggle"'):
            self.assertIn(expected,linux)
        for wheel, vertical, horizontal in (("Up","up","left"),("Down","down","right")):
            self.assertIn(f'Mod+WheelScroll{wheel} cooldown-ms=150 {{ focus-workspace-{vertical}; }}', linux)
            self.assertIn(f'Mod+Shift+WheelScroll{wheel} {{ focus-column-{horizontal}; }}', linux)
        self.assertNotIn("cliphist",linux)
        self.assertNotIn('spawn-at-startup "mako"',linux)
        self.assertNotIn('workstation-clipboard',self.no_history["niri"])

    def test_linux_capture_uses_absolute_unique_paths(self):
        import tempfile
        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder)
            niri = folder/"niri"
            niri.write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
            niri.chmod(0o700)
            env = dict(os.environ, HOME=str(folder), PATH=str(folder)+os.pathsep+os.environ["PATH"])
            for mode, action in (("window","screenshot-window"),("display","screenshot-screen"),("selection","screenshot")):
                args = subprocess.check_output(["bash", "-eu", ROOT/"desktop/linux/capture", mode],
                    env=env, text=True).splitlines()
                self.assertEqual(args[:4],["msg","action",action,"--path"])
                self.assertEqual(Path(args[4]).parent, folder/"Pictures/Screenshots")
                self.assertTrue(args[4].endswith(".png"))
                self.assertFalse(Path(args[4]).exists())


if __name__ == "__main__":
    unittest.main()
