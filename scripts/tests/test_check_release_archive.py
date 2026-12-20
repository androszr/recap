"""Bite tests for scripts/check-release-archive.py.

Each case builds a fake .xcarchive in a temp directory with plistlib and runs
the guard as a subprocess. The good tree passes; every break exits 1 with its
own line.
"""

import os
import plistlib
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPT = os.path.join(REPO_ROOT, 'scripts', 'check-release-archive.py')

APP_ID = 'com.example.recap'
FAKE_KEY = 'phc_fakeKeyForTests123'


def write_plist(path: str, data: dict) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as handle:
        plistlib.dump(data, handle)


def app_info() -> dict:
    return {
        'CFBundleIdentifier': APP_ID,
        'CFBundleExecutable': 'Recap',
        'CFBundleDisplayName': 'Bob Recap',
        'CFBundleShortVersionString': '1.0',
        'CFBundleVersion': '9999',
        'MinimumOSVersion': '26.0',
        'UIDeviceFamily': [1],
        'UIBackgroundModes': ['audio'],
        'NSSupportsLiveActivities': True,
        'ITSAppUsesNonExemptEncryption': False,
        'CFBundleIcons': {'CFBundlePrimaryIcon': {'CFBundleIconName': 'AppIcon'}},
        'PostHogProjectKey': FAKE_KEY,
    }


def appex_info() -> dict:
    return {
        'CFBundleIdentifier': APP_ID + '.widgets',
        'CFBundleShortVersionString': '1.0',
        'CFBundleVersion': '9999',
        'NSExtension': {'NSExtensionPointIdentifier': 'com.apple.widgetkit-extension'},
    }


def build_archive(root: str, app=None, appex='default', binary=b'plain binary', manifests=(True, True)) -> str:
    archive = os.path.join(root, 'Recap.xcarchive')
    app_dir = os.path.join(archive, 'Products', 'Applications', 'Recap.app')
    write_plist(os.path.join(app_dir, 'Info.plist'), app if app is not None else app_info())
    with open(os.path.join(app_dir, 'Recap'), 'wb') as handle:
        handle.write(binary)
    if manifests[0]:
        write_plist(os.path.join(app_dir, 'PrivacyInfo.xcprivacy'), {'NSPrivacyTracking': False})
    if appex == 'default':
        appex = appex_info()
    if appex is not None:
        appex_dir = os.path.join(app_dir, 'PlugIns', 'RecapWidgets.appex')
        write_plist(os.path.join(appex_dir, 'Info.plist'), appex)
        if manifests[1]:
            write_plist(os.path.join(appex_dir, 'PrivacyInfo.xcprivacy'), {'NSPrivacyTracking': False})
    return archive


def run(archive: str, build: str = '9999', extra=()) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, SCRIPT, archive, '--build-number', build, *extra],
        capture_output=True, text=True,
    )


class CheckReleaseArchiveTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = self._tmp.name

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def assert_fails(self, result, needle: str) -> None:
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(needle, result.stdout + result.stderr)

    def test_good_tree_passes(self):
        result = run(build_archive(self.tmp))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('release archive OK: 1.0 (9999)', result.stdout)

    def test_missing_appex(self):
        self.assert_fails(run(build_archive(self.tmp, appex=None)), 'PlugIns')

    def test_app_and_appex_build_differ(self):
        appex = appex_info()
        appex['CFBundleVersion'] = '1'
        self.assert_fails(run(build_archive(self.tmp, appex=appex)), 'CFBundleVersion')

    def test_build_is_not_the_requested_number(self):
        self.assert_fails(run(build_archive(self.tmp), build='12'), '12')

    def test_unprefixed_appex_id(self):
        appex = appex_info()
        appex['CFBundleIdentifier'] = 'com.other.widgets'
        self.assert_fails(run(build_archive(self.tmp, appex=appex)), 'prefix')

    def test_ats_key_in_shipping_plist(self):
        app = app_info()
        app['NSAppTransportSecurity'] = {'NSAllowsArbitraryLoads': True}
        self.assert_fails(run(build_archive(self.tmp, app=app)), 'NSAppTransportSecurity')

    def test_missing_manifest(self):
        self.assert_fails(run(build_archive(self.tmp, manifests=(True, False))), 'PrivacyInfo.xcprivacy')

    def test_debug_only_symbol_in_binary(self):
        self.assert_fails(run(build_archive(self.tmp, binary=b'xx OneDriveSpike xx')), 'OneDriveSpike')

    def test_ui_test_fixture_seam_in_binary(self):
        self.assert_fails(run(build_archive(self.tmp, binary=b'xx UITestFixtureRoot xx')), 'UITestFixtureRoot')

    def test_missing_encryption_answer(self):
        app = app_info()
        del app['ITSAppUsesNonExemptEncryption']
        self.assert_fails(run(build_archive(self.tmp, app=app)), 'ITSAppUsesNonExemptEncryption')

    def app_with_key(self, key):
        app = app_info()
        if key is None:
            del app['PostHogProjectKey']
        else:
            app['PostHogProjectKey'] = key
        return app

    def test_empty_analytics_key(self):
        self.assert_fails(run(build_archive(self.tmp, app=self.app_with_key(''))), 'PostHogProjectKey')

    def test_missing_analytics_key(self):
        self.assert_fails(run(build_archive(self.tmp, app=self.app_with_key(None))), 'PostHogProjectKey')

    def test_unexpanded_analytics_key(self):
        self.assert_fails(
            run(build_archive(self.tmp, app=self.app_with_key('$(POSTHOG_PROJECT_KEY)'))), 'unexpanded')

    def test_personal_api_key_refused(self):
        result = run(build_archive(self.tmp, app=self.app_with_key('phx_secretLooking123')))
        self.assert_fails(result, 'phc_')
        self.assertNotIn('phx_secretLooking123', result.stdout + result.stderr)

    def test_whitespace_in_key(self):
        self.assert_fails(run(build_archive(self.tmp, app=self.app_with_key('phc_abc \n'))), 'whitespace')

    def test_key_value_never_printed(self):
        result = run(build_archive(self.tmp))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn(FAKE_KEY, result.stdout + result.stderr)

    def test_allow_missing_tolerates_empty_and_missing(self):
        flag = ('--allow-missing-analytics-key',)
        for key in ('', None):
            with self.subTest(key=key):
                with tempfile.TemporaryDirectory() as root:
                    result = run(build_archive(root, app=self.app_with_key(key)), extra=flag)
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_allow_missing_still_refuses_unexpanded(self):
        result = run(build_archive(self.tmp, app=self.app_with_key('$(POSTHOG_PROJECT_KEY)')),
                     extra=('--allow-missing-analytics-key',))
        self.assert_fails(result, 'unexpanded')


if __name__ == '__main__':
    unittest.main()
