import Foundation

/// Which screens the boost is allowed on.
public enum DisplayScope: String, CaseIterable, Codable, Sendable {
    case all, builtInOnly, externalOnly
}

/// A connected screen as Brio sees it.
public struct DisplayDescriptor: Equatable, Sendable, Identifiable {
    public var id: UInt32
    /// Stable across reconnections and reboots (CGDisplay UUID), used to remember per-screen choices.
    public var uuid: String
    public var name: String
    public var isBuiltIn: Bool
    /// The headroom macOS could open on this screen (1 = no HDR, ~1 on an XDR panel set to a 500-nit preset).
    public var potentialHeadroom: Double

    public init(id: UInt32, uuid: String, name: String, isBuiltIn: Bool, potentialHeadroom: Double) {
        self.id = id
        self.uuid = uuid
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.potentialHeadroom = potentialHeadroom
    }

    /// The panel can go past SDR white at all.
    public var supportsBoost: Bool { potentialHeadroom > 1.05 }
}

public enum DisplayPolicy {
    public static func isInScope(_ display: DisplayDescriptor, scope: DisplayScope) -> Bool {
        switch scope {
        case .all: true
        case .builtInOnly: display.isBuiltIn
        case .externalOnly: !display.isBuiltIn
        }
    }

    /// Whether the boost should run on `display`.
    public static func shouldBoost(_ display: DisplayDescriptor, scope: DisplayScope, excluded: Set<String>) -> Bool {
        display.supportsBoost && isInScope(display, scope: scope) && !excluded.contains(display.uuid)
    }

    /// The level for a display: the shared one when levels are synced, else its own (or the shared one as default).
    public static func level(for display: DisplayDescriptor, synced: Bool, shared: Double, perDisplay: [String: Double]) -> Double {
        synced ? shared : (perDisplay[display.uuid] ?? shared)
    }
}
