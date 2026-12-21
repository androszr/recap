"""Tests for scripts/check-device-spike.py, run as a subprocess against temp roots."""

import os
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPT = os.path.join(REPO_ROOT, 'scripts', 'check-device-spike.py')

LABELS = [
    'Locked start (AudioRecordingIntent from Control Center, phone locked)',
    'Audio quality (AAC mono 48 kHz, 64 vs 96 kbps; pick)',
    'Picker shows OneDrive (work account, OneDrive app signed in)',
    'Picker reaches OneDrive ▸ bob-meetings',
    'Bookmark survives relaunch and reboot',
    '50 MB write after locked recording stops',
    'Minutes until the folder is on the Mac',
    'Provider reports upload status',
    'Share sheet reaches OneDrive ▸ bob-meetings',
]


def page(overrides=None, drop=None, extra=None):
    overrides = overrides or {}
    lines = ['| Row | Result | Sets |', '|---|---|---|']
    for index, label in enumerate(LABELS, start=1):
        if index == drop:
            continue
        lines.append('| %s | %s | x |' % (label, overrides.get(index, 'PENDING')))
    for label, value in (extra or []):
        lines.append('| %s | %s | x |' % (label, value))
    return '\n'.join(lines) + '\n'


class CheckDeviceSpike(unittest.TestCase):
    def run_check(self, text, files=None):
        with tempfile.TemporaryDirectory() as root:
            os.makedirs(os.path.join(root, 'docs'))
            with open(os.path.join(root, 'docs', 'device-spike.md'), 'w', encoding='utf-8') as handle:
                handle.write(text)
            for rel, content in (files or {}).items():
                path = os.path.join(root, rel)
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, 'w', encoding='utf-8') as handle:
                    handle.write(content)
            return subprocess.run([sys.executable, SCRIPT, '--root', root], capture_output=True, text=True)

    def test_real_page_passes(self):
        result = subprocess.run([sys.executable, SCRIPT], capture_output=True, text=True, cwd=REPO_ROOT)
        self.assertEqual(result.returncode, 0, result.stdout)
        # Rows fill in as the phone runs settle them; the real page only has to agree with the code.
        self.assertIn('OK: 9 rows', result.stdout)

    def test_missing_row_fails(self):
        self.assertEqual(self.run_check(page(drop=4)).returncode, 1)

    def test_duplicated_row_fails(self):
        self.assertEqual(self.run_check(page(extra=[(LABELS[0], 'PENDING')])).returncode, 1)

    def test_unknown_result_fails(self):
        self.assertEqual(self.run_check(page({1: 'MAYBE'})).returncode, 1)

    def test_minutes_must_be_an_integer(self):
        self.assertEqual(self.run_check(page({7: 'soon'})).returncode, 1)
        self.assertEqual(self.run_check(page({7: '12'})).returncode, 0)

    def test_locked_start_background_needs_pass(self):
        files = {'ios/Recap/Intents/LaunchPolicy.swift': 'static let lockedStart: Mode = .background\n'}
        self.assertEqual(self.run_check(page(), files).returncode, 1)
        self.assertEqual(self.run_check(page({1: 'PASS'}), files).returncode, 0)

    def test_96_kbps_needs_the_row(self):
        files = {'ios/Recap/Recording/AudioFormat.swift': 'bitRate: 96_000\n'}
        self.assertEqual(self.run_check(page(), files).returncode, 1)
        self.assertEqual(self.run_check(page({2: '96 kbps'}), files).returncode, 0)

    def test_96_row_without_constant_fails(self):
        files = {'ios/Recap/Recording/AudioFormat.swift': 'bitRate: 64_000\n'}
        self.assertEqual(self.run_check(page({2: '96 kbps'}), files).returncode, 1)

    def test_main_route_follows_rows_three_to_six(self):
        files = {'ios/Recap/OneDrive/HandoffPolicy.swift': 'static let mainRoute: Route = .shareSheet\n'}
        self.assertEqual(self.run_check(page(), files).returncode, 1)
        self.assertEqual(self.run_check(page({3: 'FAIL'}), files).returncode, 0)

    def test_reports_upload_status_true_needs_pass(self):
        files = {'ios/Recap/OneDrive/FolderTarget.swift': 'static let reportsUploadStatus = true\n'}
        self.assertEqual(self.run_check(page(), files).returncode, 1)
        self.assertEqual(self.run_check(page({8: 'PASS'}), files).returncode, 0)

    def test_absent_swift_files_are_skipped(self):
        self.assertEqual(self.run_check(page()).returncode, 0)


if __name__ == '__main__':
    unittest.main()
