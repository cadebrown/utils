"""Hermetic tests for computer-use readiness reporting. Never contacts live apps."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import computer_use

SAMPLE = """Source: Peekaboo Bridge (selected)
Screen Recording (Required): Not Granted
Accessibility (Required): Granted
Event Synthesizing (Optional): Not Granted

Source: local runtime
Screen Recording (Required): Granted
Accessibility (Required): Granted
Event Synthesizing (Optional): Not Granted
"""


class ComputerUseTests(unittest.TestCase):
    def test_parse_and_readiness(self):
        parsed = computer_use.parse_permissions(SAMPLE)
        self.assertEqual(parsed["bridge"], {
            "screenRecording": False, "accessibility": True, "eventSynthesizing": False,
        })
        self.assertTrue(parsed["local"]["screenRecording"])
        # Bridge exists without SR, so bridge-dependent MCP still needs the bridge grant.
        r = computer_use.report({"peekaboo": {}, "chrome-devtools": {}}, parsed, True)
        self.assertFalse(r["nativeComputerUseReady"])
        self.assertTrue(r["browserComputerUseDeclared"])
        self.assertEqual(len(r["nextSteps"]), 3)

    def test_ready_and_cli_exit_codes(self):
        good = """Source: Peekaboo Bridge
Screen Recording (Required): Granted
Accessibility (Required): Granted
"""
        servers = {"peekaboo": {"type": "local", "command": ["peekaboo", "mcp"]}, "chrome-devtools": {}}
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / "opencode.json"
            cfg.write_text(json.dumps({"mcp": {"servers": servers}}))
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                rc = computer_use.main(["--config", str(cfg), "--json", "--require-native"])
            self.assertEqual(rc, 1)  # --live not passed, permissions unknown -> not proven ready

            completed = type("R", (), {"stdout": good, "stderr": "", "returncode": 0})()
            with patch("subprocess.run", return_value=completed), contextlib.redirect_stdout(out):
                rc_live = computer_use.main(["--config", str(cfg), "--live", "--json", "--require-native"])
            self.assertEqual(rc_live, 0)

            # Missing chrome-devtools leaves browser declaration false, native unaffected.
            r = computer_use.report({"peekaboo": {}}, computer_use.parse_permissions(good), True)
            self.assertTrue(r["nativeComputerUseReady"])
            self.assertFalse(r["browserComputerUseDeclared"])

    def test_no_secret_or_network_calls_in_default_mode(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / "missing.json"
            with patch("subprocess.run", side_effect=AssertionError("must not run subprocess")), \
                    contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(computer_use.main(["--config", str(cfg), "--json"]), 0)


if __name__ == "__main__":
    unittest.main()
