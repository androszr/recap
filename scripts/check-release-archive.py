#!/usr/bin/env python3
"""Read an .xcarchive back and refuse what App Store Connect or the phone would.

Works on a signed or an unsigned archive: it reads the built Info.plists and
the app's main binary, never the signature. It is the one place that checks
the BUILT app, not the source that was meant to make it.

    python3 scripts/check-release-archive.py Recap.xcarchive --build-number 42

    --allow-missing-analytics-key   tolerate an empty or absent PostHogProjectKey
        (the local archive check on a Mac with no Local.xcconfig); an unexpanded,
        spaced or non-phc_ value is still refused. CI never passes it.

Prints `release archive OK: <version> (<build>)` and exits 0, or one line per
problem and exit 1.
"""

import argparse
import glob
import os
import plistlib
import sys

DEBUG_ONLY_SYMBOLS = (
    b'OneDriveSpike',
    b'DiagnosticsView',
    b'UITestLaunch',
    b'UITestFixtureRoot',
)


def load(path, problems, label):
    try:
        with open(path, 'rb') as handle:
            return plistlib.load(handle)
    except FileNotFoundError:
        problems.append(f'{label}: missing')
    except Exception as error:
        problems.append(f'{label}: does not parse ({error})')
    return None


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('archive')
    parser.add_argument('--build-number', required=True)
    parser.add_argument('--allow-missing-analytics-key', action='store_true')
    args = parser.parse_args(argv)

    problems = []
    apps = glob.glob(os.path.join(args.archive, 'Products', 'Applications', '*.app'))
    if len(apps) != 1:
        print(f'Products/Applications: expected one .app, found {len(apps)}')
        return 1
    app = apps[0]
    info = load(os.path.join(app, 'Info.plist'), problems, 'app Info.plist')
    if info is None:
        print('\n'.join(problems))
        return 1

    appexes = sorted(glob.glob(os.path.join(app, 'PlugIns', '*.appex')))
    appex = None
    appex_info = None
    if len(appexes) != 1:
        problems.append(f'PlugIns: expected exactly one .appex, found {len(appexes)}')
    else:
        appex = appexes[0]
        appex_info = load(os.path.join(appex, 'Info.plist'), problems, 'appex Info.plist')

    version = info.get('CFBundleShortVersionString')
    build = info.get('CFBundleVersion')
    if build != str(args.build_number):
        problems.append(f'app CFBundleVersion is {build!r}, expected {args.build_number!r}')
    if not version:
        problems.append('app CFBundleShortVersionString is missing')

    if appex_info is not None:
        if appex_info.get('CFBundleVersion') != build:
            problems.append(
                f'CFBundleVersion differs: app {build!r}, widgets {appex_info.get("CFBundleVersion")!r}'
            )
        if appex_info.get('CFBundleShortVersionString') != version:
            problems.append(
                'CFBundleShortVersionString differs: '
                f'app {version!r}, widgets {appex_info.get("CFBundleShortVersionString")!r}'
            )
        app_id = info.get('CFBundleIdentifier', '')
        appex_id = appex_info.get('CFBundleIdentifier', '')
        if not appex_id.startswith(app_id + '.'):
            problems.append(f'widgets id {appex_id!r} lacks the prefix {app_id + "."!r}')
        point = (appex_info.get('NSExtension') or {}).get('NSExtensionPointIdentifier')
        if point != 'com.apple.widgetkit-extension':
            problems.append(f'widgets NSExtensionPointIdentifier is {point!r}, expected com.apple.widgetkit-extension')

    if info.get('CFBundleDisplayName') != 'Bob Recap':
        problems.append(f'CFBundleDisplayName is {info.get("CFBundleDisplayName")!r}, expected \'Bob Recap\'')
    icon_name = ((info.get('CFBundleIcons') or {}).get('CFBundlePrimaryIcon') or {}).get('CFBundleIconName')
    if icon_name != 'AppIcon':
        problems.append(f'CFBundleIconName is {icon_name!r}, expected \'AppIcon\'')
    if not str(info.get('MinimumOSVersion', '')).startswith('26.'):
        problems.append(f'MinimumOSVersion is {info.get("MinimumOSVersion")!r}, expected 26.x')
    if info.get('UIDeviceFamily') != [1]:
        problems.append(f'UIDeviceFamily is {info.get("UIDeviceFamily")!r}, expected [1]')
    if 'audio' not in (info.get('UIBackgroundModes') or []):
        problems.append('UIBackgroundModes lacks audio')
    if info.get('NSSupportsLiveActivities') is not True:
        problems.append('NSSupportsLiveActivities is not true')
    if info.get('ITSAppUsesNonExemptEncryption') is not False:
        problems.append('ITSAppUsesNonExemptEncryption is not false in the built app')
    # Never format the key's value into a message: it is read, not shown.
    analytics_key = info.get('PostHogProjectKey')
    if not isinstance(analytics_key, str) or analytics_key == '':
        if not args.allow_missing_analytics_key:
            problems.append('app PostHogProjectKey is empty or missing (analytics would be off in this build)')
    elif '$(' in analytics_key:
        problems.append('app PostHogProjectKey is an unexpanded build setting')
    elif any(ch.isspace() for ch in analytics_key):
        problems.append('app PostHogProjectKey contains whitespace')
    elif not analytics_key.startswith('phc_'):
        problems.append('app PostHogProjectKey is not a PostHog project key (expected phc_…)')
    for label, plist in (('app', info), ('widgets', appex_info)):
        if plist is not None and 'NSAppTransportSecurity' in plist:
            problems.append(f'{label} Info.plist carries NSAppTransportSecurity (no ATS exception ships)')

    for label, bundle in (('app', app), ('widgets', appex)):
        if bundle is not None and not os.path.exists(os.path.join(bundle, 'PrivacyInfo.xcprivacy')):
            problems.append(f'{label} bundle has no PrivacyInfo.xcprivacy')

    executable = info.get('CFBundleExecutable')
    binary = os.path.join(app, executable) if executable else None
    if binary and os.path.exists(binary):
        with open(binary, 'rb') as handle:
            data = handle.read()
        for symbol in DEBUG_ONLY_SYMBOLS:
            if symbol in data:
                problems.append(f'app binary contains {symbol.decode()} (Debug-only code leaked into Release)')
    else:
        problems.append(f'app binary {executable!r} not found')

    if problems:
        print('\n'.join(problems))
        return 1
    print(f'release archive OK: {version} ({build})')
    return 0


if __name__ == '__main__':
    sys.exit(main())
