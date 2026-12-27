# Crackinate

**macOS menu bar app for preventing screen sleep and lid-close sleep.**

Crackinate keeps your Mac awake when you need it — with configurable timers, persistent settings, and thermal safety guardrails.

> ⚠️ **Not for Mac App Store distribution.** Apple rejects apps that prevent lid-close sleep. This is a personal/internal tool.

## Features

- 🔒 **Screen Sleep Prevention** — Prevent display and system idle-sleep via `NSProcessInfo.beginActivity`
- 🚫 **Lid-Close Sleep Prevention** — Keep the system running with the lid closed (requires one-time sudo setup)
- ⏱ **Timed Keep-Awake** — 5min / 15min / 30min / 1hr / 2hr presets with countdown display
- 🌡 **Thermal Safety** — Auto-disables all keep-awake on critical system temperature
- 🔋 **Battery Warnings** — Confirms before enabling lid-close prevention on battery
- 🖥 **Display Dimming** — Dims built-in display when lid closes while keep-awake is active
- 🚀 **Launch at Login + Auto-Revive** — A LaunchAgent starts the app at login and restarts it after a crash
- ⌨️ **CLI Companion** — Control keep-awake from the terminal (`crackinate activate`, `crackinate status`, etc.)
- 🔒 **Single Instance** — Prevents duplicate menu bar icons
- 💾 **Persistent Settings** — All preferences survive reboots via UserDefaults

## Requirements

- macOS 14 (Sonoma) or later
- Apple Silicon or Intel (`make` builds for the Mac you run it on; only Apple Silicon has been tested)

## Installation

### Build from Source

```bash
git clone https://github.com/vindennl48/Crackinate.git
cd Crackinate
make app
open .build/release/Crackinate.app
```

### One-Command Install (Recommended)

```bash
./scripts/install.sh
```

This builds the app, replaces any previous version in `/Applications`, and installs the CLI to `/usr/local/bin/crackinate`. Your settings and the one-time lid-close setup are kept. If the build fails, the installed version isn't touched.

### Uninstall

```bash
./scripts/uninstall.sh
```

Turns normal sleep back on, then removes the app, CLI, sudoers file, LaunchAgent, and settings. Use this rather than deleting the app by hand.

### Build with Xcode

```bash
open -a Xcode Package.swift
```

### CLI Companion

The CLI installs automatically with `./scripts/install.sh`, or manually:

```bash
make install-cli   # installs to /usr/local/bin/crackinate
```

```bash
crackinate activate           # Turn ON screen + lid
crackinate deactivate         # Turn OFF everything
crackinate screen on|off      # Toggle screen awake
crackinate lid on|off         # Toggle lid-close prevention
crackinate timer 30m          # Activate with 30-minute auto-off
crackinate status             # Show current state
```

Each command waits for the app to confirm the change, prints the new state, and exits non-zero if it didn't happen. `timer forever` removes the time limit.

## Usage

### Menu Bar

Crackinate lives in your menu bar. Click the icon to open the popover:

```
┌─────────────────────────────┐
│  ⚡  Crackinate              │
│                             │
│  Keep Screen Awake    [ON]  │
│  Prevent Lid Sleep    [ON]  │
│                             │
│  Timer: [Forever  ▾]        │
│  ⏳ 14:32 remaining  [Stop] │
│                             │
│  ─────────────────────────  │
│  ⚙️  Preferences...          │
│  ❌  Quit Crackinate         │
└─────────────────────────────┘
```

### Modes

| Screen Awake | Lid-Close | Effect |
|-------------|-----------|--------|
| OFF | OFF | Normal macOS behavior |
| ON | OFF | Screen stays on, lid-close still sleeps |
| OFF | ON | Screen can sleep, lid-close ignored |
| ON | ON | Full keep-awake: screen on + lid-close ignored |

### Lid-Close Sleep Prevention Setup

The first time you toggle "Prevent Lid Sleep," Crackinate will ask for admin privileges to install a passwordless sudoers file. This is a one-time setup. After that, toggling lid-close prevention works without any password prompt.

### Timer

Select a duration from the picker to automatically disable keep-awake after that time:
- **Forever** — Stays active until manually turned off
- **5 min / 15 min / 30 min / 1 hr / 2 hr** — Auto-disables on expiry

