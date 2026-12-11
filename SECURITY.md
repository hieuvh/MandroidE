# Security Policy

## Supported versions

Security work focuses on the latest 0.11.x release. Include the exact version when reporting an older build; maintainers may request reproduction on the latest version using a disposable data root. The project does not promise a support period or response SLA.

## Private reporting

Use **Security → Report a vulnerability** in the GitHub repository when available. Maintainers must enable [private vulnerability reporting](https://docs.github.com/en/code-security/security-advisories/working-with-repository-security-advisories/configuring-private-vulnerability-reporting-for-a-repository).

If that button is unavailable, open an issue requesting a private contact channel only. Keep exploits, tokens, accounts, sensitive information, and actionable vulnerability details out of public issues. The project does not designate an unverified security email address.

Include version/commit, platform, affected component, impact, and minimal reproduction steps using test data. Submit sanitized fixtures and logs only. Coordinate disclosure with maintainers.

## Security and data boundaries

- The app runs with the macOS user's privileges. Magisk and ADB root apply inside the selected AVD. Root and Frida allow extensive changes inside Android.
- frida-server listens on Android loopback and is accessed through the session's ADB forward. Local processes with ADB access remain part of the trust boundary.
- Disabling `FLAG_SECURE` is selected by default and applies only after root verification. Protected content may appear in screenshots/video. Disable this option to retain that protection.
- `.mandroidebackup` packages include account data and Android encryption keys. Packages are not automatically encrypted. Keep backups and userdata out of issues, PRs, and CI artifacts.
- Runtimes and tools come from upstream sources, with component-specific metadata, checksum, and ABI checks. Normal CI needs no Google account, AVD, or user data.

Test only devices and applications you are authorized to test. Issues in Android Emulator, Magisk, Frida, or scrcpy may need upstream reports. Also report integration issues to MandroidE when they increase the impact.
