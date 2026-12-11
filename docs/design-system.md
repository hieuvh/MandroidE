# MandroidE Design System

The interface is a native management workspace with four stable sections and the Android display as its main content. It uses SwiftUI, AppKit, and SF Symbols without external UI dependencies.

## Tokens

`Sources/MandroidE/DesignSystem/Theme.swift` defines colors and spacing.

- Backgrounds and separators use semantic AppKit colors that adapt to appearance and macOS accessibility settings.
- Mint has light/dark variants. Pair `onAccent` with accent backgrounds for primary buttons; avoid bright mint text on white.
- Layout spacing: 4, 8, 12, 16, 24, and 32 pt. Native controls retain system layout conventions.
- Typography uses system text styles. Monospaced text is reserved for logs, commands, and technical identifiers.
- The Android canvas stays dark. Management surfaces follow the system appearance.

## Components

| Component | Purpose |
|---|---|
| `StatusBadge` | Short status with text and a symbol |
| `InlineNotice` | Contextual guidance or operation results |
| `OperationProgressView` | Determinate/indeterminate progress and Cancel |
| `SectionHeading` | Group heading with an optional description |
| `ShortcutCard` | Navigation to a workspace section |
| `SheetHeader` | Sheet title and description |
| `PrimaryActionStyle` | Primary action with accent/onAccent colors |
| `.sectionSurface()` | Shared group background and border |

`ComponentCatalog.swift` previews light/dark, disabled, busy, error, and empty states. It creates no sessions and uses no device data. Add abstractions for repeated semantics or behavior, rather than wrapping every `Text` or `Button`.

## Layout rules

The sidebar selects a device. **Overview**, **Configuration**, **Controls**, and **Tools** use `⌘1…⌘4`. While a VM runs, configuration/tools open in an inspector while the player stays active. Device deletion remains in the management menu with explicit confirmation.

Creation presets must match actual hardware values. Detailed hardware settings use a disclosure group. Automatic root and immediate launch remain explicit. Root/capture defaults were preserved during the refactor, and protected-content capture explains its effects.

Device names, numeric fields, and the Frida version have accessibility labels. Decorative device icons do not contribute to sidebar row names. Status must include text or a symbol rather than relying on color alone.

## UI review

Check the minimum 920 × 650 window, light/dark appearances, keyboard navigation, and a narrow inspector. Keep `AndroidVideoView` mounted when switching sections. Verify focus loss and input release whenever the player's position or geometry changes. Measure contrast against the actual composited background; semantic colors alone do not prove compliance.

Version 0.11.0 uses English for maintained interface text, accessibility labels, Core messages, and documentation. Existing user names and historical raw evidence retain their original text. System-provided dialogs and upstream Android interfaces follow their own language settings.
