import AppKit
import BrioCore
import Combine

/// What Brio is doing on one screen, for the menu and the settings.
enum DisplayStatus: Equatable {
    /// No HDR headroom on this screen (not XDR, or an XDR panel on a 500-nit preset).
    case unsupported
    /// Left alone by the "which screens" setting or by the user.
    case skipped
    case off
    case paused
    /// The HDR layer is up; macOS is still raising the backlight.
    case waiting
    /// macOS didn't open any headroom.
    case unavailable
    case boosted(factor: Double)
}

/// Drives the extra brightness.
///
/// On each screen an invisible extended-range layer makes macOS raise the backlight and open the HDR headroom (SDR
/// content is then dimmed in the pipeline so it looks unchanged). Once the headroom stops rising, the display's
/// transfer table is multiplied by the boost factor (never above the headroom), which lifts all SDR content into
/// that headroom. Eclipse scales the same table below 1.
@MainActor
final class BrightnessEngine: ObservableObject {
    static let shared = BrightnessEngine()

    @Published private(set) var displays: [DisplayDescriptor] = []
    @Published private(set) var status: [CGDirectDisplayID: DisplayStatus] = [:]
    @Published private(set) var pauseReason: PauseReason?
    /// Another app keeps replacing the display's color table (a color or brightness tool): Brio and it fight.
    @Published private(set) var colorConflict = false

    var conditions = SystemConditions() {
        didSet { if conditions != oldValue { update() } }
    }

    private let prefs = Preferences.shared
    private let gamma = GammaController()
    private var triggers: [CGDirectDisplayID: EDRWindow] = [:]
    private var gates: [CGDirectDisplayID: HeadroomGate] = [:]
    private var boostFactors: [CGDirectDisplayID: Double] = [:]
    private var eclipseFactors: [CGDirectDisplayID: Double] = [:]
    private var driftTimes: [Date] = []
    private var timer: Timer?
    private var fastTicks = false
    private var cancellables: Set<AnyCancellable> = []

    private init() {}
    private static let debug = ProcessInfo.processInfo.environment["BRIO_DEBUG"] != nil

