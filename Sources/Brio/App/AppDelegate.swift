import AppKit
import BrioCore
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let prefs = Preferences.shared
    private let engine = BrightnessEngine.shared
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // What the boost does when Brio opens. After an update it simply stays as it was.
        let afterUpdate = UserDefaults.standard.bool(forKey: UpdateKeys.relaunchedByUpdate)
        UserDefaults.standard.removeObject(forKey: UpdateKeys.relaunchedByUpdate)
        if !afterUpdate {
            switch prefs.launchBehavior {
            case .launchAndEnable: prefs.enabled = prefs.onboardingCompleted
            case .launchDisabled: prefs.enabled = false
            case .doNotLaunch: break // keep the last state
            }
        }
        Self.applyDockIcon(prefs.showDockIcon)

        engine.start()
        Automations.shared.start()
        RingLight.shared.start()
        Hotkeys.shared.onAction = { [weak self] in self?.perform($0) }
        Hotkeys.shared.start()
        setUpStatusItem()

        // Put the screens back if Brio is stopped from the outside (kill, logout).
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            signalSources.append(source)
        }

        if !prefs.onboardingCompleted { showOnboarding() }
        announceUpdateIfNeeded()
        Updater.shared.startAutomaticChecks()
    }

    private var signalSources: [DispatchSourceSignal] = []

    /// Shows the indicator once after a new version starts for the first time.
    private func announceUpdateIfNeeded() {
        let current = Updater.shared.currentVersion
        let defaults = UserDefaults.standard
        defer { defaults.set(current, forKey: UpdateKeys.lastRunVersion) }
        guard let last = defaults.string(forKey: UpdateKeys.lastRunVersion), last != current,
              let old = AppVersion(last), let new = AppVersion(current), new > old else { return }
        Indicator.shared.show(.updated(version: current))
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.shutdown()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { handle(url) }
    }

    static func applyDockIcon(_ show: Bool) {
        NSApp.setActivationPolicy(show ? .regular : .accessory)
    }

    // MARK: - Actions

    func perform(_ action: ShortcutAction) {
        switch action {
        case .toggle:
            prefs.enabled.toggle()
            Indicator.shared.show(.boost(on: prefs.enabled, factor: BoostMath.targetFactor(level: prefs.level, ceiling: prefs.ceiling)))
        case .brighter, .dimmer:
            let step = action == .brighter ? 0.1 : -0.1
            prefs.level = min(max(((prefs.level + step) * 10).rounded() / 10, 0), 1)
            if !prefs.enabled && action == .brighter { prefs.enabled = true }
            Indicator.shared.show(.level(prefs.level))
        case .eclipse:
            prefs.eclipseEnabled.toggle()
            Indicator.shared.show(.eclipse(on: prefs.eclipseEnabled))
        case .ringLight:
            prefs.ringLightEnabled.toggle()
            Indicator.shared.show(.ringLight(on: prefs.ringLightEnabled))
        }
    }

    /// brio://on, off, toggle, brighter, dimmer, eclipse, ringlight, level?value=0.6, settings
    private func handle(_ url: URL) {
        guard url.scheme == "brio" else { return }
        let command = (url.host ?? url.path).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        switch command {
        case "on": prefs.enabled = true
        case "off": prefs.enabled = false
        case "toggle": perform(.toggle)
        case "brighter": perform(.brighter)
        case "dimmer": perform(.dimmer)
        case "eclipse": perform(.eclipse)
        case "ringlight": perform(.ringLight)
        case "level":
            let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "value" }?.value
            if let v = value.flatMap(Double.init) { prefs.level = min(max(v > 1 ? v / 100 : v, 0), 1) }
        case "settings": showSettings()
        case "update":
            // Check now and install a newer version if there is one.
            SettingsNavigation.shared.tab = .updates
            showSettings()
            Task {
                await Updater.shared.check(userInitiated: true)
                if Updater.shared.availableRelease != nil { await Updater.shared.install() }
            }
        default: break
        }
    }

    // MARK: - Menu bar

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusItemClicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        popover.behavior = .transient
        popover.animates = true
        let host = NSHostingController(rootView: MenuView(
            openSettings: { [weak self] in self?.popover.performClose(nil); self?.showSettings() },
            quit: { NSApp.terminate(nil) }))
        // The popover follows the panel's height as rows appear (Eclipse and ring light sliders).
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        Publishers.CombineLatest(prefs.$enabled, engine.$status)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in self?.updateStatusIcon() }
            .store(in: &cancellables)
        updateStatusIcon()
    }

    private func updateStatusIcon() {
        let boosting = prefs.enabled && engine.pauseReason == nil && engine.isBoostingAnywhere
        let name = boosting ? "sun.max.fill" : (prefs.enabled ? "sun.max" : "sun.min")
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Brio")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = boosting ? tr("Brio : actif", "Brio: on") : tr("Brio : inactif", "Brio: off")
    }

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        // ⌥-click or right-click switches the boost without opening the panel.
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.option) == true {
            perform(.toggle)
            return
        }
        if popover.isShown {
            popover.performClose(nil)
        } else if let button = statusItem.button {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    // MARK: - Windows

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 580),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = tr("Réglages de Brio", "Brio Settings")
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: SettingsView())
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showOnboarding() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 600), styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: OnboardingView(finish: { [weak self] in self?.finishOnboarding() }))
        window.center()
        onboardingWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func finishOnboarding() {
        prefs.onboardingCompleted = true
        LoginItem.apply(prefs.launchBehavior)
        prefs.enabled = true
        onboardingWindow?.close()
        onboardingWindow = nil
        Indicator.shared.show(.boost(on: true, factor: BoostMath.targetFactor(level: prefs.level, ceiling: prefs.ceiling)))
    }
}
