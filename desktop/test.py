#!/usr/bin/env python3
"""Check portable configuration invariants without applying a desktop."""
from pathlib import Path
import re
import unittest
import json
import os
import subprocess
import tempfile

ROOT = Path(__file__).parent

class DesktopConfig(unittest.TestCase):
    def test_omniwm_bindings_are_unique(self):
        text = (ROOT / 'settings.luau').read_text()
        entries = re.findall(r'\{ id = "([^"]+)", binding = "([^"]+)" \}', text)
        self.assertGreater(len(entries), 40)
        self.assertEqual(len(entries), len({key for key, _ in entries}))
        self.assertEqual(len(entries), len({key for _, key in entries}))
        self.assertIn(('undo', 'Right Option+Z'), entries)
        self.assertIn(('redo', 'Right Option+Shift+Z'), entries)
        self.assertIn('updateChecksEnabled = false', text)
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
        self.assertIn('Mod+Backslash', keys)
        self.assertIn('Mod+Shift+S', keys)
        self.assertNotIn('cliphist', text)
        self.assertNotIn('Mod+P', keys)

    def test_every_default_chord_is_represented(self):
        data = json.loads((ROOT / 'bindings.json').read_text())
        rows = [row for row in data if not row.get('optional')]
        self.assertEqual(len(rows), len({row['action'] for row in rows}))
        expected = {(row['omni'], chord) for row in rows for chord in row.get('macos', [])}
        self.assertTrue(all('Right Option+' in key for _,key in expected))
        actual = set(re.findall(r'id = "([^"]+)", binding = "([^"]+)"', (ROOT / 'settings.luau').read_text()))
        self.assertEqual(expected,actual)
        linux = (ROOT / 'niri.kdl').read_text().split('binds {', 1)[1]
        controls = {line.split()[0] for line in linux.splitlines() if line.startswith('    ')}
        self.assertEqual(controls,{key.replace("Super+", "Mod+") for row in rows for key in row.get('linux', [])})

    def test_workspace_numbers_and_modifier_order(self):
        data = json.loads((ROOT / 'bindings.json').read_text())
        for n in range(1,10):
            for action, mod, meaning in [('switchWorkspace', '', 'focus-workspace'),
                                         ('moveColumnToWorkspace', 'Shift+', 'move-column-to-workspace')]:
                row, = [row for row in data if row.get('omni') == f'{action}.{n-1}']
                self.assertEqual(row['macos'],[f'Right Option+{mod}{n}'])
                self.assertEqual(row['linux'],[f'Super+{mod}{n}'])
                self.assertEqual(row['niri'], f'{meaning} {n}')

class Clipboard(unittest.TestCase):
    def test_cancel_empty_failure_and_binary_success(self):
        with tempfile.TemporaryDirectory() as folder:
            d = Path(folder)
            tools = {
                "cliphist": 'if [ "$1" = list ]; then echo "10 example"; else cat >/dev/null; cat payload; exit "$DECODER"; fi',
                "fuzzel": 'cat >/dev/null; printf "%s" "$CHOICE"; exit "$PICKER"',
                "wl-copy": 'cat > result',
            }
            for name, text in tools.items():
                (d/name).write_text("#!/bin/sh\n"+text+"\n")
                (d/name).chmod(0o700)
            payload = bytes(range(256)) + b"\x00\n\n"
            (d/"payload").write_bytes(payload)
            def run(picker,choice,decoder):
                env = dict(os.environ, PATH=folder+os.pathsep+os.environ["PATH"],
                           PICKER=str(picker), CHOICE=choice, DECODER=str(decoder))
                return subprocess.run(["bash",ROOT/"pick-clipboard"],cwd=d,env=env,timeout=5).returncode
            self.assertEqual(run(1,"ignored",0),0)
            self.assertEqual(run(0,"",0),0)
            self.assertNotEqual(run(0,"10 example",1),0)
            self.assertFalse((d/"result").exists())
            self.assertEqual(run(0,"10 example",0),0)
            self.assertEqual((d/"result").read_bytes(), payload)

if __name__ == '__main__':
    unittest.main()
