import Combine

/// The setting of whether a selected area is edited in place before it is delivered, as the
/// switch in Settings works with it (F-009, F-014).
///
/// The switch is the setting at once: nothing is typed and nothing is asked. The capture flow
/// reads the preference when a capture begins, so a change is in effect for the next capture and
/// the one that is going on is not touched.
@MainActor
final class QuickEditSettings: ObservableObject {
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
}

extension QuickEditSettings {
    /// The real preferences.
    static func live(preferences: AppPreferences) -> QuickEditSettings {
        QuickEditSettings(
            isOn: preferences.quickEditAfterSelection,
            save: { preferences.setQuickEditAfterSelection($0) })
    }
}
