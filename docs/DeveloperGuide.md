# Crackinate Developer Guide

## Architecture Overview

Crackinate is a single-process macOS menu bar app written in Swift. It uses AppKit for the status item and SwiftUI for all views.

```
┌─────────────────────────────────────────────────────────────┐
│                      Crackinate.app                         │
│                                                             │
│  ┌─────────────┐  ┌──────────────┐  ┌───────────────────┐  │
│  │ AppDelegate  │  │ PopoverView   │  │   SettingsView    │  │
│  │ (NSStatusItem│  │ (SwiftUI)     │  │   (SwiftUI)       │  │
│  │  + NSPopover)│  │               │  │                   │  │
│  └──────┬───────┘  └──────┬───────┘  └────────┬──────────┘  │
│         │                 │                    │             │
│         │          ┌──────▼────────────────────▼──────┐      │
│         │          │       PersistenceManager          │      │
│         │          │       (UserDefaults)              │      │
│         │          └──────────────────────────────────┘      │
│         │                                                    │
│  ┌──────▼──────────────────────────────────────────────┐     │
│  │                 KeepAwakeManager                     │     │
│  │  ┌──────────────────┐  ┌────────────────────────┐   │     │
│  │  │ Screen Sleep     │  │ Lid-Close Prevention    │   │     │
│  │  │ NSProcessInfo    │  │ pmset via Process        │   │     │
│  │  │ beginActivity()  │  │ + sudoers file           │   │     │
│  │  └──────────────────┘  └────────────────────────┘   │     │
│  └─────────────────────────────────────────────────────┘     │
│                                                             │
│  ┌───────────────┐ ┌──────────────┐ ┌───────────────────┐  │
│  │ TimerManager   │ │ThermalMonitor│ │  PowerMonitor     │  │
│  │ (countdown +  │ │(NSProcessInfo│ │  (IOPSCopyPower)  │  │
│  │  expiry)      │ │ thermalState)│ │                   │  │
│  └───────────────┘ └──────────────┘ └───────────────────┘  │
│                                                             │
│  ┌───────────────┐ ┌──────────────┐ ┌───────────────────┐  │
│  │ LidDetector    │ │DisplayDimmer │ │ NotificationMgr   │  │
│  │ (IOKit poll)  │ │(CoreDisplay) │ │ (UNNotification)  │  │
│  └───────────────┘ └──────────────┘ └───────────────────┘  │
│                                                             │
│  ┌───────────────┐ ┌──────────────┐                        │
│  │ SudoersInstaller││LaunchAgentMgr│                       │
│  │ (/etc/sudoers) │ │(launchd)     │                       │
│  └───────────────┘ └──────────────┘                        │
└─────────────────────────────────────────────────────────────┘
```

## Project Structure

```
Crackinate/
├── Package.swift                  # SwiftPM build config
├── Makefile                       # Build shortcuts
├── README.md
├── docs/
│   ├── UserGuide.md
│   ├── DeveloperGuide.md
│   ├── features.md                # Feature spec and status
│   └── archive/                   # Original planning notes
├── scripts/                       # install.sh, uninstall.sh, common.sh
├── CLI/                           # `crackinate` command
├── CLITests/
├── Crackinate/
│   ├── CrackinateApp.swift        # @main entry, Settings scene
│   ├── AppDelegate.swift          # NSStatusItem, lifecycle, single-instance
│   ├── Constants.swift            # SettingsKeys enum, app constants
│   ├── PersistenceManager.swift   # UserDefaults typed wrapper
│   ├── IconProvider.swift         # Menu bar icon states (6 variants)
│   ├── Info.plist                 # LSUIElement, bundle config
│   ├── Managers/
│   │   ├── KeepAwakeManager.swift     # Core: state, failures, crash recovery
│   │   ├── PmsetController.swift      # Runs pmset; SleepControlling protocol
│   │   ├── InstanceLock.swift         # One running copy, via flock
│   │   ├── TimerManager.swift         # One timer per mode
│   │   ├── ThermalMonitor.swift       # Thermal safety observer
│   │   ├── PowerMonitor.swift         # AC/battery via IOKit
│   │   ├── LidDetector.swift          # IORegistry lid polling
│   │   ├── SudoersInstaller.swift     # /etc/sudoers.d/ management
│   │   ├── LaunchAgentManager.swift   # Launch at login + crash restart
│   │   ├── NotificationManager.swift  # UNUserNotificationCenter
│   │   └── DisplayDimmer.swift        # CoreDisplay brightness (experimental)
│   ├── Views/
│   │   ├── PopoverView.swift          # Main popover with toggles + timer
│   │   └── SettingsView.swift         # 5-tab preferences
│   └── Components/
│       ├── ToggleRow.swift            # Icon + label + switch row
│       ├── TimerPicker.swift          # Duration picker (Forever/5m/15m/...)
│       └── CountdownDisplay.swift     # Live countdown with stop button
└── CrackinateTests/
    ├── Fakes.swift                    # Fake pmset, worker and settings
    ├── InstanceLockTests.swift
    ├── KeepAwakeManagerTests.swift
    ├── LaunchAgentManagerTests.swift
    ├── PersistenceManagerTests.swift
    ├── PmsetControllerTests.swift
    ├── SudoersInstallerTests.swift
    └── TimerManagerTests.swift
```

## Key Design Decisions

### Why AppKit NSStatusItem + SwiftUI Views?

`NSStatusItem` gives full control over the menu bar button (left-click, right-click, variable length). SwiftUI's `MenuBarExtra` is simpler but can't do dynamic icons or right-click menus easily.

### Why sudoers instead of SMAppService Daemon?

