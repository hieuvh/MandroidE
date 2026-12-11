"""Guard the English edition while retaining original Unicode/evidence payloads."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / 'scripts/check-english.py'


class EnglishPublicationTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='mandroide-english-test-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        subprocess.run(['git', 'init', '-q', str(self.root)], check=True)

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding='utf-8')

    def run_check(self):
        return subprocess.run([sys.executable, str(SCRIPT), '--root', str(self.root)], capture_output=True, text=True)

    def test_ui_and_documentation_regressions_fail(self):
        self.write('Sources/MandroidE/Example.swift', 'Text("\u0110\u00e3 t\u1eaft")\n')
        self.write('docs/example.md', '# H\u01b0\u1edbng d\u1eabn\n')
        result = self.run_check()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Example.swift:1:', result.stdout)
        self.assertIn('docs/example.md:1:', result.stdout)

    def test_unicode_fixtures_and_raw_history_remain_allowed(self):
        source = REPO / 'Tests/MandroidCoreTests/DisplayTests.swift'
        self.write('Tests/MandroidCoreTests/DisplayTests.swift', source.read_text())
        self.write('docs/regression-evidence/history.log', '\u0110\u00e3 t\u1eaft\n')
        result = self.run_check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        # An added interface string in a fixture file must still fail.
        with (self.root / 'Tests/MandroidCoreTests/DisplayTests.swift').open('a') as handle:
            handle.write('let copy = "\u0110\u00e3 t\u1eaft"\n')
        self.assertNotEqual(self.run_check().returncode, 0)

    def test_known_ascii_vietnamese_labels_fail(self):
        self.write('Sources/MandroidE/Example.swift', 'Text("Cao' + ' (px)")\n')
        self.assertNotEqual(self.run_check().returncode, 0)


if __name__ == '__main__':
    unittest.main()
