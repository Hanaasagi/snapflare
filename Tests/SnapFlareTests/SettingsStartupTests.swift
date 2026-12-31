import Foundation
import Testing

@testable import SnapFlare

/// The order the settings startup gate keeps (F-025, ADR-063): read-only check before install,
/// hand-over writes nothing, prepare under the lock, and only then start. Driven with recording
/// doubles — no real window, lock or alert.
@MainActor
@Suite("SettingsStartup")
struct SettingsStartupTests {
    private final class Rig {
        var events: [String] = []
        var lockHeld = true
        var responses: [SettingsStartup.Response] = []
        var protections: [SettingsMigrationManager.Protection] = []

        func protect(_ protection: SettingsMigrationManager.Protection) -> SettingsStartup.Response
        {
            protections.append(protection)
            events.append("protect:\(protection)")
            return responses.isEmpty ? .quit : responses.removeFirst()
        }
    }

    private func storage(
        for temporary: TemporaryDefaults, rig: Rig
    ) -> SettingsMigrationManager.Storage {
        .init(
            read: { temporary.defaults.persistentDomain(forName: temporary.name) ?? [:] },
            write: { value, key in
                rig.events.append("write:\(key)")
                if let value {
                    temporary.defaults.set(value, forKey: key)
                } else {
                    temporary.defaults.removeObject(forKey: key)
                }
            })
    }

    private func fixtureSteps() -> [SettingsMigrationManager.Step] {
        [
            .init(from: 1, to: 2) { domain in
                guard let old = domain["fixture.oldKey"] as? Int else { return nil }
                return [.init(key: "fixture.newKey", value: old)]
            },
            .init(from: 2, to: 3) { domain in
                guard let new = domain["fixture.newKey"] as? Int else { return nil }
                return [.init(key: "fixture.ratio", value: Double(new) / 100.0)]
            },
        ]
    }

    private func startup(
        _ manager: SettingsMigrationManager?, rig: Rig,
        outcome: InstallFlow.Outcome = .keepRunning
    ) -> SettingsStartup {
        SettingsStartup(
            manager: manager,
            install: { finish in
                rig.events.append("install")
                finish(outcome)
            },
            holdsLock: { rig.lockHeld },
            retryLock: {
                rig.events.append("retryLock")
                rig.lockHeld = true
                return true
            },
            protect: { rig.protect($0) },
            start: { rig.events.append("start") },
            quit: { rig.events.append("quit") })
    }

    @Test("a ready config installs, prepares and starts in that order")
    func happyPathOrder() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let rig = Rig()
        let manager = SettingsMigrationManager(storage: storage(for: temporary, rig: rig))
        startup(manager, rig: rig).run()
        #expect(rig.events == ["install", "write:settings.schemaVersion", "start"])
        #expect(rig.protections.isEmpty)
    }

    @Test("handing over to another copy writes nothing and does not start")
    func movedAwayWritesNothing() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let rig = Rig()
        let manager = SettingsMigrationManager(storage: storage(for: temporary, rig: rig))
        startup(manager, rig: rig, outcome: .movedAway).run()
        #expect(rig.events == ["install"])
        #expect(temporary.defaults.persistentDomain(forName: temporary.name) == nil)
    }

    @Test("a higher version is protected before the install flow")
    func tooNewProtectedBeforeInstall() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(2, forKey: SettingsMigrationManager.versionKey)
        let rig = Rig()
        let manager = SettingsMigrationManager(storage: storage(for: temporary, rig: rig))
        startup(manager, rig: rig).run()
        #expect(rig.events == ["protect:tooNew", "quit"])
        #expect(!rig.events.contains("install"))
        #expect(!rig.events.contains("start"))
    }

    @Test("a corrupt version is protected before the install flow")
    func corruptProtectedBeforeInstall() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("x", forKey: SettingsMigrationManager.versionKey)
        let rig = Rig()
        let manager = SettingsMigrationManager(storage: storage(for: temporary, rig: rig))
        startup(manager, rig: rig).run()
        #expect(rig.events == ["protect:failed", "quit"])
        #expect(!rig.events.contains("install"))
    }

    @Test("retrying a corrupt check looks again, then quits without installing")
    func corruptRetryThenQuit() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("x", forKey: SettingsMigrationManager.versionKey)
        let rig = Rig()
        rig.responses = [.retry, .quit]
        let manager = SettingsMigrationManager(storage: storage(for: temporary, rig: rig))
        startup(manager, rig: rig).run()
        #expect(rig.events == ["protect:failed", "protect:failed", "quit"])
        #expect(!rig.events.contains("install"))
    }

    @Test("a conversion without the lock retries, takes the lock, then starts")
    func needsLockRetryTakesLock() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(1, forKey: SettingsMigrationManager.versionKey)
        temporary.defaults.set(35, forKey: "fixture.oldKey")
        let rig = Rig()
        rig.lockHeld = false
        rig.responses = [.retry]
        let manager = SettingsMigrationManager(
            storage: storage(for: temporary, rig: rig), steps: fixtureSteps(), currentVersion: 3)
        startup(manager, rig: rig).run()
        #expect(rig.events.first == "install")
        #expect(rig.events.contains("protect:needsLock"))
        #expect(rig.events.contains("retryLock"))
        #expect(rig.events.last == "start")
        #expect(
            temporary.defaults.persistentDomain(forName: temporary.name)?[
                SettingsMigrationManager.versionKey] as? Int == 3)
    }

    @Test("a failing step retries, then quits without starting")
    func failedRetryThenQuit() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(1, forKey: SettingsMigrationManager.versionKey)
        let rig = Rig()
        rig.responses = [.retry, .quit]
        let manager = SettingsMigrationManager(
            storage: storage(for: temporary, rig: rig),
            steps: [
                .init(from: 1, to: 2) { _ in [.init(key: "fixture.newKey", value: 35)] },
                .init(from: 2, to: 3) { _ in nil },
            ], currentVersion: 3)
        startup(manager, rig: rig).run()
        #expect(rig.events.filter { $0 == "protect:failed" }.count == 2)
        #expect(rig.events.last == "quit")
        #expect(!rig.events.contains("start"))
        #expect(
            temporary.defaults.persistentDomain(forName: temporary.name)?[
                SettingsMigrationManager.versionKey] as? Int == 2)
    }

    @Test("a bare executable with no manager installs and starts without writing")
    func nilManagerStarts() {
        let rig = Rig()
        startup(nil, rig: rig).run()
        #expect(rig.events == ["install", "start"])
    }
}
