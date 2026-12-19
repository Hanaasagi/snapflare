import AppKit
import Foundation
import Testing

@testable import SnapFlare

/// What the app does at its start when it may not be where it should be (F-016), with the alerts
/// and the opening of the new copy replaced, and the copy itself real: small signed apps in
/// temporary folders. A line is added to `events` for each thing that happens, in the order it
/// happens.
@MainActor
@Suite("InstallFlow")
struct InstallFlowTests {
    @MainActor
    private final class Harness {
        let root: TemporaryFolder
        let applications: URL
        let app: URL
        let destination: URL

        /// What the user presses for each alert, by the order of the alerts. A missing answer is
        /// the first button.
        var answers: [Int] = []
        /// How opening the new copy ends. Nil is that it opened.
        var launchError: Error?
        /// When false, opening the new copy does not end until `finishLaunch` is called.
        var launchEndsAtOnce = true
        var pendingLaunch: (@MainActor (Error?) -> Void)?

        private(set) var alerts: [InstallAlert] = []
        private(set) var launches: [(app: URL, arguments: [String])] = []
        private(set) var events: [String] = []
        private(set) var outcomes: [InstallFlow.Outcome] = []

        init(appVersion: String = "1.0.0") throws {
            root = try TemporaryFolder()
            applications = root.url.appendingPathComponent("Applications", isDirectory: true)
            try FileManager.default.createDirectory(
                at: applications, withIntermediateDirectories: true)
            app = root.url.appendingPathComponent("image/SnapFlare.app", isDirectory: true)
            destination = applications.appendingPathComponent("SnapFlare.app", isDirectory: true)
            try FakeApp.make(at: app, version: appVersion, marker: "running")
        }

        func remove() {
            _ = chmod(applications.path, 0o755)
            root.remove()
        }

        func flow(at location: InstallLocation) -> InstallFlow {
            InstallFlow(
                location: location, app: app, installer: AppInstaller(destination: destination),
                relauncher: Relauncher { [self] app, arguments, done in
                    launches.append((app, arguments))
                    events.append("open")
                    if launchEndsAtOnce {
                        done(launchError)
                    } else {
                        pendingLaunch = done
                    }
                },
                show: { [self] alert in
                    let answer = alerts.count < answers.count ? answers[alerts.count] : 0
                    alerts.append(alert)
                    events.append("alert")
                    return answer
                },
                quit: { [self] in events.append("quit") })
        }

        func run(at location: InstallLocation) {
            flow(at: location).run { [self] outcome in
                outcomes.append(outcome)
                events.append("finish \(outcome)")
            }
        }

        func finishLaunch(_ error: Error? = nil) {
            pendingLaunch?(error)
            pendingLaunch = nil
        }
    }

    private struct Boom: Error, LocalizedError {
        var errorDescription: String? { "boom" }
    }

    @Test(
        "where the app is installed, or put on purpose, nothing is asked and nothing is done",
        arguments: [InstallLocation.applications, .userApplications, .other])
    func staysQuiet(location: InstallLocation) throws {
        let harness = try Harness()
        defer { harness.remove() }

        harness.run(at: location)

        #expect(harness.alerts.isEmpty)
        #expect(harness.launches.isEmpty)
        #expect(harness.outcomes == [.keepRunning])
        #expect(!FileManager.default.fileExists(atPath: harness.destination.path))
    }

    @Test(
        "the question is asked from an image and from the made-up place, and \"Don’t Move\" leaves it",
        arguments: [InstallLocation.mountedReadOnly, .translocated])
    func keepChosen(location: InstallLocation) throws {
        let harness = try Harness()
        defer { harness.remove() }
        harness.answers = [1]

        harness.run(at: location)

        #expect(harness.alerts == [.askToMove(location)])
        #expect(harness.launches.isEmpty)
        #expect(harness.outcomes == [.keepRunning])
        #expect(!FileManager.default.fileExists(atPath: harness.destination.path))
        #expect(harness.events == ["alert", "finish keepRunning"])
    }

    @Test(
        "\"Move to Applications\" copies, opens the copy with the wait for the lock, and quits",
        arguments: [InstallLocation.mountedReadOnly, .translocated])
    func moveChosen(location: InstallLocation) throws {
        let harness = try Harness()
        defer { harness.remove() }

        harness.run(at: location)

        #expect(harness.alerts == [.askToMove(location)])
        #expect(FakeApp.marker(of: harness.destination) == "running")
        #expect(FakeApp.isSigned(harness.destination))
        #expect(harness.launches.count == 1)
        #expect(harness.launches.first?.app == harness.destination)
        #expect(harness.launches.first?.arguments == ["--wait-for-lock"])
        #expect(harness.outcomes == [.movedAway])
        // It is told to wait before this copy quits, and the start does not go on.
        #expect(harness.events == ["alert", "open", "finish movedAway", "quit"])
    }

