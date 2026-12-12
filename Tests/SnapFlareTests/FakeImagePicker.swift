import AppKit
import Foundation

@testable import SnapFlare

/// What takes the place of the open panel of the system in a test: nothing is shown on the
/// screen, and the test says when the user chooses a file and when they cancel.
@MainActor
final class FakeImagePicker: CustomImagePicking {
    /// What a time the panel was shown asked for.
    struct Showing {
        let folder: URL?
        let window: NSWindow?
    }

    /// Whether the panel is on the screen, as far as this picker has it.
    var isShowing = false
    /// Every time the panel was shown, in order.
    private(set) var shown: [Showing] = []
    /// How many times the picker was told to let go.
    private(set) var dismissals = 0
    private var onPick: ((URL) -> Void)?

    func show(startingIn folder: URL?, over window: NSWindow?, onPick: @escaping (URL) -> Void) {
        shown.append(Showing(folder: folder, window: window))
        self.onPick = onPick
        isShowing = true
    }

    func dismiss() {
        dismissals += 1
        onPick = nil
        isShowing = false
    }

    /// The user chooses the file at `url`, and the panel closes. Nothing happens when the panel
    /// was not shown.
    func pick(_ url: URL) {
        guard isShowing, let onPick else { return }
        self.onPick = nil
        isShowing = false
        onPick(url)
    }

    /// The user cancels: the panel closes, and nobody is told of a file.
    func cancel() {
        onPick = nil
        isShowing = false
    }
}
