import AppKit
import BrioCore
import Combine

enum LaunchBehavior: String, CaseIterable {
    /// Open at login and boost right away.
    case launchAndEnable
    /// Open at login, boost off until asked.
    case launchDisabled
    /// Not a login item.
    case doNotLaunch
}

enum ShortcutAction: String, CaseIterable {
    case toggle, brighter, dimmer, eclipse, ringLight
}

/// Every setting, saved in UserDefaults as it changes.
@MainActor
final class Preferences: ObservableObject {
    static let shared = Preferences()
    private let defaults = UserDefaults.standard

    @Published var enabled: Bool { didSet { save(enabled, "enabled") } }
    /// 0…1 of the way from SDR white to the ceiling.
    @Published var level: Double { didSet { save(level, "level") } }
    /// The multiplier at 100 %.
    @Published var ceiling: Double { didSet { save(ceiling, "ceiling") } }
    @Published var syncLevels: Bool { didSet { save(syncLevels, "syncLevels") } }
    @Published var perDisplayLevels: [String: Double] { didSet { save(perDisplayLevels, "perDisplayLevels") } }
    @Published var scope: DisplayScope { didSet { save(scope.rawValue, "scope") } }
    @Published var excludedDisplays: Set<String> { didSet { save(Array(excludedDisplays), "excludedDisplays") } }

    @Published var launchBehavior: LaunchBehavior { didSet { save(launchBehavior.rawValue, "launchBehavior") } }
    @Published var showDockIcon: Bool { didSet { save(showDockIcon, "showDockIcon") } }
    @Published var showIndicator: Bool { didSet { save(showIndicator, "showIndicator") } }
    @Published var onboardingCompleted: Bool { didSet { save(onboardingCompleted, "onboardingCompleted") } }

    @Published var rules: AutomationRules { didSet { saveRules() } }

    @Published var eclipseEnabled: Bool { didSet { save(eclipseEnabled, "eclipseEnabled") } }
    /// How much light Eclipse keeps (1 = none removed).
    @Published var eclipseLevel: Double { didSet { save(eclipseLevel, "eclipseLevel") } }

    @Published var ringLightEnabled: Bool { didSet { save(ringLightEnabled, "ringLightEnabled") } }
    @Published var ringThickness: Double { didSet { save(ringThickness, "ringThickness") } }
    @Published var ringKelvin: Double { didSet { save(ringKelvin, "ringKelvin") } }

    @Published var shortcuts: [ShortcutAction: Shortcut] { didSet { saveShortcuts() } }

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            "level": 1.0, "ceiling": BoostMath.defaultCeiling, "syncLevels": true, "showIndicator": true,
            "eclipseLevel": 0.5, "ringThickness": 60.0, "ringKelvin": 4800.0,
            "rules.pauseInLowPowerMode": true, "rules.pauseWhenHot": true,
            "rules.turnOffAfterMinutes": 30, "rules.batteryThreshold": 20,
        ])
        enabled = d.bool(forKey: "enabled")
        level = d.double(forKey: "level")
        ceiling = BoostMath.snappedCeiling(d.double(forKey: "ceiling"))
        syncLevels = d.bool(forKey: "syncLevels")
        perDisplayLevels = d.dictionary(forKey: "perDisplayLevels") as? [String: Double] ?? [:]
        scope = d.string(forKey: "scope").flatMap(DisplayScope.init) ?? .all
        excludedDisplays = Set(d.stringArray(forKey: "excludedDisplays") ?? [])
        launchBehavior = d.string(forKey: "launchBehavior").flatMap(LaunchBehavior.init) ?? .launchAndEnable
        showDockIcon = d.bool(forKey: "showDockIcon")
        showIndicator = d.bool(forKey: "showIndicator")
        onboardingCompleted = d.bool(forKey: "onboardingCompleted")

        var r = AutomationRules()
        r.turnOffAfterTime = d.bool(forKey: "rules.turnOffAfterTime")
        r.turnOffAfterMinutes = d.integer(forKey: "rules.turnOffAfterMinutes")
        r.pauseBelowBattery = d.bool(forKey: "rules.pauseBelowBattery")
        r.batteryThreshold = d.integer(forKey: "rules.batteryThreshold")
        r.pauseInLowPowerMode = d.bool(forKey: "rules.pauseInLowPowerMode")
        r.pauseWhenHot = d.bool(forKey: "rules.pauseWhenHot")
        rules = r

        eclipseEnabled = d.bool(forKey: "eclipseEnabled")
        eclipseLevel = d.double(forKey: "eclipseLevel")
        ringLightEnabled = false // a ring light left on at login would be a surprise
        ringThickness = d.double(forKey: "ringThickness")
        ringKelvin = d.double(forKey: "ringKelvin")

        var keys: [ShortcutAction: Shortcut] = [:]
        if let data = d.data(forKey: "shortcuts"),
           let saved = try? JSONDecoder().decode([String: Shortcut].self, from: data) {
            for (name, shortcut) in saved { if let action = ShortcutAction(rawValue: name) { keys[action] = shortcut } }
        } else {
            // ⌃⌥B toggles the boost; B sits at the same place on AZERTY and QWERTY.
            keys[.toggle] = Shortcut(keyCode: 11, modifiers: Shortcut.control | Shortcut.option)
        }
        shortcuts = keys
    }

    private func save(_ value: Any, _ key: String) { defaults.set(value, forKey: key) }

    private func saveRules() {
        defaults.set(rules.turnOffAfterTime, forKey: "rules.turnOffAfterTime")
        defaults.set(rules.turnOffAfterMinutes, forKey: "rules.turnOffAfterMinutes")
        defaults.set(rules.pauseBelowBattery, forKey: "rules.pauseBelowBattery")
        defaults.set(rules.batteryThreshold, forKey: "rules.batteryThreshold")
        defaults.set(rules.pauseInLowPowerMode, forKey: "rules.pauseInLowPowerMode")
        defaults.set(rules.pauseWhenHot, forKey: "rules.pauseWhenHot")
    }

    private func saveShortcuts() {
        let named = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
        defaults.set(try? JSONEncoder().encode(named), forKey: "shortcuts")
    }

    /// The level used on `display`.
    func level(for display: DisplayDescriptor) -> Double {
        DisplayPolicy.level(for: display, synced: syncLevels, shared: level, perDisplay: perDisplayLevels)
    }

    func setLevel(_ value: Double, for display: DisplayDescriptor?) {
        let v = min(max(value, 0), 1)
        if let display, !syncLevels { perDisplayLevels[display.uuid] = v } else { level = v }
    }
}
