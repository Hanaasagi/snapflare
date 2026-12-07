import Combine
import Foundation

/// The setting of how long the recent screenshots are kept, as the pop-up in Settings works with
/// it (F-009, F-010).
///
/// The user chooses one of a few lengths of time, and a choice is the setting at once: nothing is
/// typed, so there is no half-written number to wait for and no value to refuse. Making the days
/// fewer asks first when that would delete recent screenshots, because it cannot be undone;
/// making them more asks nothing.
@MainActor
final class RecentsSettings: ObservableObject {
    /// The lengths of time the pop-up offers, in days, the shortest first. The default is one of
    /// them, and each is within `RecentRetention.allowedDays`.
    static let presets = [1, RecentRetention.standardDays, 30, 60, 90]

    /// The days the recent screenshots are kept now.
    @Published private(set) var days: Int

    private let save: @MainActor (Int) -> Void
    private let affected: @MainActor (_ days: Int, _ current: Int) -> Int
    private let confirm: @MainActor (_ days: Int, _ count: Int) -> Bool
    private let applied: @MainActor () -> Void

    /// - Parameters:
    ///   - days: The days that are in effect.
    ///   - save: Stores the days; they are in effect from then on.
    ///   - affected: How many recent screenshots `days` would delete for being old that the days
    ///     in effect, `current`, would not.
    ///   - confirm: Asks whether to make the days `days`, which deletes `count` screenshots, and
    ///     returns whether the user agreed.
    ///   - applied: Called after the days were changed, so that what is kept follows them.
    init(
        days: Int,
        save: @escaping @MainActor (Int) -> Void,
        affected: @escaping @MainActor (_ days: Int, _ current: Int) -> Int,
        confirm: @escaping @MainActor (_ days: Int, _ count: Int) -> Bool,
        applied: @escaping @MainActor () -> Void
    ) {
        self.days = RecentRetention.clamped(days: days)
        self.save = save
        self.affected = affected
        self.confirm = confirm
        self.applied = applied
    }

    /// What the pop-up lists, in days, the shortest first: the presets, and the days in effect
    /// when they are none of those (an earlier build or an edit of the preferences left them), so
    /// that what is in effect is always on the list and is shown as it is.
    var choices: [Int] {
        Self.presets.contains(days) ? Self.presets : (Self.presets + [days]).sorted()
    }

    /// The user chose `requested` days in the pop-up, one of `choices`; a number outside
    /// `RecentRetention.allowedDays`, which the pop-up cannot offer, is brought into it. Returns
    /// whether the days are that many now: false means the user declined the question, and the
    /// pop-up has to show the days in effect again.
    @discardableResult
    func choose(_ requested: Int) -> Bool {
        let target = RecentRetention.clamped(days: requested)
        guard target != days else { return true }
        if target < days {
            let count = affected(target, days)
            if count > 0, !confirm(target, count) { return false }
        }
        save(target)
        days = target
        applied()
        return true
    }
}
