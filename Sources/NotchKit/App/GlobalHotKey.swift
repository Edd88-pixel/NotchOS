import Carbon.HIToolbox

enum HotKeyPreset: String, CaseIterable, Identifiable {
    case none
    case controlOptionN
    case controlOptionSpace
    case commandShiftN

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Aucun"
        case .controlOptionN: "⌃⌥N"
        case .controlOptionSpace: "⌃⌥Espace"
        case .commandShiftN: "⇧⌘N"
        }
    }

    fileprivate var keyCode: UInt32? {
        switch self {
        case .none: nil
        case .controlOptionN, .commandShiftN: UInt32(kVK_ANSI_N)
        case .controlOptionSpace: UInt32(kVK_Space)
        }
    }

    fileprivate var modifiers: UInt32 {
        switch self {
        case .none: 0
        case .controlOptionN, .controlOptionSpace: UInt32(controlKey | optionKey)
        case .commandShiftN: UInt32(cmdKey | shiftKey)
        }
    }
}

/// System-wide shortcut through the Carbon hot key API, which needs no
/// Accessibility permission and costs nothing until the keys are pressed.
final class GlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { hotKey.action() }
            return noErr
        }, 1, &spec, context, &handlerRef)
    }

    /// Replaces the registered shortcut. Returns false when the system refuses
    /// it, typically because another application already owns the combination.
    @discardableResult
    func register(_ preset: HotKeyPreset) -> Bool {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        guard let keyCode = preset.keyCode else { return true }
        let id = EventHotKeyID(signature: OSType(0x4E4F5443), id: 1) // "NOTC"
        let status = RegisterEventHotKey(keyCode, preset.modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef)
        return status == noErr
    }
}
