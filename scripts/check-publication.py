#!/usr/bin/env python3
"""Check the Git publication scope without modifying the working tree or index."""
import argparse
from contextlib import contextmanager
import re
from pathlib import Path
import subprocess
import tempfile
from urllib.parse import unquote, urlsplit

REQUIRED = (
    'LICENSE', 'README.md', 'README.en.md', 'CONTRIBUTING.md', 'SECURITY.md',
    'CODE_OF_CONDUCT.md', 'CHANGELOG.md', 'RELEASING.md', 'THIRD_PARTY.md',
    'Package.swift', '.gitignore', '.gitattributes', '.github/workflows/macos.yml',
)
PRIVATE_ROOTS = {
    'google-one-scanner-macos', '.research', '.build', '.swiftpm', 'dist',
    '.venv', '.cache', 'sdk', 'avd', 'magisk', 'tools', 'logs',
}
PRIVATE_PARTS = {'node_modules', '__pycache__', '.venv', '.cache'}
PRIVATE_SUFFIXES = {
    '.apk', '.aab', '.qcow2', '.img', '.p12', '.pfx', '.jks', '.keystore',
    '.pem', '.key', '.pyc', '.mandroidebackup',
    '.gz', '.xz', '.tgz', '.tar', '.7z', '.dmg', '.pkg',
}
FIXTURE_ARCHIVES = {
    'Tests/MandroidCoreTests/Fixtures/runtime-streaming-zip64.zip',
    'Tests/MandroidCoreTests/Fixtures/runtime-traversal.zip',
    'Tests/MandroidCoreTests/Fixtures/compression-test.gz',
    'Tests/MandroidCoreTests/Fixtures/compression-test.xz',
}
TEXT_SUFFIXES = {'.md', '.txt', '.log', '.json', '.swift', '.py', '.sh', '.js', '.c', '.h', '.yml', '.yaml', '.xml', '.plist', '.cfg'}
PATTERNS = {
    'private key': re.compile(r'-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----'),
    'GitHub token': re.compile(r'(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{35,})'),
    'AWS access key': re.compile(r'AKIA[0-9A-Z]{16}'),
    'Google API key': re.compile(r'AIza[0-9A-Za-z_-]{35}'),
    'OpenAI project key': re.compile(r'sk-proj-[A-Za-z0-9_-]{40,}'),
    'unredacted local user path': re.compile(r'/Users/(?!USER/|EXAMPLE/|you/)[A-Za-z0-9._-]+/'),
}


def git(root, *args, git_dir=None):
    command = ['git', '-c', 'core.excludesFile=/dev/null']
    if git_dir is not None:
        command += ['--git-dir=' + str(git_dir), '--work-tree=' + str(root)]
    return subprocess.run(command + list(args), cwd=root, check=True, capture_output=True)


@contextmanager
def git_metadata(root):
    try:
        top = git(root, 'rev-parse', '--show-toplevel').stdout.decode().strip()
    except subprocess.CalledProcessError:
        top = ''
    if top and Path(top).resolve() == root:
        yield None
    else:
        # Apply Git's ignore rules even before the real repository is created.
        with tempfile.TemporaryDirectory(prefix='mandroide-publication-') as directory:
            temporary = Path(directory)
            subprocess.run(['git', 'init', '-q', str(temporary)], check=True, capture_output=True)
            yield temporary / '.git'


def publication_files(root):
    with git_metadata(root) as metadata:
        output = git(root, 'ls-files', '--cached', '--others', '--exclude-standard', '-z', git_dir=metadata).stdout
    return sorted(set(item.decode('utf-8') for item in output.split(b'\0') if item))


def check(root, names):
    errors = []
    selected = set(names)
    for required in REQUIRED:
        if required not in selected or not (root / required).is_file():
            errors.append(required + ': required publication file is missing or excluded')
    for name in names:
        relative = Path(name)
        path = root / relative
        if not path.exists() and not path.is_symlink():
            errors.append(name + ': tracked file is missing; stage its deletion or restore it')
            continue
        if (relative.parts[0] in PRIVATE_ROOTS or PRIVATE_PARTS.intersection(relative.parts)
                or (relative.suffix.lower() in PRIVATE_SUFFIXES and name not in FIXTURE_ARCHIVES)
                or (relative.suffix.lower() == '.zip' and name not in FIXTURE_ARCHIVES)
                or any(part.lower().endswith(('.app', '.mandroidebackup')) for part in relative.parts)
                or relative.name in {'.DS_Store', 'devices.json'}
                or (len(relative.parts) == 1 and relative.name.startswith('runtime-receipt') and relative.suffix == '.json')
                or (relative.name.startswith('.env') and relative.name not in {'.env.example', '.env.sample'})):
            errors.append(name + ': private, runtime, credential, or unrelated project payload')
            continue
        if path.is_symlink():
            target = path.resolve()
            if not target.is_relative_to(root) or str(target.relative_to(root)) not in selected:
                errors.append(name + ': symlink target is outside the publication scope')
            continue
        if not path.is_file():
            errors.append(name + ': unsupported publication entry')
            continue
        if path.stat().st_size > 100 * 1024 * 1024:
            errors.append(name + ': exceeds the 100 MiB regular Git file limit')
        if path.suffix not in TEXT_SUFFIXES and path.name not in {'LICENSE', '.gitignore', '.gitattributes'}:
            continue
        try:
            text = path.read_text(encoding='utf-8')
        except (UnicodeError, OSError):
            errors.append(name + ': expected UTF-8 text could not be read')
            continue
        for label, pattern in PATTERNS.items():
            match = pattern.search(text)
            if match:
                line = text.count('\n', 0, match.start()) + 1
                # Never print matched credentials or private paths.
                errors.append(f'{name}:{line}: {label}')
        if path.suffix == '.md':
            prose = re.sub(r'(?ms)^```.*?^```[^\n]*$', lambda m: '\n' * m.group().count('\n'), text)
            for match in re.finditer(r'!?\[[^\]]*\]\((?:<([^>]+)>|([^\s)]+))(?:\s+[^)]*)?\)', prose):
                link = match.group(1) or match.group(2)
                if urlsplit(link).scheme or link.startswith(('#', '/')):
                    continue
                target = (path.parent / unquote(link.split('#', 1)[0])).resolve()
                if (not target.exists() or not target.is_relative_to(root)
                        or (target.is_file() and str(target.relative_to(root)) not in selected)):
                    line = prose.count('\n', 0, match.start()) + 1
                    errors.append(f'{name}:{line}: local Markdown target is missing or excluded')
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parent.parent)
    args = parser.parse_args()
    root = args.root.resolve()
    try:
        names = publication_files(root)
        errors = check(root, names)
    except (OSError, subprocess.CalledProcessError, UnicodeError) as error:
        parser.exit(2, 'Publication scope could not be inspected (' + type(error).__name__ + ').\n')
    if errors:
        for error in errors:
            print(error)
        parser.exit(1, f'Publication check failed: {len(errors)} issue(s).\n')
    print(f'Publication check passed: {len(names)} files; excluded local data remains untouched.')


if __name__ == '__main__':
    main()
