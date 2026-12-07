import Foundation

/// RGB (0…1) of a light source at `kelvin`, for the ring light's tone (warm 2700 K … cool 6500 K).
public enum ColorTemperature {
    public static func rgb(kelvin: Double) -> (red: Double, green: Double, blue: Double) {
        let t = min(max(kelvin, 1000), 12000) / 100
        let red: Double = t <= 66 ? 255 : 329.698727446 * pow(t - 60, -0.1332047592)
        let green: Double = t <= 66 ? 99.4708025861 * log(t) - 161.1195681661 : 288.1221695283 * pow(t - 60, -0.0755148492)
        let blue: Double = t >= 66 ? 255 : (t <= 19 ? 0 : 138.5177312231 * log(t - 10) - 305.0447927307)
        func unit(_ v: Double) -> Double { min(max(v, 0), 255) / 255 }
        return (unit(red), unit(green), unit(blue))
    }
}

/// A global keyboard shortcut: a virtual key code and Carbon modifier flags (cmdKey, optionKey…).
public struct Shortcut: Codable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    // Carbon's modifier bits, repeated here so the core doesn't need Carbon.
    public static let command: UInt32 = 1 << 8
    public static let shift: UInt32 = 1 << 9
    public static let option: UInt32 = 1 << 11
    public static let control: UInt32 = 1 << 12

    /// ⌃⌥⇧⌘ in the order macOS menus show them.
    public var modifierSymbols: String {
        var s = ""
        if modifiers & Self.control != 0 { s += "⌃" }
        if modifiers & Self.option != 0 { s += "⌥" }
        if modifiers & Self.shift != 0 { s += "⇧" }
        if modifiers & Self.command != 0 { s += "⌘" }
        return s
    }

    /// A global shortcut needs at least one of ⌃⌥⌘ so it doesn't swallow ordinary typing.
    public var isUsable: Bool { modifiers & (Self.command | Self.option | Self.control) != 0 }
}
