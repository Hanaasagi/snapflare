import AppKit
import SwiftUI

/// What the controller of the permission guide asks of the window of the card, so that its tests
/// do not need a window (F-017).
@MainActor
protocol PermissionGuidePanelDriving: AnyObject {
    /// Puts the card on screen at `frame`, in front of the window with number `windowNumber`.
    func present(at frame: CGRect, above windowNumber: Int)
    /// Moves the card, which is on screen, to `frame`, with no animation.
    func move(to frame: CGRect)
    /// Puts the card right in front of the window `windowNumber` again.
    func orderAbove(windowNumber: Int)
    /// Whether the card is in front of the window `windowNumber`.
    func isAbove(windowNumber: Int) -> Bool
    /// Takes the card off the screen.
    func hide()
    /// While it is on, the card lets the pointer through to what is under it, so that the drop
    /// of the icon lands in System Settings and not on the card.
    func setMouseThrough(_ on: Bool)
}

/// The hosting view of the card. The first click on it must act: the card never takes the focus,
/// so it is never in the window that has it, and a click that only activated a window would be
/// a lost one.
final class GuideHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        // The size of the card is set by the controller, from its geometry.
        sizingOptions = []
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}

/// The window of the card of the permission guide (F-017): a panel that never takes the focus,
/// so that System Settings stays the app in front and its window the one that is key, and that
/// sits right in front of the window of System Settings and no higher.
///
/// Its level is the ordinary one that the window of System Settings has. A level above it would
/// keep the card over every other app's windows, which is not where a card that belongs to
/// System Settings should be: with the ordinary one the card goes behind a window that is raised
/// over System Settings, and comes back with it. What the probe found: ordering the card right in
/// front of the window by its number works, a card that is not on the same level flickered when
/// System Settings was raised, and the one that is, did not.
final class PermissionGuidePanel: NSPanel, PermissionGuidePanelDriving {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    private let state: PermissionGuideCardState

    init(state: PermissionGuideCardState, actions: PermissionGuideActions) {
        self.state = state
        // The controller sets the real frame when it shows the card.
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: PermissionGuideGeometry.cardWidth, height: 100),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = false
        level = .normal
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        // Not on every space, and not over a full-screen app: the card is where System Settings
        // is, and the probe found it did not make the desktop switch.
        collectionBehavior = [.ignoresCycle]
        contentView = GuideHostingView(
            rootView: LanguageRoot { PermissionGuideCardView(state: state, actions: actions) })
    }

    func present(at frame: CGRect, above windowNumber: Int) {
        setFrame(frame, display: false)
        order(.above, relativeTo: windowNumber)
        guard !state.isPresented else { return }
        // On the next turn, so that the card is drawn once as it is not yet there, and the
        // change to presented is seen as a fade.
        Task { @MainActor [state] in state.isPresented = true }
    }

    func move(to frame: CGRect) {
        setFrame(frame, display: true)
    }

    func orderAbove(windowNumber: Int) {
        order(.above, relativeTo: windowNumber)
    }

    func isAbove(windowNumber: Int) -> Bool {
        SettingsWindowList.isWindow(self.windowNumber, above: windowNumber)
    }

    func hide() {
        orderOut(nil)
    }

    func setMouseThrough(_ on: Bool) {
        ignoresMouseEvents = on
    }
}
