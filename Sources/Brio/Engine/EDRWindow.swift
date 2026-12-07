import AppKit
import Metal
import QuartzCore

/// A Metal layer marked as extended-range content. Its presence on screen makes macOS raise the panel's backlight
/// and open the HDR headroom, even though it draws nothing visible.
final class EDRLayerView: NSView {
    private static let device = MTLCreateSystemDefaultDevice()
    private static let queue = device?.makeCommandQueue()

    private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        layer.device = Self.device
        layer.pixelFormat = .rgba16Float
        layer.wantsExtendedDynamicRangeContent = true
        layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        layer.isOpaque = false
        layer.framebufferOnly = true
        return layer
    }

    /// Fills the layer with `value` on every channel (alpha 0 draws nothing visible).
    @discardableResult
    func fill(value: Double, alpha: Double) -> Bool {
        guard let metalLayer, let queue = Self.queue else { return false }
        let scale = window?.backingScaleFactor ?? 2
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = CGSize(width: 2, height: 2)
        guard let drawable = metalLayer.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return false }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: value, green: value, blue: value, alpha: alpha)
        buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        buffer.present(drawable)
        buffer.commit()
        return true
    }
}

/// A one-point, transparent, click-through window in a corner of one display, on every Space (full-screen apps
/// included), holding an `EDRLayerView` that keeps the HDR headroom open.
final class EDRWindow: NSWindow {
    let edrView: EDRLayerView
    let displayID: CGDirectDisplayID

    init(displayID: CGDirectDisplayID) {
        self.displayID = displayID
        edrView = EDRLayerView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        level = .screenSaver
        sharingType = .none
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        contentView = edrView
        reposition()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func reposition() {
        guard let screen = DisplayCatalog.screen(for: displayID) else { return }
        let frame = NSRect(x: screen.frame.maxX - 1, y: screen.frame.maxY - 1, width: 1, height: 1)
        setFrame(frame, display: false)
        edrView.frame = NSRect(origin: .zero, size: frame.size)
    }

    func show() { orderFrontRegardless() }
}
