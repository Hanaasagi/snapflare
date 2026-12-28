import Combine
import Foundation

/// The state of the shortcut page of Settings (F-009): the saved shortcut of each action (the
/// four captures and the drawer of the recent screenshots), whether it is in effect, what the
/// recorder is doing, and the notice under the row that was changed.
///
/// It decides what each key press means while recording; reading the key presses is the job of the
/// recorder control (`RecorderInput`). The hot keys are paused while recording, all of them, so
/// that a combination in use can be pressed again without taking a screenshot, and every way out
/// of recording puts things back as they were: a shortcut that was working works again.
///
/// No two actions hold the same combination. When one is recorded that another action has, the
/// action that was recorded gets it, and the other one has no shortcut.
@MainActor
final class ShortcutSettings: ObservableObject {
    typealias Kind = HotKeyAction

    /// What the user is told below a row.
    enum Notice: Equatable {
        /// A key was pressed that is no shortcut on its own: no command, control or option, and
        /// not a function key.
        case notAShortcut
        /// The combination is a macOS system shortcut; the shortcut stays as it was.
        case system(HotKeyBinding)
        /// macOS refused to register the combination; the shortcut stays as it was.
        case refused(HotKeyBinding)
        /// The combination was the shortcut of another capture, which now has none.
        case taken(HotKeyBinding, from: Kind)
    }

    /// The saved shortcuts. A capture that has none, because the user removed it or another
    /// capture took its combination, has no entry.
    @Published private(set) var bindings: [Kind: HotKeyBinding]
    /// The captures whose saved shortcut is not registered: macOS refused it and the user chose
    /// not to try again, or putting it back after a cancelled recording failed.
    @Published private(set) var notInEffect: Set<Kind> = []
    /// The capture whose shortcut is being recorded. At most one at a time.
    @Published private(set) var recording: Kind?
    /// The modifier keys held while recording, shown live in the recorder before a key is pressed.
    @Published private(set) var recordingModifiers: HotKeyBinding.Modifiers = []
    /// The notice of the page, and the row it goes under. There is at most one at a time.
    @Published private(set) var notice: Notice?
    @Published private(set) var noticeKind: Kind?

    private let register: @MainActor (Kind, HotKeyBinding) throws -> Void
    private let unregister: @MainActor (Kind) -> Void
    private let systemShortcuts: @MainActor () -> [HotKeyBinding]
    private let save: @MainActor (Kind, HotKeyBinding?) -> Void

    /// - Parameters:
    ///   - bindings: The saved shortcuts, none for a capture the user removed it from. They are
    ///     taken to be in effect: the app registers them after this is made, and says so for each
    ///     that fails (`registrationFailedAtLaunch`).
    ///   - register: Registers a combination for a capture, replacing the one in place.
    ///   - unregister: Takes the registered combination of a capture away.
    ///   - systemShortcuts: The macOS system shortcuts that are enabled now.
    ///   - save: Stores the shortcut of a capture, or nil for none, in the preferences.
    init(
        bindings: [Kind: HotKeyBinding],
        register: @escaping @MainActor (Kind, HotKeyBinding) throws -> Void,
        unregister: @escaping @MainActor (Kind) -> Void,
        systemShortcuts: @escaping @MainActor () -> [HotKeyBinding] = { SystemShortcuts.enabled() },
        save: @escaping @MainActor (Kind, HotKeyBinding?) -> Void
    ) {
        self.bindings = bindings
        self.register = register
        self.unregister = unregister
        self.systemShortcuts = systemShortcuts
        self.save = save
    }

    // MARK: - Reading

    func binding(for kind: Kind) -> HotKeyBinding? {
        bindings[kind]
    }

    func isNotInEffect(_ kind: Kind) -> Bool {
        notInEffect.contains(kind)
    }

    /// Whether any row is being recorded.
    var isRecording: Bool { recording != nil }

    func isRecording(_ kind: Kind) -> Bool {
        recording == kind
    }

    /// Whether Restore Default has something to do for a capture: the shortcut is something else,
    /// or not set; or, for a capture that has no default, it has a shortcut.
    func canReset(_ kind: Kind) -> Bool {
        bindings[kind] != kind.defaultBinding
    }

    // MARK: - Launch

    /// The saved shortcut of a capture could not be registered when the app started, and the user
    /// chose not to try again. The page says so and offers `retry`.
    func registrationFailedAtLaunch(_ kind: Kind) {
        if bindings[kind] != nil { notInEffect.insert(kind) }
    }

    // MARK: - Recording

    /// Starts recording the shortcut of `kind`. When another row is recording, that one is given
    /// up: nothing is put back, because the hot keys stay paused for the row that comes next.
    func beginRecording(_ kind: Kind) {
        guard recording != kind else { return }
        clearNotice()
        if recording == nil { pauseHotKeys() }
        recording = kind
        recordingModifiers = []
    }

