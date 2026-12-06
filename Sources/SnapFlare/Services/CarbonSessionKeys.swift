import Carbon.HIToolbox

/// The drawer's session keys, registered as Carbon hot keys: the way the screenshot sessions take
/// Esc and Space. No permission is needed (ADR-017).
///
/// One handler for presses and releases serves every key registered here. It answers only for
/// the keys of this class and passes everything else on, so the handlers of `HotKey` still get
/// the presses of the capture shortcuts: Carbon stops asking handlers when one says it has
/// handled the event.
@MainActor
final class CarbonSessionKeys: SessionKeyBackend {
    /// Four-character code 'SNDK', which marks the hot keys of the drawer's session. `HotKey`
    /// uses 'SNAP'.
    nonisolated static let signature: OSType = 0x534E_444B

    var onEvent: (@MainActor (_ id: UInt32, _ pressed: Bool) -> Void)?

    private let held = Held()

    func register(_ binding: HotKeyBinding, id: UInt32) -> Bool {
        guard installHandler() else { return false }
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            binding.keyCode, binding.modifiers.carbonMask,
            EventHotKeyID(signature: Self.signature, id: id), GetApplicationEventTarget(), 0,
            &reference)
        guard status == noErr, let reference else { return false }
        held.keys[id] = reference
        return true
    }

    func unregister(id: UInt32) {
        guard let reference = held.keys.removeValue(forKey: id) else { return }
        UnregisterEventHotKey(reference)
    }

    /// Installed with the first key and kept for as long as this object lives.
    private func installHandler() -> Bool {
        guard held.handler == nil else { return true }
        var types = [
            EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        let status = InstallEventHandler(
            GetApplicationEventTarget(), sessionKeyEvent, types.count, &types,
            Unmanaged.passUnretained(self).toOpaque(), &held.handler)
        return status == noErr
    }
}

/// What the system holds for the keys. Releasing it unregisters every key and removes the
/// handler, so none of them outlives the object they call.
private final class Held: @unchecked Sendable {
    var keys: [UInt32: EventHotKeyRef] = [:]
    var handler: EventHandlerRef?

    deinit {
        for reference in keys.values { UnregisterEventHotKey(reference) }
        if let handler { RemoveEventHandler(handler) }
    }
}

/// Carbon calls this on the main thread for each press and release of a hot key in the app.
private func sessionKeyEvent(
    _ nextHandler: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
        MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
    // Not one of this class's keys: another handler's.
    guard status == noErr, hotKeyID.signature == CarbonSessionKeys.signature else {
        return OSStatus(eventNotHandledErr)
    }

    let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
    let keys = Unmanaged<CarbonSessionKeys>.fromOpaque(userData).takeUnretainedValue()
    MainActor.assumeIsolated { keys.onEvent?(hotKeyID.id, pressed) }
    return noErr
}
