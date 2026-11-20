import Carbon.HIToolbox

/// One global hot key, backed by Carbon's `RegisterEventHotKey`.
///
/// Carbon hot keys need no Accessibility permission. macOS does not tell an app whether another
/// app already uses a combination, so a successful registration is not proof that every press
/// reaches this app. Registration errors are reported, and `SystemShortcuts` finds conflicts with
/// shortcuts owned by macOS itself.
@MainActor
final class HotKey {
    enum Failure: Error, Equatable {
        case handlerInstallFailed(OSStatus)
        /// `RegisterEventHotKey` refused. Registering a combination that this app already holds
        /// fails with `eventHotKeyExistsErr`.
        case registrationFailed(OSStatus)
    }

    /// The registered binding, or nil while nothing is registered.
    private(set) var binding: HotKeyBinding?

    private let handler: @MainActor () -> Void
    private var registration: Registration?
    private static var lastID: UInt32 = 0

    /// - Parameter handler: Called on the main actor each time the registered combination is
    ///   pressed.
    init(handler: @escaping @MainActor () -> Void) {
        self.handler = handler
    }

    /// Registers `newBinding`, replacing the current one.
    ///
    /// When the new combination cannot be registered, the previous binding stays active and the
    /// error is thrown, so a failed edit in Settings never leaves the app without a shortcut.
    func register(_ newBinding: HotKeyBinding) throws {
        let previous = binding
        unregister()
        do {
            Self.lastID += 1
            registration = try Registration(id: Self.lastID, binding: newBinding, handler: handler)
            binding = newBinding
        } catch {
            if let previous {
                Self.lastID += 1
                registration = try? Registration(
                    id: Self.lastID, binding: previous, handler: handler)
                binding = registration == nil ? nil : previous
            }
            throw error
        }
    }

    /// Releases the registration. Does nothing when nothing is registered.
    func unregister() {
        registration = nil
        binding = nil
    }
}

extension HotKeyBinding.Modifiers {
    /// The modifier mask `RegisterEventHotKey` expects.
    var carbonMask: UInt32 {
        var mask = 0
        if contains(.control) { mask |= controlKey }
        if contains(.option) { mask |= optionKey }
        if contains(.shift) { mask |= shiftKey }
        if contains(.command) { mask |= cmdKey }
        return UInt32(mask)
    }

    /// Reads a Carbon modifier mask. Bits that are not one of the four modifier keys, such as the
    /// function-key flag on arrow keys, are ignored.
    init(carbonMask: Int) {
        var modifiers: Self = []
        if carbonMask & controlKey != 0 { modifiers.insert(.control) }
        if carbonMask & optionKey != 0 { modifiers.insert(.option) }
        if carbonMask & shiftKey != 0 { modifiers.insert(.shift) }
        if carbonMask & cmdKey != 0 { modifiers.insert(.command) }
        self = modifiers
    }
}

/// A live Carbon registration. Releasing the object unregisters the hot key and removes its
/// event handler, so a registration can never outlive the `HotKey` that owns it.
private final class Registration: @unchecked Sendable {
    /// Four-character code 'SNAP', identifies hot keys registered by this app.
    private static let signature: OSType = 0x534E_4150

    let hotKeyID: EventHotKeyID
    let handler: @MainActor () -> Void
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    init(id: UInt32, binding: HotKeyBinding, handler: @escaping @MainActor () -> Void) throws {
        hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        self.handler = handler

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(), hotKeyPressed, 1, &eventType,
            Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
        guard installStatus == noErr else {
            throw HotKey.Failure.handlerInstallFailed(installStatus)
        }

        let registerStatus = RegisterEventHotKey(
            binding.keyCode, binding.modifiers.carbonMask, hotKeyID, GetApplicationEventTarget(),
            0, &hotKeyRef)
        guard registerStatus == noErr else {
            throw HotKey.Failure.registrationFailed(registerStatus)
        }
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }
}

/// Carbon calls this on the main thread for every hot key press in the app.
private func hotKeyPressed(
    _ nextHandler: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }

    var pressed = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
        MemoryLayout<EventHotKeyID>.size, nil, &pressed)
    guard status == noErr else { return status }

    let registration = Unmanaged<Registration>.fromOpaque(userData).takeUnretainedValue()
    // Another registration's press; let its own handler take it.
    guard pressed.id == registration.hotKeyID.id else { return OSStatus(eventNotHandledErr) }

    MainActor.assumeIsolated { registration.handler() }
    return noErr
}
