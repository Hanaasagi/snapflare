import Foundation
import Testing

@testable import SnapFlare

/// The settings version engine (F-025, ADR-063): version reading, the read-only verdict, the
/// marker write, the step-by-step chain and the lock gate. Every test uses a suite of its own.
@Suite("SettingsMigration")
struct SettingsMigrationTests {
    // MARK: - Rig

    private func storage(
        for temporary: TemporaryDefaults, log: WriteLog? = nil
    ) -> SettingsMigrationManager.Storage {
        .init(
            read: { temporary.defaults.persistentDomain(forName: temporary.name) ?? [:] },
            write: { value, key in
                log?.keys.append(key)
                if let value {
                    temporary.defaults.set(value, forKey: key)
                } else {
                    temporary.defaults.removeObject(forKey: key)
                }
            })
    }

    private final class WriteLog {
        var keys: [String] = []
    }

    /// The test-only cross-version example (PRD 5.2): v1 → v2 copies `fixture.oldKey` to
    /// `fixture.newKey`, v2 → v3 divides it by 100 into `fixture.ratio`. Both keep a valid target
    /// already present, so an interrupted run converges. Never in the production table.
    private func fixtureSteps() -> [SettingsMigrationManager.Step] {
        [
            .init(from: 1, to: 2) { domain in
                if let existing = domain["fixture.newKey"] as? Int {
                    return [.init(key: "fixture.newKey", value: existing)]
                }
                guard let old = domain["fixture.oldKey"] as? Int else { return nil }
                return [.init(key: "fixture.newKey", value: old)]
            },
            .init(from: 2, to: 3) { domain in
                if let ratio = domain["fixture.ratio"] as? Double {
                    return [.init(key: "fixture.ratio", value: ratio)]
                }
                guard let new = domain["fixture.newKey"] as? Int else { return nil }
                return [.init(key: "fixture.ratio", value: Double(new) / 100.0)]
            },
        ]
    }

    private func domain(_ temporary: TemporaryDefaults) -> [String: Any] {
        temporary.defaults.persistentDomain(forName: temporary.name) ?? [:]
    }

    // MARK: - Version reading (A1 / T07)

    @Test("only a positive whole number is a version")
    func versionReading() {
        typealias V = SettingsMigrationManager.Version
        let key = SettingsMigrationManager.versionKey
        #expect(SettingsMigrationManager.version(in: [:]) == .absent)
        #expect(SettingsMigrationManager.version(in: [key: 1]) == .valid(1))
        #expect(SettingsMigrationManager.version(in: [key: 3]) == .valid(3))
        #expect(SettingsMigrationManager.version(in: [key: true]) == .invalid)
        #expect(SettingsMigrationManager.version(in: [key: "1"]) == .invalid)
        #expect(SettingsMigrationManager.version(in: [key: 1.5]) == .invalid)
        #expect(SettingsMigrationManager.version(in: [key: 1.0]) == .invalid)
        #expect(SettingsMigrationManager.version(in: [key: 0]) == .invalid)
        #expect(SettingsMigrationManager.version(in: [key: -2]) == .invalid)
    }

    // MARK: - First contact (A2 / T01, A3 / T02)

    @Test("an empty domain with registered runtime values writes only the marker")
    func emptyDomainWritesOnlyMarker() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        // Registered values live in the registration domain, not the persistent one. A fixture key
        // is used so the process-wide registration domain does not leak a real business key into
        // another suite running in parallel.
        temporary.defaults.register(defaults: ["fixture.registered": "/registered"])
        let log = WriteLog()
        let manager = SettingsMigrationManager(storage: storage(for: temporary, log: log))

