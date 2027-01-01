import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The card of the attributes in the layer of the editing of a selection in place (F-014): it is as
/// large as what the tool that is on has to show, which is another size for each tool, and the tip
/// of its caret is under the button of that tool.
///
/// Unlike `QuickEditLayerViewTests`, nothing is told here about how large the card is or where
/// the buttons are: the hosting views are measured as the app measures them, in a view that is in
/// no window, and the main loop is turned for what the layer does in the turn that follows a
/// change. What a tool has, at the first display of an editing that begins with it, is the
/// measure of what it should have after another tool was chosen.
@MainActor
@Suite("QuickEditCard", .serialized, MainActorWorkload())
struct QuickEditCardTests {
    private let display = DisplayInfo(id: 7, frame: CGRect(x: 0, y: 0, width: 1000, height: 700))
    private let selection = CGRect(x: 300, y: 200, width: 400, height: 300)

    @MainActor
    private struct Rig {
        let controller: QuickEditController
        let view: QuickEditLayerView
        let scheduler: ManualScheduler
        let applied: AppliedCursors
        let timer: FakeRepeater

        var hosts: [QuickEditHostingView<AnyView>] {
            view.subviews.compactMap { $0 as? QuickEditHostingView<AnyView> }
        }

        var card: QuickEditHostingView<AnyView> { hosts[1] }
    }

    /// Where the card is, and where its tip is.
    private struct Place: Equatable {
        var frame: CGRect
        var caretX: CGFloat
        var edge: AttributeLayerGeometry.Edge
    }

    /// The layer of an editing with `tool` on, which has a card, as it is at its first display.
    private func make(tool: EditorTool) -> Rig {
        let scheduler = ManualScheduler()
        let controller = QuickEditController(
            display: display,
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: selection, visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667),
            memory: nil, scheduler: scheduler)
        controller.state.selectTool(tool)
        let applied = AppliedCursors()
        let timer = FakeRepeater()
        let view = QuickEditLayerView(
            controller: controller, locale: Locale(identifier: "en"),
            cursorKeeper: CursorKeeper(apply: applied.apply, repeater: timer.repeater))
        let rig = Rig(
            controller: controller, view: view, scheduler: scheduler, applied: applied,
            timer: timer)
        // What a window does when the view is put in it: the views are laid out, which is when
        // SwiftUI says where the buttons are.
        for host in rig.hosts { host.layoutSubtreeIfNeeded() }
        turn()
        return rig
    }

    /// What the card has at the first display of an editing with each tool on.
    private func firstDisplays(of tools: [EditorTool]) -> [EditorTool: Place] {
        var places: [EditorTool: Place] = [:]
        for tool in tools {
            let rig = make(tool: tool)
            #expect(!rig.card.isHidden, "the card is up at the first display with the \(tool) tool")
            places[tool] = place(of: rig)
        }
        return places
    }

    private func place(of rig: Rig) -> Place {
        Place(
            frame: rig.card.frame, caretX: rig.view.cardAppearance.caretX,
            edge: rig.view.cardAppearance.edge)
    }

    /// The main loop turns a few times, which is what a view that does something in the turn that
    /// follows a change needs.
    private func turn(_ times: Int = 4) {
        for _ in 0..<times {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
    }

    /// The tool is chosen with a click on its button, and the turns that follow are taken: that
    /// of the main loop, and that of the controller.
    private func choose(_ tool: EditorTool, in rig: Rig) {
        rig.controller.state.pressTool(tool)
        turn()
        rig.scheduler.advance(by: 0)
    }

    /// What is wrong with the card of `rig`, if anything, when it should be as `wanted` says.
    private func problems(of rig: Rig, wanted: Place) -> [String] {
        let card = rig.card
        var found: [String] = []
        if card.isHidden { found.append("the card is hidden") }
        let now = place(of: rig)
        if now != wanted { found.append("the card is \(now), it should be \(wanted)") }
        // What the card holds is drawn at its own size, in the middle of its frame, and its tip is
        // `caretX` from the left of what is drawn: a frame of another size moves the tip.
        card.layoutSubtreeIfNeeded()
        let holds = card.fittingSize
        if card.frame.size != holds {
            found.append("the card is \(card.frame.size) and holds \(holds)")
        }
        if now.caretX > holds.width - AttributeLayerGeometry.caretInset + 0.5 {
            found.append("the tip, \(now.caretX), is not on the card, which is \(holds.width) wide")
        }
        return found
    }

    // MARK: A tool is chosen

    @Test("the card is as wide as the tool that is chosen, and its tip is where it was at first")
    func tipFollowsTheTool() {
        // Narrow and wide ones in turn: the card of the spotlight is half of the card of the
        // rectangle, and that of the text is wider than most.
        let tools: [EditorTool] = [
            .line, .rectangle, .spotlight, .mosaic, .text, .arrow, .ellipse, .pen, .spotlight,
            .rectangle,
        ]
        let first = firstDisplays(of: Array(Set(tools)))
        let rig = make(tool: .rectangle)
        for tool in tools {
            choose(tool, in: rig)
            let found = problems(of: rig, wanted: first[tool]!)
            #expect(found.isEmpty, "after the \(tool) tool: \(found)")
        }
    }

    @Test("the card is put in the turn that follows the click, ahead of the controller's own")
    func putInTheTurnThatFollowsTheClick() {
        let first = firstDisplays(of: [.spotlight])
        let rig = make(tool: .rectangle)
        rig.controller.state.pressTool(.spotlight)
        // The controller's own turn is the scheduler's, which has not come: a frame that was
        // drawn before it would have the new card in the place and with the caret of the old.
        #expect(rig.scheduler.pending == 1)
        turn()
        #expect(rig.scheduler.pending == 1)
        let found = problems(of: rig, wanted: first[.spotlight]!)
        #expect(found.isEmpty, "\(found)")
    }

    @Test("a tool that is chosen when there is no card brings it up, as wide as it is")
    func cardComesUp() {
        let tools: [EditorTool] = [.spotlight, .text, .line]
        let first = firstDisplays(of: tools)
        let rig = make(tool: .rectangle)
        // The select tool with nothing selected has no card.
        choose(.select, in: rig)
        #expect(rig.card.isHidden)
        for tool in tools {
            choose(tool, in: rig)
            let found = problems(of: rig, wanted: first[tool]!)
            #expect(found.isEmpty, "after the \(tool) tool: \(found)")
            choose(.select, in: rig)
            #expect(rig.card.isHidden, "after the select tool, from the \(tool) tool")
        }
    }

    @Test("a click on the tool that is on puts the card away, and another brings it back")
    func putAwayAndBack() {
        let first = firstDisplays(of: [.text])
        let rig = make(tool: .text)
        choose(.text, in: rig)
        #expect(rig.card.isHidden)
        choose(.text, in: rig)
        let found = problems(of: rig, wanted: first[.text]!)
        #expect(found.isEmpty, "\(found)")
    }
}
