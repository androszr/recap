#!/usr/bin/env python3
"""Refuse an exported build whose app or widgets lose the App Group.

Each argument is an entitlements plist (the XML from
`codesign -d --entitlements - --xml <bundle>`). Every file must carry a
non-empty first `com.apple.security.application-groups` entry that starts with
`group.`, and all files must name the same group. Prints the group on success,
one line per problem and exit 1 otherwise.
"""

import plistlib
import sys

KEY = 'com.apple.security.application-groups'


def first_group(path):
    try:
        with open(path, 'rb') as handle:
            data = plistlib.load(handle)
    except Exception as error:
        return None, f'{path}: cannot read entitlements ({error})'
    groups = data.get(KEY) if isinstance(data, dict) else None
    if not isinstance(groups, list) or not groups:
        return None, f'{path}: no {KEY} entry'
    group = groups[0]
    if not isinstance(group, str) or not group.startswith('group.') or len(group) <= len('group.'):
        return None, f'{path}: first App Group is {group!r}, expected a non-empty id starting "group."'
    return group, None


def main(argv):
    if not argv:
        print('usage: check-app-group.py <entitlements.plist>...')
        return 2
    problems = []
    found = {}
    for path in argv:
        group, problem = first_group(path)
        if problem:
            problems.append(problem)
        else:
            found[path] = group
    if len(set(found.values())) > 1:
        problems.append('different App Groups: ' + ', '.join(f'{p}={g}' for p, g in sorted(found.items())))
    if problems:
        print('\n'.join(problems))
        return 1
    print(f'App Group OK: {next(iter(found.values()))}')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
