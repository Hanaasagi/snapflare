import AppKit

/// How the thumbnail stays on screen while the user slides between desktops (ADR-014).
///
/// Two ways are kept working, so that the app can change from one to the other in one place,
/// `ThumbnailController.defaultPinning`:
/// - `OverlaySpacePinning`, what the app uses. It makes private system calls, so an app that
///   uses it cannot go to the Mac App Store.
/// - `PublicWindowPinning`, what the app did before, and what a Mac App Store build needs. It
///   only sets public window properties. With it the thumbnail slides away with the old desktop
///   and comes back about a second later.
@MainActor
protocol ThumbnailPinning {
    /// The window level of the thumbnail panel.
    var level: NSWindow.Level { get }
    /// How the thumbnail panel behaves across desktops and full-screen apps.
    var collectionBehavior: NSWindow.CollectionBehavior { get }
    /// Called right after the panel has been put on screen.
    func pin(windowNumber: Int)
    /// Called when the app quits.
    func tearDown()
}

extension ThumbnailPinning {
    /// Above full-screen apps, like the flash.
    var level: NSWindow.Level { .screenSaver }

    /// On every desktop and over full-screen apps. Both strategies need these: in the probe, a
    /// tile in the overlay Space without them vanished over a full-screen app, and a tile
    /// without `.stationary` and without an overlay Space vanished there as well (ADR-014).
    var collectionBehavior: NSWindow.CollectionBehavior {
        [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }
}

/// What the thumbnail did before ADR-014: only public window properties, nothing more.
struct PublicWindowPinning: ThumbnailPinning {
    func pin(windowNumber: Int) {}
    func tearDown() {}
}

/// The public window properties, and on top of them a move of the panel into the app's own
/// overlay Space, where it takes no part in desktop switches. When that Space is not available,
/// the panel behaves like the one of `PublicWindowPinning`.
struct OverlaySpacePinning: ThumbnailPinning {
    private let space: OverlaySpace

    init(space: OverlaySpace = .shared) {
        self.space = space
    }

    func pin(windowNumber: Int) {
        space.add(windowNumber: windowNumber)
    }

    func tearDown() {
        space.destroy()
    }
}
