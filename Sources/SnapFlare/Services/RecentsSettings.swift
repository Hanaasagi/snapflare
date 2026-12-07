import Combine
import Foundation

/// The setting of how long the recent screenshots are kept, as the field in Settings works with
/// it (F-009, F-010).
///
/// What the user types is a draft. It becomes the setting only when it is committed, by Return or
/// by leaving the field, so that typing "30" is never a moment of "3": that would delete what is
/// older than three days on the way. A draft that makes no sense goes back to the days in effect,
/// and a number outside `RecentRetention.allowedDays` is brought into it. Making the days fewer
/// asks first when that would delete recent screenshots, because it cannot be undone; making them
/// more asks nothing.
@MainActor
final class RecentsSettings: ObservableObject {
    /// The most digits the field takes: more than any number of days has, and few enough for what
    /// is typed or pasted to fit in an `Int`.
    static let longestDraft = 9

    /// What the field shows: the digits typed so far, and the days in effect when nothing is being
    /// typed.
    @Published private(set) var draft: String
    /// The days the recent screenshots are kept now.
    @Published private(set) var days: Int

    private let save: @MainActor (Int) -> Void
    private let affected: @MainActor (_ days: Int, _ current: Int) -> Int
    private let confirm: @MainActor (_ days: Int, _ count: Int) -> Bool
    private let applied: @MainActor () -> Void
    /// Whether a commit is under way. The question is a modal alert, which takes the focus from
    /// the field and so ends up committing again.
    private var committing = false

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
        let days = RecentRetention.clamped(days: days)
        self.days = days
        draft = String(days)
        self.save = save
        self.affected = affected
        self.confirm = confirm
        self.applied = applied
    }

    /// The field changed to `text`. Only digits stay, including the full-width ones, up to
    /// `longestDraft` of them. Nothing else happens before the draft is committed.
    func type(_ text: String) {
        var digits = ""
        for scalar in text.unicodeScalars where scalar.properties.numericType == .decimal {
            guard digits.count < Self.longestDraft, let value = scalar.properties.numericValue
            else { continue }
            digits += String(Int(value))
        }
        draft = digits
    }

    /// Return was pressed, or the field lost the focus: the draft becomes the setting.
    func commit() {
        guard !committing else { return }
        committing = true
        defer { committing = false }

        guard let typed = Int(draft) else { return revert() }
        let target = RecentRetention.clamped(days: typed)
        guard target != days else { return revert() }
        if target < days {
            let count = affected(target, days)
            if count > 0, !confirm(target, count) { return revert() }
        }
        save(target)
        days = target
        draft = String(target)
        applied()
    }

    /// Escape was pressed, or the draft cannot be used: the field shows the days in effect again.
    func revert() {
        draft = String(days)
    }
}
