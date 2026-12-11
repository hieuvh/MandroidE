# Design System, Structure, and Open-Source Review

Review date: **2026-12-10**. Scope: the MandroidE workspace, Swift source, and running app interface.

> This is the historical pre-refactor assessment. UI/structure improvements have since shipped; see [current architecture](architecture.md), [design system](design-system.md), and [validation](design-refactor-validation.md). File paths and line counts below describe the original review, rather than the current tree. Open-source preparation later selected MIT; the earlier license discussion is retained as a recommendation from that review.

## Assessment

The project already had useful native foundations: SwiftUI/AppKit, a separate Core target, checksums, recoverable filesystem transactions, and real Android test documentation. The interface had grown feature by feature, with mostly local design conventions. Public release needed a project license, contribution process, and automated checks.

Recommended direction: **a compact native Android management app, with Android as the primary content and advanced tools shown in context**. Retain mint identity, SF Symbols, and system controls.

| Area | Original observation | Priority |
|---|---|---|
| Native foundation | Split view, menus, shortcuts, detached display | Preserve |
| Information hierarchy | Long management page; advanced configuration appeared early | P1 |
| Design system | Repeated colors/cards; no shared tokens/components | P1 |
| Code organization | Separate Core; two app files held many responsibilities | P1 |
| Accessibility/language | Toolbar labels existed; forced dark mode, small text, mixed English/Vietnamese | P1 |
| Open source | Third-party notices existed; project license, CI, community docs missing | P0/P1 |

P0 means before publication, P1 public-preview foundations, and P2 later refinement. This qualitative assessment is not HIG certification or a usability study.

## Evidence and limits

- Directly observed management and creation views; opened/cancelled the sheet without creating or starting a device.
- Read package/build/test setup, principal views, AppModel, domain, sessions, hardware, notices, and README.
- Original `Sources/MandroidE`: **11 files / 2,224 lines**; Core: **23 files / 3,817 lines**. MainView had 586 lines and AppModel 578: roughly **52% of UI-target code**. Size suggests boundary review; it does not itself establish defects.
- Found **116 `@Test` declarations in 12 Core test files**, without rerunning them in this assessment. No previews, UI test target, string catalog, or `.github` CI were present then.
- Core did not import SwiftUI, but sessions still depended on real processes/network/filesystems.
- The workspace had no Git metadata at that time, so remote/history/tracking could not be assessed.
- `RTK.md` was absent from the searched project/parent/nearby scope. The review used available source and chat instructions.
- Contrast, full VoiceOver, every window size, and live player streaming were not audited. Player observations came from source. This was not a full security/license audit.

## Design and experience

### P1: organize by task

Original `MainView.swift:31` put devices, archives, hardware, game controls, root, and Frida on one scrolling page; line 71 repeated many groups in an Android Tools sheet while running. The observed accessibility tree had 142 entries, including many coordinate pairs. This increased initial reading and moved configuration between states.

Keep a device sidebar and four stable sections:

| Section | Default content |
|---|---|
| Overview | Name/status, Android, hardware summary, Start/Show Display |
| Configuration | Hardware/display, advanced disclosures |
| Controls | Game presets and visual editor, numeric coordinates in advanced settings |
| Tools | ADB/root/Frida, backup/clone, dedicated log area |

While running, retain the central player with a short-task inspector. A narrow window may use a sheet. Detached-display Overview should remain useful with Show Android Window. Avoid navigation levels for every small group. The direction follows [macOS HIG](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos) guidance on density, modality, and flexible windows.

### P1: presets first in creation

Original line 519 immediately exposed API, image, name, RAM, CPU, dimensions, DPI, storage, and root. Defaults did not match Full HD, so the sheet opened as Custom (line 526 and `DeviceHardware.swift:35`).

