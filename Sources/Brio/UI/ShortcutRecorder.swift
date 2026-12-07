import AppKit
import BrioCore
import SwiftUI

/// Click, then press a shortcut with ⌃, ⌥ or ⌘. ⌫ clears it, ⎋ cancels.
struct ShortcutRecorder: NSViewRepresentable {
    @Binding var shortcut: Shortcut?

    func makeNSView(context: Context) -> ShortcutField { ShortcutField() }

    func updateNSView(_ field: ShortcutField, context: Context) {
        if let shortcut {
            field.display = MainActor.assumeIsolated { KeyNames.display(shortcut) }
        } else {
            field.display = tr("Aucun", "None")
        }
        field.onChange = { shortcut = $0 }
    }
}

final class ShortcutField: NSView {
    var display = "" { didSet { needsDisplay = true } }
    var onChange: ((Shortcut?) -> Void)?
    private var recording = false {
        didSet {
            needsDisplay = true
            MainActor.assumeIsolated { Hotkeys.shared.suspended = recording }
        }
    }

    override var intrinsicContentSize: NSSize { NSSize(width: 120, height: 24) }
    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        recording = true
        window?.makeFirstResponder(self)
    }

    override func resignFirstResponder() -> Bool {
        recording = false
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard recording else { return super.performKeyEquivalent(with: event) }
        keyDown(with: event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard recording else { return super.keyDown(with: event) }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 53 && flags.isEmpty { recording = false; return } // ⎋
        if (event.keyCode == 51 || event.keyCode == 117) && flags.isEmpty { onChange?(nil); recording = false; return }
        let shortcut = Shortcut(keyCode: UInt32(event.keyCode), modifiers: MainActor.assumeIsolated { KeyNames.carbonModifiers(flags) })
        guard shortcut.isUsable else { NSSound.beep(); return }
        onChange?(shortcut)
        recording = false
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        (recording ? NSColor.controlAccentColor.withAlphaComponent(0.15) : NSColor.controlBackgroundColor).setFill()
        path.fill()
        (recording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        path.stroke()
        let text = recording ? tr("Raccourci…", "Shortcut…") : display
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: recording ? NSColor.controlAccentColor : NSColor.labelColor,
        ])
        let size = string.size()
        string.draw(at: CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}