    func start() {
        refreshDisplays()
        let changes: [AnyPublisher<Void, Never>] = [
            prefs.$enabled.map { _ in () }.eraseToAnyPublisher(),
            prefs.$level.map { _ in () }.eraseToAnyPublisher(),
            prefs.$ceiling.map { _ in () }.eraseToAnyPublisher(),
            prefs.$syncLevels.map { _ in () }.eraseToAnyPublisher(),
            prefs.$perDisplayLevels.map { _ in () }.eraseToAnyPublisher(),
            prefs.$scope.map { _ in () }.eraseToAnyPublisher(),
            prefs.$excludedDisplays.map { _ in () }.eraseToAnyPublisher(),
            prefs.$eclipseEnabled.map { _ in () }.eraseToAnyPublisher(),
            prefs.$eclipseLevel.map { _ in () }.eraseToAnyPublisher(),
            prefs.$rules.map { _ in () }.eraseToAnyPublisher(),
        ]
        // Re-evaluate on the next run-loop turn, once the new value is stored.
        Publishers.MergeMany(changes)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.update() }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDisplays() }
        }
        update()
    }

    /// Puts every screen back as it was (quitting).
    func shutdown() {
        timer?.invalidate()
        timer = nil
        gamma.restoreAll()
        for window in triggers.values { window.orderOut(nil) }
        triggers = [:]
    }

    func refreshDisplays() {
        displays = DisplayCatalog.current()
        let ids = Set(displays.map(\.id))
        for (id, window) in triggers where !ids.contains(id) { window.orderOut(nil); triggers[id] = nil }
        for window in triggers.values { window.reposition() }
        gamma.prune(keeping: ids)
        boostFactors = boostFactors.filter { ids.contains($0.key) }
        eclipseFactors = eclipseFactors.filter { ids.contains($0.key) }
        gates = gates.filter { ids.contains($0.key) }
        update()
    }

    /// Lists the screens without opening any HDR layer or touching gamma (for `--snapshot`).
    func refreshDisplaysForSnapshot() { displays = DisplayCatalog.current() }

    /// The factor the boost reaches on `display` at its current level.
    func targetFactor(for display: DisplayDescriptor) -> Double {
        BoostMath.targetFactor(level: prefs.level(for: display), ceiling: prefs.ceiling)
    }

    var isBoostingAnywhere: Bool {
        status.values.contains { if case .boosted = $0 { true } else { $0 == .waiting } }
    }

    var hasCompatibleDisplay: Bool { displays.contains(where: \.supportsBoost) }

    // MARK: - Evaluation

    func update() {
        pauseReason = Automation.pauseReason(rules: prefs.rules, conditions: conditions)
        tick()
        schedule()
    }

    private func wantsBoost(_ display: DisplayDescriptor) -> Bool {
        prefs.enabled && pauseReason == nil
            && DisplayPolicy.shouldBoost(display, scope: prefs.scope, excluded: prefs.excludedDisplays)
    }

    private func eclipseGoal(_ display: DisplayDescriptor) -> Double {
        guard prefs.eclipseEnabled, !conditions.screensAsleep, !prefs.excludedDisplays.contains(display.uuid) else { return 1 }
        return min(max(prefs.eclipseLevel, 0.05), 1)
    }

    private func tick() {
        var animating = false
        var newStatus: [CGDirectDisplayID: DisplayStatus] = [:]
        let now = Date()

        for display in displays {
            let id = display.id
            let boost = wantsBoost(display)
            var boostGoal = 1.0
            var gateState: HeadroomGate?
            if boost {
                ensureTrigger(id)
                var gate = gates[id] ?? HeadroomGate(startedAt: now)
                gate.observe(DisplayCatalog.headroom(of: id), at: now)
                gates[id] = gate
                gateState = gate
                if let headroom = gate.headroom {
                    boostGoal = BoostMath.usableFactor(target: targetFactor(for: display), headroom: headroom)
                } else if !gate.failed {
                    animating = true // keep watching the headroom rise
                }
            }

            // Fade the boost and Eclipse separately; the table carries their product.
            if gamma.detectDrift(id) {
                boostFactors[id] = 1
                eclipseFactors[id] = 1
                driftTimes.append(now)
            }
            let oldBoost = boostFactors[id] ?? 1, oldEclipse = eclipseFactors[id] ?? 1
            let newBoost = BoostMath.step(from: oldBoost, to: boostGoal, rate: 0.18)
            let newEclipse = BoostMath.step(from: oldEclipse, to: eclipseGoal(display), rate: 0.25)
            let product = newBoost * newEclipse
            if product != oldBoost * oldEclipse || (abs(product - 1) > 0.002 && !gamma.isModified(id)) {
                if gamma.apply(factor: product, to: id) {
                    boostFactors[id] = newBoost
                    eclipseFactors[id] = newEclipse
                }
            }
            if newBoost != boostGoal || newEclipse != eclipseGoal(display) { animating = true }

            // Only once the boost has faded out may the headroom close (closing it first would clip the picture).
            if !boost && newBoost <= 1.0005 {
                removeTrigger(id)
                gates[id] = nil
            }

            if Self.debug {
                FileHandle.standardError.write(String(format: "%.2f id=%u boost=%d headroom=%.3f gate=%@ goal=%.3f applied=%.3f eclipse=%.3f\n",
                    now.timeIntervalSince1970.truncatingRemainder(dividingBy: 100), id, boost ? 1 : 0, DisplayCatalog.headroom(of: id),
                    gateState?.headroom.map { String(format: "%.2f", $0) } ?? "-", boostGoal, newBoost, newEclipse).data(using: .utf8)!)
            }

            if !display.supportsBoost {
                newStatus[id] = .unsupported
            } else if !DisplayPolicy.shouldBoost(display, scope: prefs.scope, excluded: prefs.excludedDisplays) {
                newStatus[id] = .skipped
            } else if !prefs.enabled {
                newStatus[id] = .off
            } else if pauseReason != nil {
                newStatus[id] = .paused
            } else if gateState?.failed == true {
                newStatus[id] = .unavailable
            } else if gateState?.headroom == nil {
                newStatus[id] = .waiting
            } else {
                newStatus[id] = .boosted(factor: newBoost)
            }
        }
        if status != newStatus { status = newStatus }
        // A table replaced once (display wake, ColorSync) is normal; three times in 20 s means a tug of war.
        driftTimes.removeAll { now.timeIntervalSince($0) > 20 }
        let conflict = driftTimes.count >= 3
        if conflict != colorConflict { colorConflict = conflict }
        if animating != fastTicks {
            fastTicks = animating
            schedule()
        }
    }

    /// 30 Hz while fading or waiting for the headroom, once a second otherwise (to catch tables reset by macOS).
    private func schedule() {
        let interval = fastTicks ? 1.0 / 30 : 1.0
        if let timer, abs(timer.timeInterval - interval) < 0.001 { return }
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func ensureTrigger(_ id: CGDirectDisplayID) {
        guard triggers[id] == nil else { return }
        let window = EDRWindow(displayID: id)
        window.edrView.fill(value: 0, alpha: 0)
        window.show()
        triggers[id] = window
    }

    private func removeTrigger(_ id: CGDirectDisplayID) {
        triggers[id]?.orderOut(nil)
        triggers[id] = nil
    }
}
