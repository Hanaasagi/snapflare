import AppKit
import Testing

@testable import SnapFlare

/// A window for the preview that only writes down what it was asked to do.
@MainActor
final class FakePeeking: DrawerPeeking {
    enum Call: Equatable {
        case show(pixels: CGSize, layout: PeekGeometry.Layout)
        case hide
    }

    private(set) var calls: [Call] = []

    func show(_ picture: CGImage, layout: PeekGeometry.Layout) {
        calls.append(
            .show(pixels: CGSize(width: picture.width, height: picture.height), layout: layout))
    }

    func hide() { calls.append(.hide) }

    /// The width in pixels of each picture that was shown, in order.
    var shownWidths: [Int] {
        calls.compactMap { call -> Int? in
            guard case .show(let pixels, _) = call else { return nil }
            return Int(pixels.width)
        }
    }
}

/// The preview of a tile, which Space opens: which tile it is for, what it shows and where, and
/// what ends it (F-013 "空格预览"). The geometry of the window and the window itself have tests of
/// their own.
@MainActor
@Suite("DrawerController, the preview")
struct DrawerPeekTests {
    private let space = HotKeyBinding(keyCode: DrawerKeys.space, modifiers: [])
    private let left = HotKeyBinding(keyCode: DrawerKeys.leftArrow, modifiers: [])
    private let right = HotKeyBinding(keyCode: DrawerKeys.rightArrow, modifiers: [])
    private let escape = HotKeyBinding(keyCode: DrawerKeys.escape, modifiers: [])
    private let deleteKey = HotKeyBinding(keyCode: DrawerKeys.delete, modifiers: [])

    /// A rig whose readable records each have an original: 600 × 400 pixels for the newest, and 20
    /// pixels wider for each tile after it, so that the pictures can be told apart. The records
    /// are of a screen of scale 2, so the first is 300 × 200 points.
    private func make(count: Int = 12, damaged: Set<Int> = []) -> DrawerRig {
        let rig = DrawerRig(count: count, damaged: damaged)
        for (index, record) in rig.recents.records.enumerated() where !record.isDamaged {
            rig.recents.originals[record.id] = TestImages.redBlue(
                width: 600 + 20 * index, height: 400)
        }
        return rig
    }

    /// What the window is shown for the tile `index`, when the drawer has `count` tiles.
    private func shown(_ index: Int, count: Int = 12, in rig: DrawerRig) -> FakePeeking.Call {
        .show(
            pixels: CGSize(width: 600 + 20 * index, height: 400),
            layout: PeekGeometry.layout(
                picture: CGSize(width: 300 + 10 * index, height: 200),
                visible: DrawerRig.screen.visible, drawer: rig.frame(count: count)))
    }

    /// Opens the drawer and the preview of its first tile, and waits for the picture.
    private func peeking(_ rig: DrawerRig) async {
        rig.controller.toggle()
        rig.backend.press(space)
        await rig.controller.peekLoading?.value
    }

    private func originalsAsked(_ rig: DrawerRig) -> [String] {
        rig.recents.calls.filter { $0.hasPrefix("original") }
    }

    // MARK: - Opening

    @Test("Space shows the original of the selected tile, laid out beside the drawer")
    func spaceShows() async {
        let rig = make()

        await peeking(rig)

        #expect(originalsAsked(rig) == ["original \(rig.ids[0])"])
        #expect(rig.peeking.calls == [shown(0, in: rig)])
        guard case .show(_, let layout) = rig.peeking.calls.first else { return }
        #expect(rig.controller.peekFrame == layout.frame)
        #expect(!layout.frame.intersects(rig.controller.frame))
    }

