import AppKit
import SwiftUI

/// Hears when the pointer is over a part of the card of the permission guide (F-017), and takes
/// no click.
///
/// The card is a panel of an app that is not in front, and the panel is never the key window.
/// A tracking area that is active only in the key window or in the active app does not fire over
/// it, so the area here is `.activeAlways`, as those of the thumbnail and of the drawer are.
/// It is not asked for a cursor: the system lets only the app in front change the pointer
/// (ADR-023), and `.activeAlways` is not supported together with `.cursorUpdate` (ADR-031). What
/// the owner does with the news is to look different (`GuideLinkLabel`, `GuideCloseLabel`).
final class GuideHoverView: NSView {
    /// Called with `true` when the pointer comes in and `false` when it goes out, and only when
    /// that is a change.
    var onChange: (Bool) -> Void = { _ in }
    private(set) var isHovering = false

    /// The view is behind the one it is for, and what is under the pointer is that one's.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The one area follows the visible rect by itself; it is made again, and not added to, when
    /// the system asks for the areas again.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        set(true)
    }

    override func mouseExited(with event: NSEvent) {
        set(false)
    }

    /// No event of an exit comes to a view that has left its window, and a pointer that was in it
    /// is out of it then.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { set(false) }
    }

    private func set(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        onChange(hovering)
    }
}

/// `GuideHoverView` behind a view of SwiftUI: `.background(GuideHoverTracker { … })`.
struct GuideHoverTracker: NSViewRepresentable {
    var onChange: (Bool) -> Void

    func makeNSView(context: Context) -> GuideHoverView { makeHoverView() }

    func updateNSView(_ view: GuideHoverView, context: Context) { update(view) }

    func makeHoverView() -> GuideHoverView {
        let view = GuideHoverView()
        update(view)
        return view
    }

    func update(_ view: GuideHoverView) {
        view.onChange = onChange
    }
}
