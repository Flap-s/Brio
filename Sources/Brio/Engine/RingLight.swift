import AppKit
import BrioCore
import Combine

/// A soft white frame around every screen to light your face in video calls.
@MainActor
final class RingLight {
    static let shared = RingLight()
    private let prefs = Preferences.shared
    private var windows: [CGDirectDisplayID: NSWindow] = [:]
    private var cancellables: Set<AnyCancellable> = []

    private init() {}

    func start() {
        Publishers.CombineLatest3(prefs.$ringLightEnabled, prefs.$ringThickness, prefs.$ringKelvin)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
    }

    private func rebuild() {
        for window in windows.values { window.orderOut(nil) }
        windows = [:]
        update()
    }

    func update() {
        guard prefs.ringLightEnabled else {
            for window in windows.values { window.orderOut(nil) }
            windows = [:]
            return
        }
        for screen in NSScreen.screens {
            guard let id = DisplayCatalog.id(of: screen) else { continue }
            let window = windows[id] ?? makeWindow()
            window.setFrame(screen.frame, display: false)
            (window.contentView as? RingLightView)?.configure(thickness: prefs.ringThickness, kelvin: prefs.ringKelvin)
            window.orderFrontRegardless()
            windows[id] = window
        }
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.contentView = RingLightView()
        return window
    }
}

final class RingLightView: NSView {
    private let ring = CAShapeLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        ring.fillRule = .evenOdd
        layer?.addSublayer(ring)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var thickness: CGFloat = 60
    private var kelvin: Double = 4800

    func configure(thickness: Double, kelvin: Double) {
        self.thickness = thickness
        self.kelvin = kelvin
        needsLayout = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.frame = bounds
        let path = CGMutablePath()
        path.addRect(bounds)
        let inner = bounds.insetBy(dx: thickness, dy: thickness)
        if inner.width > 0, inner.height > 0 {
            path.addRoundedRect(in: inner, cornerWidth: min(thickness, 40), cornerHeight: min(thickness, 40))
        }
        ring.path = path
        let c = ColorTemperature.rgb(kelvin: kelvin)
        ring.fillColor = CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: 1)
        CATransaction.commit()
    }
}
