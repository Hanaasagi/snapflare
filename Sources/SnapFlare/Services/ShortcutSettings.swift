import Combine
import Foundation

/// The state of the shortcut page of Settings (F-009): the saved shortcut, whether it is in
/// effect, what the recorder is doing, and the notice under the control.
///
/// It decides what each key press means while recording; reading the key presses is the job of the
/// recorder control (`RecorderInput`). The hot key is paused while recording, so the combination
/// being replaced can be pressed again without taking a screenshot, and every way out of recording
/// puts things back as they were: a shortcut that was working works again.
@MainActor
final class ShortcutSettings: ObservableObject {
    /// What the user is told below the control.
    enum Notice: Equatable {
        /// A key was pressed without command, control or option.
        case needsModifier
        /// The combination is a macOS system shortcut; the shortcut stays as it was.
        case system(HotKeyBinding)
        /// macOS refused to register the combination; the shortcut stays as it was.
        case refused(HotKeyBinding)
    }

    /// The saved shortcut; nil when the user removed it.
    @Published private(set) var binding: HotKeyBinding?
    /// True while the saved shortcut is not registered: macOS refused it and the user chose not
    /// to try again, or putting it back after a cancelled recording failed.
    @Published private(set) var notInEffect: Bool
    @Published private(set) var isRecording = false
    @Published private(set) var notice: Notice?

    private let register: @MainActor (HotKeyBinding) throws -> Void
    private let unregister: @MainActor () -> Void
    private let systemShortcuts: @MainActor () -> [HotKeyBinding]
    private let save: @MainActor (HotKeyBinding?) -> Void

    /// - Parameters:
    ///   - binding: The saved shortcut, nil when the user removed it. It is taken to be in effect:
    ///     the app registers it after this is made, and says so if that fails
    ///     (`registrationFailedAtLaunch`).
    ///   - register: Registers a combination, replacing the one in place.
    ///   - unregister: Takes the registered combination away.
    ///   - systemShortcuts: The macOS system shortcuts that are enabled now.
    ///   - save: Stores the shortcut, or nil for none, in the preferences.
    init(
        binding: HotKeyBinding?,
        register: @escaping @MainActor (HotKeyBinding) throws -> Void,
        unregister: @escaping @MainActor () -> Void,
        systemShortcuts: @escaping @MainActor () -> [HotKeyBinding] = { SystemShortcuts.enabled() },
        save: @escaping @MainActor (HotKeyBinding?) -> Void
    ) {
        self.binding = binding
        notInEffect = false
        self.register = register
        self.unregister = unregister
        self.systemShortcuts = systemShortcuts
        self.save = save
    }

    /// Whether Restore Default has something to do: the shortcut is something else, or not set.
    var canReset: Bool { binding != .fullScreen }

    /// The saved shortcut could not be registered when the app started, and the user chose not to
    /// try again. The page says so and offers `retry`.
    func registrationFailedAtLaunch() {
        notInEffect = binding != nil
    }

    // MARK: - Recording

    func beginRecording() {
        guard !isRecording else { return }
        notice = nil
        isRecording = true
        unregister()
    }

    /// Acts on a key press. Does nothing when nothing is being recorded.
    func handle(_ input: RecorderInput) {
        guard isRecording else { return }
        switch input {
        case .cancel:
            cancelRecording()
        case .clear:
            isRecording = false
            binding = nil
            notInEffect = false
            notice = nil
            save(nil)
        case .needsModifier:
            notice = .needsModifier
        case .accept(let new):
            isRecording = false
            attempt(new)
        }
    }

    /// Ends recording with the shortcut as it was. Also the way out when the user clicks away,
    /// switches the tab, closes the window or leaves the app.
    func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
        notice = nil
        restoreSavedShortcut()
    }

    // MARK: - Other ways to change the shortcut

    /// Sets the default, through the same checks as a recorded combination.
    func resetToDefault() {
        guard canReset, !isRecording else { return }
        attempt(.fullScreen)
    }

    /// Registers the saved shortcut again, for when it is not in effect. Does nothing while
    /// recording, so that the hot key stays paused until recording ends.
    func retry() {
        guard notInEffect, !isRecording, let binding else { return }
        do {
            try register(binding)
            notInEffect = false
        } catch {
            // Still not in effect, and the page keeps saying so.
        }
    }

    func clearNotice() {
        notice = nil
    }

    // MARK: - Private

    /// Checks `new` and, when it passes, registers it and saves it. A combination that is
    /// rejected leaves everything as it was.
    private func attempt(_ new: HotKeyBinding) {
        notice = nil
        // The combination already in place was reported when the app started: it is not a
        // conflict the user just chose.
        if new != binding && systemShortcuts().contains(new) {
            notice = .system(new)
            restoreSavedShortcut()
            return
        }
        do {
            try register(new)
        } catch {
            notice = .refused(new)
            restoreSavedShortcut()
            return
        }
        if new != binding { save(new) }
        binding = new
        notInEffect = false
    }

    /// Puts back the registration that was in place before a try. Nothing was in place when the
    /// shortcut is not set or was not in effect.
    private func restoreSavedShortcut() {
        guard let binding, !notInEffect else { return }
        do {
            try register(binding)
        } catch {
            notInEffect = true
        }
    }
}
