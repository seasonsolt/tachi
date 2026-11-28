import Carbon
import Foundation

// MARK: - Global Hotkey Manager (Option + Space via Carbon RegisterEventHotKey)
// Carbon RegisterEventHotKey works out-of-the-box without requiring macOS Accessibility permission.

@MainActor
final class GlobalHotkeyManager {
    static let shared = GlobalHotkeyManager()

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?
    private(set) var lastRegistrationStatus: OSStatus = noErr

    func registerOptionSpace(handler: @escaping () -> Void) {
        register(preset: .optionSpace, handler: handler)
    }

    func register(preset: GlobalHotkeyPreset, handler: @escaping () -> Void) {
        unregister()
        onTrigger = handler

        guard let binding = Self.carbonBinding(for: preset) else {
            lastRegistrationStatus = noErr
            return
        }

        // Use GetEventDispatcherTarget() so global hotkeys work reliably for LSUIElement
        // menu bar apps even when another application is frontmost.
        let target = GetEventDispatcherTarget()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            target,
            { _, eventRef, userData -> OSStatus in
                guard let userData, let eventRef else { return noErr }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr, hotKeyID.id == 1 else { return noErr }
                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    manager.onTrigger?()
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )

        guard installStatus == noErr else {
            lastRegistrationStatus = installStatus
            NSLog("[GlobalHotkey] Failed to install event handler: \(installStatus)")
            return
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x54414348), id: 1) // 'TACH'
        let regStatus = RegisterEventHotKey(
            binding.keyCode,
            binding.modifiers,
            hotKeyID,
            target,
            0,
            &hotKeyRef
        )
        lastRegistrationStatus = regStatus

        if regStatus != noErr {
            NSLog("[GlobalHotkey] Failed to register \(preset.shortLabel): \(regStatus)")
        } else {
            NSLog("[GlobalHotkey] Registered \(preset.shortLabel) cleanly")
        }
    }

    nonisolated static func carbonBinding(for preset: GlobalHotkeyPreset) -> (keyCode: UInt32, modifiers: UInt32)? {
        switch preset {
        case .optionSpace:
            return (UInt32(kVK_Space), UInt32(optionKey))
        case .controlSpace:
            return (UInt32(kVK_Space), UInt32(controlKey))
        case .optionCommandSpace:
            return (UInt32(kVK_Space), UInt32(optionKey | cmdKey))
        case .shiftCommandD:
            return (UInt32(kVK_ANSI_D), UInt32(shiftKey | cmdKey))
        case .disabled:
            return nil
        }
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }
}
