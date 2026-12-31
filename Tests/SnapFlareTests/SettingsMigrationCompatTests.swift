import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The compatibility contract (F-025, PRD section 3): preparing the config keeps every business
/// key, value and type, and the readers behave as before. Every test uses a suite of its own and,
/// for the history, a temporary folder with a fixed clock.
@MainActor
@Suite("SettingsMigrationCompat")
struct SettingsMigrationCompatTests {
    private func storage(for temporary: TemporaryDefaults) -> SettingsMigrationManager.Storage {
        .init(
            read: { temporary.defaults.persistentDomain(forName: temporary.name) ?? [:] },
            write: { value, key in
                if let value {
                    temporary.defaults.set(value, forKey: key)
                } else {
                    temporary.defaults.removeObject(forKey: key)
                }
            })
    }

    private func domain(_ temporary: TemporaryDefaults) -> [String: Any] {
        temporary.defaults.persistentDomain(forName: temporary.name) ?? [:]
    }

    /// The PRD 7.1 sample: deliberately missing the version and the watermark density.
    private func seedSample(_ defaults: UserDefaults) {
        defaults.set("unset", forKey: "shortcut.region")
        defaults.set("105:768", forKey: "shortcut.fullScreen")
        defaults.set("/tmp/SnapFlareFixture", forKey: "screenshotFolder")
        defaults.set(21, forKey: "recentRetentionDays")
        defaults.set(false, forKey: "menuBarIconVisible")
        defaults.set(true, forKey: "quickEditAfterSelection")
        defaults.set(true, forKey: "permissionGuideShown")
        defaults.set("zh-Hans", forKey: "uiLanguage")
        defaults.set([], forKey: "editor.smartMosaic.custom")
        defaults.set(["text": "内部", "opacity": 35], forKey: "editor.watermark")
        defaults.set("keep", forKey: "fixture.unknown")
    }

    @Test("the old sample keeps every value and type and only gains the marker (T02)")
    func samplePreserved() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        seedSample(temporary.defaults)
        let before = domain(temporary)
        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: true))
        let after = domain(temporary)

        #expect(after[SettingsMigrationManager.versionKey] as? Int == 1)
        #expect(after["shortcut.region"] as? String == "unset")
        #expect(after["shortcut.fullScreen"] as? String == "105:768")
        #expect(after["screenshotFolder"] as? String == "/tmp/SnapFlareFixture")
        #expect(after["recentRetentionDays"] as? Int == 21)
        #expect(after["menuBarIconVisible"] as? Bool == false)
        #expect(after["quickEditAfterSelection"] as? Bool == true)
        #expect(after["permissionGuideShown"] as? Bool == true)
        #expect(after["uiLanguage"] as? String == "zh-Hans")
        #expect(after["editor.smartMosaic.custom"] as? [String] == [])
        #expect(after["fixture.unknown"] as? String == "keep")
        let watermark = after["editor.watermark"] as? [String: Any]
        #expect(watermark?["text"] as? String == "内部")
        #expect(watermark?["opacity"] as? Int == 35)
        #expect(watermark?["density"] == nil)
        // Nothing but the marker was added; no business key changed.
        #expect(Set(after.keys).subtracting(before.keys) == [SettingsMigrationManager.versionKey])
        for key in before.keys {
            #expect((after[key] as? NSObject) == (before[key] as? NSObject), "changed \(key)")
        }
    }

    @Test("a stored value equal to the old default is kept, not treated as unset (T02)")
    func storedDefaultKept() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(RecentRetention.standardDays, forKey: "recentRetentionDays")
        temporary.defaults.set(true, forKey: "menuBarIconVisible")
        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        _ = manager.prepare(holdsLock: true)
        let after = domain(temporary)
        #expect(after["recentRetentionDays"] as? Int == RecentRetention.standardDays)
        #expect(after["menuBarIconVisible"] as? Bool == true)
    }

    @Test("an editor-only old domain is recognized and kept (T02)")
    func editorOnlyOldDomain() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(["text": "x"], forKey: "editor.watermark")
        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        #expect(manager.inspect() == .unversioned)
        _ = manager.prepare(holdsLock: true)
        #expect(domain(temporary)["editor.watermark"] as? [String: String] == ["text": "x"])
    }

    @Test("the five shortcuts read the same after preparing (T03)")
    func shortcutsPreserved() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("unset", forKey: "shortcut.region")
        temporary.defaults.set("105:768", forKey: "shortcut.fullScreen")
        temporary.defaults.set("nonsense", forKey: "shortcut.window")
        temporary.defaults.set("107:256", forKey: "shortcut.recents")
        temporary.defaults.set("105:768", forKey: "captureShortcut")  // retired
        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        _ = manager.prepare(holdsLock: true)

        let preferences = AppPreferences(defaults: temporary.defaults)
        #expect(preferences.shortcut(for: .region) == nil)
        #expect(preferences.shortcut(for: .fullScreen)?.keyCode == 105)
        #expect(preferences.shortcut(for: .window) == HotKeyAction.window.defaultBinding)
        #expect(preferences.shortcut(for: .scroll) == HotKeyAction.scroll.defaultBinding)
        #expect(preferences.shortcut(for: .recents)?.keyCode == 107)
        // The retired key is still there, untouched and unread.
        #expect(domain(temporary)["captureShortcut"] as? String == "105:768")
    }

    @Test("mosaic empty vs absent and a watermark missing density read as before (T04)")
    func mosaicAndWatermark() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set([], forKey: "editor.smartMosaic.custom")
        temporary.defaults.set(["text": "内部", "opacity": 35], forKey: "editor.watermark")
        let before = domain(temporary)
        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        _ = manager.prepare(holdsLock: true)

        let memory = EditorStyleMemory(defaults: temporary.defaults)
        #expect(memory.smartCustom() == Set<SensitiveCategory>())  // empty, not nil
        let watermark = memory.watermark()
        #expect(watermark.text == "内部")
        #expect(watermark.opacity == 35)
        #expect(watermark.density == WatermarkDensity.sparse)
        // Reading did not rewrite the storage (apart from the marker the migration added).
        let after = domain(temporary)
        for key in before.keys {
            #expect((after[key] as? NSObject) == (before[key] as? NSObject), "changed \(key)")
        }

        // An absent custom combination is nil, distinct from the empty one.
        let other = TemporaryDefaults()
        defer { other.remove() }
        #expect(EditorStyleMemory(defaults: other.defaults).smartCustom() == nil)
    }

    @Test("resetting one shortcut or the folder touches nothing else (T11)")
    func singleOptionReset() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        seedSample(temporary.defaults)
        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        _ = manager.prepare(holdsLock: true)
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.setShortcut(nil, for: .fullScreen)
        var after = domain(temporary)
        #expect(after["shortcut.fullScreen"] as? String == "unset")
        #expect(after["shortcut.region"] as? String == "unset")
        #expect(after[SettingsMigrationManager.versionKey] as? Int == 1)
        #expect(after["permissionGuideShown"] as? Bool == true)
        #expect(after["screenshotFolder"] as? String == "/tmp/SnapFlareFixture")

        preferences.setScreenshotFolder(nil)
        after = domain(temporary)
        #expect(after["screenshotFolder"] == nil)
        #expect(after["recentRetentionDays"] as? Int == 21)
        #expect(after[SettingsMigrationManager.versionKey] as? Int == 1)
        #expect(after["permissionGuideShown"] as? Bool == true)
    }
}

