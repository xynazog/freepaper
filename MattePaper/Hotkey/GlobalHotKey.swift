import Carbon.HIToolbox
import AppKit

/// A system-wide hotkey registered via Carbon's `RegisterEventHotKey`.
///
/// Why Carbon and not `NSEvent.addGlobalMonitorForEvents`? Carbon hotkeys work
/// **without** the Accessibility permission and are delivered even when our app
/// isn't frontmost — exactly what we want for a menu-bar toggle. The Carbon
/// Event Manager API is still fully supported for this single purpose.
final class GlobalHotKey {

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private let handler: () -> Void

    // A unique signature/id so the dispatcher can route events to us.
    private static let signature: OSType = {
        // 'MPpr'
        let chars: [UInt8] = Array("MPpr".utf8)
        return chars.reduce(0) { ($0 << 8) + OSType($1) }
    }()
    private let hotKeyID = EventHotKeyID(signature: GlobalHotKey.signature, id: 1)

    /// Register `keyCode` + `modifiers` (Carbon modifier mask, e.g.
    /// `UInt32(cmdKey | optionKey)`). Calls `handler` on the main queue when hit.
    init?(keyCode: UInt32, modifiers: UInt32, handler: @escaping () -> Void) {
        self.handler = handler

        // Install one app-level handler for hotkey-pressed events.
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData, let event else { return noErr }
                var firedID = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &firedID
                )
                let instance = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                if firedID.signature == instance.hotKeyID.signature,
                   firedID.id == instance.hotKeyID.id {
                    DispatchQueue.main.async { instance.handler() }
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandler
        )
        guard installStatus == noErr else { return nil }

        let registerStatus = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        guard registerStatus == noErr else {
            if let eventHandler { RemoveEventHandler(eventHandler) }
            return nil
        }
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }
}

/// Default toggle binding: ⌥⌘P (Option-Command-P). `kVK_ANSI_P` = 35.
enum DefaultHotKey {
    static let keyCode = UInt32(kVK_ANSI_P)
    static let modifiers = UInt32(cmdKey | optionKey)
    static let displayString = "⌥⌘P"
}
