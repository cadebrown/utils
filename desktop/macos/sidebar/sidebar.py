#!/usr/bin/env python3
"""Read Finder's local archive as data, never instantiate archived classes."""
import base64
import json
import os
from pathlib import Path
import plistlib
import subprocess
import sys

ARCHIVE = Path.home() / 'Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.FavoriteItems.sfl4'
DEFAULT = Path.home() / '.config/setup/templates/finder-favorites.txt'
HIDDEN = 'com.apple.LSSharedFileList.ItemIsHidden'

class ArchiveError(Exception):
    pass

def archive_items(data):
    try:
        doc = plistlib.loads(data)
        if doc['$archiver'] != 'NSKeyedArchiver':
            raise ArchiveError('unexpected archive type')
        objects = doc['$objects']
        def get(ref):
            if not isinstance(ref, plistlib.UID) or ref.data >= len(objects):
                raise ArchiveError('invalid archive reference')
            return objects[ref.data]
        def mapping(ref):
            obj = get(ref)
            keys, values = obj['NS.keys'], obj['NS.objects']
            if len(keys) != len(values):
                raise ArchiveError('invalid dictionary')
            pairs = [(get(k), v) for k, v in zip(keys, values)]
            if any(not isinstance(k, str) for k, _ in pairs) or len(dict(pairs)) != len(pairs):
                raise ArchiveError('invalid dictionary keys')
            return dict(pairs)
        root = mapping(doc['$top']['root'])
        items = get(root['items'])['NS.objects']
        result = []
        for ref in items:
            item = mapping(ref)
            props = mapping(item['CustomItemProperties']) if 'CustomItemProperties' in item else {}
            hidden = get(props[HIDDEN]) if HIDDEN in props else False
            if not isinstance(hidden, bool):
                raise ArchiveError('unknown hidden flag')
            if hidden:
                continue
            bookmark = get(item['Bookmark']) if 'Bookmark' in item else None
            result.append(bookmark if isinstance(bookmark, bytes) else None)
        return result
    except (KeyError, TypeError, ValueError, IndexError, plistlib.InvalidFileException) as error:
        raise ArchiveError('unrecognized or damaged Finder archive') from error

def wanted(text):
    result, seen = [], set()
    for n, raw in enumerate(text.splitlines(), 1):
        if not raw or raw.startswith('#'):
            continue
        if not (raw.startswith('/') or raw == '~' or raw.startswith('~/')):
            raise ValueError(f'line {n}: expected an absolute or ~/ path')
        path = os.path.normpath(os.path.expanduser(raw))
        if path in seen:
            raise ValueError(f'line {n}: duplicate path: {path}')
        seen.add(path)
        result.append(path)
    return result

def main(args):
    if args == ['--help']:
        print('usage: workstation-finder-favorites diff [--from PATH]')
        return 0
    if args == ['diff']:
        source = DEFAULT
    elif len(args) == 3 and args[:2] == ['diff', '--from'] and os.path.isabs(args[2]):
        source = Path(args[2])
    else:
        print('usage: workstation-finder-favorites diff [--from ABSOLUTE_PATH]', file=sys.stderr)
        return 2
    try:
        requested = wanted(source.read_text(encoding='utf-8'))
        bookmarks = archive_items(ARCHIVE.read_bytes())
        helper = os.environ.get('WORKSTATION_SIDEBAR_HELPER', str(Path(__file__).with_name('sidebar-bookmarks')))
        inputs = ''.join(base64.b64encode(b or b'').decode() + '\n' for b in bookmarks)
        p = subprocess.run([helper], input=inputs, text=True, capture_output=True, check=True)
        lines = p.stdout.splitlines()
        if len(lines) != len(bookmarks):
            raise ArchiveError('bookmark reader returned incomplete output')
        paths = []
        for line in lines:
            value = json.loads(line)
            if value is None:
                paths.append(None)
            elif isinstance(value, list) and len(value) == 1 and isinstance(value[0], str) and value[0].startswith('/'):
                paths.append(os.path.normpath(value[0]))
            else:
                raise ArchiveError('bookmark reader returned invalid output')
    except (OSError, ValueError, ArchiveError, subprocess.SubprocessError) as error:
        print(f'error: {error}', file=sys.stderr)
        return 2
    for path in requested:
        if path in paths:
            print(f'observed: {path}')
        else:
            print(f'not observed (unknown): {path}')
    present = [p for p in paths if p in requested]
    if present != [p for p in requested if p in present]:
        print('observed requested items are in a different order')
    print(f'coverage unknown: {sum(p is None for p in paths)} unreadable visible bookmark(s); archive may omit Finder defaults or other sidebar items')
    print('Review Finder Favorites manually; drag missing folders into Favorites. Existing items are untouched.')
    return 1 if any(p not in paths for p in requested) else 0

if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