    @Test("this copy does not quit before macOS has opened the new one")
    func quitsOnlyAfterOpening() throws {
        let harness = try Harness()
        defer { harness.remove() }
        harness.launchEndsAtOnce = false

        harness.run(at: .mountedReadOnly)

        #expect(harness.events == ["alert", "open"])
        #expect(harness.outcomes.isEmpty)

        harness.finishLaunch()

        #expect(harness.events == ["alert", "open", "finish movedAway", "quit"])
    }

    @Test("when the new copy cannot be opened, this one stays, and the user is told")
    func openFails() throws {
        let harness = try Harness()
        defer { harness.remove() }
        harness.launchError = Boom()

        harness.run(at: .mountedReadOnly)

        #expect(harness.alerts == [.askToMove(.mountedReadOnly), .openFailed(reason: "boom")])
        #expect(harness.outcomes == [.keepRunning])
        #expect(!harness.events.contains("quit"))
        // The copy is in Applications, and stays there.
        #expect(FakeApp.isSigned(harness.destination))
    }

    @Test("an Applications folder that cannot be written to is only explained")
    func notWritable() throws {
        let harness = try Harness()
        defer { harness.remove() }
        #expect(chmod(harness.applications.path, 0o555) == 0)

        harness.run(at: .mountedReadOnly)

        #expect(harness.alerts == [.askToMove(.mountedReadOnly), .failed(.notWritable)])
        #expect(harness.launches.isEmpty)
        #expect(harness.outcomes == [.keepRunning])
        #expect(!harness.events.contains("quit"))
    }

    @Test("a newer copy in Applications is not replaced, and the user is told which version")
    func newerInstalled() throws {
        let harness = try Harness(appVersion: "1.0.0")
        defer { harness.remove() }
        try FakeApp.make(at: harness.destination, version: "2.0.0", marker: "installed")

        harness.run(at: .translocated)

        #expect(
            harness.alerts == [
                .askToMove(.translocated), .failed(.newerInstalled(version: "2.0.0")),
            ])
        #expect(harness.launches.isEmpty)
        #expect(harness.outcomes == [.keepRunning])
        #expect(FakeApp.marker(of: harness.destination) == "installed")
    }

    @Test("a copy that does not pass the signature check is not put in place")
    func signatureIsBroken() throws {
        let harness = try Harness()
        defer { harness.remove() }
        try FakeApp.tamper(harness.app)

        harness.run(at: .mountedReadOnly)

        #expect(harness.alerts == [.askToMove(.mountedReadOnly), .failed(.signatureInvalid)])
        #expect(harness.launches.isEmpty)
        #expect(harness.outcomes == [.keepRunning])
        #expect(!FileManager.default.fileExists(atPath: harness.destination.path))
    }

    @Test("a copy that fails to be made says why, and the start goes on")
    func copyFails() throws {
        let harness = try Harness()
        defer { harness.remove() }
        let unreadable = harness.app.appendingPathComponent(FakeApp.markerFile)
        #expect(chmod(unreadable.path, 0) == 0)
        defer { _ = chmod(unreadable.path, 0o644) }

        harness.run(at: .mountedReadOnly)

        #expect(harness.alerts.count == 2)
        guard case .failed(.copyFailed(let reason)) = harness.alerts.last else {
            Issue.record("the second alert was \(String(describing: harness.alerts.last))")
            return
        }
        #expect(!reason.isEmpty)
        #expect(harness.launches.isEmpty)
        #expect(harness.outcomes == [.keepRunning])
    }

    @Test("the outcome is told once, whatever happens")
    func toldOnce() throws {
        let harness = try Harness()
        defer { harness.remove() }
        harness.answers = [0]
        harness.launchError = Boom()

        harness.run(at: .mountedReadOnly)

        #expect(harness.outcomes.count == 1)
    }
}

@MainActor
@Suite("Relauncher")
struct RelauncherTests {
    @Test("the new copy is opened as a new instance, with the arguments it is given")
    func configuration() {
        let configuration = Relauncher.configuration(arguments: ["--wait-for-lock"])

        #expect(configuration.createsNewApplicationInstance)
        #expect(configuration.arguments == ["--wait-for-lock"])
    }

    @Test("the wait for the lock is the argument the new copy reads")
    func theArgumentIsTheOneRead() {
        let arguments = LaunchArguments(commandLine: ["SnapFlare", LaunchArguments.waitForLock])

        #expect(arguments.waitsForLock)
    }
}
