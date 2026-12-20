#!/usr/bin/env python3
"""Refuse a release config App Store Connect would bounce.

Static, source-only, so it runs on ubuntu in CI and in a second locally. It
reads the files a TestFlight upload depends on and names each one that is
wrong:

  * `ios/Config/ExportOptions.plist`: app-store-connect, export, automatic
    signing, symbols uploaded, Apple not rewriting the build number, and no
    `teamID` (the workflow adds it from a secret on a runner copy).
  * both app plists (`Info.plist`, `Info-Debug.plist`): the encryption answer
    is NO, a launch screen exists, and the two version keys point at the build
    settings. `Widgets-Info.plist` carries the same two version keys, because
    an app extension whose versions differ from the app's is refused.
  * `Base.xcconfig` defines the version, the build number and the bundle id.
  * the app icon: every file the catalogue lists exists and is a 1024x1024
    PNG with no alpha channel.
  * both privacy manifests parse, and every required-reason API a target's
    sources reach has its category declared. The scan is a heuristic
    tripwire, not a proof.

`--root DIR` points the checks at another tree (the tests use it); the default
is the current directory. Exit 0 when clean, 1 with one line per problem.
"""

import argparse
import json
import os
import plistlib
import re
import struct
import sys

VERSION_REFS = {
    'CFBundleShortVersionString': '$(MARKETING_VERSION)',
    'CFBundleVersion': '$(CURRENT_PROJECT_VERSION)',
}

# (source pattern, manifest category)
API_CATEGORIES = (
    (r'UserDefaults', 'NSPrivacyAccessedAPICategoryUserDefaults'),
    (r'volumeAvailableCapacity|systemFreeSize', 'NSPrivacyAccessedAPICategoryDiskSpace'),
    (r'creationDate|contentModificationDate|modificationDate|attributesOfItem',
     'NSPrivacyAccessedAPICategoryFileTimestamp'),
    (r'systemUptime|mach_absolute_time', 'NSPrivacyAccessedAPICategorySystemBootTime'),
)

TARGETS = (('Recap', 'ios/Recap'), ('RecapWidgets', 'ios/RecapWidgets'))


def load_plist(root, rel, problems):
    path = os.path.join(root, rel)
    try:
        with open(path, 'rb') as handle:
            data = plistlib.load(handle)
    except FileNotFoundError:
        problems.append(f'{rel}: missing')
        return None
    except Exception as error:  # a plist that does not parse is the finding
        problems.append(f'{rel}: does not parse ({error})')
        return None
    if not isinstance(data, dict):
        problems.append(f'{rel}: not a dictionary')
        return None
    return data


def check_export_options(root, problems):
    rel = 'ios/Config/ExportOptions.plist'
    data = load_plist(root, rel, problems)
    if data is None:
        return
    expected = {
        'method': 'app-store-connect',
        'destination': 'export',
        'signingStyle': 'automatic',
        'uploadSymbols': True,
        'manageAppVersionAndBuildNumber': False,
    }
    for key, want in expected.items():
        if data.get(key) != want:
            problems.append(f'{rel}: {key} must be {want!r}, found {data.get(key)!r}')
    if 'teamID' in data:
        problems.append(f'{rel}: teamID must stay out of the repo (the workflow adds it from APPLE_TEAM_ID)')


def check_app_plists(root, problems):
    for rel in ('ios/Config/Info.plist', 'ios/Config/Info-Debug.plist'):
        data = load_plist(root, rel, problems)
        if data is None:
            continue
        if data.get('ITSAppUsesNonExemptEncryption') is not False:
            problems.append(f'{rel}: ITSAppUsesNonExemptEncryption must be false')
        if 'UILaunchScreen' not in data:
            problems.append(f'{rel}: UILaunchScreen is missing')
        for key, want in VERSION_REFS.items():
            if data.get(key) != want:
                problems.append(f'{rel}: {key} must be {want}, found {data.get(key)!r}')
    data = load_plist(root, 'ios/Config/Widgets-Info.plist', problems)
    if data is not None:
        for key, want in VERSION_REFS.items():
            if data.get(key) != want:
                problems.append(f'ios/Config/Widgets-Info.plist: {key} must be {want}, found {data.get(key)!r}')


