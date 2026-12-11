# Releasing MandroidE

## Source scope

The repository contains MandroidE source, documentation, scripts, and project-owned test fixtures. The unrelated local `google-one-scanner-macos/` project stays on disk and outside Git/source archives. Runtimes, AVDs, accounts, device backups, APKs, caches, signing keys, and `.research/` are also excluded.

```bash
python3 scripts/check-publication.py
python3 scripts/check-english.py
python3 -m unittest discover -s Tests/Publication -p 'test_*.py' -v
python3 -m unittest discover -s Tests/FridaSmoke -p 'test_*.py' -v
bash scripts/test.sh --no-parallel
```

`check-publication.py` checks tracked files and untracked files that are not ignored. Without an existing repository, it uses temporary Git metadata to apply `.gitignore` without creating `.git` in the workspace. It detects excluded payloads, common credential patterns, unredacted user paths, large files, and missing local Markdown links. These checks cannot certify every binary or detect every secret.

When initializing a repository, stage only the intended scope and inspect the index before committing:

```bash
git init -b main
git add .gitignore .gitattributes .github LICENSE README.md README.en.md \
  CHANGELOG.md CONTRIBUTING.md CODE_OF_CONDUCT.md SECURITY.md RELEASING.md \
  THIRD_PARTY.md Package.swift Resources Sources Tests docs scripts
git diff --cached --stat
python3 scripts/check-publication.py
python3 scripts/check-english.py
```

`.gitignore` does not remove previously tracked files. If necessary, remove an excluded directory from the index only with `git rm -r --cached -- google-one-scanner-macos`, preserving its on-disk contents. Review history separately before making a repository public if sensitive data was ever committed. Never delete data folders as part of publication cleanup.

The public repository is [hieuvh/MandroidE](https://github.com/hieuvh/MandroidE). Maintainers should enable private vulnerability reporting, inspect Actions results, and configure branch protection as appropriate. Document actual repository and CI status without inventing successful runs.

## macOS CI

The [workflow](.github/workflows/macos.yml) runs on pushes, pull requests, and manual dispatch using `macos-15` and `macos-15-intel`. Official actions are pinned by commit SHA. The token has read-only contents access, and checkout credentials are not persisted.

CI checks publication scope, Python and Swift tests, release builds, ad-hoc signatures, and bundled resources/licenses. The ZIP artifact includes the app and a checksum and is retained for seven days. CI does not boot AVDs, download system images, or use Google accounts or Developer ID keys. Intel build/test results do not establish Android runtime compatibility on Intel.

Only a successful hosted run verifies GitHub execution. See [Actions](https://github.com/hieuvh/MandroidE/actions) for actual status and the [open-source preparation report](docs/open-source-readiness.md) for separate local checks.

## Build and package

Build to a separate path to avoid overwriting a running app:

```bash
MANDROIDE_BUILD_APP_PATH="$PWD/dist/MandroidE-release.app" bash scripts/build-app.sh
codesign --verify --strict dist/MandroidE-release.app
cmp LICENSE dist/MandroidE-release.app/Contents/Resources/LICENSE.txt
cmp Resources/ThirdPartyNotices.txt \
  dist/MandroidE-release.app/Contents/Resources/ThirdPartyNotices.txt
ditto -c -k --sequesterRsrc --keepParent \
  dist/MandroidE-release.app dist/MandroidE-macos.zip
shasum -a256 dist/MandroidE-macos.zip
```

Build-script bundles are ad-hoc signed for local development. Do not describe CI artifacts as Developer ID signed or notarized. For wider binary distribution, complete [Apple's Developer ID/notarization process](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), verify the packaged bundle, and state signing status in release notes. Manage signing credentials separately from the repository.

Include the MIT license, third-party notices, and scrcpy license with the app. Keep Google runtimes, Magisk/Play Store APKs, frida-server, and userdata out of the app ZIP. See [THIRD_PARTY.md](THIRD_PARTY.md).

## Version and verification

- Update `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`, together with the changelog and release notes.
- Verify changes using a disposable data root. Record API/flavor/ABI/revision and tool versions. Do not recreate user-deleted AVDs.
- Frida/ART changes require cold-boot, spawn, hook, and attach/detach journeys. Keep failed controls and check crashes across the Android guest.
- State unverified areas, including Intel runtime, physical input, UI end-to-end testing, and notarization. A build alone does not establish full CI or regression success.
- Create a tag and publish a release only after reviewing the commit, source archive, checksums, licenses, and actual CI results. Generate source archives with `git archive` after checking scope.
