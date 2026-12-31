import Foundation

/// The version of the settings format on this machine, and the steps that bring an older format up
/// to the one this build reads (F-025, ADR-063).
///
/// Pure logic: the storage and the steps are injected, so a test drives it with a suite of its own
/// and a chain of its own. The production target is v1 with no steps — the first release only marks
/// the format it already reads, and keeps every business key, value and file as it was. Real
/// conversions arrive when a later release needs them; the engine here is what they will use.
///
/// Compatibility is decided by the settings version alone, never by the product version, the build
/// number, the last time the app opened, or whether the permission guide has been seen.
struct SettingsMigrationManager {
    /// The key the completed format version is stored under.
    static let versionKey = "settings.schemaVersion"
    /// The format this build reads and writes. Bumped only when stored data needs a conversion.
    static let currentVersion = 1

    /// Every business key the app has ever stored, including retired ones, as a frozen list. It is
    /// deliberately not derived from the current enums: a key renamed or removed later must stay
    /// here, so an old user is never mistaken for a fresh install. The screenshot history is not in
    /// it — its files are never scanned to decide this.
    static let knownBusinessKeys: [String] = [
        "shortcut.region", "shortcut.window", "shortcut.fullScreen", "shortcut.scroll",
        "shortcut.recents",
        "captureShortcut",  // retired; the app no longer reads it, but an old domain may hold it
        "screenshotFolder", "recentRetentionDays", "quickEditAfterSelection",
        "permissionGuideShown", "magnifier.colorFormat", "menuBarIconVisible", "uiLanguage",
        "editor.style.arrow", "editor.style.line", "editor.style.rectangle", "editor.style.ellipse",
        "editor.style.pen", "editor.style.text", "editor.style.mosaic", "editor.style.spotlight",
        "editor.lastTool", "editor.decoration", "editor.watermark",
        "editor.smartMosaic.preset", "editor.smartMosaic.custom", "editor.customImageFolder",
    ]

    /// One step of the chain: from `from` to `to`, always `from + 1`.
    struct Step {
        let from: Int
        let to: Int
        /// Computes the changes from the domain as it is now; nil when the step cannot be done.
        /// Only the returned keys are written. It must be idempotent: a valid target value already
        /// present is kept, not recomputed, so an interrupted step run again converges.
        let changes: (_ domain: [String: Any]) -> [Change]?

        init(from: Int, to: Int, changes: @escaping ([String: Any]) -> [Change]?) {
            self.from = from
            self.to = to
            self.changes = changes
        }
    }

    /// One key a step writes; a nil value removes the key.
    struct Change {
        let key: String
        let value: Any?
    }

    /// The storage the manager reads and writes: the app's persistent domain, or a test suite.
    struct Storage {
        /// The persistent domain as it is; nil when it cannot be read at all.
        let read: () -> [String: Any]?
        /// Stores a value under a key; nil removes the key.
        let write: (_ value: Any?, _ key: String) -> Void

        init(read: @escaping () -> [String: Any]?, write: @escaping (Any?, String) -> Void) {
            self.read = read
            self.write = write
        }
    }

    let storage: Storage
    let steps: [Step]
    let currentVersion: Int
    let knownKeys: [String]

    init(
        storage: Storage, steps: [Step] = [],
        currentVersion: Int = SettingsMigrationManager.currentVersion,
        knownKeys: [String] = SettingsMigrationManager.knownBusinessKeys
    ) {
        self.storage = storage
        self.steps = steps
        self.currentVersion = currentVersion
        self.knownKeys = knownKeys
    }

    /// The manager the running app uses, reading and writing its own persistent domain. Nil for a
    /// bare executable with no bundle identifier: it must not guess one and write the real domain.
    static func live() -> SettingsMigrationManager? {
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        let defaults = UserDefaults.standard
        return SettingsMigrationManager(
            storage: Storage(
                read: { defaults.persistentDomain(forName: bundleID) ?? [:] },
                write: { value, key in
                    if let value {
                        defaults.set(value, forKey: key)
                    } else {
                        defaults.removeObject(forKey: key)
                    }
                }))
    }

    /// Why the startup is protected, shown to the user as one of three alerts (F-025).
    enum Protection: Equatable {
        /// The stored format is newer than this build reads.
        case tooNew
        /// A conversion is needed but the lock is not held.
        case needsLock
        /// The version is corrupt, the domain unreadable, or a step failed.
        case failed
    }

    // MARK: - Reading the version

    /// What the stored version value is. It must be a positive whole number: a Boolean, a string,
    /// a floating-point number, zero or a negative number is invalid, not a version.
    enum Version: Equatable {
        case absent
        case valid(Int)
        case invalid
    }