        #expect(manager.inspect() == .initialize)
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: true))
        #expect(log.keys == [SettingsMigrationManager.versionKey])
        let stored = domain(temporary)
        #expect(stored.count == 1)
        #expect(stored[SettingsMigrationManager.versionKey] as? Int == 1)
        #expect(stored["fixture.registered"] == nil)
    }

    @Test("an unmarked old domain keeps every value and gains the marker")
    func unversionedLegacyKeepsValues() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("unset", forKey: "shortcut.region")
        temporary.defaults.set("105:768", forKey: "shortcut.fullScreen")
        temporary.defaults.set(21, forKey: "recentRetentionDays")
        temporary.defaults.set(false, forKey: "menuBarIconVisible")
        temporary.defaults.set("keep", forKey: "fixture.unknown")
        let manager = SettingsMigrationManager(storage: storage(for: temporary))

        #expect(manager.inspect() == .unversioned)
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: true))
        let stored = domain(temporary)
        #expect(stored[SettingsMigrationManager.versionKey] as? Int == 1)
        #expect(stored["shortcut.region"] as? String == "unset")
        #expect(stored["shortcut.fullScreen"] as? String == "105:768")
        #expect(stored["recentRetentionDays"] as? Int == 21)
        #expect(stored["menuBarIconVisible"] as? Bool == false)
        #expect(stored["fixture.unknown"] as? String == "keep")
    }

    @Test("a domain with only unknown keys is initialized and keeps them")
    func unknownOnlyIsInitialized() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("keep", forKey: "fixture.unknown")
        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        #expect(manager.inspect() == .initialize)
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: true))
        #expect(domain(temporary)["fixture.unknown"] as? String == "keep")
    }

    @Test("the retired captureShortcut key still marks a domain as old")
    func retiredKeyCountsAsOld() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("105:768", forKey: "captureShortcut")
        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        #expect(manager.inspect() == .unversioned)
    }

    // MARK: - Same version (A6 / T05)

    @Test("the current version starts with zero writes")
    func currentVersionZeroWrites() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(1, forKey: SettingsMigrationManager.versionKey)
        temporary.defaults.set("unset", forKey: "shortcut.region")
        let log = WriteLog()
        let manager = SettingsMigrationManager(storage: storage(for: temporary, log: log))
        #expect(manager.inspect() == .ready)
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: false))
        #expect(log.keys.isEmpty)
    }

    // MARK: - Too new / corrupt (A1 / T07)

    @Test("a higher version blocks without writing")
    func tooNewBlocks() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(2, forKey: SettingsMigrationManager.versionKey)
        temporary.defaults.set("unset", forKey: "shortcut.region")
        let log = WriteLog()
        let manager = SettingsMigrationManager(storage: storage(for: temporary, log: log))
        #expect(manager.inspect() == .tooNew(found: 2))
        #expect(manager.prepare(holdsLock: true) == .tooNew(found: 2))
        #expect(log.keys.isEmpty)
        #expect(domain(temporary)["shortcut.region"] as? String == "unset")
    }

    @Test("an invalid version is corruption, not an empty config")
    func invalidVersionIsCorruption() {
        for bad: Any in [true, "1", 1.5, 0, -1] {
            let temporary = TemporaryDefaults()
            defer { temporary.remove() }
            temporary.defaults.set(bad, forKey: SettingsMigrationManager.versionKey)
            temporary.defaults.set("unset", forKey: "shortcut.region")
            let log = WriteLog()
            let manager = SettingsMigrationManager(storage: storage(for: temporary, log: log))
            #expect(manager.inspect() == .corrupt)
            #expect(manager.prepare(holdsLock: true) == .failed)
            #expect(log.keys.isEmpty)
            #expect(domain(temporary)["shortcut.region"] as? String == "unset")
        }
    }

    @Test("an unreadable domain is corruption")
    func unreadableDomain() {
        let manager = SettingsMigrationManager(
            storage: .init(
                read: { nil }, write: { _, _ in #expect(Bool(false), "must not write") }))
        #expect(manager.inspect() == .corrupt)
        #expect(manager.prepare(holdsLock: true) == .failed)
    }

    // MARK: - The chain (A7 / T06)

    @Test("an unmarked old domain climbs the whole chain to v3")
    func chainFromUnversioned() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("unset", forKey: "shortcut.region")
        temporary.defaults.set(35, forKey: "fixture.oldKey")
        let manager = SettingsMigrationManager(
            storage: storage(for: temporary), steps: fixtureSteps(), currentVersion: 3)
        #expect(manager.inspect() == .unversioned)
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: true))
        let stored = domain(temporary)
        #expect(stored[SettingsMigrationManager.versionKey] as? Int == 3)
        #expect(stored["fixture.newKey"] as? Int == 35)
        #expect(stored["fixture.ratio"] as? Double == 0.35)
        #expect(stored["shortcut.region"] as? String == "unset")
        // Running again writes nothing.
        let log = WriteLog()
        let again = SettingsMigrationManager(
            storage: storage(for: temporary, log: log), steps: fixtureSteps(), currentVersion: 3)
        #expect(again.prepare(holdsLock: true) == .ready(wrote: false))
        #expect(log.keys.isEmpty)
    }

    @Test("a missing step is refused before the first write")
    func missingStepRefused() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(1, forKey: SettingsMigrationManager.versionKey)
        temporary.defaults.set(35, forKey: "fixture.oldKey")
        let log = WriteLog()
        let manager = SettingsMigrationManager(
            storage: storage(for: temporary, log: log),
            steps: [.init(from: 1, to: 2) { _ in [.init(key: "fixture.newKey", value: 35)] }],
            currentVersion: 3)
        #expect(manager.inspect() == .corrupt)
        #expect(manager.prepare(holdsLock: true) == .failed)
        #expect(log.keys.isEmpty)
        #expect(domain(temporary)[SettingsMigrationManager.versionKey] as? Int == 1)
    }

    @Test("a duplicated step is refused")
    func duplicatedStepRefused() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(1, forKey: SettingsMigrationManager.versionKey)
        let step = SettingsMigrationManager.Step(from: 1, to: 2) { _ in [] }
        let manager = SettingsMigrationManager(
            storage: storage(for: temporary), steps: [step, step], currentVersion: 2)
        #expect(manager.inspect() == .corrupt)
        #expect(manager.prepare(holdsLock: true) == .failed)
    }

    @Test("an interrupted run resumes and converges to the same result")
    func interruptionResumes() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        // Step 1 advanced to v2; step 2 wrote the ratio but the version was not advanced yet.
        temporary.defaults.set(2, forKey: SettingsMigrationManager.versionKey)
        temporary.defaults.set(35, forKey: "fixture.oldKey")
        temporary.defaults.set(35, forKey: "fixture.newKey")
        temporary.defaults.set(0.35, forKey: "fixture.ratio")
        let manager = SettingsMigrationManager(
            storage: storage(for: temporary), steps: fixtureSteps(), currentVersion: 3)
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: true))
        let stored = domain(temporary)
        #expect(stored[SettingsMigrationManager.versionKey] as? Int == 3)
        #expect(stored["fixture.ratio"] as? Double == 0.35)
    }

    @Test("a step that fails stops without advancing past it")
    func stepFailureStops() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(1, forKey: SettingsMigrationManager.versionKey)
        let log = WriteLog()
        let manager = SettingsMigrationManager(
            storage: storage(for: temporary, log: log),
            steps: [
                .init(from: 1, to: 2) { _ in [.init(key: "fixture.newKey", value: 35)] },
                .init(from: 2, to: 3) { _ in nil },
            ], currentVersion: 3)
        #expect(manager.prepare(holdsLock: true) == .failed)
        #expect(domain(temporary)[SettingsMigrationManager.versionKey] as? Int == 2)
        #expect(domain(temporary)["fixture.ratio"] == nil)
    }

    // MARK: - The lock gate (A8 / T08)

    @Test("a conversion needs the lock; without it nothing is written")
    func conversionNeedsLock() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(1, forKey: SettingsMigrationManager.versionKey)
        temporary.defaults.set(35, forKey: "fixture.oldKey")
        let log = WriteLog()
        let manager = SettingsMigrationManager(
            storage: storage(for: temporary, log: log), steps: fixtureSteps(), currentVersion: 3)
        #expect(manager.prepare(holdsLock: false) == .needsLock)
        #expect(log.keys.isEmpty)
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: true))
    }

    @Test("a missing marker alone is deferred without the lock and written with it")
    func markerDefersWithoutLock() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("unset", forKey: "shortcut.region")
        let log = WriteLog()
        let manager = SettingsMigrationManager(storage: storage(for: temporary, log: log))
        #expect(manager.prepare(holdsLock: false) == .ready(wrote: false))
        #expect(log.keys.isEmpty)
        #expect(domain(temporary)[SettingsMigrationManager.versionKey] == nil)
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: true))
        #expect(domain(temporary)[SettingsMigrationManager.versionKey] as? Int == 1)
    }
}
