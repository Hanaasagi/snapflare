import Carbon.HIToolbox
import Testing

@testable import SnapFlare

/// These tests register a real Carbon hot key, but only a combination that nobody types: Control,
/// Option, Shift and Command together with F20 (`HotKeyTests` uses F13 to F19). The presses are
/// sent to the app's own event target by hand, so no key is pressed and no permission is needed.
@MainActor
@Suite("CarbonSessionKeys")
struct CarbonSessionKeysTests {
    private let binding = HotKeyBinding(
        keyCode: UInt32(kVK_F20), modifiers: [.control, .option, .shift, .command])

    /// What `HotKey` marks its keys with.
    private let hotKeySignature: OSType = 0x534E_4150

    /// Sends the press or release of a hot key to the app, as the system does, and returns what
    /// the handlers made of it: `noErr` when one handled it, `eventNotHandledErr` when none did.
    private func send(id: UInt32, signature: OSType, pressed: Bool) -> OSStatus {
        var event: EventRef?
        let kind = pressed ? kEventHotKeyPressed : kEventHotKeyReleased
        guard
            CreateEvent(
                nil, OSType(kEventClassKeyboard), UInt32(kind), 0,
                EventAttributes(kEventAttributeNone), &event) == noErr, let event
        else { return OSStatus(paramErr) }
        defer { ReleaseEvent(event) }
        var hotKeyID = EventHotKeyID(signature: signature, id: id)
        guard
            SetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                MemoryLayout<EventHotKeyID>.size, &hotKeyID) == noErr
        else { return OSStatus(paramErr) }
        return SendEventToEventTarget(event, GetApplicationEventTarget())
    }

    @Test("registers a key, refuses the same combination twice, and gives it back")
    func registerAndUnregister() {
        let keys = CarbonSessionKeys()
        #expect(keys.register(binding, id: SessionHotKeys.firstID))

        // The system refuses a combination that this app holds already.
        #expect(!keys.register(binding, id: SessionHotKeys.firstID + 1))

        keys.unregister(id: SessionHotKeys.firstID)
        #expect(keys.register(binding, id: SessionHotKeys.firstID + 2))
        keys.unregister(id: SessionHotKeys.firstID + 2)
        // An id that is not registered is nothing to give back.
        keys.unregister(id: SessionHotKeys.firstID + 2)
    }

    @Test(
        "the press and the release of its key reach the object, with the id it was registered under"
    )
    func eventsReachTheObject() {
        let keys = CarbonSessionKeys()
        var events: [String] = []
        keys.onEvent = { id, pressed in events.append("\(id - SessionHotKeys.firstID) \(pressed)") }
        #expect(keys.register(binding, id: SessionHotKeys.firstID + 5))
        defer { keys.unregister(id: SessionHotKeys.firstID + 5) }

        let down = send(
            id: SessionHotKeys.firstID + 5, signature: CarbonSessionKeys.signature, pressed: true)
        let up = send(
            id: SessionHotKeys.firstID + 5, signature: CarbonSessionKeys.signature, pressed: false)

        #expect(down == noErr)
        #expect(up == noErr)
        #expect(events == ["5 true", "5 false"])
    }

    @Test("a press that is not one of its keys is left to the other handlers")
    func otherKeysAreLeftAlone() {
        let keys = CarbonSessionKeys()
        var events = 0
        keys.onEvent = { _, _ in events += 1 }
        #expect(keys.register(binding, id: SessionHotKeys.firstID))
        defer { keys.unregister(id: SessionHotKeys.firstID) }

        // A key of `HotKey`, under an id that no `HotKey` has ever had.
        let foreign = send(id: 0x3FFF_FFF0, signature: hotKeySignature, pressed: true)
        let stranger = send(id: SessionHotKeys.firstID, signature: 0x5A5A_5A5A, pressed: true)

        #expect(foreign == OSStatus(eventNotHandledErr))
        #expect(stranger == OSStatus(eventNotHandledErr))
        #expect(events == 0)
    }

    @Test("once the object is gone, its keys and its handler are gone with it")
    func releasingTheObjectGivesEverythingBack() {
        var keys: CarbonSessionKeys? = CarbonSessionKeys()
        #expect(keys?.register(binding, id: SessionHotKeys.firstID) == true)

        keys = nil

        // No handler is left to take a press of its kind.
        let afterwards = send(
            id: SessionHotKeys.firstID, signature: CarbonSessionKeys.signature, pressed: true)
        #expect(afterwards == OSStatus(eventNotHandledErr))
        // And the combination is free again.
        let again = CarbonSessionKeys()
        #expect(again.register(binding, id: SessionHotKeys.firstID))
        again.unregister(id: SessionHotKeys.firstID)
    }
}
