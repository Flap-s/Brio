import XCTest
@testable import BrioCore

final class BoostMathTests: XCTestCase {
    func testTargetFactorSpansOneToCeiling() {
        XCTAssertEqual(BoostMath.targetFactor(level: 0, ceiling: 1.5), 1)
        XCTAssertEqual(BoostMath.targetFactor(level: 1, ceiling: 1.5), 1.5, accuracy: 1e-9)
        XCTAssertEqual(BoostMath.targetFactor(level: 3, ceiling: 1.5), 1.5, accuracy: 1e-9, "level is clamped")
        XCTAssertEqual(BoostMath.targetFactor(level: 1, ceiling: 9), BoostMath.maximumCeiling, accuracy: 1e-9, "ceiling is clamped")
        // Halfway in light, not in table units.
        let half = BoostMath.targetFactor(level: 0.5, ceiling: BoostMath.tableFactor(nits: 1000))
        XCTAssertEqual(BoostMath.approximateNits(factor: half), 750)
    }

    func testNitsFollowTheEncodingGamma() {
        XCTAssertEqual(BoostMath.approximateNits(factor: 1), 500)
        XCTAssertEqual(BoostMath.approximateNits(factor: BoostMath.tableFactor(nits: 1000)), 1000)
        XCTAssertEqual(BoostMath.tableFactor(nits: 1000), 1.37, accuracy: 0.01)
        XCTAssertEqual(BoostMath.approximateNits(factor: 1.5), 1220, "the ×1.5 table")
        XCTAssertEqual(BoostMath.approximateNits(factor: 3), 1600, "capped at the panel's peak")
        XCTAssertEqual(BoostMath.extraPercent(factor: BoostMath.tableFactor(nits: 1000)), 100)
        XCTAssertEqual(BoostMath.snappedCeiling(1.5), BoostMath.tableFactor(nits: 1200), accuracy: 1e-9)
        XCTAssertEqual(BoostMath.snappedCeiling(0), BoostMath.tableFactor(nits: 800), accuracy: 1e-9)
    }

    func testUsableFactorNeverExceedsHeadroom() {
        XCTAssertEqual(BoostMath.usableFactor(target: 1.5, headroom: 2), BoostMath.tableFactor(luminanceGain: 2), accuracy: 1e-9)
        XCTAssertEqual(BoostMath.usableFactor(target: 1.5, headroom: 11), 1.5)
        XCTAssertEqual(BoostMath.usableFactor(target: 1.5, headroom: 0.5), 1, "no headroom means no boost, never a dimming")
    }

    func testStepConvergesAndSnaps() {
        var f = 1.0
        for _ in 0..<60 { f = BoostMath.step(from: f, to: 2) }
        XCTAssertEqual(f, 2)
        XCTAssertEqual(BoostMath.step(from: 1.999, to: 2), 2)
    }

    func testCombinedAppliesEclipse() {
        XCTAssertEqual(BoostMath.combined(boost: 2, eclipse: nil), 2)
        XCTAssertEqual(BoostMath.combined(boost: 1, eclipse: 0.5), 0.5)
        XCTAssertEqual(BoostMath.combined(boost: 1, eclipse: 0), 0.05, "Eclipse never goes fully black")
    }

    func testGammaScalingAndReadBack() {
        let table = GammaTable.linear(count: 5)
        let boosted = table.scaled(by: 2)
        XCTAssertEqual(boosted.red, [0, 0.5, 1, 1.5, 2])
        XCTAssertEqual(table.peak, 1)
        XCTAssertEqual(boosted.peak, 2)
    }

    func testResamplingKeepsTheCurve() {
        let table = GammaTable.linear(count: 1024)
        let small = table.resampled(to: 256)
        XCTAssertEqual(small.count, 256)
        XCTAssertEqual(small.red.first, 0)
        XCTAssertEqual(small.red.last!, 1, accuracy: 1e-6)
        XCTAssertTrue(small.looksLike(table))
        XCTAssertTrue(small.scaled(by: 1.45).looksLike(table.scaled(by: 1.45)))
        XCTAssertFalse(small.scaled(by: 1.45).looksLike(table))
    }

    func testHeadroomGateWaitsForTheHeadroomToSettle() {
        let t0 = Date(timeIntervalSince1970: 0)
        var gate = HeadroomGate(startedAt: t0)
        for (i, h) in [1.2, 1.6, 2.4, 4.0, 6.0].enumerated() { gate.observe(h, at: t0.addingTimeInterval(Double(i) * 0.25)) }
        XCTAssertNil(gate.headroom, "still rising")
        for i in 0..<6 { gate.observe(6.0, at: t0.addingTimeInterval(1.25 + Double(i) * 0.25)) }
        XCTAssertEqual(gate.headroom, 6.0)
        gate.observe(4.0, at: t0.addingTimeInterval(4))
        XCTAssertEqual(gate.headroom, 4.0, "follows the headroom once settled")
    }

