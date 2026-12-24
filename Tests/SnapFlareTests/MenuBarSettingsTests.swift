import Foundation
import Testing

@testable import SnapFlare

/// What the setting asked of the world.
@MainActor
private final class World {
    var saved: [Bool] = []
}

@MainActor
@Suite("MenuBarSettings")
struct MenuBarSettingsTests {
    private let world = World()

    private func make(isOn: Bool = true) -> MenuBarSettings {
        let world = world
        return MenuBarSettings(isOn: isOn, save: { world.saved.append($0) })
    }

    @Test("it starts as the preference says")
    func starts() {
        #expect(make().isOn)
        #expect(make(isOn: false).isOn == false)
        #expect(world.saved.isEmpty)
    }

    @Test("turning it on or off is the setting at once, and is stored")
    func setsAndStores() {
        let setting = make()

        setting.set(false)
        #expect(setting.isOn == false)
        setting.set(true)
        #expect(setting.isOn)

        #expect(world.saved == [false, true])
    }

    @Test("a switch that is already as asked stores nothing")
    func sameAnswerStoresNothing() {
        let on = make()
        on.set(true)
        let off = make(isOn: false)
        off.set(false)

        #expect(world.saved.isEmpty)
    }

    @Test("the live switch reads the preference and writes it back")
    func live() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)
        let setting = MenuBarSettings.live(preferences: preferences)

        #expect(setting.isOn)
        setting.set(false)
        #expect(preferences.menuBarIconVisible == false)
        #expect(AppPreferences(defaults: temporary.defaults).menuBarIconVisible == false)
    }
}
