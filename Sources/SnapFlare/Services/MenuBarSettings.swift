import Combine
import Foundation

/// The switch of the General page that keeps an icon of SnapFlare in the menu bar (F-009, F-022).
///
/// On by default: the icon is how a new user finds the captures, the recent screenshots, Settings
/// and Quit without knowing a shortcut. Turned off, the app is as it was in M11.1 (F-015): no icon
/// anywhere, and Settings is reached by opening the app again.
@MainActor
final class MenuBarSettings: ObservableObject {
    /// Whether the switch is on.
    @Published private(set) var isOn: Bool

    private let save: @MainActor (Bool) -> Void

    /// - Parameters:
    ///   - isOn: Whether the setting is on now.
    ///   - save: Stores the setting; it is in effect from then on.
    init(isOn: Bool, save: @escaping @MainActor (Bool) -> Void) {
        self.isOn = isOn
        self.save = save
    }

    /// The user turned the switch on or off. Nothing is stored for a switch that is already as
    /// asked.
    func set(_ isOn: Bool) {
        guard isOn != self.isOn else { return }
        self.isOn = isOn
        save(isOn)
    }

    /// The switch as the app has it: the stored preference, and a change is stored at once.
    static func live(preferences: AppPreferences) -> MenuBarSettings {
        MenuBarSettings(
            isOn: preferences.menuBarIconVisible,
            save: { preferences.setMenuBarIconVisible($0) })
    }
}
