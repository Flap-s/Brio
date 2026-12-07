import AppKit
import BrioCore
import Combine
import IOKit.ps

/// Watches the battery, Low Power Mode, heat and screen sleep, and turns the boost off after the chosen time.
@MainActor
final class Automations: ObservableObject {
    static let shared = Automations()

    @Published private(set) var conditions = SystemConditions()
    /// When the "turn off after" timer will switch the boost off.
    @Published private(set) var turnOffDate: Date?

    private let prefs = Preferences.shared
    private var powerSource: CFRunLoopSource?
    private var turnOffTimer: Timer?
    private var enabledAt: Date?
    private var cancellables: Set<AnyCancellable> = []

    private init() {}

    func start() {
        readPower()
        conditions.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        conditions.thermal = Self.thermal(ProcessInfo.processInfo.thermalState)

        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let me = Unmanaged<Automations>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { me.readPower() }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            powerSource = source
        }

        let center = NotificationCenter.default
        center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(\.lowPowerMode, ProcessInfo.processInfo.isLowPowerModeEnabled) }
        }
        center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(\.thermal, Self.thermal(ProcessInfo.processInfo.thermalState)) }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(\.screensAsleep, true) }
        }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.set(\.screensAsleep, false)
                // Displays come back with their own tables; look at them again.
                BrightnessEngine.shared.refreshDisplays()
            }
        }

        prefs.$enabled.removeDuplicates().sink { [weak self] on in
            self?.enabledAt = on ? Date() : nil
            self?.scheduleTurnOff()
        }.store(in: &cancellables)
        prefs.$rules.sink { [weak self] _ in
            DispatchQueue.main.async { self?.scheduleTurnOff() }
        }.store(in: &cancellables)
        publish()
    }

    private func set<T>(_ key: WritableKeyPath<SystemConditions, T>, _ value: T) {
        conditions[keyPath: key] = value
        publish()
    }

    private func publish() { BrightnessEngine.shared.conditions = conditions }

    private func readPower() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        var onBattery = false
        var percent: Int?
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            onBattery = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSBatteryPowerValue
            if let current = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 {
                percent = Int((Double(current) / Double(max) * 100).rounded())
            }
        }
        conditions.onBattery = onBattery
        conditions.batteryPercent = percent
        publish()
    }

    private func scheduleTurnOff() {
        turnOffTimer?.invalidate()
        turnOffTimer = nil
        guard let enabledAt, let date = Automation.turnOffDate(rules: prefs.rules, enabledAt: enabledAt) else {
            turnOffDate = nil
            return
        }
        turnOffDate = date
        let timer = Timer(fire: max(date, Date().addingTimeInterval(1)), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.prefs.enabled else { return }
                self.prefs.enabled = false
                Indicator.shared.show(.boost(on: false, factor: 1))
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        turnOffTimer = timer
    }

    private static func thermal(_ state: ProcessInfo.ThermalState) -> ThermalLevel {
        switch state {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .nominal
        }
    }
}
