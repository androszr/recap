"""Bite tests for scripts/check-app-group.py, fed real entitlements plists."""

import os
import plistlib
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPT = os.path.join(REPO_ROOT, 'scripts', 'check-app-group.py')
KEY = 'com.apple.security.application-groups'


class CheckAppGroupTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = self._tmp.name

    def tearDown(self):
        self._tmp.cleanup()

    def write(self, name, data):
        path = os.path.join(self.tmp, name)
        with open(path, 'wb') as handle:
            plistlib.dump(data, handle)
        return path

    def run_guard(self, *paths):
        return subprocess.run([sys.executable, SCRIPT, *paths], capture_output=True, text=True)

    def test_good(self):
        a = self.write('a.plist', {KEY: ['group.x.y']})
        b = self.write('b.plist', {KEY: ['group.x.y', 'group.other']})
        result = self.run_guard(a, b)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('group.x.y', result.stdout)

    def test_missing_key(self):
        a = self.write('a.plist', {'other': True})
        self.assertEqual(self.run_guard(a).returncode, 1)

    def test_empty_array(self):
        a = self.write('a.plist', {KEY: []})
        self.assertEqual(self.run_guard(a).returncode, 1)

    def test_not_a_group(self):
        a = self.write('a.plist', {KEY: ['x.y']})
        result = self.run_guard(a)
        self.assertEqual(result.returncode, 1)
        self.assertIn('group.', result.stdout)

    def test_mismatch(self):
        a = self.write('a.plist', {KEY: ['group.one']})
        b = self.write('b.plist', {KEY: ['group.two']})
        result = self.run_guard(a, b)
        self.assertEqual(result.returncode, 1)
        self.assertIn('different', result.stdout)


if __name__ == '__main__':
    unittest.main()
