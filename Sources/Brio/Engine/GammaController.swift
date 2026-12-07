import AppKit
import BrioCore

/// Scales display transfer tables, remembering each display's own table to put it back exactly.
/// macOS also restores every table changed by a process when that process quits or crashes.
@MainActor
final class GammaController {
    /// Boosted tables are written with this many samples (see `GammaTable.resampled(to:)`).
    static let boostSamples = 256

    private var baselines: [CGDirectDisplayID: GammaTable] = [:]
    private var applied: [CGDirectDisplayID: GammaTable] = [:]

    func read(_ id: CGDirectDisplayID) -> GammaTable? {
        let capacity = CGDisplayGammaTableCapacity(id)
        guard capacity > 1 else { return nil }
        var r = [CGGammaValue](repeating: 0, count: Int(capacity)), g = r, b = r
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(id, capacity, &r, &g, &b, &count) == .success, count > 1 else { return nil }
        let n = Int(count)
        return GammaTable(red: Array(r.prefix(n)), green: Array(g.prefix(n)), blue: Array(b.prefix(n)))
    }

    func isModified(_ id: CGDirectDisplayID) -> Bool { applied[id] != nil }

    /// Scales the display's own table by `factor`; 1 puts it back.
    @discardableResult
    func apply(factor: Double, to id: CGDirectDisplayID) -> Bool {
        if abs(factor - 1) < 0.002 {
            restore(id)
            return true
        }
        if baselines[id] == nil {
            guard let current = read(id) else { return false }
            baselines[id] = current
        }
        guard let baseline = baselines[id] else { return false }
        let table = baseline.resampled(to: Self.boostSamples).scaled(by: factor)
        guard write(table, to: id) else { return false }
        applied[id] = table
        return true
    }

    func restore(_ id: CGDirectDisplayID) {
        guard applied[id] != nil else { return }
        if let baseline = baselines[id] { _ = write(baseline, to: id) }
        applied[id] = nil
        baselines[id] = nil
    }

    func restoreAll() {
        for id in Array(applied.keys) { restore(id) }
        applied = [:]
    }

    /// Something else (a display wake, ColorSync, another app) replaced our table: adopt the new one as the
    /// display's own and report it so the boost is applied on top of it again.
    func detectDrift(_ id: CGDirectDisplayID) -> Bool {
        guard let mine = applied[id], let current = read(id) else { return false }
        guard !current.looksLike(mine) else { return false }
        if current.peak > 1.001 {
            // Someone left a boosted table behind: never stack a boost on a boost.
            CGDisplayRestoreColorSyncSettings()
            baselines[id] = read(id)
        } else {
            baselines[id] = current
        }
        applied[id] = nil
        return true
    }

    func prune(keeping ids: Set<CGDirectDisplayID>) {
        for id in applied.keys where !ids.contains(id) { applied[id] = nil }
        for id in baselines.keys where !ids.contains(id) { baselines[id] = nil }
    }

    private func write(_ table: GammaTable, to id: CGDirectDisplayID) -> Bool {
        CGSetDisplayTransferByTable(id, UInt32(table.count), table.red, table.green, table.blue) == .success
    }
}