    /// Updates the live modifier feedback while recording (the recorder shows the keys held).
    func setRecordingModifiers(_ modifiers: HotKeyBinding.Modifiers) {
        guard recording != nil else { return }
        if recordingModifiers != modifiers { recordingModifiers = modifiers }
    }

    /// Acts on a key press. Does nothing when nothing is being recorded.
    func handle(_ input: RecorderInput) {
        guard let kind = recording else { return }
        switch input {
        case .cancel:
            cancelRecording()
        case .clear:
            recording = nil
            recordingModifiers = []
            bindings[kind] = nil
            notInEffect.remove(kind)
            clearNotice()
            save(kind, nil)
            restoreSavedShortcuts()
        case .notAShortcut:
            post(.notAShortcut, under: kind)
        case .accept(let new):
            recording = nil
            recordingModifiers = []
            attempt(kind, new)
        }
    }

    /// Ends recording with the shortcuts as they were. Also the way out when the user clicks away,
    /// switches the tab, closes the window or leaves the app.
    func cancelRecording() {
        guard recording != nil else { return }
        recording = nil
        recordingModifiers = []
        clearNotice()
        restoreSavedShortcuts()
    }

    // MARK: - Other ways to change a shortcut

    /// Sets the default of a capture, through the same checks as a recorded combination. A capture
    /// that has no default shortcut loses the one it has.
    func resetToDefault(_ kind: Kind) {
        guard canReset(kind), recording == nil else { return }
        guard let defaultBinding = kind.defaultBinding else {
            removeShortcut(of: kind)
            return
        }
        pauseHotKeys()
        attempt(kind, defaultBinding)
    }

    /// Registers the saved shortcut of a capture again, for when it is not in effect. Does nothing
    /// while recording, so that the hot keys stay paused until recording ends.
    func retry(_ kind: Kind) {
        guard notInEffect.contains(kind), recording == nil, let binding = bindings[kind] else {
            return
        }
        do {
            try register(kind, binding)
            notInEffect.remove(kind)
        } catch {
            // Still not in effect, and the page keeps saying so.
        }
    }

    func clearNotice() {
        notice = nil
        noticeKind = nil
    }

    // MARK: - Private

    private func post(_ notice: Notice, under kind: Kind) {
        self.notice = notice
        noticeKind = kind
    }

    /// Whether the hot key of a capture is registered, or would be but for a recording.
    private func isRegistered(_ kind: Kind) -> Bool {
        bindings[kind] != nil && !notInEffect.contains(kind)
    }

    /// Takes the shortcut of a capture away: its hot key is let go, and none is saved. The other
    /// captures keep what they are registered with, so nothing is paused for this.
    private func removeShortcut(of kind: Kind) {
        clearNotice()
        if isRegistered(kind) { unregister(kind) }
        bindings[kind] = nil
        notInEffect.remove(kind)
        save(kind, nil)
    }

    private func pauseHotKeys() {
        for kind in Kind.allCases where isRegistered(kind) {
            unregister(kind)
        }
    }

    /// Checks `new` for `kind` and, when it passes, registers it and saves it. A combination
    /// that is rejected leaves everything as it was. The hot keys are all paused when this runs,
    /// so the capture that has the combination now has let go of it, and the system accepts it
    /// for `kind`.
    private func attempt(_ kind: Kind, _ new: HotKeyBinding) {
        clearNotice()
        let old = bindings[kind]
        // The combination already in place was reported when the app started: it is not a
        // conflict the user just chose.
        if new != old && systemShortcuts().contains(new) {
            post(.system(new), under: kind)
            restoreSavedShortcuts()
            return
        }
        let previousOwner = Kind.allCases.first { $0 != kind && bindings[$0] == new }
        do {
            try register(kind, new)
        } catch {
            post(.refused(new), under: kind)
            restoreSavedShortcuts()
            return
        }
        if new != old { save(kind, new) }
        bindings[kind] = new
        notInEffect.remove(kind)
        // The conflict comes with the registration: it only counts when the system took the
        // combination.
        if let previousOwner {
            bindings[previousOwner] = nil
            notInEffect.remove(previousOwner)
            save(previousOwner, nil)
            post(.taken(new, from: previousOwner), under: kind)
        }
        restoreSavedShortcuts(except: kind)
    }

    /// Puts back the registrations that were in place before the hot keys were paused, except for
    /// `skipped`, which was just registered. Nothing was in place for a capture that has no
    /// shortcut or whose shortcut was not in effect.
    private func restoreSavedShortcuts(except skipped: Kind? = nil) {
        for kind in Kind.allCases where kind != skipped && isRegistered(kind) {
            guard let binding = bindings[kind] else { continue }
            do {
                try register(kind, binding)
            } catch {
                notInEffect.insert(kind)
            }
        }
    }
}
