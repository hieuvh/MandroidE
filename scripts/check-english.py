#!/usr/bin/env python3
"""Prevent Vietnamese copy from returning to maintained English publication surfaces.

This is a focused regression check, not a general language detector. Historical
raw evidence and intentional Unicode input fixtures remain in their original form.
"""
import argparse
import importlib.util
from pathlib import Path
import re

SCRIPT_DIR = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('publication', SCRIPT_DIR / 'check-publication.py')
publication = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publication)

# Escapes keep the check's own source readable without matching itself.
VIETNAMESE = re.compile(
    r'[\u00c0-\u00c3\u00c8-\u00ca\u00cc-\u00cd\u00d2-\u00d5\u00d9-\u00da\u00dd'
    r'\u00e0-\u00e3\u00e8-\u00ea\u00ec-\u00ed\u00f2-\u00f5\u00f9-\u00fa\u00fd'
    r'\u0102-\u0103\u0110-\u0111\u0128-\u0129\u0168-\u0169\u01a0-\u01a1\u01af-\u01b0\u1ea0-\u1ef9]'
)
# Exact payloads exercise UTF-8/profile preservation; they are not interface copy.
UNICODE_FIXTURES = {
    'Tests/MandroidCoreTests/CoreTests.swift': {
        'let first = DeviceProfile(name: "M\xe1y ki\u1ec3m th\u1eed", memoryMB: 4096, cpuCount: 4, rootEnabled: true, imageFlavor: .aosp)',
    },
    'Tests/MandroidCoreTests/ManagementTests.swift': {
        'let expected = Data(String(repeating: "Xin ch\xe0o Android!\\n", count: 100).utf8)',
    },
    'Tests/MandroidCoreTests/DisplayTests.swift': {
        'let text = "Xin ch\xe0o Android \U0001f1fb\U0001f1f3"',
        'let large = DisplayProtocol.clipboard(String(repeating: "\u1ebf", count: 100_000), paste: false)',
        'let injected = DisplayProtocol.text(String(repeating: "\u1ebf", count: 150))',
    },
    'Sources/MandroidEProbe/RegressionJourney.swift': {
        'let paste = "Xin ch\xe0o Android \xb7 regression \\(token) \U0001f9ea"',
        'let copy = "Sao ch\xe9p t\u1eeb Android \xb7 \\(token)"',
    },
}
TEXT_EXTENSIONS = {'.md', '.swift', '.py', '.sh', '.js', '.yml', '.yaml', '.plist', '.txt'}


def check(root):
    errors = []
    count = 0
    for name in publication.publication_files(root):
        path = Path(name)
        # Evidence is immutable: do not rewrite past observations or payloads.
        if (any(part.endswith('-evidence') or part == 'regression-evidence' for part in path.parts)
                or name.startswith('Tests/FridaSmoke/results/')):
            continue
        if path.suffix not in TEXT_EXTENSIONS or not (root / path).is_file():
            continue
        count += 1
        for number, line in enumerate((root / path).read_text(encoding='utf-8').splitlines(), 1):
            if line.strip() in UNICODE_FIXTURES.get(name, ()):
                continue
            if VIETNAMESE.search(line) or any(copy in line for copy in ('Cao' + ' (px)', 'Root qua' + ' ADB', 'Trang Android' + ' SDK')):
                errors.append(f'{name}:{number}: maintained copy must be English')
    return errors, count


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=SCRIPT_DIR.parent)
    args = parser.parse_args()
    errors, count = check(args.root.resolve())
    for error in errors:
        print(error)
    if errors:
        parser.exit(1, f'English copy check failed: {len(errors)} issue(s).\n')
    print(f'English copy check passed: {count} maintained files; raw evidence and Unicode fixtures preserved.')


if __name__ == '__main__':
    main()
