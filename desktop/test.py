#!/usr/bin/env python3
"""Check portable configuration invariants without applying a desktop."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).parent

class DesktopConfig(unittest.TestCase):
    def test_omniwm_bindings_are_unique(self):
        text = (ROOT / 'settings.luau').read_text()
        entries = re.findall(r'\{ id = "([^"]+)", binding = "([^"]+)" \}', text)
        self.assertGreater(len(entries), 40)
        self.assertEqual(len(entries), len({key for key, _ in entries}))
        self.assertEqual(len(entries), len({key for _, key in entries}))
        self.assertIn(('switchWorkspace.0', 'Right Option+1'), entries)
        self.assertIn(('moveColumnToWorkspace.8', 'Right Option+Shift+9'), entries)

    def test_niri_bindings_are_unique(self):
        text = (ROOT / 'niri.kdl').read_text()
        binds = text.split("binds {", 1)[1]
        keys = re.findall(r'^\s+([\w+]+)(?:\s+[\w-]+=(?:true|false))*\s+\{', binds, re.M)
        self.assertIn("XF86AudioRaiseVolume", keys)
        self.assertIn("Mod+Ctrl+Escape", keys)
        self.assertEqual(len(keys), len(set(keys)))
        self.assertIn('Mod+Shift+9', keys)
        self.assertIn('Mod+Return', keys)

if __name__ == '__main__':
    unittest.main()
