import AppKit

/// Other apps that also drive the HDR headroom or the gamma tables: running both makes the picture flicker or blow out.
@MainActor
enum Conflicts {
    private static let names = ["BrightIntosh", "Lunar", "f.lux", "Iris", "BetterDisplay"]

    static func running() -> [String] {
        let me = Bundle.main.bundleIdentifier
        let found = NSWorkspace.shared.runningApplications.compactMap { app -> String? in
            guard app.bundleIdentifier != me, let name = app.localizedName else { return nil }
            return names.first { name.caseInsensitiveCompare($0) == .orderedSame }
        }
        return Array(Set(found)).sorted()
    }
}
