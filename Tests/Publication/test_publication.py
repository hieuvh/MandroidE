"""Exercise the publication gate against disposable Git repositories."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / 'scripts/check-publication.py'
REQUIRED = ['README.md', 'README.en.md', 'CONTRIBUTING.md', 'SECURITY.md', 'CODE_OF_CONDUCT.md',
            'CHANGELOG.md', 'RELEASING.md', 'THIRD_PARTY.md', 'Package.swift', '.gitattributes', '.github/workflows/macos.yml']


class PublicationTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='mandroide-publication-test-')
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        subprocess.run(['git', 'init', '-q', str(self.root)], check=True)
        for name in REQUIRED:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text('Publication fixture\n')
        (self.root / 'LICENSE').write_bytes((REPO / 'LICENSE').read_bytes())
        (self.root / '.gitignore').write_bytes((REPO / '.gitignore').read_bytes())

    def run_check(self):
        return subprocess.run([sys.executable, str(SCRIPT), '--root', str(self.root)], capture_output=True, text=True)

    def track(self, name):
        subprocess.run(['git', '-C', str(self.root), 'add', '-f', '--', name], check=True)

    def test_clean_scope_passes(self):
        result = self.run_check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_required_compression_fixtures_are_not_excluded(self):
        expected = set()
        for source in (REPO / 'Tests/MandroidCoreTests/Fixtures').iterdir():
            if source.suffix not in {'.zip', '.gz', '.xz'}:
                continue
            name = str(source.relative_to(REPO))
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(source.read_bytes())
            expected.add(name)
        selected = subprocess.run(['git', '-C', str(self.root), 'ls-files', '--others', '--exclude-standard'], check=True, capture_output=True, text=True).stdout.splitlines()
        self.assertEqual(len(expected), 4)
        self.assertTrue(expected.issubset(selected))
        self.assertEqual(self.run_check().returncode, 0)

    def test_ignored_scanner_data_is_not_modified(self):
        path = self.root / 'google-one-scanner-macos/account-data.txt'
        path.parent.mkdir()
        path.write_bytes(b'local-only-canary')
        self.assertEqual(self.run_check().returncode, 0)
        self.assertEqual(path.read_bytes(), b'local-only-canary')

    def test_force_tracked_scanner_is_rejected(self):
        path = self.root / 'google-one-scanner-macos/fixture.txt'
        path.parent.mkdir()
        path.write_text('unrelated project\n')
        self.track(str(path.relative_to(self.root)))
        self.assertNotEqual(self.run_check().returncode, 0)
        self.assertTrue(path.exists())

    def test_force_tracked_apk_is_rejected(self):
        (self.root / 'download.apk').write_bytes(b'not-a-real-apk')
        self.track('download.apk')
        self.assertNotEqual(self.run_check().returncode, 0)

    def test_force_tracked_backup_contents_are_rejected(self):
        path = self.root / 'device.mandroidebackup/payload.txt'
        path.parent.mkdir()
        path.write_text('local backup canary\n')
        self.track(str(path.relative_to(self.root)))
        self.assertNotEqual(self.run_check().returncode, 0)
        self.assertEqual(path.read_text(), 'local backup canary\n')

    def test_token_is_rejected_without_printing_its_value(self):
        token = 'ghp_' + 'a' * 36
        (self.root / 'accidental.txt').write_text(token)
        result = self.run_check()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('GitHub token', result.stdout)
        self.assertNotIn(token, result.stdout + result.stderr)

    def test_missing_document_link_is_rejected(self):
        (self.root / 'README.md').write_text('[missing](missing.md)\n')
        self.assertNotEqual(self.run_check().returncode, 0)

    def test_link_into_ignored_local_data_is_rejected(self):
        path = self.root / '.research/private.txt'
        path.parent.mkdir()
        path.write_text('canary\n')
        (self.root / 'README.md').write_text('[private](.research/private.txt)\n')
        self.assertNotEqual(self.run_check().returncode, 0)
        self.assertTrue(path.exists())


if __name__ == '__main__':
    unittest.main()