Each mode has its own timer; the countdown shows whichever ends next. While a countdown is running, click Stop to choose a different duration, or use `crackinate timer`. When the timer expires or you click Stop, the picker resets to your default from Settings.

A countdown timer appears in the popover when a timed session is active.

## Settings

Open Settings from the popover, or right-click the menu bar icon:

- **General** — Launch at Login toggle
- **Keep Awake** — Default timer duration
- **Display** — Dim built-in display when lid closed (experimental)
- **Safety** — Auto-disable on critical temperature / Battery warnings
- **About** — Version info

## Safety

### Thermal Protection

If your Mac reaches critical temperature, Crackinate **automatically disables all keep-awake modes** to prevent hardware damage. A notification is shown at serious level, and keep-awake is force-disabled at critical.

### Battery Protection

Enabling lid-close prevention on battery power shows a confirmation dialog (can be disabled in Settings).

### Single Instance

Only one copy can run at a time, wherever it was started from. The running copy holds a file lock; any other copy exits straight away.

### Safe Quit

Quitting Crackinate releases all assertions and resets `pmset disablesleep` to 0. If that fails, the app keeps showing lid-close prevention as on, notifies you, and retries every 30 seconds or at next launch.

After a crash, macOS releases the screen assertion itself. Lid-close prevention outlives the app, so the next launch resumes it with its original end time, or turns it off if that has passed.

## Development

### Project Structure

```
Crackinate/
├── CrackinateApp.swift          # @main entry point
├── AppDelegate.swift            # NSStatusItem, NSPopover, CLI listener, lid dimming
├── Constants.swift              # SettingsKeys, constants
├── PersistenceManager.swift     # UserDefaults wrapper
├── IconProvider.swift           # Menu bar icons (6 states)
├── Info.plist
├── Managers/
│   ├── KeepAwakeManager.swift   # Core sleep prevention engine
│   ├── PmsetController.swift    # Reads and sets pmset disablesleep
│   ├── InstanceLock.swift       # Allows one running copy
│   ├── TimerManager.swift       # One countdown per mode
│   ├── ThermalMonitor.swift     # Thermal safety
│   ├── PowerMonitor.swift       # AC/battery detection
│   ├── LidDetector.swift        # Lid state via IORegistry
│   ├── SudoersInstaller.swift   # sudoers file management
│   ├── LaunchAgentManager.swift # Login item + auto-revive
│   ├── NotificationManager.swift
│   └── DisplayDimmer.swift      # CoreDisplay brightness control
├── Views/
│   ├── PopoverView.swift        # Main popover UI
│   └── SettingsView.swift       # Preferences window
├── Components/
│   ├── ToggleRow.swift
│   ├── TimerPicker.swift
│   └── CountdownDisplay.swift
├── CLI/
│   ├── main.swift               # CLI command routing
│   └── Helpers.swift            # Talks to the app, checks the result
├── CrackinateTests/             # App unit tests
├── CLITests/                    # CLI unit tests
├── scripts/
│   ├── common.sh                # Shared: stops the app and restores sleep
│   ├── install.sh               # One-command build + install
│   └── uninstall.sh             # Complete removal
├── docs/                        # User Guide, Developer Guide, feature spec
├── Package.swift
└── Makefile
```

### Building & Testing

```bash
make build          # Debug build
make app            # Release .app bundle
make clean          # Remove build artifacts
make test           # Run all tests (requires Xcode)
```

To run tests, ensure `xcode-select` points to Xcode:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
swift test
```

Tests use fakes for pmset, settings and the LaunchAgent, so they never change your Mac.

## Documentation

- [User Guide](docs/UserGuide.md) — How to use Crackinate
- [Developer Guide](docs/DeveloperGuide.md) — Architecture, design decisions, contributing
- [Feature Spec](docs/features.md) — Full feature specification
- [Archive](docs/archive/) — Original research and planning notes

## License

No license has been chosen yet, so all rights are reserved.

## Credits

Built with Swift, AppKit, SwiftUI, and IOKit.
Inspired by Amphetamine, Caffeine, and SleepOff.
