import Foundation

@testable import SnapFlare

/// What takes the place of the clock in a test: nothing runs until the test moves time forward.
@MainActor
final class ManualScheduler: Scheduler {
    private struct Entry {
        var due: TimeInterval
        let interval: TimeInterval?
        let action: @MainActor () -> Void
    }

    private var entries: [Int: Entry] = [:]
    private var nextID = 0

    /// Seconds since the test began.
    private(set) var now: TimeInterval = 0

    /// How many pieces of work are waiting to run, repeating ones included.
    var pending: Int { entries.count }

    /// When the work that waits is due, soonest first.
    var dueTimes: [TimeInterval] { entries.values.map(\.due).sorted() }

    func schedule(
        after delay: TimeInterval, every interval: TimeInterval?,
        _ action: @escaping @MainActor () -> Void
    ) -> ScheduledWork {
        let id = nextID
        nextID += 1
        entries[id] = Entry(due: now + delay, interval: interval, action: action)
        return ScheduledWork { [weak self] in self?.entries[id] = nil }
    }

    /// Moves the clock forward by `seconds`, running what falls due on the way, in the order of
    /// the times it was due. Work that an action schedules runs too, when it falls due within
    /// the span.
    func advance(by seconds: TimeInterval) {
        let end = now + seconds
        // A repeating time that is added up from many steps can fall a hair short of the end.
        let slack = 1e-9
        while let next = entries.filter({ $0.value.due <= end + slack })
            .min(by: { ($0.value.due, $0.key) < ($1.value.due, $1.key) })
        {
            now = max(now, next.value.due)
            if let interval = next.value.interval {
                entries[next.key]?.due += interval
            } else {
                entries[next.key] = nil
            }
            next.value.action()
        }
        now = end
    }
}
