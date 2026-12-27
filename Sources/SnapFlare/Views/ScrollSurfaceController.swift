import AppKit
import SwiftUI

/// What a scrolling capture puts on the real screen: the line round the area and the control bar,
/// each in a panel of its own (F-101).
///
/// Neither panel takes the front from the app the user is scrolling, so showing them leaves the
/// wheel and the keys with that app. The line's panel lets every event through to the page
/// behind it, and the bar's panel takes only the clicks on its buttons. Both are windows of this
/// app, which the capture leaves out of its pictures, so neither is ever in them.
///
/// Panels need a real screen, so this class has no unit test: what it does is put the pieces
/// together, and the pieces are tested (`ScrollBarGeometry`, `ScrollRingGeometry`, the mouse
/// handling of `ScrollBarEventView`). The windows themselves are for the L4 steps of F-101.
@MainActor
final class ScrollSurfaceController: ScrollSurface {
    /// A panel that never becomes key or main, so the app in front stays in front.
    private final class SurfacePanel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    /// The line sits at the level of the selection overlay, over the menu bar and over full-screen
    /// apps; the bar is one step above it, so nothing of the line ever covers a button.
    private static let ringLevel = NSWindow.Level.screenSaver
    private static let barLevel = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)

    private var ring: SurfacePanel?
    private var bar: SurfacePanel?
    private var ringView: NSHostingView<ScrollRingView>?
    private var barView: ScrollBarEventView?

    // MARK: - ScrollSurface

    func present(
        region: CGRect, on screen: DisplayInfo, showing display: ScrollDisplay,
        onPress: @escaping @MainActor (ScrollBarGeometry.Button) -> Void
    ) {
        guard ring == nil else { return }

        let ringHost = NSHostingView(rootView: ScrollRingView(tone: display.phase.tone))
        let ringPanel = makePanel(frame: ScrollRingGeometry.windowFrame(for: region))
        ringPanel.level = Self.ringLevel
        ringPanel.ignoresMouseEvents = true
        ringPanel.hasShadow = false
        ringPanel.contentView = ringHost

        // The bar stays on the display, clear of the menu bar and the Dock.
        let usable =
            NSScreen.screens.first { $0.displayID == screen.id }?.visibleFrame ?? screen.frame
        let placement = ScrollBarGeometry.placement(for: region, in: usable)
        let content = ScrollBarEventView(display: display)
        content.locale = LanguageStore.shared.snapshot.uiLocale
        content.onPress = onPress
        let barPanel = makePanel(frame: placement.frame)
        barPanel.level = Self.barLevel
        barPanel.hasShadow = true
        barPanel.contentView = content

        ring = ringPanel
        bar = barPanel
        ringView = ringHost
        barView = content
        ringPanel.orderFrontRegardless()
        barPanel.orderFrontRegardless()
    }

    func update(_ display: ScrollDisplay) {
        ringView?.rootView = ScrollRingView(tone: display.phase.tone)
        barView?.show(display)
    }

    func dismiss() {
        for panel in [bar, ring] {
            panel?.orderOut(nil)
            panel?.close()
        }
        ring = nil
        bar = nil
        ringView = nil
        barView = nil
    }

    // MARK: - Building

    private func makePanel(frame: CGRect) -> SurfacePanel {
        let panel = SurfacePanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // Without this the window server pops a panel in with a scale and fades it out, which
        // looks wrong on a line that has to be exactly round the area.
        panel.animationBehavior = .none
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [
            .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
        ]
        panel.setFrame(frame, display: false)
        return panel
    }
}