    static func version(in domain: [String: Any]) -> Version {
        guard let value = domain[versionKey] else { return .absent }
        guard let number = value as? NSNumber else { return .invalid }
        // A Boolean is stored as a char-sized number ('c'); a real integer is not. Reject it before
        // it can pass for the integer 1.
        guard number.objCType.pointee != 99 else { return .invalid }
        guard !CFNumberIsFloatType(number) else { return .invalid }
        let integer = number.intValue
        guard integer >= 1 else { return .invalid }
        return .valid(integer)
    }

    // MARK: - The read-only verdict

    /// What the startup may do, decided without writing anything. Used before the install flow, so
    /// an old copy does not replace the app and only then find it cannot run.
    enum Verdict: Equatable {
        /// The version is the current one: start with zero writes.
        case ready
        /// No version and no known business key: an empty config, initialized to the current version.
        case initialize
        /// No version but known business keys: an unmarked old config, starting from v1.
        case unversioned
        /// A lower version with a complete, unique chain: convert step by step.
        case convertible(from: Int)
        /// A higher version than this build reads: block and ask for a newer version.
        case tooNew(found: Int)
        /// An invalid value, an unreadable domain, or a broken chain: protect the data.
        case corrupt
    }

    func inspect() -> Verdict {
        guard let domain = storage.read() else { return .corrupt }
        switch Self.version(in: domain) {
        case .invalid:
            return .corrupt
        case .absent:
            return isUnmarkedOld(domain) ? .unversioned : .initialize
        case .valid(let found):
            if found == currentVersion { return .ready }
            if found > currentVersion { return .tooNew(found: found) }
            return chain(from: found) != nil ? .convertible(from: found) : .corrupt
        }
    }

    private func isUnmarkedOld(_ domain: [String: Any]) -> Bool {
        knownKeys.contains { domain[$0] != nil }
    }

    // MARK: - Preparing

    /// The outcome of preparing the config for this launch. Only a copy that holds the lock may
    /// convert business values; a missing v1 marker alone may be deferred while the app runs.
    enum Preparation: Equatable {
        /// Ready to start; `wrote` says whether anything was stored this launch.
        case ready(wrote: Bool)
        /// A conversion is needed but the lock is not held: ask the user to quit the other copies.
        case needsLock
        /// The stored version is higher than this build reads.
        case tooNew(found: Int)
        /// Invalid value, unreadable domain, broken chain, or a step that failed: protect the data.
        case failed
    }

    func prepare(holdsLock: Bool) -> Preparation {
        guard let domain = storage.read() else { return .failed }
        switch Self.version(in: domain) {
        case .invalid:
            return .failed
        case .absent:
            // An unmarked old config starts from v1; an empty one is initialized to the current
            // version. With the production target of v1 both come to the same marker write.
            let start = isUnmarkedOld(domain) ? 1 : currentVersion
            if start == currentVersion {
                // Only the marker is missing: write it when we hold the lock, otherwise defer the
                // write and run on the compatible config as it is.
                guard holdsLock else { return .ready(wrote: false) }
                storage.write(currentVersion, Self.versionKey)
                return .ready(wrote: true)
            }
            guard holdsLock else { return .needsLock }
            return run(from: start, domain: domain)
        case .valid(let found):
            if found == currentVersion { return .ready(wrote: false) }
            if found > currentVersion { return .tooNew(found: found) }
            guard holdsLock else { return .needsLock }
            return run(from: found, domain: domain)
        }
    }

    /// The steps from `start` up to the current version, in order, each unique and `from + 1`; nil
    /// when the chain is incomplete, duplicated or has a gap. Checked before the first write.
    private func chain(from start: Int) -> [Step]? {
        guard start < currentVersion else { return nil }
        let window = steps.filter { $0.from >= start && $0.from < currentVersion }
        let ordered = window.sorted { $0.from < $1.from }
        guard ordered.count == currentVersion - start else { return nil }
        for (index, step) in ordered.enumerated() {
            guard step.from == start + index, step.to == step.from + 1 else { return nil }
        }
        return ordered
    }

    /// Runs the chain, advancing the stored version after each step so an interrupted run resumes
    /// from where it got to. A step that fails stops the run without advancing past it.
    private func run(from start: Int, domain: [String: Any]) -> Preparation {
        guard let ordered = chain(from: start) else { return .failed }
        var working = domain
        for step in ordered {
            guard let changes = step.changes(working) else { return .failed }
            for change in changes {
                storage.write(change.value, change.key)
                if let value = change.value {
                    working[change.key] = value
                } else {
                    working.removeValue(forKey: change.key)
                }
            }
            storage.write(step.to, Self.versionKey)
            working[Self.versionKey] = step.to
        }
        return .ready(wrote: true)
    }
}
