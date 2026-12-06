import Foundation

/// Something that runs work later on the main actor. The logic of the drawer asks for time
/// through this, so that its tests move a clock by hand instead of waiting for one.
@MainActor
protocol Scheduler: AnyObject {
    /// Runs `action` after `delay` seconds, and then every `interval` seconds when there is one,
    /// until the work that is returned is cancelled. Dropping the work does not cancel it.
    func schedule(
        after delay: TimeInterval, every interval: TimeInterval?,
        _ action: @escaping @MainActor () -> Void
    ) -> ScheduledWork
}

extension Scheduler {
    /// Runs `action` once, after `delay` seconds.
    func schedule(
        after delay: TimeInterval, _ action: @escaping @MainActor () -> Void
    ) -> ScheduledWork {
        schedule(after: delay, every: nil, action)
    }
}

/// Work that a `Scheduler` was asked to run.
@MainActor
final class ScheduledWork {
    private var stop: (@MainActor () -> Void)?

    init(stop: @escaping @MainActor () -> Void) {
        self.stop = stop
    }

    /// Stops it. Does nothing when it was stopped already, or has run its one time.
    func cancel() {
        stop?()
        stop = nil
    }
}

/// The scheduler of the app: tasks on the main actor, which the main run loop gives a turn while
/// a menu is open or a drag is tracked, and which keep a steady rate when they repeat.
@MainActor
final class MainScheduler: Scheduler {
    func schedule(
        after delay: TimeInterval, every interval: TimeInterval?,
        _ action: @escaping @MainActor () -> Void
    ) -> ScheduledWork {
        let task = Task { @MainActor in
            let clock = ContinuousClock()
            var due = clock.now.advanced(by: .seconds(delay))
            while !Task.isCancelled {
                try? await clock.sleep(until: due)
                guard !Task.isCancelled else { return }
                action()
                guard let interval else { return }
                due = due.advanced(by: .seconds(interval))
            }
        }
        return ScheduledWork { task.cancel() }
    }
}
