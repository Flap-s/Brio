import AppKit
import SwiftUI

/// `Brio --snapshot <directory>` renders the menu, the settings and the welcome window to PNG files, in French and
/// English, to review the layout without touching the screen's brightness.
@MainActor
enum Snapshot {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--snapshot"), index + 1 < args.count else { return }
        let directory = URL(fileURLWithPath: args[index + 1])
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        BrightnessEngine.shared.refreshDisplaysForSnapshot()
        let saved = Localization.shared.language
        for language in [AppLanguage.french, .english] {
            Localization.shared.language = language
            let suffix = language == .french ? "fr" : "en"
            render(MenuView(), size: CGSize(width: 320, height: 0), to: directory.appendingPathComponent("menu-\(suffix).png"))
            for tab in SettingsTab.allCases {
                SettingsNavigation.shared.tab = tab
                render(SettingsView(), size: CGSize(width: 860, height: 640), to: directory.appendingPathComponent("settings-\(suffix)-\(tab.rawValue).png"))
            }
            render(OnboardingView(), size: CGSize(width: 520, height: 640), to: directory.appendingPathComponent("onboarding-\(suffix).png"))
        }
        Localization.shared.language = saved
        exit(0)
    }

    private static func render<V: View>(_ view: V, size: CGSize, to url: URL) {
        // A height of 0 means "as tall as the content".
        var size = size
        if size.height == 0 {
            let probe = NSHostingView(rootView: view.frame(width: size.width))
            size.height = probe.fittingSize.height
        }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .aqua)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height)
            .background(Color(nsColor: .windowBackgroundColor)))
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
