"""Bite tests for scripts/check-release-config.py and scripts/make-app-icon.py.

The guard runs against a temp copy of the real config tree (ios/Config, the
two source folders and their manifests) with one break made at a time, through
its --root argument. The real tree must pass untouched.
"""

import os
import plistlib
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GUARD = os.path.join(REPO_ROOT, 'scripts', 'check-release-config.py')
ICON = os.path.join(REPO_ROOT, 'scripts', 'make-app-icon.py')
SWIFT_ONLY = shutil.ignore_patterns('*.png')


def run_guard(root: str) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, GUARD, '--root', root], capture_output=True, text=True)


def png_header(data: bytes):
    assert data[:8] == b'\x89PNG\r\n\x1a\n'
    width, height, _depth, color = struct.unpack('>IIBB', data[16:26])
    return width, height, color


class CheckReleaseConfigTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = self._tmp.name
        for folder in ('Config', 'Recap', 'RecapWidgets'):
            shutil.copytree(os.path.join(REPO_ROOT, 'ios', folder), os.path.join(self.root, 'ios', folder))

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def path(self, *parts: str) -> str:
        return os.path.join(self.root, *parts)

    def edit_plist(self, rel: str, mutate) -> None:
        with open(self.path(rel), 'rb') as handle:
            data = plistlib.load(handle)
        mutate(data)
        with open(self.path(rel), 'wb') as handle:
            plistlib.dump(data, handle)

    def assert_fails(self, needle: str) -> None:
        result = run_guard(self.root)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(needle, result.stdout + result.stderr)

    def test_real_tree_passes(self):
        result = subprocess.run([sys.executable, GUARD], capture_output=True, text=True, cwd=REPO_ROOT)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_copy_passes(self):
        result = run_guard(self.root)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_team_id_in_export_options(self):
        self.edit_plist('ios/Config/ExportOptions.plist', lambda d: d.update(teamID='ABCDE12345'))
        self.assert_fails('ExportOptions.plist')

    def test_encryption_key_missing_in_one_twin(self):
        self.edit_plist('ios/Config/Info-Debug.plist', lambda d: d.pop('ITSAppUsesNonExemptEncryption'))
        self.assert_fails('Info-Debug.plist')

    def test_widget_version_reference_missing(self):
        self.edit_plist('ios/Config/Widgets-Info.plist', lambda d: d.pop('CFBundleVersion'))
        self.assert_fails('Widgets-Info.plist')

    def test_alpha_icon(self):
        icon = self.path('ios/Recap/Assets.xcassets/AppIcon.appiconset/AppIcon.png')
        out = subprocess.run([sys.executable, ICON, '--size', '1024', '--out', icon], capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stderr)
        # Rewrite as colour type 6 (RGBA): header changes, so the guard must refuse it.
        with open(icon, 'rb') as handle:
            data = bytearray(handle.read())
        data[25] = 6
        # fix the IHDR crc
        crc = zlib.crc32(bytes(data[12:29])) & 0xffffffff
        data[29:33] = struct.pack('>I', crc)
        with open(icon, 'wb') as handle:
            handle.write(data)
        self.assert_fails('AppIcon.png')

    def test_missing_icon_file(self):
        os.remove(self.path('ios/Recap/Assets.xcassets/AppIcon.appiconset/AppIcon-Dark.png'))
        self.assert_fails('AppIcon-Dark.png')

    def test_userdefaults_without_manifest_category(self):
        def drop(data):
            data['NSPrivacyAccessedAPITypes'] = [
                t for t in data['NSPrivacyAccessedAPITypes']
                if t['NSPrivacyAccessedAPIType'] != 'NSPrivacyAccessedAPICategoryUserDefaults'
            ]
        self.edit_plist('ios/Recap/PrivacyInfo.xcprivacy', drop)
        self.assert_fails('NSPrivacyAccessedAPICategoryUserDefaults')


class MakeAppIconTests(unittest.TestCase):
    def render(self, variant: str, out: str) -> bytes:
        result = subprocess.run(
            [sys.executable, ICON, '--variant', variant, '--size', '64', '--out', out],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        with open(out, 'rb') as handle:
            return handle.read()

    def test_each_variant_is_opaque_and_deterministic(self):
        with tempfile.TemporaryDirectory() as tmp:
            seen = set()
            for variant in ('light', 'dark', 'tinted'):
                first = self.render(variant, os.path.join(tmp, variant + '.png'))
                again = self.render(variant, os.path.join(tmp, variant + '2.png'))
                self.assertEqual(first, again)
                self.assertEqual(png_header(first), (64, 64, 2))
                seen.add(first)
            self.assertEqual(len(seen), 3)


if __name__ == '__main__':
    unittest.main()
