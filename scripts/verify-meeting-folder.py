#!/usr/bin/env python3
"""Check that a meeting folder is complete.

Usage: verify-meeting-folder.py <folder>

Prints OK and exits 0 when DONE.json lists only files that exist with the
listed size and SHA-256 and meta.json carries `schema` and `id`. Otherwise
prints one `<name>: <problem>` line per problem and exits 1. No argument
prints a usage line and exits 2. Files DONE.json does not list are ignored.
"""

import hashlib
import json
import os
import sys


def sha256_of(path):
    digest = hashlib.sha256()
    with open(path, 'rb') as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b''):
            digest.update(chunk)
    return digest.hexdigest()


def load_object(path):
    """Return (object, problem); problem is None when it parsed as a JSON object."""
    try:
        with open(path, 'rb') as handle:
            value = json.loads(handle.read().decode('utf-8'))
    except (OSError, ValueError) as error:
        return None, 'unreadable (%s)' % error
    if not isinstance(value, dict):
        return None, 'not a JSON object'
    return value, None


def check(folder):
    problems = []
    done_path = os.path.join(folder, 'DONE.json')
    if not os.path.isfile(done_path):
        return ['DONE.json: missing']
    done, problem = load_object(done_path)
    if problem:
        return ['DONE.json: ' + problem]
    files = done.get('files')
    if not isinstance(files, list):
        return ['DONE.json: no files list']

    listed = {e.get('name') for e in files if isinstance(e, dict)}
    for required in ('audio.m4a', 'meta.json'):
        if required not in listed:
            problems.append('%s: not listed in DONE.json' % required)

    for entry in files:
        if not isinstance(entry, dict) or not isinstance(entry.get('name'), str) or not entry['name']:
            problems.append('DONE.json: malformed file entry')
            continue
        name = entry['name']
        if name != os.path.basename(name):
            problems.append('%s: name is not a plain file name' % name)
            continue
        path = os.path.join(folder, name)
        if not os.path.isfile(path):
            problems.append('%s: missing' % name)
            continue
        size = os.path.getsize(path)
        want = entry.get('size')
        if isinstance(want, int) and want > 0 and size == 0:
            problems.append('%s: not downloaded' % name)
            continue
        if size != want:
            problems.append('%s: size %d does not match %s' % (name, size, want))
            continue
        if sha256_of(path) != entry.get('sha256'):
            problems.append('%s: sha256 does not match' % name)

    meta_path = os.path.join(folder, 'meta.json')
    if not os.path.isfile(meta_path):
        problems.append('meta.json: missing')
    else:
        meta, problem = load_object(meta_path)
        if problem:
            problems.append('meta.json: ' + problem)
        else:
            for key in ('schema', 'id'):
                if key not in meta:
                    problems.append('meta.json: no %s' % key)
    return problems


def main(argv):
    if len(argv) != 2:
        print('usage: verify-meeting-folder.py <meeting-folder>')
        return 2
    folder = argv[1]
    if not os.path.isdir(folder):
        print('%s: missing' % folder)
        return 1
    problems = check(folder)
    if problems:
        print('\n'.join(problems))
        return 1
    print('OK')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
