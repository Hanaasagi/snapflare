import Testing

@testable import SnapFlare

/// What the setting asked of the world.
@MainActor
private final class World {
    var saved: [Bool] = []
}

@MainActor
@Suite("QuickEditSettings")
struct QuickEditSettingsTests {
    private let world = World()

    private func make(isOn: Bool = false) -> QuickEditSettings {
        let world = world
        return QuickEditSettings(isOn: isOn, save: { world.saved.append($0) })
    }

    @Test("it starts as the preference says")
    func starts() {
        #expect(make().isOn == false)
        #expect(make(isOn: true).isOn)
        #expect(world.saved.isEmpty)
    }

    @Test("turning it on or off is the setting at once, and is stored")
    func setsAndStores() {
        let setting = make()

        setting.set(true)
        #expect(setting.isOn)
        setting.set(false)
        #expect(setting.isOn == false)

        #expect(world.saved == [true, false])
    }

    @Test("a switch that is already as asked stores nothing")
    func sameAnswerStoresNothing() {
        let off = make()
        off.set(false)
        let on = make(isOn: true)
        on.set(true)

        #expect(world.saved.isEmpty)
    }

    @Test("the live setting reads the preference and writes it back")
    func liveUsesThePreference() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        let setting = QuickEditSettings.live(preferences: preferences)
        #expect(setting.isOn == false)

        setting.set(true)

        #expect(preferences.quickEditAfterSelection)
        #expect(QuickEditSettings.live(preferences: preferences).isOn)
    }
}
