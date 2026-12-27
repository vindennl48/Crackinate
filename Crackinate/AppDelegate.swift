import Cocoa
import SwiftUI

/// Main app delegate — manages the NSStatusItem, NSPopover, and lifecycle.
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var settingsWindow: NSWindow?
    private var signalSources: [DispatchSourceSignal] = []

    // MARK: - NSApplicationDelegate

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Exit before touching any shared state. Status 0, so launchd doesn't restart this copy.
        guard InstanceLock.shared.acquire() else {
            print("[Crackinate] Another copy is already running — exiting.")
            exit(0)
        }

        NSApp.setActivationPolicy(.accessory)
        installTerminationSignalHandlers()

        let manager = KeepAwakeManager.shared
        manager.onSessionExpired = {
            NotificationManager.shared.send(
                title: "Keep-awake ended",
                body: "Your Mac can now sleep normally."
            )
        }
        manager.onDisableFailed = { error in
            NotificationManager.shared.send(
                title: "Your Mac still won't sleep",
                body: "Crackinate couldn't turn off lid-close prevention and will keep trying. \(error.localizedDescription)"
            )
        }

        setupStatusItem()
        setupPopover()
        observeStateChanges()
        NotificationManager.shared.requestPermission()

        let restoration = manager.performStateRestoration()

        setupCLIListener()
        ThermalMonitor.shared.startMonitoring()
        PowerMonitor.shared.startMonitoring()
        DisplayDimmer.shared.captureBuiltInDisplay()
        LidDetector.shared.startPolling()

        LaunchAgentManager.shared.repairPathIfNeeded()
        LaunchAgentManager.shared.removeLegacyLoginItem()

        if PersistenceManager.shared.firstLaunchDate == nil {
            PersistenceManager.shared.firstLaunchDate = Date()
        }
        if restoration == .disabledElsewhere {
            DispatchQueue.main.async { self.offerToRestoreSleep() }
        }
    }

    private func observeStateChanges() {
        let center = NotificationCenter.default
        for name: Notification.Name in [
            .screenAwakeDidChange, .lidClosePreventionDidChange, .thermalWarningDidChange,
        ] {
            center.addObserver(self, selector: #selector(updateIcon), name: name, object: nil)
        }
        center.addObserver(
            self, selector: #selector(lidStateDidChange(_:)), name: .lidStateDidChange, object: nil)
        center.addObserver(
            self, selector: #selector(powerSourceDidChange), name: .powerSourceDidChange, object: nil)
        center.addObserver(
            self, selector: #selector(showSettings), name: .openSettingsRequested, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    /// Sleep was already disabled at launch and we have no record of doing it.
    private func offerToRestoreSleep() {
        let alert = NSAlert()
        alert.messageText = "Sleep is turned off on this Mac"
        alert.informativeText = "Something other than Crackinate's current settings disabled sleep, so your Mac will stay awake even with the lid closed.\n\nTurn normal sleep back on?"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Turn Sleep Back On")
        alert.addButton(withTitle: "Leave As Is")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            KeepAwakeManager.shared.restoreNormalSleep()
        }
    }

    // MARK: - Status Item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            updateIcon()
            button.action = #selector(togglePopover)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    // MARK: - Popover

    private func setupPopover() {
        popover = NSPopover()
        popover.contentSize = NSSize(width: 300, height: 400)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(
            rootView: PopoverView()
        )
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }

        if event.type == .rightMouseUp {
            showContextMenu(for: sender)
            return
        }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showContextMenu(for button: NSStatusBarButton) {
        let menu = NSMenu()

        menu.addItem(
            NSMenuItem(
                title: "Preferences...",
                action: #selector(showSettings),
                keyEquivalent: ","
            )
        )
        menu.addItem(.separator())
        menu.addItem(
            NSMenuItem(
                title: "Quit Crackinate",
                action: #selector(quit),
                keyEquivalent: "q"
            )
        )

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: - Icon Updates

    @objc func updateIcon() {
        guard let button = statusItem.button else { return }
        let provider = IconProvider.shared
        button.image = provider.currentIcon
        button.toolTip = provider.toolTip
    }

    // MARK: - Actions

    /// One window for every entry point. AppKit can't open a SwiftUI Settings scene on macOS 14+.
    @objc func showSettings() {
        popover?.performClose(nil)
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            window.title = "Crackinate Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Lifecycle

    func applicationWillTerminate(_ notification: Notification) {
        DisplayDimmer.shared.restore()
        KeepAwakeManager.shared.shutDown()
    }

    /// `kill`, `pkill` and launchd send SIGTERM, which would otherwise skip cleanup.
    private func installTerminationSignalHandlers() {
        signalSources = [SIGTERM, SIGINT].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            return source
        }
    }

    // MARK: - System Events

    @objc private func didWake() {
        TimerManager.shared.expireOverdue()
    }

    @objc private func powerSourceDidChange() {
        guard !PowerMonitor.shared.isOnACPower,
              PersistenceManager.shared.warnOnBatteryLidClosed,
              KeepAwakeManager.shared.isLidClosePreventionActive else { return }
        NotificationManager.shared.send(
            title: "Switched to battery",
            body: "Lid-close prevention is still on and will drain your battery."
        )
    }

    @objc private func lidStateDidChange(_ notification: Notification) {
        guard let isClosed = (notification.object as? NSNumber)?.boolValue else { return }
        if isClosed {
            if PersistenceManager.shared.dimDisplayWhenLidClosed, KeepAwakeManager.shared.isAnyActive {
                DisplayDimmer.shared.dim()
            }
        } else {
            // Always undo our own dimming, even if the setting changed while the lid was closed.
            DisplayDimmer.shared.captureBuiltInDisplay()
            DisplayDimmer.shared.restore()
        }
    }

    // MARK: - CLI Commands

    private func setupCLIListener() {
        let center = DistributedNotificationCenter.default()

        let commands: [(String, Selector)] = [
            ("com.crackinate.activate",   #selector(handleCLIActivate)),
            ("com.crackinate.deactivate",  #selector(handleCLIDeactivate)),
            ("com.crackinate.screenOn",    #selector(handleCLIScreenOn)),
            ("com.crackinate.screenOff",   #selector(handleCLIScreenOff)),
            ("com.crackinate.lidOn",       #selector(handleCLILidOn)),
            ("com.crackinate.lidOff",      #selector(handleCLILidOff)),
            ("com.crackinate.status",      #selector(handleCLIStatus)),
            ("com.crackinate.timer",       #selector(handleCLITimer)),
        ]

        for (name, sel) in commands {
            center.addObserver(self, selector: sel, name: NSNotification.Name(name), object: nil)
        }

        print("[Crackinate] CLI listener ready")
    }

    @objc private func handleCLIActivate() {
        DispatchQueue.main.async {
            KeepAwakeManager.shared.enableScreenAwake()
            KeepAwakeManager.shared.enableLidClosePrevention()
        }
    }

    @objc private func handleCLIDeactivate() {
        DispatchQueue.main.async { KeepAwakeManager.shared.disableAll() }
    }

    @objc private func handleCLIScreenOn() {
        DispatchQueue.main.async { KeepAwakeManager.shared.enableScreenAwake() }
    }

    @objc private func handleCLIScreenOff() {
        DispatchQueue.main.async { KeepAwakeManager.shared.disableScreenAwake() }
    }

    @objc private func handleCLILidOn() {
        DispatchQueue.main.async { KeepAwakeManager.shared.enableLidClosePrevention() }
    }

    @objc private func handleCLILidOff() {
        DispatchQueue.main.async { KeepAwakeManager.shared.disableLidClosePrevention() }
    }

    /// `duration` is in seconds; 0 means no time limit.
    @objc private func handleCLITimer(_ notification: Notification) {
        guard let seconds = notification.userInfo?["duration"] as? Int, seconds >= 0 else { return }
        let duration: TimeInterval? = seconds == 0 ? nil : TimeInterval(seconds)
        DispatchQueue.main.async {
            KeepAwakeManager.shared.enableScreenAwake(duration: duration)
            KeepAwakeManager.shared.enableLidClosePrevention(duration: duration)
        }
    }

    @objc private func handleCLIStatus(_ notification: Notification) {
        DispatchQueue.main.async {
            let mgr = KeepAwakeManager.shared
            var status: String
            switch (mgr.isScreenAwakeActive, mgr.isLidClosePreventionActive) {
            case (true, true):   status = "Screen awake + Lid-close prevention active"
            case (true, false):  status = "Screen awake"
            case (false, true):  status = "Lid-close prevention active"
            case (false, false): status = "Inactive"
            }
            if let remaining = TimerManager.shared.remainingTime {
                let total = Int(remaining)
                status += " | Timer: \(total / 60):\(String(format: "%02d", total % 60)) remaining"
            }

            var info: [String: Any] = [
                "status": status,
                "screen": mgr.isScreenAwakeActive,
                "lid": mgr.isLidClosePreventionActive,
                "timer": TimerManager.shared.isTimerActive,
            ]
            if let error = mgr.lastLidError { info["lidError"] = error }

            DistributedNotificationCenter.default().postNotificationName(
                NSNotification.Name("com.crackinate.statusReply"),
                object: nil,
                userInfo: info,
                options: .deliverImmediately
            )
        }
    }
}

extension Notification.Name {
    static let openSettingsRequested = Notification.Name("CrackinateOpenSettingsRequested")
}