/// The history is never touched by the config migration, and a 21-day retention keeps a 10-day-old
/// record (F-025, T10). Temporary folder, fixed clock.
@Suite("RecentRetentionMigration")
struct RecentRetentionMigrationTests {
    private let day: TimeInterval = 24 * 60 * 60

    private func storage(for temporary: TemporaryDefaults) -> SettingsMigrationManager.Storage {
        .init(
            read: { temporary.defaults.persistentDomain(forName: temporary.name) ?? [:] },
            write: { value, key in
                if let value {
                    temporary.defaults.set(value, forKey: key)
                } else {
                    temporary.defaults.removeObject(forKey: key)
                }
            })
    }

    @Test("a 10-day-old record survives a 21-day retention after preparing")
    func oldRecordKept() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(21, forKey: "recentRetentionDays")

        let store = RecentStore.test(in: folder, retention: .keeping(days: 21))
        // A record taken ten days before the fixed now.
        let id = RecentFixtures.id(secondsAfter: 3_600 - 10 * day)
        try await store.add(RecentFixtures.record(id))

        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        #expect(manager.prepare(holdsLock: true) == .ready(wrote: true))

        let loaded = await store.load()
        #expect(loaded.records.contains { $0.id == id })
    }

    @Test("a failed preparation leaves the history files alone")
    func failureDoesNotTouchHistory() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("corrupt", forKey: SettingsMigrationManager.versionKey)

        let store = RecentStore.test(in: folder, retention: .keeping(days: 21))
        let id = RecentFixtures.id(secondsAfter: 3_600 - 10 * day)
        try await store.add(RecentFixtures.record(id))
        let before = try FileManager.default.contentsOfDirectory(atPath: store.root.path)

        let manager = SettingsMigrationManager(storage: storage(for: temporary))
        #expect(manager.prepare(holdsLock: true) == .failed)
        // The migration never scans or deletes the records; the folder is as it was.
        let after = try FileManager.default.contentsOfDirectory(atPath: store.root.path)
        #expect(before.sorted() == after.sorted())
        #expect(after.contains(id))
    }
}
