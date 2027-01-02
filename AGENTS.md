# Notes for agents

Crackinate is a macOS menu bar app (Swift, SwiftPM, no Xcode project) that keeps the Mac awake,
plus a `crackinate` CLI. README.md covers features; docs/DeveloperGuide.md covers architecture.

## Build and test

- `swift test` (or `make test`) is the check to run. It is safe: everything goes through fakes.
  It needs Xcode, not the Command Line Tools (`xcode-select -p` must point into Xcode.app).
- `make build` compiles only. `make app` makes `.build/release/Crackinate.app`, signed ad hoc.
- Don't use `make run`, `make open`, `scripts/install.sh` or `scripts/uninstall.sh` in an agent
  copy. They start the real app (a menu bar icon on screen) or change the real Mac: `/Applications`,
  `/usr/local/bin`, `/etc/sudoers.d/crackinate`, the LaunchAgent, and sleep itself.

## Where things are

- `Crackinate/Managers/KeepAwakeManager.swift` holds all keep-awake state; `PmsetController.swift`
  is the only place that runs `pmset`. The CLI lives in `CLI/` and talks to the app over distributed
  notifications (`com.crackinate.*`); the protocol is in the Developer Guide.
- `scripts/common.sh` is shared by both scripts and is sourced, not run.
- `docs/archive/` is old planning. It is out of date; don't follow it.

## Traps

- `pmset -a disablesleep 1` is system-wide and survives the app quitting or crashing. A Mac left
  like that won't sleep with the lid shut and can overheat in a bag. If you ever set it, undo it
  with `sudo pmset -a disablesleep 0`, and check with `pmset -g live | grep SleepDisabled`.
- Tests must never touch `.shared` singletons, real pmset, real UserDefaults, sudoers or
  LaunchAgents. Subclass `ManagerTestCase` (CrackinateTests/Fakes.swift) and inject fakes.
- The sudoers rule allows exactly `/usr/bin/pmset -a disablesleep 0` and `... 1`. Changing the
  arguments `PmsetController` passes breaks passwordless lid mode for everyone already set up.
  The file is checked with `visudo -c` before install because a bad file can break sudo itself.
- Lid state follows what pmset confirms, not what the toggle asked for. Don't "simplify" this.
- Only the LaunchAgent starts the app at login. Don't add an SMAppService login item back: two
  launchers race and crash-restart stops working. The single-instance lock is a `flock` on
  `~/Library/Application Support/Crackinate/instance.lock`.
- The app catches SIGTERM/SIGINT to reset pmset on the way out. `kill -9` skips that.
- Notifications are skipped outside a `.app` bundle, since UNUserNotificationCenter crashes there.
  Test notification behaviour only from `make app`.
- Lid detection reads `AppleClamshellState` from `IOPMrootDomain` as a CFBoolean. Desktop Macs have
  no lid, so it's absent there. Display dimming uses private CoreDisplay calls via `dlsym` and the
  built-in display ID captured while the lid is open, because the display disappears once the lid is closed.
- The installed CLI is a symlink into the installed app, so the two stay the same version. Older
  apps don't send the fields the CLI waits for, so a mismatched pair times out after 5 seconds.
- Not for the App Store (Apple rejects lid-close prevention), and there are no published releases.
