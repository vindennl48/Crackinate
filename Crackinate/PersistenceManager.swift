import Foundation

/// Wrapper around `UserDefaults` with typed accessors for every setting.
/// Call `registerDefaults()` once at app launch.
final class PersistenceManager {

    // MARK: - Singleton

    static let shared = PersistenceManager()

    private let defaults: UserDefaults

    /// Tests pass their own suite so they never touch real preferences.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - Register Defaults

    func registerDefaults() {
        defaults.register(defaults: [
            SettingsKeys.screenAwakeEnabled: false,
            SettingsKeys.lidSleepDisabled: false,
            SettingsKeys.timerDuration: 0,            // 0 = forever
            SettingsKeys.lidCleanupPending: false,
            SettingsKeys.launchAtLogin: false,
            SettingsKeys.dimDisplayWhenLidClosed: false,
            SettingsKeys.autoDisableOnThermal: true,
            SettingsKeys.warnOnBatteryLidClosed: true,
        ])
    }

    // MARK: - Toggle States

    var screenAwakeEnabled: Bool {
        get { defaults.bool(forKey: SettingsKeys.screenAwakeEnabled) }
        set { defaults.set(newValue, forKey: SettingsKeys.screenAwakeEnabled) }
    }

    var lidSleepDisabled: Bool {
        get { defaults.bool(forKey: SettingsKeys.lidSleepDisabled) }
        set { defaults.set(newValue, forKey: SettingsKeys.lidSleepDisabled) }
    }

    // MARK: - Timer

    /// Timer duration in seconds. 0 means "forever" (no timer).
    var timerDuration: Int {
        get { defaults.integer(forKey: SettingsKeys.timerDuration) }
        set { defaults.set(newValue, forKey: SettingsKeys.timerDuration) }
    }

    /// When the current lid-close session ends. nil means no time limit.
    /// Saved so a crash can't turn a timed session into an unlimited one.
    var lidDeadline: Date? {
        get { defaults.object(forKey: SettingsKeys.lidDeadline) as? Date }
        set { defaults.set(newValue, forKey: SettingsKeys.lidDeadline) }
    }

    /// Lid-close prevention should be off, but pmset hasn't confirmed it yet.
    var lidCleanupPending: Bool {
        get { defaults.bool(forKey: SettingsKeys.lidCleanupPending) }
        set { defaults.set(newValue, forKey: SettingsKeys.lidCleanupPending) }
    }

    // MARK: - General

    var launchAtLogin: Bool {
        get { defaults.bool(forKey: SettingsKeys.launchAtLogin) }
        set { defaults.set(newValue, forKey: SettingsKeys.launchAtLogin) }
    }

    // MARK: - Display

    var dimDisplayWhenLidClosed: Bool {
        get { defaults.bool(forKey: SettingsKeys.dimDisplayWhenLidClosed) }
        set { defaults.set(newValue, forKey: SettingsKeys.dimDisplayWhenLidClosed) }
    }

    // MARK: - Safety

    var autoDisableOnThermal: Bool {
        get { defaults.bool(forKey: SettingsKeys.autoDisableOnThermal) }
        set { defaults.set(newValue, forKey: SettingsKeys.autoDisableOnThermal) }
    }

    var warnOnBatteryLidClosed: Bool {
        get { defaults.bool(forKey: SettingsKeys.warnOnBatteryLidClosed) }
        set { defaults.set(newValue, forKey: SettingsKeys.warnOnBatteryLidClosed) }
    }

    // MARK: - Setup

    var firstLaunchDate: Date? {
        get { defaults.object(forKey: SettingsKeys.firstLaunchDate) as? Date }
        set { defaults.set(newValue, forKey: SettingsKeys.firstLaunchDate) }
    }
}
