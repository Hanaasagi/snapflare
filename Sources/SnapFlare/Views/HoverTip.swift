import AppKit
import SwiftUI

/// A hover tooltip for an icon-only control (M12.5, ADR-065). The system tooltip (`.help`) does not
/// present over the non-activating panels the bars live in, so the tip is self-drawn
/// (`ToolTipWindow`). Detection is SwiftUI's own hover (`.onHover`): no AppKit view is laid into the
/// control, so it still renders off-screen (`ImageRenderer`) for the tests and the previews. The
/// tip pops above the control, centered on it; the control's rect on the screen is worked out from
/// its global frame and the window's content rect.
struct HoverTip: ViewModifier {
    /// What the tip says; nil or empty for none.
    let text: String?
    /// What shows the tip. The real one by default; a test passes its own.
    var presenter: ToolTipPresenting = RealToolTipPresenter()

    /// The control's frame in the window's global space, kept as the layout reports it.
    @State private var global: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .background {
                // The frame is kept straight from the geometry, not through a preference: a
                // preference read on the same view fired once with `.zero` and never the real
                // frame, which put every tip at the window's top-left corner (M12.5, L4).
                GeometryReader { proxy in
                    let frame = proxy.frame(in: .global)
                    Color.clear
                        .onAppear { global = frame }
                        .onChange(of: frame) { _, new in global = new }
                }
            }
            .onHover { hovering in
                Self.act(hovering: hovering, text: text, anchor: anchor(), presenter: presenter)
            }
    }

    /// The control's rect on the screen, from its global frame and the content rect of the window
    /// it is in. That window is the frontmost one under the pointer — the bar's panel, or the
    /// attribute card's own panel, which is not the key window — because the global frame is
    /// relative to that window's content (M12.5, L4). A small rect at the pointer when none is found.
    private func anchor() -> CGRect {
        let mouse = NSEvent.mouseLocation
        if let window = NSApp.windows.last(where: {
            $0.isVisible && !$0.ignoresMouseEvents && $0.frame.contains(mouse)
        }) {
            return ToolTipGeometry.screenRect(
                global: global, content: window.contentRect(forFrameRect: window.frame))
        }
        return CGRect(x: mouse.x - 14, y: mouse.y, width: 28, height: 24)
    }

    /// What a hover does: resting on a named control shows the tip, leaving takes it down; no name
    /// means no tip. With a stub presenter a test drives it without a window.
    @MainActor
    static func act(
        hovering: Bool, text: String?, anchor: CGRect, presenter: ToolTipPresenting
    ) {
        if hovering {
            guard let text, !text.isEmpty else { return }
            presenter.show(text: text, anchor: anchor)
        } else {
            presenter.hide()
        }
    }
}

extension View {
    /// Names this control with a hover tooltip (M12.5). Pass nil for none. The tip is self-drawn
    /// (`ToolTipWindow`) so it shows over the non-activating panels the bars live in.
    func hoverTip(_ text: String?) -> some View {
        modifier(HoverTip(text: text))
    }
}
