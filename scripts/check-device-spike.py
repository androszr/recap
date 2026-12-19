#!/usr/bin/env python3
"""Checks docs/device-spike.md: nine exact rows, valid results, and no constant
switched to a branch the page has not confirmed. Stdlib only.

Usage: check-device-spike.py [--root DIR]
"""

import argparse
import glob
import os
import re
import sys

ROWS = {
    'locked': 'Locked start (AudioRecordingIntent from Control Center, phone locked)',
    'audio': 'Audio quality (AAC mono 48 kHz, 64 vs 96 kbps; pick)',
    'shows': 'Picker shows OneDrive (work account, OneDrive app signed in)',
    'reaches': 'Picker reaches OneDrive ▸ bob-meetings',
    'bookmark': 'Bookmark survives relaunch and reboot',
    'write': '50 MB write after locked recording stops',
    'minutes': 'Minutes until the folder is on the Mac',
    'upload': 'Provider reports upload status',
    'share': 'Share sheet reaches OneDrive ▸ bob-meetings',
}
BY_LABEL = {label: key for key, label in ROWS.items()}


def read(root, rel):
    path = os.path.join(root, rel)
    if not os.path.exists(path):
        return None
    with open(path, encoding='utf-8') as handle:
        return handle.read()


def parse(text, problems):
    results = {}
    for line in text.splitlines():
        if not line.startswith('|'):
            continue
        cells = [c.strip() for c in line.strip().strip('|').split('|')]
        if len(cells) < 2 or cells[0] not in BY_LABEL:
            continue
        key = BY_LABEL[cells[0]]
        if key in results:
            problems.append('FAIL: row appears twice: ' + cells[0])
            continue
        results[key] = cells[1]
    for key, label in ROWS.items():
        if key not in results:
            problems.append('FAIL: missing row: ' + label)
    return results


def valid(key, value):
    if key == 'audio':
        return value in ('PENDING', '64 kbps', '96 kbps')
    if key == 'minutes':
        return value == 'PENDING' or re.fullmatch(r'\d+', value) is not None
    return value in ('PENDING', 'PASS', 'FAIL')


def strip_comments(source):
    return re.sub(r'//[^\n]*', '', source)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--root', default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    root = parser.parse_args().root

    problems = []
    page = read(root, 'docs/device-spike.md')
    if page is None:
        print('FAIL: docs/device-spike.md is missing')
        return 1
    results = parse(page, problems)
    for key, value in results.items():
        if not valid(key, value):
            problems.append('FAIL: %s has an unknown result %r' % (ROWS[key], value))

    get = lambda key: results.get(key, 'PENDING')

    policy = read(root, 'ios/Recap/Intents/LaunchPolicy.swift')
    if policy is not None and re.search(r'lockedStart[^=\n]*=\s*\.background', strip_comments(policy)) and get('locked') != 'PASS':
        problems.append('FAIL: LaunchPolicy.lockedStart is .background but Locked start is not PASS')

    audio = read(root, 'ios/Recap/Recording/AudioFormat.swift')
    if audio is not None:
        has96 = re.search(r'\b96_?000\b', strip_comments(audio)) is not None
        if has96 and get('audio') != '96 kbps':
            problems.append('FAIL: AudioFormat uses 96 000 but Audio quality is not 96 kbps')
        if get('audio') == '96 kbps' and not has96:
            problems.append('FAIL: Audio quality says 96 kbps but AudioFormat does not use 96 000')

    handoff = read(root, 'ios/Recap/OneDrive/HandoffPolicy.swift')
    if handoff is not None:
        match = re.search(r'mainRoute[^=\n]*=\s*\.(\w+)', strip_comments(handoff))
        if match:
            failed = any(get(k) == 'FAIL' for k in ('shows', 'reaches', 'bookmark', 'write'))
            expected = 'shareSheet' if failed else 'folder'
            if match.group(1) != expected:
                problems.append('FAIL: HandoffPolicy.mainRoute is .%s but rows 3-6 say .%s' % (match.group(1), expected))

    for path in glob.glob(os.path.join(root, 'ios/Recap/OneDrive/*.swift')):
        with open(path, encoding='utf-8') as handle:
            source = strip_comments(handle.read())
        if re.search(r'reportsUploadStatus[^=\n]*=\s*true\b', source) and get('upload') != 'PASS':
            problems.append('FAIL: reportsUploadStatus is true but Provider reports upload status is not PASS')

    if problems:
        print('\n'.join(problems))
        return 1
    pending = sum(1 for v in results.values() if v == 'PENDING')
    print('OK: %d rows (%d PENDING)' % (len(results), pending))
    return 0


if __name__ == '__main__':
    sys.exit(main())
