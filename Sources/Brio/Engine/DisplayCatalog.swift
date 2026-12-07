import AppKit
import BrioCore

/// Reads the connected screens.
@MainActor
enum DisplayCatalog {
    static func id(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    static func screen(for id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { Self.id(of: $0) == id }
    }

    static func uuid(of id: CGDirectDisplayID) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let string = CFUUIDCreateString(nil, uuid) as String? else { return "display-\(id)" }
        return string
    }

    static func current() -> [DisplayDescriptor] {
        NSScreen.screens.compactMap { screen in
            guard let id = id(of: screen) else { return nil }
            return DisplayDescriptor(id: id, uuid: uuid(of: id), name: screen.localizedName,
                                     isBuiltIn: CGDisplayIsBuiltin(id) != 0,
                                     potentialHeadroom: Double(screen.maximumPotentialExtendedDynamicRangeColorComponentValue))
        }
        .sorted { ($0.isBuiltIn ? 0 : 1, $0.name) < ($1.isBuiltIn ? 0 : 1, $1.name) }
    }

    /// The headroom macOS has opened on the screen right now (1 = SDR only).
    static func headroom(of id: CGDirectDisplayID) -> Double {
        screen(for: id).map { Double($0.maximumExtendedDynamicRangeColorComponentValue) } ?? 1
    }
}