def check_xcconfig(root, problems):
    rel = 'ios/Config/Base.xcconfig'
    try:
        with open(os.path.join(root, rel), encoding='utf-8') as handle:
            text = handle.read()
    except FileNotFoundError:
        problems.append(f'{rel}: missing')
        return
    for key in ('MARKETING_VERSION', 'CURRENT_PROJECT_VERSION', 'APP_BUNDLE_ID'):
        if not re.search(rf'^{key}\s*=\s*\S', text, re.MULTILINE):
            problems.append(f'{rel}: {key} is not defined')


def png_problem(path):
    with open(path, 'rb') as handle:
        head = handle.read(26)
    if head[:8] != b'\x89PNG\r\n\x1a\n' or len(head) < 26:
        return 'not a PNG'
    width, height, _depth, color = struct.unpack('>IIBB', head[16:26])
    if (width, height) != (1024, 1024):
        return f'is {width}x{height}, must be 1024x1024'
    if color != 2:
        return f'has colour type {color}, must be 2 (RGB, no alpha)'
    return None


def check_icon(root, problems):
    folder = 'ios/Recap/Assets.xcassets/AppIcon.appiconset'
    contents = os.path.join(root, folder, 'Contents.json')
    try:
        with open(contents, encoding='utf-8') as handle:
            data = json.load(handle)
    except FileNotFoundError:
        problems.append(f'{folder}/Contents.json: missing')
        return
    except ValueError as error:
        problems.append(f'{folder}/Contents.json: does not parse ({error})')
        return
    names = [image['filename'] for image in data.get('images', []) if 'filename' in image]
    if len(names) != 3:
        problems.append(f'{folder}/Contents.json: expected three icon files (light, dark, tinted), found {len(names)}')
    for name in names:
        path = os.path.join(root, folder, name)
        if not os.path.exists(path):
            problems.append(f'{folder}/{name}: listed in Contents.json but missing')
            continue
        issue = png_problem(path)
        if issue:
            problems.append(f'{folder}/{name}: {issue}')


def declared_categories(root, rel, problems):
    data = load_plist(root, rel, problems)
    if data is None:
        return None
    if data.get('NSPrivacyTracking') is not False:
        problems.append(f'{rel}: NSPrivacyTracking must be false')
    return {
        entry.get('NSPrivacyAccessedAPIType')
        for entry in data.get('NSPrivacyAccessedAPITypes', [])
        if isinstance(entry, dict)
    }


def swift_text(folder):
    for base, _dirs, files in os.walk(folder):
        for name in sorted(files):
            if not name.endswith('.swift'):
                continue
            with open(os.path.join(base, name), encoding='utf-8', errors='replace') as handle:
                for line in handle:
                    if not line.lstrip().startswith('//'):
                        yield line


def check_manifests(root, problems):
    for _target, folder in TARGETS:
        rel = f'{folder}/PrivacyInfo.xcprivacy'
        declared = declared_categories(root, rel, problems)
        if declared is None:
            continue
        source = '\n'.join(swift_text(os.path.join(root, folder)))
        for pattern, category in API_CATEGORIES:
            if re.search(pattern, source) and category not in declared:
                problems.append(f'{rel}: sources use an API that needs {category}, which is not declared')


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--root', default='.')
    args = parser.parse_args(argv)
    problems = []
    check_export_options(args.root, problems)
    check_app_plists(args.root, problems)
    check_xcconfig(args.root, problems)
    check_icon(args.root, problems)
    check_manifests(args.root, problems)
    if problems:
        for line in problems:
            print(line)
        return 1
    print('release config OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
