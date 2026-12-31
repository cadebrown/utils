#!/usr/bin/env python3
import importlib.util
from pathlib import Path
import plistlib
import unittest
import contextlib
import io
import tempfile
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('sidebar', Path(__file__).with_name('sidebar.py'))
s = importlib.util.module_from_spec(spec)
spec.loader.exec_module(s)
U = plistlib.UID

def archive(hidden=False, bookmark=b'fake'):
    objects = ['$null', {'NS.keys': [U(2)], 'NS.objects': [U(3)]}, 'items',
               {'NS.objects': [U(4)]}, {'NS.keys': [U(5), U(6)], 'NS.objects': [U(7), U(8)]},
               'Bookmark', 'CustomItemProperties', bookmark,
               {'NS.keys': [U(9)], 'NS.objects': [U(10)]}, s.HIDDEN, hidden]
    return plistlib.dumps({'$archiver':'NSKeyedArchiver', '$top':{'root':U(1)}, '$objects':objects}, fmt=plistlib.FMT_BINARY)

class TestSidebar(unittest.TestCase):
    def test_archive_visible_hidden_unknown(self):
        self.assertEqual(s.archive_items(archive()), [b'fake'])
        self.assertEqual(s.archive_items(archive(True)), [])
        self.assertEqual(s.archive_items(archive(bookmark='unknown')), [None])
    def test_unrecognized_archive(self):
        with self.assertRaises(s.ArchiveError): s.archive_items(plistlib.dumps({'bad': 'data'}))
    def test_compare_reports_unknown_and_order(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'requested'
            source.write_text('/a\n/b\n/missing\n')
            result = type('Result', (), {'stdout': '["/b"]\n["/a"]\nnull\n'})()
            with patch.object(s, 'ARCHIVE', source), patch.object(s, 'archive_items', return_value=[b'x'] * 3), patch.object(s.subprocess, 'run', return_value=result), contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(s.main(['diff', '--from', str(source)]), 1)
            self.assertIn('not observed (unknown): /missing', out.getvalue())
            self.assertIn('different order', out.getvalue())
            self.assertIn('1 unreadable visible bookmark', out.getvalue())
    def test_paths_and_order(self):
        self.assertEqual(s.wanted('/unlikely-does-not-exist\n/Applications\n'), ['/unlikely-does-not-exist', '/Applications'])
        self.assertEqual(s.wanted('~/Folder With Spaces\n'), [str(Path.home() / 'Folder With Spaces')])
        with self.assertRaises(ValueError): s.wanted('/a\n/a\n')
        with self.assertRaises(ValueError): s.wanted('relative\n')

    def test_complete_but_out_of_order_is_drift(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'requested'
            source.write_text('/a\n/b\n')
            for order, status in ((['a', 'keep', 'b'], 0), (['b', 'keep', 'a'], 1)):
                output = ''.join(f'["/{name}"]\n' for name in order)
                response = type('Result', (), {'stdout': output})()
                with patch.object(s, 'ARCHIVE', source), patch.object(s, 'archive_items', return_value=[b'x'] * 3), patch.object(s.subprocess, 'run', return_value=response), contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(s.main(['diff', '--from', str(source)]), status)

if __name__ == '__main__': unittest.main()
