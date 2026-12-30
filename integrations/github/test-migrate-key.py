#!/usr/bin/env python3
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("migrate-key.py")
FAKE_OP = r'''#!/usr/bin/env python3
import json, os, pathlib, sys
args=sys.argv[1:]
root=pathlib.Path(os.environ['FAKE_DIR'])
with (root/'calls').open('a') as f: f.write(json.dumps(args)+'\n')
if args[:1]==['whoami']: print('{}')
elif args[:2]==['vault','get']: print(json.dumps({'id':'vault123'}))
elif args[:2]==['item','list']: print(json.dumps([{'title':'Existing'}] if os.environ.get('DUPLICATE') else []))
elif args[:2]==['item','create']:
    template=json.load(sys.stdin)
    assert template['fields'][0]['type']=='CONCEALED'
    (root/'value').write_text(template['fields'][0]['value'])
    print(json.dumps({'id':'item123','vault':{'id':'vault123'}}))
elif args[:1]==['read']:
    if os.environ.get('MODIFY'):
        pathlib.Path(os.environ['CONFIG']).write_text('{"external":true}')
    sys.stdout.write('wrong' if os.environ.get('MISMATCH') else (root/'value').read_text())
else: sys.exit(1)
'''

class Tests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.op = self.root / 'op'
        self.op.write_text(FAKE_OP)
        self.op.chmod(0o700)
        self.key = self.root / 'private key.pem'
        self.secret = 'synthetic fixture only\n'
        self.key.write_text(self.secret)
        self.key.chmod(0o600)
        self.config = self.root / 'config.json'
        self.original = '{\n  "app_id": 1,\n  "key" : {"path": ' + json.dumps(str(self.key)) + '},\n  "other": [1, 2]\n}\n'
        self.config.write_text(self.original)
        self.config.chmod(0o600)
        self.env = dict(os.environ, PATH=str(self.root)+os.pathsep+os.environ['PATH'], FAKE_DIR=str(self.root), CONFIG=str(self.config))

    def run_cli(self, *args, **extra):
        return subprocess.run([sys.executable, str(SCRIPT), '--config', str(self.config), '--vault', 'Synthetic', '--title', 'Existing' if extra.get('DUPLICATE') else 'New', *args], env=dict(self.env, **extra), capture_output=True, text=True)

    def test_dry_run_never_creates_or_changes_config(self):
        p = self.run_cli()
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(self.config.read_text(), self.original)
        self.assertNotIn('create', (self.root/'calls').read_text())
        self.assertFalse((self.root/'value').exists())

    def test_apply_verifies_and_only_changes_key_value(self):
        p = self.run_cli('--apply')
        self.assertEqual(p.returncode, 0, p.stderr)
        expected = self.original.replace('{"path": '+json.dumps(str(self.key))+'}', '{"op_reference": "op://vault123/item123/signing_key"}')
        self.assertEqual(self.config.read_text(), expected)
        self.assertEqual(self.key.read_text(), self.secret)
        self.assertNotIn(self.secret.strip(), (self.root/'calls').read_text() + p.stdout + p.stderr)
        self.assertEqual(self.config.stat().st_mode & 0o777, 0o600)

    def test_duplicate_stops_before_creation(self):
        p = self.run_cli('--apply', DUPLICATE='1')
        self.assertNotEqual(p.returncode, 0)
        self.assertEqual(self.config.read_text(), self.original)
        self.assertNotIn('create', (self.root/'calls').read_text())

    def test_bad_round_trip_preserves_config_and_key(self):
        p = self.run_cli('--apply', MISMATCH='1')
        self.assertNotEqual(p.returncode, 0)
        self.assertIn('may exist', p.stderr)
        self.assertEqual(self.config.read_text(), self.original)
        self.assertEqual(self.key.read_text(), self.secret)

    def test_concurrent_edit_is_not_overwritten(self):
        p = self.run_cli('--apply', MODIFY='1')
        self.assertNotEqual(p.returncode, 0)
        self.assertEqual(self.config.read_text(), '{"external":true}')

    def test_insecure_source_rejected_before_op(self):
        self.key.chmod(0o644)
        p = self.run_cli('--apply')
        self.assertNotEqual(p.returncode, 0)
        self.assertFalse((self.root/'calls').exists())
        self.assertEqual(self.config.read_text(), self.original)

    def test_git_checkout_source_rejected(self):
        subprocess.run(['git', 'init', '-q', str(self.root)], check=True)
        p = self.run_cli('--apply')
        self.assertNotEqual(p.returncode, 0)
        self.assertFalse((self.root/'calls').exists())

if __name__ == '__main__':
    unittest.main()