Use a concise sheet with name, Android, image, and a matching preset; expand custom RAM/CPU/DPI as needed. Add a wizard only if testing demonstrates overload. Show Prepare → Download → Verify → Install → Start progress with sizes and available cancel/resume actions. Retain explicit SDK-license review. Use persistent field labels, including name and Frida version. Keep Play Store availability/free-space requirements visible; move lengthy ABI/API explanations to help/docs.

### P1: shared tokens and components

Mint was duplicated in MainView and EmbeddedPlayerView; card/background/border treatments and sheet padding were local.

| Element | Recommendation |
|---|---|
| Color | Semantic accent/surface/separator/text/success/warning/error |
| Spacing | 4/8/12/16/24/32 pt for custom layout; native control padding |
| Typography | System title/heading/body/caption; mono for logs/commands/IDs |
| Shape | One light section container; fewer nested cards |
| State | Shared badges, notices, progress, empty/error presentation |
| Controls | Native primary/secondary/destructive actions and labeled validation |
| Catalog | Normal, disabled, busy, error, and appearance previews |

Extract shared meaning rather than wrapping every Text/Button. Keep the initial design system inside the app target rather than publishing a separate package prematurely.

### P1: appearance and accessibility

Forced `.preferredColorScheme(.dark)` appeared in root/sheets/detached display. Original text reached 9 pt, with 11 pt logs/licenses. Preserve the existing player help/accessibility hints.

Follow system appearance on management surfaces; the Android canvas can stay black. Use semantic foreground/background colors and suitable accent variants. Review essential small text without assuming every caption fails. Test light/dark, Increase Contrast, Reduce Transparency, keyboard, and VoiceOver. Device rows should read name/status, excluding decorative icon descriptions. Associate numeric fields with labels.

Target 4.5:1 for normal text and measure composited colors. References: [Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode), [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility).

### P1: separate configuration from verification

The original creation sheet defaulted automaticRoot to true, and new/migrated profiles defaulted disableSecureFlag to true. Impact explanations were deep in configuration.

The review proposed stock Android defaults for a broader audience, with explicit root/protected-content choices or a documented testing preset. It did **not** propose changing existing profiles silently. Badges should distinguish configured Magisk, verified root, and unverified state. Agent confirmation remains necessary for hook-success states. This was a clarity recommendation, not a finding of false root reporting. The implemented refactor retained prior defaults.

### P2: consistent language and recoverable state

The original interface mixed English/Vietnamese, and Core also held Vietnamese messages. The review suggested en/vi catalogs and linked READMEs, preserving standard technical terms. Typed domain errors would eventually allow UI translation. Stable accessible notices and contextual Retry/View Log actions would improve recovery.

The later 0.11.0 scope is a complete **English edition**, rather than a bilingual language switch. Historical evidence and Unicode payloads remain verbatim.

## Architecture

The original targets already separated App/Core/Probe/CArchive. App composition used `@State AppModel` and `@Bindable` views. AppModel combined device/runtime/root/Frida/archive/player coordination with sheets, clipboard, panels, and windows; concrete services were created in its initializer. Only data paths were injected. Some domain rules, such as writable-system enablement, lived in view bindings.

### P1: feature boundaries

Keep AppModel as a composition root and progressively extract library/provisioning/player/tools state. Reuse services and avoid unnecessary protocols/coordinators. Move profile rules into tested model/domain methods shared by UI/probes. Inject only boundaries that require fakes, such as sessions, provisioning, archives, and panels. Represent active operations by kind/device/progress/cancellation/reason instead of unrelated busy flags. Retain one running VM.

Suggested structure, preserving SwiftPM targets:

```text
Sources/
  MandroidE/
    App/                  # Entry point, composition, commands
    DesignSystem/         # Tokens, components, catalog
    Features/
      DeviceLibrary/      # Sidebar, overview, configuration, creation
      Provisioning/       # Setup, licenses, progress
      Player/             # Embedded and detached display
      Controls/           # Mapping, FPS, visual editor
      Tools/              # ADB, root, Frida
      Archives/           # Backup, clone, restore
    Platform/             # AppKit bridges
    Resources/
  MandroidCore/
    Devices/
    Runtime/
    Sessions/
    Root/
    Archives/
    Infrastructure/
  CArchive/
  MandroidEProbe/
Tests/
  MandroidCoreTests/
  FridaSmoke/
  DisplaySmoke/
  GamingSmoke/
```

