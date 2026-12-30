"""Check rendered policy and rule validation without launching a window manager."""
import json
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]


def render(rules):
    return subprocess.run(
        ["nix", "eval", "--impure", "--json", "--expr",
         f'import ./desktop/render.nix {{ workstation = true; rules = {rules}; }}'],
        cwd=ROOT, text=True, capture_output=True,
    )


class OmniPolicy(unittest.TestCase):
    def test_synthetic_rule_and_policy(self):
        result = render('[{ bundleId = "org.example.Editor"; layout = "float"; minWidth = 500; minHeight = 320.5; }]')
        self.assertEqual(result.returncode, 0, result.stderr)
        settings = json.loads(result.stdout)["omniwm"]
        self.assertIn('bundleId = "org.example.Editor", layout = "float", minWidth = 500, minHeight = 320.5', settings)
        for value in ('tabRailAppIcons = true', 'followsMouse = false', 'scrollModifierKey = "optionShift"',
                      'workspaceSwipeEnabled = false', 'historyEnabled = false', 'windowSwitcher = { enabled = false }'):
            self.assertIn(value, settings)

    def test_bad_dimensions_rejected(self):
        for value in ('0', '-1', '"wide"', 'true'):
            with self.subTest(value=value):
                result = render(f'[( {{ bundleId = "org.example.Editor"; minWidth = {value}; }} )]')
                self.assertNotEqual(result.returncode, 0)


if __name__ == '__main__':
    unittest.main()
