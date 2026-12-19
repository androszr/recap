"""Tests for scripts/verify-meeting-folder.py, run as a subprocess on temp copies of the fixture."""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPT = os.path.join(REPO_ROOT, 'scripts', 'verify-meeting-folder.py')
FIXTURE = os.path.join(REPO_ROOT, 'ios', 'RecapTests', 'Fixtures', 'meeting-v1')


def run(*args):
    return subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, text=True, cwd=REPO_ROOT)


class VerifyMeetingFolderTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.folder = os.path.join(self._tmp.name, 'meeting')
        shutil.copytree(FIXTURE, self.folder)

    def tearDown(self):
        self._tmp.cleanup()

    def path(self, name):
        return os.path.join(self.folder, name)

    def assertFailsNaming(self, name, text=''):
        result = run(self.folder)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(name + ':', result.stdout)
        self.assertIn(text, result.stdout)

    def test_fixture_is_ok(self):
        result = run(FIXTURE)
        self.assertEqual((result.returncode, result.stdout), (0, 'OK\n'))

    def test_missing_audio(self):
        os.remove(self.path('audio.m4a'))
        self.assertFailsNaming('audio.m4a', 'missing')

    def test_wrong_size(self):
        with open(self.path('audio.m4a'), 'ab') as handle:
            handle.write(b'x')
        self.assertFailsNaming('audio.m4a', 'size')

    def test_wrong_hash(self):
        with open(self.path('audio.m4a'), 'r+b') as handle:
            first = handle.read(1)
            handle.seek(0)
            handle.write(bytes([first[0] ^ 1]))
        self.assertFailsNaming('audio.m4a', 'sha256')

    def test_no_done(self):
        os.remove(self.path('DONE.json'))
        self.assertFailsNaming('DONE.json', 'missing')

    def test_malformed_done(self):
        with open(self.path('DONE.json'), 'w') as handle:
            handle.write('{not json')
        self.assertFailsNaming('DONE.json')

    def test_meta_without_id(self):
        # Rewrite meta.json and refresh DONE.json so only the missing id is wrong.
        import hashlib
        with open(self.path('meta.json')) as handle:
            meta = json.load(handle)
        del meta['id']
        data = json.dumps(meta).encode()
        with open(self.path('meta.json'), 'wb') as handle:
            handle.write(data)
        with open(self.path('DONE.json')) as handle:
            done = json.load(handle)
        for entry in done['files']:
            if entry['name'] == 'meta.json':
                entry['size'] = len(data)
                entry['sha256'] = hashlib.sha256(data).hexdigest()
        with open(self.path('DONE.json'), 'w') as handle:
            json.dump(done, handle)
        self.assertFailsNaming('meta.json', 'no id')

    def test_zero_byte_audio_is_not_downloaded(self):
        open(self.path('audio.m4a'), 'wb').close()
        self.assertFailsNaming('audio.m4a', 'not downloaded')

    def test_unlisted_files_are_ignored(self):
        with open(self.path('PROCESSED.json'), 'w') as handle:
            handle.write('{}')
        result = run(self.folder)
        self.assertEqual((result.returncode, result.stdout), (0, 'OK\n'))

    def _rewrite_done(self, keep):
        with open(self.path('DONE.json')) as handle:
            done = json.load(handle)
        done['files'] = [e for e in done['files'] if e['name'] in keep]
        with open(self.path('DONE.json'), 'w') as handle:
            json.dump(done, handle)

    def test_empty_files_list_fails(self):
        self._rewrite_done(())
        self.assertFailsNaming('audio.m4a', 'not listed')
        self.assertIn('meta.json: not listed', run(self.folder).stdout)

    def test_meta_not_listed_fails(self):
        self._rewrite_done(('audio.m4a',))
        self.assertFailsNaming('meta.json', 'not listed')

    def test_no_argument_exits_two(self):
        self.assertEqual(run().returncode, 2)

    def test_missing_folder_exits_one(self):
        result = run('/nonexistent-meeting')
        self.assertEqual(result.returncode, 1)
        self.assertIn('missing', result.stdout)


if __name__ == '__main__':
    unittest.main()