A TCA migration, micro-packages, or render/input rewrite was not recommended: lifecycle risk outweighed the benefit.

### P1: focused previews/tests

Start with fake-data previews for rows, badges, progress, and forms. Cover missing runtime, booting, disconnected video with live VM, ungranted root, and retryable errors. Keep Core tests and add meaningful moved-rule/state-transition tests, not padding assertions. Minimal UI journeys should cover creation, validation, busy state, and recovery. Mark real-Android smoke separately from default unit CI.

## Open-source readiness recommendations

### P0: licensing and scope

The original workspace lacked a project LICENSE; third-party notices did not license project code. [GitHub licensing guidance](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository) explains the need for explicit reuse/modification/distribution terms.

The review suggested considering [Apache-2.0](https://choosealicense.com/licenses/apache-2.0/) for broad permissive reuse and patent terms, or copyleft if derivative-source obligations were desired. It did not apply a license. Later preparation selected MIT for project-owned content. Referenced/adapted code and binary versions still require provenance/license review; separate downloading alone does not resolve copied-code obligations.

The local scanner has its own README/runtime/tests and is not a MandroidE package target. Exclude it from the initial public scope or publish independently; do not delete its current data.

### P0: publication files

Identify the intended Git checkout and inspect the exact commit set/history. Exclude runtimes, AVD/userdata/accounts, identifying logs, private screenshots, and signing keys, including research `test-key.p12` files. Research artifacts existed locally; the assessment did not establish that they were tracked or exposed.

### P1: reproducible contribution

Provide a concise README with requirements/build/test/limits/license; CONTRIBUTING with toolchain and code map; SECURITY with a real private channel; community rules; environment/reproduction templates; macOS build/test CI separate from emulator journeys; release tags/changelog/checksums/signing status; and an honest support matrix. Move lengthy per-version history out of the original 257-line README without deleting evidence.

References: [GitHub contribution guidelines](https://docs.github.com/en/communities/setting-up-your-project-for-healthy-contributions/setting-guidelines-for-repository-contributors), [starting an open-source project](https://opensource.guide/starting-a-project/).

### P1/P2: source versus binary releases

The build script signs ad-hoc. Source previews can be public before a general-user binary workflow is ready. Wider app distribution should use [Developer ID/notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Notarization is not a prerequisite for open-source licensing.

## Proposed delivery and acceptance

| Stage | Work | Completion evidence |
|---|---|---|
| Publication | Scope, provenance/license, filtered files, docs, CI | Clean checkout builds/tests; reviewed content |
| UI foundations | Tokens/components, appearance, labels/language | Catalog states and appearance/keyboard/contrast checks |
| Tasks/architecture | Concise overview, matching creation presets, stable sections, feature state | Main actions easy to find; domain rules tested |
| Public preview | Sanitized media, support matrix, release notes/binary workflow | Accurate verification scope and reporting/contribution channels |

Acceptance criteria: name/status/main action visible at 920 × 650; a valid default preset without mandatory numeric edits; one primary action per section; deletion confirmation; stable configuration location with understandable locks; distinct VM/video/root states and reconnect; measured appearance/contrast with persistent labels; Escape/focus-loss input release; no input-pipeline regressions.

The initial review used Axiom Design as its review framework with macOS-specific guidance. Its accompanying interactive illustration demonstrated four-section navigation, a short creation sheet, and simulated running/stopped states. Tab changes, sheet open/cancel, and state toggles produced no observed console errors. It was not connected to an emulator or implemented in SwiftUI; full light/responsive/accessibility testing of that illustration was not completed.
