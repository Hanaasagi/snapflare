import Carbon.HIToolbox
import Testing

@testable import SnapFlare

/// These tests register real Carbon hot keys, but only combinations nobody types: Control, Option,
/// Shift and Command together with F13 to F19. Each test uses its own key so that parallel runs
/// cannot collide, and every registration is released before the test ends.
@MainActor
@Suite("HotKey")
struct HotKeyTests {
    private let allModifiers: HotKeyBinding.Modifiers = [.control, .option, .shift, .command]

    private func binding(_ keyCode: Int) -> HotKeyBinding {
        HotKeyBinding(keyCode: UInt32(keyCode), modifiers: allModifiers)
    }

    private var duplicateStatus: OSStatus { OSStatus(eventHotKeyExistsErr) }

    @Test("registers a binding and releases it again")
    func registerAndUnregister() throws {
        let hotKey = HotKey {}
        #expect(hotKey.binding == nil)

        try hotKey.register(binding(kVK_F13))
        #expect(hotKey.binding == binding(kVK_F13))

        hotKey.unregister()
        #expect(hotKey.binding == nil)
        // Releasing twice is harmless.
        hotKey.unregister()
    }

    @Test("a second registration of the same combination in this app is refused")
    func duplicateIsRefused() throws {
        let first = HotKey {}
        let second = HotKey {}
        try first.register(binding(kVK_F14))

        #expect(throws: HotKey.Failure.registrationFailed(duplicateStatus)) {
            try second.register(binding(kVK_F14))
        }
        #expect(second.binding == nil)

        // Once the first one lets go, the combination is free again.
        first.unregister()
        try second.register(binding(kVK_F14))
        second.unregister()
    }

    @Test("registering another binding moves the registration")
    func rebind() throws {
        let hotKey = HotKey {}
        let probe = HotKey {}
        try hotKey.register(binding(kVK_F15))

        try hotKey.register(binding(kVK_F16))
        #expect(hotKey.binding == binding(kVK_F16))

        // The old combination is free, the new one is taken.
        try probe.register(binding(kVK_F15))
        probe.unregister()
        #expect(throws: HotKey.Failure.registrationFailed(duplicateStatus)) {
            try probe.register(binding(kVK_F16))
        }
        hotKey.unregister()
    }

    @Test("a failed rebind keeps the old binding")
    func failedRebindKeepsOldBinding() throws {
        let hotKey = HotKey {}
        let blocker = HotKey {}
        let probe = HotKey {}
        try hotKey.register(binding(kVK_F17))
        try blocker.register(binding(kVK_F18))

        #expect(throws: HotKey.Failure.registrationFailed(duplicateStatus)) {
            try hotKey.register(binding(kVK_F18))
        }

        #expect(hotKey.binding == binding(kVK_F17))
        // The old combination is still held, so nobody else can take it.
        #expect(throws: HotKey.Failure.registrationFailed(duplicateStatus)) {
            try probe.register(binding(kVK_F17))
        }
        hotKey.unregister()
        blocker.unregister()
    }

    @Test("the registration is released when the HotKey goes away")
    func releasedOnDeinit() throws {
        let probe = HotKey {}
        do {
            let hotKey = HotKey {}
            try hotKey.register(binding(kVK_F19))
        }
        try probe.register(binding(kVK_F19))
        probe.unregister()
    }
}