    @Test("the picture is laid out at the size of the screen it was taken on")
    func sizeInPoints() async {
        let rig = make()
        rig.recents.records = rig.recents.records.map {
            RecentRecord(
                id: $0.id, capturedAt: $0.capturedAt,
                details: .init(pixelWidth: 3024, pixelHeight: 1964, scale: 1))
        }

        await peeking(rig)

        // At scale 1 the 600 × 400 pixels are 600 × 400 points, not 300 × 200.
        let expected = PeekGeometry.layout(
            picture: CGSize(width: 600, height: 400), visible: DrawerRig.screen.visible,
            drawer: rig.frame(count: 12))
        #expect(
            rig.peeking.calls == [.show(pixels: CGSize(width: 600, height: 400), layout: expected)])
    }

    @Test("Space on a damaged tile does nothing: there is no original to show")
    func spaceOnADamagedTile() async {
        let rig = make(damaged: [0])

        await peeking(rig)

        #expect(rig.peeking.calls.isEmpty)
        #expect(originalsAsked(rig).isEmpty)
        #expect(rig.controller.peekFrame == .zero)
    }

    // MARK: - Closing

    @Test("Space again takes the preview away, and the drawer stays")
    func spaceAgain() async {
        let rig = make()
        await peeking(rig)

        rig.backend.press(space)

        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])
        #expect(rig.controller.peekFrame == .zero)
        #expect(rig.controller.isOpen)
    }

    @Test("Esc takes the preview away first, and the drawer with the next Esc")
    func escapeOneLayerAtATime() async {
        let rig = make()
        await peeking(rig)

        rig.backend.press(escape)
        #expect(rig.controller.isOpen)
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])
        #expect(rig.windowing.calls.filter { $0 == .fall }.isEmpty)

        rig.backend.press(escape)
        #expect(!rig.controller.isOpen)
        #expect(rig.windowing.calls.last == .fall)
    }

    @Test(
        "whatever closes the drawer takes the preview with it",
        arguments: [
            DrawerController.CollapseReason.hotKey, .closeKey, .copied, .edited, .pinned,
            .captureStarted, .failure, .trigger(.appChanged),
        ])
    func closingTheDrawer(reason: DrawerController.CollapseReason) async {
        let rig = make()
        await peeking(rig)

        rig.controller.collapse(reason)

        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])
        #expect(rig.controller.peekFrame == .zero)
    }

    @Test("the shortcut of the drawer closes both, and the drawer opens again without a preview")
    func shortcutClosesBoth() async {
        let rig = make()
        await peeking(rig)

        rig.controller.toggle()
        #expect(!rig.controller.isOpen)
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])

        rig.controller.toggle()
        #expect(rig.controller.isOpen)
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])

        // The preview is for Space to ask again.
        rig.backend.press(space)
        await rig.controller.peekLoading?.value
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide, shown(0, in: rig)])
    }

    // MARK: - Following the selection

    @Test("the preview follows the selection when a key moves it, with no hiding in between")
    func followsTheKeys() async {
        let rig = make()
        await peeking(rig)

        rig.backend.press(right)
        await rig.controller.peekLoading?.value
        rig.backend.press(right)
        await rig.controller.peekLoading?.value
        rig.backend.press(left)
        await rig.controller.peekLoading?.value

        #expect(rig.peeking.shownWidths == [600, 620, 640, 620])
        #expect(!rig.peeking.calls.contains(.hide))
        #expect(rig.controller.peekFrame == layoutFrame(ofTile: 1, in: rig))
    }

    @Test("the preview follows the selection when the pointer takes it")
    func followsThePointer() async {
        let rig = make()
        await peeking(rig)

        rig.controller.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        rig.controller.pointerMoved(to: CGPoint(x: 110, y: 80), over: 0)
        rig.controller.pointerMoved(to: CGPoint(x: 300, y: 80), over: 2)
        await rig.controller.peekLoading?.value

        #expect(rig.controller.selected == 2)
        #expect(rig.peeking.shownWidths == [600, 640])
    }

    @Test("a screenshot that arrives, or a wheel that scrolls, leaves the preview as it is")
    func otherChangesLeaveItAlone() async {
        let rig = make()
        await peeking(rig)

        rig.controller.wheel(by: 100)
        rig.recents.records.insert(DrawerFixtures.record(secondsAfter: 100), at: 0)
        rig.controller.pointerMoved(to: CGPoint(x: 100, y: 80), over: 1)

        #expect(rig.peeking.calls == [shown(0, in: rig)])
        #expect(originalsAsked(rig).count == 1)
    }

    @Test("a tile that cannot be shown ends the preview, and the next tile has it again")
    func unreadableOriginal() async {
        let rig = make()
        rig.recents.originals[rig.ids[1]] = nil
        await peeking(rig)

        rig.backend.press(right)
        await rig.controller.peekLoading?.value
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])
        #expect(rig.controller.peekFrame == .zero)
        #expect(rig.controller.isOpen)

        rig.backend.press(right)
        await rig.controller.peekLoading?.value
        #expect(rig.peeking.shownWidths == [600, 640])
    }

    @Test("a damaged tile ends the preview, and moving on from it does not bring it back")
    func damagedTileEndsIt() async {
        let rig = make(damaged: [1])
        await peeking(rig)

        rig.backend.press(right)
        rig.backend.press(right)
        await rig.controller.peekLoading?.value

        #expect(rig.controller.selected == 2)
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])
        #expect(originalsAsked(rig) == ["original \(rig.ids[0])"])
    }

    @Test("a tile that turns out to be damaged while it is shown ends the preview")
    func turningDamagedEndsIt() async {
        let rig = make()
        await peeking(rig)

        var list = rig.recents.records
        list[0] = RecentRecord(id: list[0].id, capturedAt: list[0].capturedAt, details: nil)
        rig.recents.records = list

        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])
    }

    // MARK: - Deleting

    @Test("deleting the tile that is shown shows the one that takes its place")
    func deleteShowsTheNext() async {
        let rig = make()
        await peeking(rig)

        rig.backend.press(deleteKey)
        await rig.controller.peekLoading?.value

        #expect(rig.peeking.calls == [shown(0, in: rig), shown(1, count: 11, in: rig)])
    }

    @Test("deleting the last tile ends the preview")
    func deleteTheOnlyTile() async {
        let rig = make(count: 1)
        await peeking(rig)

        rig.backend.press(deleteKey)

        #expect(rig.peeking.calls == [shown(0, count: 1, in: rig), .hide])
        #expect(rig.controller.peekFrame == .zero)
    }

    // MARK: - Dragging

    @Test("a drag that begins ends the preview, and giving the drag up does not bring it back")
    func dragEndsIt() async {
        let rig = make()
        await peeking(rig)

        rig.controller.dragBegan()
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])

        rig.controller.dragEnded(accepted: false)
        await rig.controller.peekLoading?.value
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])

        // The keys are back, and Space opens the preview anew.
        rig.backend.press(space)
        await rig.controller.peekLoading?.value
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide, shown(0, in: rig)])
    }

    // MARK: - Clicks

    @Test("a click on the preview leaves the drawer and the preview as they are")
    func clickOnThePreview() async {
        let rig = make()
        await peeking(rig)
        let frame = rig.controller.peekFrame

        rig.clicks.click(at: CGPoint(x: frame.midX, y: frame.midY))

        #expect(rig.controller.isOpen)
        #expect(rig.peeking.calls == [shown(0, in: rig)])
    }

    @Test("a click outside both closes the drawer, and the preview with it")
    func clickOutside() async {
        let rig = make()
        await peeking(rig)
        let drawer = rig.controller.frame
        let preview = rig.controller.peekFrame
        let outside = CGPoint(x: max(drawer.maxX, preview.maxX) + 20, y: drawer.maxY + 200)
        #expect(!drawer.contains(outside))
        #expect(!preview.contains(outside))

        rig.clicks.click(at: outside)

        #expect(!rig.controller.isOpen)
        #expect(rig.peeking.calls == [shown(0, in: rig), .hide])
    }

    // MARK: - A picture that comes late

    @Test("a picture that comes after the selection moved on is never shown")
    func lateOriginalOfAnotherTile() async {
        let rig = make()
        rig.recents.holdsOriginals = true
        rig.controller.toggle()
        rig.backend.press(space)
        let first = rig.controller.peekLoading
        rig.backend.press(right)
        let second = rig.controller.peekLoading

        await rig.recents.deliverOriginals(asked: 2)
        await first?.value
        await second?.value

        #expect(rig.peeking.calls == [shown(1, in: rig)])
    }

    @Test("a picture that comes after the preview ended is never shown")
    func lateOriginalAfterTheEnd() async {
        let rig = make()
        rig.recents.holdsOriginals = true
        rig.controller.toggle()
        rig.backend.press(space)
        let loading = rig.controller.peekLoading
        rig.backend.press(space)

        await rig.recents.deliverOriginals(asked: 1)
        await loading?.value

        #expect(rig.peeking.calls == [.hide])
        #expect(rig.controller.peekFrame == .zero)
    }

    @Test("a picture that comes after the drawer closed is never shown")
    func lateOriginalAfterTheDrawerClosed() async {
        let rig = make()
        rig.recents.holdsOriginals = true
        rig.controller.toggle()
        rig.backend.press(space)
        let loading = rig.controller.peekLoading
        rig.controller.collapse()

        await rig.recents.deliverOriginals(asked: 1)
        await loading?.value

        #expect(rig.peeking.calls == [.hide])
    }

    @Test("while the picture is read the tile before keeps its preview, and nothing blinks")
    func theOldPictureStaysWhileTheNewOneLoads() async {
        let rig = make()
        await peeking(rig)
        rig.recents.holdsOriginals = true

        rig.backend.press(right)
        #expect(rig.peeking.calls == [shown(0, in: rig)])
        #expect(rig.controller.peekFrame != .zero)

        await rig.recents.deliverOriginals(asked: 1)
        await rig.controller.peekLoading?.value
        #expect(rig.peeking.calls == [shown(0, in: rig), shown(1, in: rig)])
    }

    // MARK: - Helpers

    private func layoutFrame(ofTile index: Int, in rig: DrawerRig) -> CGRect {
        guard case .show(_, let layout) = shown(index, in: rig) else { return .zero }
        return layout.frame
    }
}
