import Foundation
import Testing
import os

@testable import SnapFlare

/// A `ScreenRecordingPermission` double that records how it was used.
private final class PermissionDouble: Sendable {
    private let granted: OSAllocatedUnfairLock<Bool>
    private let requestCount = OSAllocatedUnfairLock(initialState: 0)
    private let settingsCount = OSAllocatedUnfairLock(initialState: 0)

    init(granted: Bool) {
        self.granted = OSAllocatedUnfairLock(initialState: granted)
    }

    var requests: Int { requestCount.withLock { $0 } }
    var settingsOpened: Int { settingsCount.withLock { $0 } }

    func setGranted(_ value: Bool) {
        granted.withLock { $0 = value }
    }

    var permission: ScreenRecordingPermission {
        ScreenRecordingPermission(
            currentStatus: { [granted] in granted.withLock { $0 } ? .granted : .denied },
            requestAccess: { [requestCount] in requestCount.withLock { $0 += 1 } },
            openSystemSettings: { [settingsCount] in settingsCount.withLock { $0 += 1 } }
        )
    }
}

@MainActor
@Suite("PermissionState")
struct PermissionStateTests {

    @Test("initial status follows the system and never requests access", arguments: [true, false])
    func initialStatus(granted: Bool) {
        let double = PermissionDouble(granted: granted)
        let state = PermissionState(permission: double.permission)

        #expect(state.status == (granted ? .granted : .denied))
        #expect(state.showsRestartHint == false)
        #expect(double.requests == 0)
        #expect(double.settingsOpened == 0)
    }

    @Test("requesting access asks the system once and re-reads the status")
    func requestAccessGranted() {
        let double = PermissionDouble(granted: false)
        let state = PermissionState(permission: double.permission)

        double.setGranted(true)
        state.requestAccess()

        #expect(double.requests == 1)
        #expect(state.status == .granted)
        #expect(state.showsRestartHint == false)
    }

    @Test("requesting access while still denied shows the restart hint")
    func requestAccessStillDenied() {
        let double = PermissionDouble(granted: false)
        let state = PermissionState(permission: double.permission)

        state.requestAccess()

        #expect(double.requests == 1)
        #expect(state.status == .denied)
        #expect(state.showsRestartHint)
    }

    @Test("opening System Settings while denied shows the restart hint")
    func openSettingsWhileDenied() {
        let double = PermissionDouble(granted: false)
        let state = PermissionState(permission: double.permission)

        state.openSystemSettings()

        #expect(double.settingsOpened == 1)
        #expect(double.requests == 0)
        #expect(state.showsRestartHint)
    }

    @Test("refresh clears the restart hint once access is granted")
    func refreshClearsHint() {
        let double = PermissionDouble(granted: false)
        let state = PermissionState(permission: double.permission)
        state.requestAccess()
        #expect(state.showsRestartHint)

        double.setGranted(true)
        state.refresh()

        #expect(state.status == .granted)
        #expect(state.showsRestartHint == false)
    }

    @Test("refresh notices access that was revoked while the app was running")
    func refreshDetectsRevokedAccess() {
        let double = PermissionDouble(granted: true)
        let state = PermissionState(permission: double.permission)

        double.setGranted(false)
        state.refresh()

        #expect(state.status == .denied)
        #expect(state.showsRestartHint == false)
        #expect(double.requests == 0)
    }
}
