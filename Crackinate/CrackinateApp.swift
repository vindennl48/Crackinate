import SwiftUI

/// Entry point for Crackinate — a menu bar app that prevents screen sleep and lid-close sleep.
@main
struct CrackinateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    init() {
        PersistenceManager.shared.registerDefaults()
    }

    var body: some Scene {
        // SwiftUI needs a scene, but AppDelegate owns the real settings window.
        Settings { EmptyView() }
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { appDelegate.showSettings() }
                        .keyboardShortcut(",")
                }
            }
    }
}
