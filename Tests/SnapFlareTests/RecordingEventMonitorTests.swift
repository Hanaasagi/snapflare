import AppKit
import Testing

@testable import SnapFlare

/// Stand-ins for the system's event monitors: what is installed and removed is written down.
@MainActor
private final class Fake {
    var installed = 0
    var removed: [Int] = []
    var handlers: [RecordingEventMonitor.Handler] = []

    func makeMonitor() -> RecordingEventMonitor {
        RecordingEventMonitor(
            install: { [self] handler in
                installed += 1
                handlers.append(handler)
                return installed
            },
            remove: { [self] token in removed.append(token as! Int) })
    }
}

@MainActor
@Suite("RecordingEventMonitor")
struct RecordingEventMonitorTests {
    @Test("starting installs a monitor that hands events to the handler")
    func start() throws {
        let fake = Fake()
        let monitor = fake.makeMonitor()
        var seen = 0

        monitor.start { event in
            seen += 1
            return event
        }

        #expect(monitor.isRunning)
        #expect(fake.installed == 1)
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false,
                keyCode: 0))
        #expect(fake.handlers[0](event) === event)
        #expect(seen == 1)
    }

    @Test("starting twice installs one monitor, or every key would be handled twice")
    func startTwice() {
        let fake = Fake()
        let monitor = fake.makeMonitor()

        monitor.start { $0 }
        monitor.start { $0 }

        #expect(fake.installed == 1)
    }

    @Test("stopping removes the monitor that was installed, once")
    func stop() {
        let fake = Fake()
        let monitor = fake.makeMonitor()
        monitor.start { $0 }

        monitor.stop()
        monitor.stop()

        #expect(!monitor.isRunning)
        #expect(fake.removed == [1])
    }

    @Test("stopping without having started removes nothing")
    func stopWithoutStarting() {
        let fake = Fake()

        fake.makeMonitor().stop()

        #expect(fake.removed.isEmpty)
    }

    @Test("it can be started again after it was stopped")
    func restart() {
        let fake = Fake()
        let monitor = fake.makeMonitor()
        monitor.start { $0 }
        monitor.stop()

        monitor.start { $0 }

        #expect(monitor.isRunning)
        #expect(fake.installed == 2)
        monitor.stop()
        #expect(fake.removed == [1, 2])
    }

    @Test("the real monitor can be started and stopped")
    func realMonitor() {
        // Only listens for events sent to this process, and sees none while the test runs.
        let monitor = RecordingEventMonitor()

        monitor.start { $0 }
        #expect(monitor.isRunning)

        monitor.stop()
        #expect(!monitor.isRunning)
    }
}
