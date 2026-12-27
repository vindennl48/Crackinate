# Crackinate User Guide

## What is Crackinate?

Crackinate is a menu bar app that keeps your Mac awake. It prevents two things:

1. **Screen sleep** — Your display dimming or turning off from inactivity
2. **Lid-close sleep** — Your Mac sleeping when you close the lid

## Getting Started

### Installation

Crackinate is built from source. From the project folder:

```bash
./scripts/install.sh
```

Then open Crackinate from `/Applications`. A sun icon (☀️) appears in your menu bar.

### First Launch

When you first open Crackinate:

- A sun icon appears in the menu bar
- The app is hidden from the Dock (menu bar only)
- Click the icon to open the popover

---

## Using Crackinate

### The Popover

Click the menu bar icon to open the control panel:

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

### Keep Screen Awake

Turn this **ON** to prevent your display from dimming or sleeping. Your Mac stays fully awake with the screen on. Perfect for:
- Watching long videos
- Reading documents
- Monitoring dashboards
- Presentations

### Prevent Lid Sleep

Turn this **ON** to prevent your Mac from sleeping when you close the lid. This requires a **one-time admin setup** — Crackinate will prompt you the first time you enable it.

⚠️ **Warning:** With lid-close prevention enabled, your Mac keeps running with the lid closed. Never put your Mac in a bag in this state — it can overheat and cause damage. Crackinate has thermal protection as a safety net, but it's not a guarantee.

### Timer

Instead of "Forever," you can set a time limit:

| Duration | Use case |
|----------|----------|
| **Forever** | Stay awake until manually turned off |
| **5 min** | Quick task, don't want to forget to turn off |
| **15 min** | Short presentation or video |
| **30 min** | Movie or meeting |
| **1 hr** | Extended work session |
| **2 hr** | Long presentation or download |

When the timer expires, Crackinate automatically turns off keep-awake and your Mac can sleep normally.

The countdown appears in the popover and the menu bar icon changes to an hourglass (⏳). You get a notification when keep-awake ends.

### Menu Bar Icon

The icon shows what Crackinate is doing:

| Icon | Meaning |
|------|---------|
| ☀️ Sun | Inactive — normal sleep behavior |
| 🖥 Display | Screen awake only |
| 🌙 Moon | Lid-close prevention only |
| ⚡ Bolt | Both modes active |
| ⏳ Hourglass | Timer countdown in progress |
| 🔥 Flame | Your Mac is hot — hover to see whether keep-awake is still on |

---

## Preferences

Open Preferences from the popover, or right-click the menu bar icon.

### General
- **Launch at Login** — Start Crackinate when you log in, and restart it if it crashes. Takes effect the next time you log in.

### Keep Awake
- **Default Timer** — Which duration is selected by default in the popover.

### Display
- **Dim built-in display when lid closed** — When keep-awake is active and you close the lid, dims the built-in display to save power. Restores brightness when you open the lid. (Experimental feature.)

### Safety
- **Auto-disable on critical temperature** — If your Mac reaches dangerous temperatures, Crackinate automatically turns off all keep-awake modes. **Leave this ON.**
- **Warn when enabling lid-close on battery** — Asks before enabling lid-close prevention on battery, and notifies you if you unplug while it's on. **Recommended.**

---

## Safety Features

### Thermal Protection

Your Mac monitors its own temperature. Crackinate watches this and acts:

| Temperature Level | What Happens |
|---|---|
| Normal / Fair | Nothing — keep-awake works normally |
| **Serious** | Notification: "Your Mac is getting hot. Consider disabling." |
| **Critical** | **All keep-awake modes turned off**, with a notification. |

This is a hard safety net to prevent hardware damage. You can disable auto-disable in Settings → Safety, but it's not recommended.

### Battery Protection

When you try to enable lid-close prevention on battery power, Crackinate warns you that it will drain your battery quickly. You must confirm before it enables.

If you unplug while lid-close prevention is on, you'll get a notification. Both warnings follow the battery setting in Settings → Safety.

### Safe Quit

- **Quitting** releases all assertions and turns normal sleep back on
- **Crashing** — with Launch at Login on, the app restarts and picks up a timed session where it left off
- **If sleep can't be turned back on**, the toggle stays ON, you get a notification, and Crackinate keeps trying

---

## Uninstalling

From the project folder:

```bash
./scripts/uninstall.sh
```

This turns normal sleep back on before removing anything. If you remove Crackinate by hand, quit it
first, then check that sleep is back on:

```bash
pmset -g live | grep SleepDisabled
```

If that shows `1`, run:

```bash
sudo pmset -a disablesleep 0
```

---

## Troubleshooting

### My Mac won't sleep

Check that both toggles are off. If your Mac still stays awake with the lid closed, run
`pmset -g live | grep SleepDisabled`. If it shows `1`, run `sudo pmset -a disablesleep 0`.

### Lid-close toggle won't stay ON

You need to complete the one-time admin setup. When you toggle it ON, Crackinate should show a "Setup Required" dialog. If it doesn't appear, check:
- You have admin privileges on this Mac
- No other app is blocking the alert

---

## Keyboard Shortcuts

These work while a Crackinate window is in front:

- **Cmd+,** — Open Preferences
- **Cmd+Q** — Quit
