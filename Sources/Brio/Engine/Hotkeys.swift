import AppKit
import BrioCore
import Carbon.HIToolbox
import Combine

/// Global shortcuts through Carbon hot keys: they work from any app without the Accessibility permission.
@MainActor
final class Hotkeys {
    static let shared = Hotkeys()
    private var refs: [EventHotKeyRef] = []
    private var actions: [UInt32: ShortcutAction] = [:]
    private var handler: EventHandlerRef?
    private var cancellables: Set<AnyCancellable> = []
    var onAction: ((ShortcutAction) -> Void)?
    /// While a recorder field listens, the shortcuts are released so pressing one records it instead of firing it.
    var suspended = false { didSet { register() } }

    private init() {}

    func start() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            let number = id.id
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let action = Hotkeys.shared.actions[number] { Hotkeys.shared.onAction?(action) }
                }
            }
            return noErr
        }, 1, &spec, nil, &handler)
        Preferences.shared.$shortcuts
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.register() }
            .store(in: &cancellables)
    }

    private func register() {
        for ref in refs { UnregisterEventHotKey(ref) }
        refs = []
        actions = [:]
        guard !suspended else { return }
        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let shortcut = Preferences.shared.shortcuts[action], shortcut.isUsable else { continue }
            let number = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x4272_696F), id: number) // "Brio"
            if RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref)
                actions[number] = action
            }
        }
    }
}

/// Key names on the current keyboard layout (AZERTY shows A where QWERTY shows Q).
@MainActor
enum KeyNames {
    private static let special: [UInt32: String] = [
        UInt32(kVK_Return): "↩", UInt32(kVK_Tab): "⇥", UInt32(kVK_Space): tr("Espace", "Space"), UInt32(kVK_Delete): "⌫",
        UInt32(kVK_Escape): "⎋", UInt32(kVK_ForwardDelete): "⌦", UInt32(kVK_LeftArrow): "←", UInt32(kVK_RightArrow): "→",
        UInt32(kVK_UpArrow): "↑", UInt32(kVK_DownArrow): "↓", UInt32(kVK_Home): "↖", UInt32(kVK_End): "↘",
        UInt32(kVK_PageUp): "⇞", UInt32(kVK_PageDown): "⇟",
        UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3", UInt32(kVK_F4): "F4", UInt32(kVK_F5): "F5",
        UInt32(kVK_F6): "F6", UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8", UInt32(kVK_F9): "F9", UInt32(kVK_F10): "F10",
        UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12", UInt32(kVK_F13): "F13", UInt32(kVK_F14): "F14", UInt32(kVK_F15): "F15",
    ]

    static func name(_ keyCode: UInt32) -> String {
        if let name = special[keyCode] { return name }
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "#\(keyCode)" }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer -> String in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return "#\(keyCode)" }
            var dead: UInt32 = 0
            var chars = [UniChar](repeating: 0, count: 4)
            var length = 0
            let status = UCKeyTranslate(layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, chars.count, &length, &chars)
            guard status == noErr, length > 0 else { return "#\(keyCode)" }
            return String(utf16CodeUnits: chars, count: length).uppercased()
        }
    }

    static func display(_ shortcut: Shortcut) -> String { shortcut.modifierSymbols + name(shortcut.keyCode) }

    static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.command) { m |= Shortcut.command }
        if flags.contains(.option) { m |= Shortcut.option }
        if flags.contains(.control) { m |= Shortcut.control }
        if flags.contains(.shift) { m |= Shortcut.shift }
        return m
    }
}
