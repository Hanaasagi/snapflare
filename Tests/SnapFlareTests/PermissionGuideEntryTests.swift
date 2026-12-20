import Foundation
import Testing
import os

@testable import SnapFlare

/// A list of what happened, in the order it happened, that the doubles of the entries write to.
final class EntryLog: Sendable {
    private let events = OSAllocatedUnfairLock<[String]>(initialState: [])

    var all: [String] { events.withLock { $0 } }

    func add(_ event: String) {
        events.withLock { $0.append(event) }
    }
}

/// A permission that writes what is done to it in a log.
final class LoggedPermission: Sendable {
    let log: EntryLog
    private let granted: OSAllocatedUnfairLock<Bool>

    init(log: EntryLog, granted: Bool) {
        self.log = log
        self.granted = OSAllocatedUnfairLock(initialState: granted)
    }

    func setGranted(_ value: Bool) {
        granted.withLock { $0 = value }
    }

    var permission: ScreenRecordingPermission {
        ScreenRecordingPermission(
            currentStatus: { [granted] in granted.withLock { $0 } ? .granted : .denied },
            requestAccess: { [log] in log.add("request") },
            openSystemSettings: { [log] in log.add("open") }
        )
    }
}

/// The ways into the permission guide that go through `PermissionState` (F-017): the alert of a
/// capture that has no permission, and the Permission page of Settings, both of which ask for
/// System Settings.
@MainActor
@Suite("PermissionGuideEntry")
struct PermissionGuideEntryTests {
    private func link(log: EntryLog, available: Bool = true) -> PermissionGuideLink {
        PermissionGuideLink(isAvailable: { available }, begin: { log.add("begin") })
    }

    @Test("with the permission missing, System Settings comes with the guide, in this order")
    func order() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: false)
        let state = PermissionState(permission: double.permission, guide: link(log: log))

        state.openSystemSettings()

        // The request puts the app in the list, the list is there when the window opens, and the
        // card goes beside a window that is there.
        #expect(log.all == ["request", "open", "begin"])
        #expect(state.showsRestartHint)
    }

    @Test("with the permission there, System Settings opens alone")
    func granted() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: true)
        let state = PermissionState(permission: double.permission, guide: link(log: log))

        state.openSystemSettings()

        #expect(log.all == ["open"])
        #expect(state.showsRestartHint == false)
    }

    @Test("where the guide may not start, System Settings opens as it did before")
    func unavailable() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: false)
        let state = PermissionState(
            permission: double.permission, guide: link(log: log, available: false))

        state.openSystemSettings()

        #expect(log.all == ["open"])
        #expect(state.showsRestartHint)
    }

    @Test("with no guide at all, System Settings opens as it did before")
    func noGuide() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: false)
        let state = PermissionState(permission: double.permission)

        state.openSystemSettings()

        #expect(log.all == ["open"])
        #expect(state.showsRestartHint)
    }

    @Test("the permission is read again first: one that was given meanwhile starts no guide")
    func readAgain() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: false)
        let state = PermissionState(permission: double.permission, guide: link(log: log))
        #expect(state.status == .denied)

        double.setGranted(true)
        state.openSystemSettings()

        #expect(state.status == .granted)
        #expect(log.all == ["open"])
        #expect(state.showsRestartHint == false)
    }

    @Test("asking for System Settings again starts the guide again")
    func askedTwice() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: false)
        let state = PermissionState(permission: double.permission, guide: link(log: log))

        state.openSystemSettings()
        state.openSystemSettings()

        // The controller takes a second start while the guide is up as a new one.
        #expect(log.all == ["request", "open", "begin", "request", "open", "begin"])
    }

    @Test("a capture that macOS refused starts the guide, though the permission was read as there")
    func refusedWhileReadAsGranted() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: true)
        let state = PermissionState(permission: double.permission, guide: link(log: log))

        state.openSystemSettings(afterRefusal: true)

        // Same order as with the permission missing.
        #expect(log.all == ["request", "open", "begin"])
    }

    @Test("after a refusal, where the guide may not start, System Settings opens alone")
    func refusedWhereNoGuide() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: true)
        let state = PermissionState(
            permission: double.permission, guide: link(log: log, available: false))

        state.openSystemSettings(afterRefusal: true)

        #expect(log.all == ["open"])
    }

    @Test("after a refusal, with no guide at all, System Settings opens alone")
    func refusedWithNoGuide() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: true)
        let state = PermissionState(permission: double.permission)

        state.openSystemSettings(afterRefusal: true)

        #expect(log.all == ["open"])
    }

    @Test("the Request Permission button asks for the permission and starts no guide")
    func requestButton() {
        let log = EntryLog()
        let double = LoggedPermission(log: log, granted: false)
        let state = PermissionState(permission: double.permission, guide: link(log: log))

        state.requestAccess()

        #expect(log.all == ["request"])
        #expect(state.showsRestartHint)
    }

    @Test(
        "the link of the app follows where the app is",
        arguments: [
            (InstallLocation.applications, true), (.userApplications, true), (.other, true),
            (.translocated, false), (.mountedReadOnly, false),
        ])
    func liveAvailability(location: InstallLocation, expected: Bool) {
        let harness = GuideHarness()

        let link = PermissionGuideLink.live(harness.controller, location: { location })

        #expect(link.isAvailable() == expected)
    }

    @Test("the link of the app begins the guide of the app")
    func liveBegin() {
        let harness = GuideHarness()
        let link = PermissionGuideLink.live(harness.controller, location: { .applications })
        #expect(!harness.controller.isActive)

        link.begin()

        #expect(harness.controller.isActive)
        harness.controller.end()
    }
}
