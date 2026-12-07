import Foundation

/// The settings that pause the boost on their own.
public struct AutomationRules: Equatable, Sendable {
    public var turnOffAfterTime = false
    public var turnOffAfterMinutes = 30
    public var pauseBelowBattery = false
    public var batteryThreshold = 20
    public var pauseInLowPowerMode = true
    public var pauseWhenHot = true

    public init() {}
}

public enum ThermalLevel: Int, Comparable, Sendable {
    case nominal, fair, serious, critical
    public static func < (a: ThermalLevel, b: ThermalLevel) -> Bool { a.rawValue < b.rawValue }
}

/// What the Mac is doing right now.
public struct SystemConditions: Equatable, Sendable {
    public var onBattery = false
    public var batteryPercent: Int?
    public var lowPowerMode = false
    public var thermal: ThermalLevel = .nominal
    public var screensAsleep = false

    public init() {}
}

public enum PauseReason: Equatable, Sendable {
    case screensAsleep
    case lowBattery(Int)
    case lowPowerMode
    case thermal
}

public enum Automation {
    /// Why the boost must stay off for now, or nil when nothing stops it.
    public static func pauseReason(rules: AutomationRules, conditions: SystemConditions) -> PauseReason? {
        if conditions.screensAsleep { return .screensAsleep }
        if rules.pauseWhenHot && conditions.thermal >= .serious { return .thermal }
        if rules.pauseInLowPowerMode && conditions.lowPowerMode { return .lowPowerMode }
        if rules.pauseBelowBattery, conditions.onBattery, let percent = conditions.batteryPercent,
           percent < rules.batteryThreshold {
            return .lowBattery(percent)
        }
        return nil
    }

    /// When the "turn off after" timer fires for a boost turned on at `enabledAt`, or nil without that rule.
    public static func turnOffDate(rules: AutomationRules, enabledAt: Date) -> Date? {
        guard rules.turnOffAfterTime, rules.turnOffAfterMinutes > 0 else { return nil }
        return enabledAt.addingTimeInterval(TimeInterval(rules.turnOffAfterMinutes * 60))
    }
}

/// Waits for the HDR headroom macOS opens after an EDR layer appears to stop rising before the boost goes on: a
/// boosted table written while the headroom is still small would clip the highlights.
public struct HeadroomGate: Equatable, Sendable {
    public static let settleTime: TimeInterval = 1.2
    public static let giveUpTime: TimeInterval = 8

    public private(set) var startedAt: Date
    public private(set) var stableSince: Date?
    public private(set) var last: Double = 0
    /// The headroom once settled; nil while waiting.
    public private(set) var headroom: Double?
    public private(set) var failed = false

    public init(startedAt: Date) { self.startedAt = startedAt }

    public mutating func observe(_ value: Double, at now: Date) {
        if let h = headroom {
            // Settled: follow the headroom (it changes with the system brightness).
            headroom = max(1, abs(value - h) > 0.02 ? value : h)
            return
        }
        if value > 1.05 && abs(value - last) < 0.01 {
            stableSince = stableSince ?? now
            if now.timeIntervalSince(stableSince!) >= Self.settleTime { headroom = value }
        } else {
            stableSince = nil
        }
        last = value
        failed = headroom == nil && now.timeIntervalSince(startedAt) > Self.giveUpTime && value <= 1.05
    }
}
