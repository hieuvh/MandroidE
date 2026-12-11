# MandroidE Architecture

The SwiftPM targets remain `MandroidE`, `MandroidCore`, `CArchive`, and `MandroidEProbe`. Features are organized inside each target without additional external frameworks.

## App

`Sources/MandroidE/App/` contains the entry point, menus, workspace, and composition root. `AppModel` owns shared sessions for one running VM and coordinates operations and errors. Related methods live in `Features/*/AppModel+*.swift`.

Presentation state is separated into `@Observable` models:

| Model | Responsibility |
|---|---|
| `DeviceLibraryModel` | Profiles, selection, installed runtimes, and Magisk profiles |
| `ProvisioningModel` | Download/install plans, licenses, progress, and pending launches |
| `PlayerModel` | Display mode, detached window, game mapping, and pointer state |
| `ToolsModel` | Frida version and log visibility |
| `ArchivesModel` | Backup, clone, and restore progress |
| `WorkspaceNavigation` | Four workspace sections and the inspector |

`AppModel` retains forwarding properties so existing operations use a single source of state. Child models do not create emulator processes, ADB connections, or video streams. Sessions and I/O are still initialized centrally; this is not yet a fully mockable service architecture.

`AppOperation` identifies the operation kind, associated device, and current message. `isWorking` derives from the active operation rather than a separate busy flag.

## Display flow

```mermaid
flowchart LR
    Sidebar[Device Library] --> Workspace[Workspace]
    Workspace --> Tabs[Overview / Configuration / Controls / Tools]
    Tabs -->|Stopped or detached| Page[Section Page]
    Tabs -->|Running| Player[Player Retained in View Tree]
    Player --> Inspector[Configuration and Tools]
```

Switching sections while a VM runs opens the inspector and keeps `AndroidVideoView` in the player branch. Overview closes the inspector. After stopping, the selected section becomes a full page. Detach/dock uses the existing AppKit window mechanism.

Navigation and opening panels release held input. Escape, focus loss, geometry changes, and multitouch release remain handled by `AndroidVideoView` and `PointerCapture`.

## Core

| Directory in `Sources/MandroidCore` | Contents |
|---|---|
| `Devices` | Profiles, validation, hardware, storage, and configuration rules |
| `Runtime` | Metadata, downloads, installation, and commits |
| `Sessions` | Emulator lifecycle and display streaming |
| `Root` | Magisk, Frida, system writes, and capture policy |
| `Archives` | Backup, clone, and restore |
| `Input` | Game controls, FPS, and motion |
| `Infrastructure` | Processes, filesystem transactions, and decompression |

The original UI refactor moved existing Core files without changing their contents. The writable-system binding rule became the tested `DeviceProfile.settingWritableSystem` method. Later Core fixes are documented in the [regression report](regression-2026-12-10.md). The English edition changes presentation strings while retaining profile schemas, migration behavior, and user data.

## Testing

```bash
bash scripts/test.sh --no-parallel
bash scripts/build-app.sh
```

`MandroidCoreTests` exercises domain/services through controlled fixtures and processes. `MandroidEFeatureTests` checks navigation and creation drafts without initializing `AppModel` or accessing user runtimes. Core lifecycle tests need localhost sockets; a sandbox can block them even when compilation succeeds.

Probes and journeys in `Tests/DisplaySmoke`, `Tests/FridaSmoke`, `Tests/GamingSmoke`, and `Tests/FPSGameJourney` use real Android guests. Unit tests do not replace them.