A privileged helper daemon (SMAppService) requires XPC protocol code, code signing setup, and user approval in System Settings. The sudoers file approach is 10% of the code and provides identical functionality for pmset. Since this app isn't for the Mac App Store (Apple rejects lid-close prevention), the privileged helper adds no value.

### Why does lid state follow pmset, not the toggle?

`disablesleep` is system-wide and outlives the app. Showing "off" while it's still on could cook a Mac
in a bag, so `KeepAwakeManager` changes its state only after `pmset` confirms. If turning it off fails,
the mode stays on, the user is notified, and it retries every 30 seconds. `lidDeadline` and
`lidCleanupPending` are saved so the next launch can finish the job after a crash or failed quit.

### Why only a LaunchAgent for launch at login?

Earlier versions also registered an SMAppService login item. Both started the app at login, and when
launchd's copy lost the race it exited, so nothing restarted the other after a crash. Old login items
are removed at launch. The LaunchAgent isn't loaded when the setting is turned on, because that would
start a second copy; it takes effect at the next login.

### Why one settings window in AppKit?

macOS 14 removed the way to open a SwiftUI `Settings` scene from AppKit, which the right-click menu
needs. `AppDelegate.showSettings()` is the single entry point.

### Why no Combine in Managers?

Service-layer code uses plain closures and NotificationCenter. SwiftUI views use `onReceive` and `onChange`. This keeps the managers simple and testable.

## Building

### Prerequisites

- macOS 14 (Sonoma) or later
- Xcode 15+ (for tests; the command-line Swift compiler works for builds)
- Apple Silicon or Intel Mac

### Build Commands

```bash
# Debug build (fast, no optimization)
make build

# Release .app bundle
make app

# Open the built app
open .build/release/Crackinate.app

# Build and install or upgrade
./scripts/install.sh

# Clean build artifacts
make clean
```

### Running Tests

Tests require Xcode's developer tools:

```bash
# If xcode-select points to Command Line Tools, switch to Xcode:
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer

# Run all tests
swift test

# Tests never touch the real pmset setting, sudoers file, LaunchAgent or preferences.
# Keep it that way: use ManagerTestCase and pass fakes in.

# Run specific test suite
swift test --filter PmsetControllerTests
```

## Threading Model

| Thread | What runs there |
|--------|----------------|
| **Main** | All UI and all manager state |
| **Main run loop** | Expiry timers, lid and power polling |
| **`com.crackinate.pmset` queue** | Changes to pmset, one at a time. Only quitting waits for it. |
| **Notification callbacks** | Delivered on main thread |

## State Management

### UserDefaults Keys

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `screenAwakeEnabled` | Bool | false | Screen sleep toggle state |
| `lidSleepDisabled` | Bool | false | Lid-close toggle state |
| `timerDuration` | Int | 0 | Seconds; 0 = forever |
| `lidDeadline` | Date | nil | When the lid-close session ends |
| `lidCleanupPending` | Bool | false | Lid-close prevention still needs turning off |
| `launchAtLogin` | Bool | false | Launch at login |
| `dimDisplayWhenLidClosed` | Bool | false | Dim display on lid close |
| `autoDisableOnThermal` | Bool | true | Safety: auto-disable on critical |
| `warnOnBatteryLidClosed` | Bool | true | Safety: battery warning |
| `firstLaunchDate` | Date | nil | When app was first opened |

### Notification Names

| Notification | Object | When |
|-------------|--------|------|
| `CrackinateScreenAwakeDidChange` | Bool (NSNumber) | Screen awake toggled |
| `CrackinateLidClosePreventionDidChange` | Bool (NSNumber) | Lid-close toggled |
| `CrackinatePowerSourceDidChange` | Bool (NSNumber) | AC/battery changed |
| `CrackinateLidStateDidChange` | Bool (NSNumber) | Lid opened/closed |
| `CrackinateThermalWarningDidChange` | nil | Thermal state changed |
| `CrackinateOpenSettingsRequested` | nil | Popover asks for Settings |

## Adding Features

### Adding a New Manager

1. Create `Crackinate/Managers/NewManager.swift`
2. Use singleton pattern: `static let shared = NewManager()`
3. Post state changes via NotificationCenter
4. Start from `AppDelegate.applicationDidFinishLaunching`
5. Clean up in `applicationWillTerminate`

### Adding a New Setting

1. Add key to `SettingsKeys` enum in `Constants.swift`
2. Add property to `PersistenceManager` with get/set
3. Add default value in `registerDefaults()`
4. Add UI in `SettingsView.swift`
5. Read from `@AppStorage` in SwiftUI or `PersistenceManager` elsewhere

### Adding a New Popover Component

1. Create view in `Crackinate/Components/`
2. Add to `PopoverView.swift` body
3. If component needs state, add `@State` or `@AppStorage`

## Distribution

Personal use only. Apple rejects App Store apps that prevent lid-close sleep, and there are no
published releases. `make app` signs ad hoc, which is enough for the Mac that built it. To sign with
a Developer ID, run `make app SIGN_ID="Developer ID Application: …"`.

## CLI Protocol

The CLI and app talk through distributed notifications named `com.crackinate.*`. After each command,
the CLI polls `status` until the reply (`screen`, `lid`, `timer`, `lidError`) matches what it asked
for, or fails after 5 seconds. Install the app and CLI together, since older apps don't send those fields.

## Reference Implementations

| Project | URL | What it does |
|---------|-----|-------------|
| SleepOff | github.com/sabraman/sleepoff | pmset toggle, lid dimming, sudoers install |
| muxbar | github.com/1989v/muxbar | Keep Awake + closed-lid, SwiftUI, caffeinate + pmset |
| Amphetamine | App Store | Screen sleep prevention (no lid-close) |
| Caffeine | Older open-source | IOPMAssertion-based screen sleep |