    func testHeadroomGateGivesUpWithoutHDR() {
        let t0 = Date(timeIntervalSince1970: 0)
        var gate = HeadroomGate(startedAt: t0)
        gate.observe(1.0, at: t0)
        XCTAssertFalse(gate.failed)
        gate.observe(1.0, at: t0.addingTimeInterval(9))
        XCTAssertTrue(gate.failed)
        XCTAssertNil(gate.headroom)
    }
}

final class AutomationTests: XCTestCase {
    func testNothingPausesByDefault() {
        XCTAssertNil(Automation.pauseReason(rules: AutomationRules(), conditions: SystemConditions()))
    }

    func testBatteryRuleOnlyOnBattery() {
        var rules = AutomationRules()
        rules.pauseBelowBattery = true
        rules.batteryThreshold = 20
        var c = SystemConditions()
        c.batteryPercent = 10
        XCTAssertNil(Automation.pauseReason(rules: rules, conditions: c), "charging: keep going")
        c.onBattery = true
        XCTAssertEqual(Automation.pauseReason(rules: rules, conditions: c), .lowBattery(10))
        c.batteryPercent = 20
        XCTAssertNil(Automation.pauseReason(rules: rules, conditions: c))
    }

    func testPriorities() {
        var rules = AutomationRules()
        rules.pauseBelowBattery = true
        var c = SystemConditions()
        c.onBattery = true
        c.batteryPercent = 5
        c.lowPowerMode = true
        c.thermal = .critical
        XCTAssertEqual(Automation.pauseReason(rules: rules, conditions: c), .thermal)
        c.screensAsleep = true
        XCTAssertEqual(Automation.pauseReason(rules: rules, conditions: c), .screensAsleep)
        rules.pauseWhenHot = false
        c.screensAsleep = false
        XCTAssertEqual(Automation.pauseReason(rules: rules, conditions: c), .lowPowerMode)
        c.thermal = .fair
        rules.pauseWhenHot = true
        rules.pauseInLowPowerMode = false
        XCTAssertEqual(Automation.pauseReason(rules: rules, conditions: c), .lowBattery(5))
    }

    func testTurnOffDate() {
        var rules = AutomationRules()
        let start = Date(timeIntervalSince1970: 1000)
        XCTAssertNil(Automation.turnOffDate(rules: rules, enabledAt: start))
        rules.turnOffAfterTime = true
        rules.turnOffAfterMinutes = 15
        XCTAssertEqual(Automation.turnOffDate(rules: rules, enabledAt: start), start.addingTimeInterval(900))
    }
}

final class DisplayPolicyTests: XCTestCase {
    let builtIn = DisplayDescriptor(id: 1, uuid: "A", name: "Built-in", isBuiltIn: true, potentialHeadroom: 16)
    let external = DisplayDescriptor(id: 2, uuid: "B", name: "XDR", isBuiltIn: false, potentialHeadroom: 3.2)
    let sdr = DisplayDescriptor(id: 3, uuid: "C", name: "SDR", isBuiltIn: false, potentialHeadroom: 1)

    func testScopes() {
        XCTAssertTrue(DisplayPolicy.shouldBoost(builtIn, scope: .all, excluded: []))
        XCTAssertFalse(DisplayPolicy.shouldBoost(builtIn, scope: .externalOnly, excluded: []))
        XCTAssertTrue(DisplayPolicy.shouldBoost(external, scope: .externalOnly, excluded: []))
        XCTAssertFalse(DisplayPolicy.shouldBoost(external, scope: .builtInOnly, excluded: []))
        XCTAssertFalse(DisplayPolicy.shouldBoost(sdr, scope: .all, excluded: []), "no headroom, nothing to boost")
        XCTAssertFalse(DisplayPolicy.shouldBoost(builtIn, scope: .all, excluded: ["A"]))
    }

    func testLevels() {
        XCTAssertEqual(DisplayPolicy.level(for: external, synced: true, shared: 0.4, perDisplay: ["B": 0.9]), 0.4)
        XCTAssertEqual(DisplayPolicy.level(for: external, synced: false, shared: 0.4, perDisplay: ["B": 0.9]), 0.9)
        XCTAssertEqual(DisplayPolicy.level(for: builtIn, synced: false, shared: 0.4, perDisplay: ["B": 0.9]), 0.4)
    }
}

final class MiscTests: XCTestCase {
    func testColorTemperature() {
        let warm = ColorTemperature.rgb(kelvin: 2700)
        let cool = ColorTemperature.rgb(kelvin: 6500)
        XCTAssertEqual(warm.red, 1)
        XCTAssertLessThan(warm.blue, 0.7)
        XCTAssertGreaterThan(cool.blue, 0.95)
    }

    func testShortcut() {
        let s = Shortcut(keyCode: 11, modifiers: Shortcut.control | Shortcut.option)
        XCTAssertEqual(s.modifierSymbols, "⌃⌥")
        XCTAssertTrue(s.isUsable)
        XCTAssertFalse(Shortcut(keyCode: 11, modifiers: Shortcut.shift).isUsable)
    }
}
