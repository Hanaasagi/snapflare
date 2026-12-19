import Foundation
import Testing

@testable import SnapFlare

/// The third way into the permission guide: the first start that finds the permission missing
/// (F-017).
@MainActor
@Suite("FirstLaunchGuide")
struct FirstLaunchGuideTests {
    // MARK: The decision

    @Test(
        "an installed app that lacks the permission and never showed the guide starts it",
        arguments: [InstallLocation.applications, .userApplications, .other])
    func starts(location: InstallLocation) {
        #expect(
            FirstLaunchGuide.shouldStart(
                location: location, permissionGranted: false, alreadyShown: false))
    }

    @Test(
        "an app that is not installed does not start it",
        arguments: [InstallLocation.translocated, .mountedReadOnly])
    func notInstalled(location: InstallLocation) {
        #expect(
            !FirstLaunchGuide.shouldStart(
                location: location, permissionGranted: false, alreadyShown: false))
    }

    @Test("a permission that is there does not start it")
    func granted() {
        #expect(
            !FirstLaunchGuide.shouldStart(
                location: .applications, permissionGranted: true, alreadyShown: false))
    }

    @Test("a guide that has appeared before does not start again")
    func alreadyShown() {
        #expect(
            !FirstLaunchGuide.shouldStart(
                location: .applications, permissionGranted: false, alreadyShown: true))
    }

    // MARK: The start

    @MainActor
    private struct Harness {
        let log = EntryLog()
        let double: LoggedPermission
        let temporary = TemporaryDefaults()
        let preferences: AppPreferences
        let state: PermissionState
        let guide: FirstLaunchGuide

        init(granted: Bool = false, location: InstallLocation = .applications) {
            double = LoggedPermission(log: log, granted: granted)
            preferences = AppPreferences(defaults: temporary.defaults)
            let log = log
            state = PermissionState(
                permission: double.permission,
                guide: PermissionGuideLink(isAvailable: { true }, begin: { log.add("begin") }))
            guide = FirstLaunchGuide(
                location: { location }, permission: state, preferences: preferences)
        }
    }

    @Test("it starts the guide as the user does when they ask for System Settings")
    func startsLikeTheUser() {
        let harness = Harness()
        defer { harness.temporary.remove() }

        harness.guide.startIfNeeded()

        #expect(harness.log.all == ["request", "open", "begin"])
    }

    @Test("it does not write the note itself: the guide appearing does")
    func writesNoNote() {
        let harness = Harness()
        defer { harness.temporary.remove() }

        harness.guide.startIfNeeded()

        #expect(harness.preferences.permissionGuideShown == false)
    }

    @Test("it starts nothing when the permission is there")
    func nothingWhenGranted() {
        let harness = Harness(granted: true)
        defer { harness.temporary.remove() }

        harness.guide.startIfNeeded()

        #expect(harness.log.all.isEmpty)
    }

    @Test("it starts nothing when the guide has appeared before")
    func nothingWhenShown() {
        let harness = Harness()
        defer { harness.temporary.remove() }
        harness.preferences.markPermissionGuideShown()

        harness.guide.startIfNeeded()

        #expect(harness.log.all.isEmpty)
    }

    @Test("it starts nothing when the app is not installed, and does not use up the first time")
    func nothingWhenNotInstalled() {
        let harness = Harness(location: .mountedReadOnly)
        defer { harness.temporary.remove() }

        harness.guide.startIfNeeded()

        #expect(harness.log.all.isEmpty)
        #expect(harness.preferences.permissionGuideShown == false)
    }

    @Test("it reads the permission again, and one that was given since starts nothing")
    func readsAgain() {
        let harness = Harness()
        defer { harness.temporary.remove() }
        #expect(harness.state.status == .denied)

        harness.double.setGranted(true)
        harness.guide.startIfNeeded()

        #expect(harness.log.all.isEmpty)
        #expect(harness.state.status == .granted)
    }
}
