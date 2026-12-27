import Foundation

/// Monitors system thermal state and auto-disables keep-awake on critical.
final class ThermalMonitor {
    static let shared = ThermalMonitor()
    private init() {}

    /// Whether the system is currently in thermal danger (serious or critical).
    var isInThermalDanger: Bool {
        let state = ProcessInfo.processInfo.thermalState
        return state == .serious || state == .critical
    }

    func startMonitoring() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(thermalStateDidChange),
            name: ProcessInfo.thermalStateDidChangeNotification,
            object: nil
        )
    }

    /// Posted by the system on an arbitrary thread.
    @objc private func thermalStateDidChange(_ notification: Notification) {
        DispatchQueue.main.async { self.handleThermalState() }
    }

    private func handleThermalState() {
        NotificationCenter.default.post(name: .thermalWarningDidChange, object: nil)
        let state = ProcessInfo.processInfo.thermalState
        switch state {
        case .critical:
            if PersistenceManager.shared.autoDisableOnThermal {
                KeepAwakeManager.shared.disableAll()
                NotificationManager.shared.send(
                    title: "Critical Temperature",
                    body: "Crackinate is turning keep-awake off to protect your Mac."
                )
            } else {
                NotificationManager.shared.send(
                    title: "Critical Temperature",
                    body: "Your Mac is dangerously hot. Turn keep-awake off."
                )
            }
        case .serious:
            NotificationManager.shared.send(
                title: "High Temperature",
                body: "Your Mac is getting hot. Consider disabling keep-awake."
            )
        case .nominal, .fair:
            break
        @unknown default:
            break
        }
    }
}

extension Notification.Name {
    static let thermalWarningDidChange = Notification.Name("CrackinateThermalWarningDidChange")
}
