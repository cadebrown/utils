"""Check rendered policy and rule validation without launching a window manager."""
import json
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]


def render(rules, arrangements=()):
    grids = json.dumps(json.dumps(arrangements))
    return subprocess.run(
        ["nix", "eval", "--impure", "--json", "--expr",
         f'import ./desktop/render.nix {{ workstation = true; rules = {rules}; '
         f'displayArrangements = builtins.fromJSON {grids}; }}'],
        cwd=ROOT, text=True, capture_output=True,
    )


class OmniPolicy(unittest.TestCase):
    def test_personal_shell_uses_the_selected_profile(self):
        result = render("[]")
        self.assertEqual(result.returncode, 0, result.stderr)
        config = json.loads(result.stdout)
        # Evaluate the two generated data tables, not the user's live configuration.
        program = """
local shell = (function()
%s
end)()
local wm = (function()
%s
end)()
assert(shell.profile == "default")
assert(not shell.leading and not shell.center and not shell.trailing)
local profile = shell.profiles[shell.profile]
assert(table.concat(profile.leading, ",") == "workspaces,scratchpads")
assert(next(profile.center) == nil and next(profile.trailing) == nil)
local bar = profile.workspaceBar
assert(bar.position == "belowMenuBar" and bar.reserveLayoutSpace and bar.height == 28)
local widget = profile.widgets.workspaces
assert(widget.indicator == "underline" and widget.showColumnGroups == true)
assert(widget.compact == false and widget.hideInactiveIcons == false)
assert(wm.workspaceBar.showLabels and not wm.workspaceBar.hideEmptyWorkspaces)
assert(wm.workspaceBar.deduplicateAppIcons == false)
for key, value in pairs(bar) do
    assert(value == wm.workspaceBar[key], key)
end
""" % (config["shell"], config["omniwm"])
        subprocess.run([shutil.which("lua") or "luajit", "-"], input=program, text=True, check=True)

    def test_synthetic_rule_and_policy(self):
        result = render('[{ bundleId = "org.example.Editor"; layout = "float"; minWidth = 500; minHeight = 320.5; }]')
        self.assertEqual(result.returncode, 0, result.stderr)
        settings = json.loads(result.stdout)["omniwm"]
        self.assertIn('bundleId = "org.example.Editor", layout = "float", minWidth = 500, minHeight = 320.5', settings)
        for value in ('tabRailAppIcons = true', 'followsMouse = false', 'scrollModifierKey = "optionShift"',
                      'workspaceSwipeEnabled = false', 'historyEnabled = false', 'windowSwitcher = { enabled = false }'):
            self.assertIn(value, settings)

    def test_physical_grid_is_optional_and_keeps_all_other_sections(self):
        grid = {"id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", "monitors": [
            {"monitorName": 'Wide "Panel"', "monitorDisplayUUID": "12345678-1234-1234-1234-123456789abc",
             "gridColumn": 0, "gridRow": 0},
            {"monitorName": "Laptop", "monitorDisplayId": 7, "gridColumn": 1, "gridRow": 0},
        ]}
        baseline = json.loads(render("[]").stdout)
        self.assertNotIn("routing =", baseline["omniwm"])
        result = render("[]", [grid])
        self.assertEqual(result.returncode, 0, result.stderr)
        actual = json.loads(result.stdout)
        config = actual["omniwm"]
        self.assertIn('routing = { mode = "custom"', config)
        self.assertIn('monitorName = ' + json.dumps('Wide "Panel"'), config)
        self.assertIn('monitorDisplayId = 7, gridColumn = 1, gridRow = 0', config)
        left = config.index("routing =")
        right = config.index("mouseWarp =")
        actual["omniwm"] = config[:left] + config[right:]
        self.assertEqual(actual, baseline)

    def test_reject_ambiguous_or_invalid_grids(self):
        monitor = {"monitorName": "Panel", "gridColumn": 0, "gridRow": 0}
        grid = {"id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", "monitors": [monitor]}
        for grids in ([grid, grid], [dict(grid, id="bad")], [dict(grid, monitors=[])],
                      [dict(grid, monitors=[monitor, dict(monitor, monitorName="Other")])],
                      [dict(grid, monitors=[monitor, dict(monitor, gridColumn=1)])],
                      [dict(grid, monitors=[dict(monitor, monitorDisplayUUID="bad")])],
                      [dict(grid, monitors=[dict(monitor, gridRow=0.5)])]):
            with self.subTest(grids=grids):
                self.assertNotEqual(render("[]", grids).returncode, 0)

    def test_bad_dimensions_rejected(self):
        for value in ('0', '-1', '"wide"', 'true'):
            with self.subTest(value=value):
                result = render(f'[( {{ bundleId = "org.example.Editor"; minWidth = {value}; }} )]')
                self.assertNotEqual(result.returncode, 0)


if __name__ == '__main__':
    unittest.main()
