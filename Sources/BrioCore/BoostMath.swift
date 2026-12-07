import Foundation

/// A display's transfer table: one curve per channel, as Quartz Display Services reads and writes them.
public struct GammaTable: Equatable, Sendable {
    public var red: [Float]
    public var green: [Float]
    public var blue: [Float]

    public init(red: [Float], green: [Float], blue: [Float]) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// The identity curve with `count` samples.
    public static func linear(count: Int) -> GammaTable {
        let n = max(count, 2)
        let ramp = (0..<n).map { Float($0) / Float(n - 1) }
        return GammaTable(red: ramp, green: ramp, blue: ramp)
    }

    public var count: Int { min(red.count, green.count, blue.count) }

    /// Every sample multiplied by `factor`. Above 1 this lifts SDR content into the HDR headroom; below 1 it dims.
    public func scaled(by factor: Double) -> GammaTable {
        let f = Float(max(0, factor))
        return GammaTable(red: red.map { $0 * f }, green: green.map { $0 * f }, blue: blue.map { $0 * f })
    }

    /// The same curves with `count` evenly spaced samples (linear interpolation).
    ///
    /// Boosted tables are written with 256 samples: the display driver keeps values above 1.0 in a 256-entry table but
    /// clamps them to 1.0 in a 1024-entry one (measured on macOS 27, M1 Pro XDR), which would burn the highlights.
    public func resampled(to count: Int) -> GammaTable {
        func resample(_ values: [Float]) -> [Float] {
            guard values.count > 1, count > 1 else { return values }
            return (0..<count).map { i in
                let x = Double(i) / Double(count - 1) * Double(values.count - 1)
                let lo = Int(x.rounded(.down)), hi = min(lo + 1, values.count - 1)
                let t = Float(x - Double(lo))
                return values[lo] * (1 - t) + values[hi] * t
            }
        }
        return GammaTable(red: resample(red), green: resample(green), blue: resample(blue))
    }

    /// The red/green/blue values at `fraction` (0…1) of the input range.
    public func sample(at fraction: Double) -> (Float, Float, Float) {
        let one = resampledPoint(fraction)
        return (one(red), one(green), one(blue))
    }

    private func resampledPoint(_ fraction: Double) -> ([Float]) -> Float {
        { values in
            guard values.count > 1 else { return values.first ?? 0 }
            let x = min(max(fraction, 0), 1) * Double(values.count - 1)
            let lo = Int(x.rounded(.down)), hi = min(lo + 1, values.count - 1)
            let t = Float(x - Double(lo))
            return values[lo] * (1 - t) + values[hi] * t
        }
    }

    /// Whether `other` (of any sample count) has the same curves within `tolerance`, checked at a few points.
    public func looksLike(_ other: GammaTable, tolerance: Float = 0.02) -> Bool {
        for f in [0.25, 0.5, 0.75, 1.0] {
            let a = sample(at: f), b = other.sample(at: f)
            if abs(a.0 - b.0) > tolerance || abs(a.1 - b.1) > tolerance || abs(a.2 - b.2) > tolerance { return false }
        }
        return true
    }

    /// Whether two tables match within `tolerance` (tables come back with rounding).
    public func matches(_ other: GammaTable, tolerance: Float = 0.004) -> Bool {
        guard count == other.count, count > 0 else { return false }
        for i in 0..<count {
            if abs(red[i] - other.red[i]) > tolerance || abs(green[i] - other.green[i]) > tolerance
                || abs(blue[i] - other.blue[i]) > tolerance {
                return false
            }
        }
        return true
    }

    /// The largest value of the brightest sample, 1 for a neutral table.
    public var peak: Float { max(red.last ?? 0, green.last ?? 0, blue.last ?? 0) }
}

public enum BoostMath {
    /// The display transfer table works on gamma-encoded values: multiplying the table by `f` multiplies the light
    /// the panel emits by about `f^2.2` (×1.37 in the table ≈ twice the light).
    public static let encodingGamma = 2.2
    /// SDR white of an XDR panel on its 1600-nit preset at full system brightness.
    public static let sdrWhiteNits = 500.0
    /// What an XDR panel shows at most: ≈1000 nits held full-screen, 1600 nits in highlights.
    public static let peakNits = 1600.0
    public static let sustainedNits = 1000.0

    /// The light multiplier produced by a table factor.
    public static func luminanceGain(tableFactor: Double) -> Double { pow(max(tableFactor, 0), encodingGamma) }

    /// The table factor that produces a light multiplier.
    public static func tableFactor(luminanceGain: Double) -> Double { pow(max(luminanceGain, 0), 1 / encodingGamma) }

    /// The table factor reaching `nits` at full system brightness.
    public static func tableFactor(nits: Double) -> Double { tableFactor(luminanceGain: nits / sdrWhiteNits) }

    /// The choices offered for 100 %, in nits at full system brightness.
    public static let ceilingPresets: [Double] = [800, 1000, 1200, 1600]
    /// ≈1200 nits: much brighter while light tones stay distinct (table ×1.49); ×2 in the table merged them.
    public static let defaultCeiling = tableFactor(nits: 1200)
    public static let maximumCeiling = tableFactor(nits: peakNits)

    /// The closest preset to a stored table factor, as a table factor.
    public static func snappedCeiling(_ ceiling: Double) -> Double {
        let nits = ceilingPresets.min { abs(tableFactor(nits: $0) - ceiling) < abs(tableFactor(nits: $1) - ceiling) } ?? 1200
        return tableFactor(nits: nits)
    }

    /// The table factor asked for at `level` (0…1) with the user's `ceiling`, spread evenly in light.
    public static func targetFactor(level: Double, ceiling: Double = defaultCeiling) -> Double {
        let l = min(max(level, 0), 1)
        let maxGain = luminanceGain(tableFactor: min(max(ceiling, 1), maximumCeiling))
        return tableFactor(luminanceGain: 1 + l * (maxGain - 1))
    }

    /// What can be applied: never more light than the headroom macOS has opened, or highlights would clip.
    public static func usableFactor(target: Double, headroom: Double) -> Double {
        min(target, tableFactor(luminanceGain: max(1, headroom)))
    }

    /// One step of the fade between the applied factor and the goal (`rate` of the gap per tick, snapping at the end).
    public static func step(from current: Double, to goal: Double, rate: Double = 0.3) -> Double {
        let next = current + (goal - current) * rate
        return abs(goal - next) < 0.004 ? goal : next
    }

    /// Final factor combining the boost (≥ 1) and the Eclipse dimming (0 < dim ≤ 1).
    public static func combined(boost: Double, eclipse: Double?) -> Double {
        boost * (eclipse.map { min(max($0, 0.05), 1) } ?? 1)
    }

    /// Extra light in percent for a table factor (×1.37 → +100 %).
    public static func extraPercent(factor: Double) -> Int { Int(((luminanceGain(tableFactor: factor) - 1) * 100).rounded()) }

    /// Brightness of white at full system brightness, in nits, for a table factor (the panel's peak at most).
    public static func approximateNits(factor: Double) -> Int {
        Int(min(sdrWhiteNits * luminanceGain(tableFactor: factor), peakNits).rounded(.toNearestOrAwayFromZero) / 10) * 10
    }
}
