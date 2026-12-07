import CoreGraphics
import Testing

@testable import SnapFlare

/// A model that a test drives. `#expect` cannot hold a call that changes a value, so the tests
/// go through this.
private final class Driven {
    private(set) var model: DrawerModel

    init(_ records: [RecentRecord]) {
        model = DrawerModel(records: records)
    }

    var selected: Int? { model.selected }
    var selectedRecord: RecentRecord? { model.selectedRecord }
    var records: [RecentRecord] { model.records }
    var owner: DrawerModel.Owner { model.owner }
    var scrolledByWheel: Bool { model.scrolledByWheel }
    var isPeeking: Bool { model.isPeeking }

    func press(_ command: DrawerCommand, viewport: DrawerViewport) -> [DrawerModel.Effect] {
        model.press(command, viewport: viewport)
    }

    func click(_ index: Int, on target: DrawerGeometry.Target) -> [DrawerModel.Effect] {
        model.click(index, on: target)
    }

    func pointerMoved(to point: CGPoint, over index: Int?) {
        model.pointerMoved(to: point, over: index)
    }

    func wheelScrolled() {
        model.wheelScrolled()
    }

    func replace(records: [RecentRecord]) {
        model.replace(records: records)
    }

    func endPeek() {
        model.endPeek()
    }
}

/// The selection of the drawer and who owns it: F-013 "选中与滚动", "拉回式" and the key table.
@Suite("DrawerModel")
struct DrawerModelTests {
    /// The row at its start, in a viewport where 6 tiles fit: a page is 5.
    private let wide = DrawerViewport(offset: 0, width: 1280)

    private func model(_ count: Int, damaged: Set<Int> = []) -> Driven {
        Driven(DrawerFixtures.records(count, damaged: damaged))
    }

    private func ids(_ count: Int, damaged: Set<Int> = []) -> [String] {
        DrawerFixtures.records(count, damaged: damaged).map(\.id)
    }

    // MARK: - Start

    @Test("the newest tile is selected, and the keyboard has it")
    func start() {
        let drawer = model(5)
        #expect(drawer.selected == 0)
        #expect(drawer.selectedRecord?.id == ids(5)[0])
        #expect(drawer.owner == .keyboard)
        #expect(!drawer.scrolledByWheel)
    }

    @Test("an empty drawer selects nothing, and only Esc does anything")
    func empty() {
        let drawer = model(0)
        #expect(drawer.selected == nil)
        #expect(drawer.selectedRecord == nil)
        for command: DrawerCommand in [
            .previous, .next, .first, .last, .copy, .edit, .pin, .peek, .delete,
        ] {
            #expect(drawer.press(command, viewport: wide) == [], "\(command)")
        }
        #expect(drawer.press(.close, viewport: wide) == [.close])
    }

    // MARK: - Moving

    @Test("the arrows move one tile and ask for it to be brought into view")
    func arrows() {
        let drawer = model(5)
        #expect(drawer.press(.next, viewport: wide) == [.reveal(1)])
        #expect(drawer.press(.next, viewport: wide) == [.reveal(2)])
        #expect(drawer.selected == 2)
        #expect(drawer.press(.previous, viewport: wide) == [.reveal(1)])
        #expect(drawer.selected == 1)
    }

    @Test("at the end of the row an arrow nudges it and does not wrap around")
    func ends() {
        let drawer = model(3)
        #expect(drawer.press(.previous, viewport: wide) == [.bump(.leading)])
        #expect(drawer.selected == 0)
        #expect(drawer.press(.last, viewport: wide) == [.reveal(2)])
        #expect(drawer.press(.next, viewport: wide) == [.bump(.trailing)])
        #expect(drawer.selected == 2)
    }

    @Test("Option and an arrow jump a page less one, and stop at the ends")
    func pages() {
        let drawer = model(20)
        let forward = [5, 10, 15, 19]
        for target in forward {
            #expect(drawer.press(.pageForward, viewport: wide) == [.reveal(target)])
        }
        #expect(drawer.press(.pageForward, viewport: wide) == [.bump(.trailing)])
        for target in [14, 9, 4, 0] {
            #expect(drawer.press(.pageBack, viewport: wide) == [.reveal(target)])
        }
        #expect(drawer.press(.pageBack, viewport: wide) == [.bump(.leading)])
    }

    @Test("a page is what the viewport shows less one: 2 tiles in a narrow one")
    func pageOfANarrowDrawer() {
        let drawer = model(10)
        let narrow = DrawerViewport(offset: 0, width: 592)
        #expect(drawer.press(.pageForward, viewport: narrow) == [.reveal(2)])
    }

    @Test("Home and End go to the ends of the row, and nudge when they are there")
    func homeAndEnd() {
        let drawer = model(10)
        #expect(drawer.press(.last, viewport: wide) == [.reveal(9)])
        #expect(drawer.press(.last, viewport: wide) == [.bump(.trailing)])
        #expect(drawer.press(.first, viewport: wide) == [.reveal(0)])
        #expect(drawer.press(.first, viewport: wide) == [.bump(.leading)])
    }

    // MARK: - What a tile can be asked

    @Test("copy and edit name the selected record")
    func copyAndEdit() {
        let drawer = model(4)
        let names = ids(4)
        #expect(drawer.press(.copy, viewport: wide) == [.copy(names[0])])
        #expect(drawer.press(.edit, viewport: wide) == [.edit(names[0])])
        _ = drawer.press(.next, viewport: wide)
        #expect(drawer.press(.copy, viewport: wide) == [.copy(names[1])])
        #expect(drawer.selected == 1)
    }

    @Test("pin names the selected record, and a click on the pin button names its tile")
    func pin() {
        let drawer = model(4)
        let names = ids(4)
        #expect(drawer.press(.pin, viewport: wide) == [.pin(names[0])])
        _ = drawer.press(.next, viewport: wide)
        #expect(drawer.press(.pin, viewport: wide) == [.pin(names[1])])
        #expect(drawer.selected == 1)
        #expect(drawer.click(3, on: .pin) == [.pin(names[3])])
        #expect(drawer.selected == 1)
        #expect(drawer.click(7, on: .pin) == [])
    }

    @Test("a record that cannot be read is selected like any other, and can only be deleted")
    func damaged() {
        let drawer = model(3, damaged: [0])
        let names = ids(3, damaged: [0])
        #expect(drawer.press(.copy, viewport: wide) == [])
        #expect(drawer.press(.edit, viewport: wide) == [])
        #expect(drawer.press(.pin, viewport: wide) == [])
        #expect(drawer.click(0, on: .body) == [])
        #expect(drawer.click(0, on: .copy) == [])
        #expect(drawer.click(0, on: .pin) == [])
        #expect(drawer.press(.next, viewport: wide) == [.reveal(1)])
        #expect(drawer.press(.previous, viewport: wide) == [.reveal(0)])
        #expect(drawer.press(.delete, viewport: wide) == [.delete(names[0]), .reveal(0)])
        #expect(drawer.records.count == 2)
    }

    // MARK: - Deleting

    @Test("deleting selects the next older tile, which takes the same place")
    func deleteSelectsTheNextOlder() {
        let drawer = model(5)
        let names = ids(5)
        #expect(drawer.press(.delete, viewport: wide) == [.delete(names[0]), .reveal(0)])
        #expect(drawer.records.map(\.id) == Array(names.dropFirst()))
        #expect(drawer.selected == 0)
        #expect(drawer.selectedRecord?.id == names[1])
    }

    @Test("deleting the last tile selects the one before it")
    func deleteTheLast() {
        let drawer = model(4)
        let names = ids(4)
        _ = drawer.press(.last, viewport: wide)
        #expect(drawer.press(.delete, viewport: wide) == [.delete(names[3]), .reveal(2)])
        #expect(drawer.selected == 2)
        #expect(drawer.selectedRecord?.id == names[2])
    }

    @Test("deleting in the middle keeps the place")
    func deleteInTheMiddle() {
        let drawer = model(5)
        let names = ids(5)
        _ = drawer.press(.next, viewport: wide)
        _ = drawer.press(.next, viewport: wide)
        _ = drawer.press(.delete, viewport: wide)
        #expect(drawer.selected == 2)
        #expect(drawer.selectedRecord?.id == names[3])
    }

    @Test("a tile that goes before the selected one leaves the selection on its own record")
    func deleteBeforeTheSelected() {
        let drawer = model(6)
        let names = ids(6)
        for _ in 0..<3 { _ = drawer.press(.next, viewport: wide) }
        #expect(drawer.selectedRecord?.id == names[3])

        _ = drawer.click(1, on: .delete)

        #expect(drawer.selected == 2)
        #expect(drawer.selectedRecord?.id == names[3])
    }

    @Test("deleting the only tile leaves an empty drawer, and says nothing about scrolling")
    func deleteTheOnlyOne() {
        let drawer = model(1)
        let names = ids(1)
        #expect(drawer.press(.delete, viewport: wide) == [.delete(names[0])])
        #expect(drawer.selected == nil)
        #expect(drawer.records.isEmpty)
    }

    @Test("deleting the whole row one tile after the other never loses the selection")
    func deleteAll() {
        let drawer = model(6)
        for left in stride(from: 5, through: 0, by: -1) {
            _ = drawer.press(.delete, viewport: wide)
            #expect(drawer.records.count == left)
            #expect(drawer.selected == (left == 0 ? nil : 0))
        }
    }

    // MARK: - Close

    @Test("Esc closes")
    func close() {
        let drawer = model(3)
        #expect(drawer.press(.close, viewport: wide) == [.close])
    }

    // MARK: - Peek

    @Test("Space shows the preview of the selected tile, and Space again takes it away")
    func spaceTogglesIt() {
        let drawer = model(3)
        #expect(!drawer.isPeeking)
        #expect(drawer.press(.peek, viewport: wide) == [])
        #expect(drawer.isPeeking)
        #expect(drawer.press(.peek, viewport: wide) == [])
        #expect(!drawer.isPeeking)
        #expect(drawer.selected == 0)
    }

    @Test("a damaged tile has no preview, and Space on it does nothing")
    func damagedHasNone() {
        let drawer = model(3, damaged: [0])
        #expect(drawer.press(.peek, viewport: wide) == [])
        #expect(!drawer.isPeeking)
    }

    @Test("Esc takes the preview away first, and folds the drawer on the next Esc")
    func escapeTakesItFirst() {
        let drawer = model(3)
        _ = drawer.press(.peek, viewport: wide)

        #expect(drawer.press(.close, viewport: wide) == [])
        #expect(!drawer.isPeeking)
        #expect(drawer.press(.close, viewport: wide) == [.close])
    }

    @Test("the preview follows the selection as the keys move it")
    func followsTheKeys() {
        let drawer = model(4)
        _ = drawer.press(.peek, viewport: wide)

        _ = drawer.press(.next, viewport: wide)
        #expect(drawer.isPeeking)
        #expect(drawer.selectedRecord?.id == ids(4)[1])
        _ = drawer.press(.last, viewport: wide)
        #expect(drawer.isPeeking)
        #expect(drawer.selected == 3)
        // At the end of the row the key only nudges it, and the preview stays.
        #expect(drawer.press(.next, viewport: wide) == [.bump(.trailing)])
        #expect(drawer.isPeeking)
    }

    @Test("a tile that cannot be read ends the preview, and the next tile does not bring it back")
    func damagedEndsIt() {
        let drawer = model(3, damaged: [1])
        _ = drawer.press(.peek, viewport: wide)

        _ = drawer.press(.next, viewport: wide)
        #expect(!drawer.isPeeking)
        _ = drawer.press(.next, viewport: wide)
        #expect(drawer.selected == 2)
        #expect(!drawer.isPeeking)
    }

    @Test("deleting the tile that is previewed moves the preview to the one that takes its place")
    func deleteFollows() {
        let drawer = model(3)
        _ = drawer.press(.peek, viewport: wide)

        _ = drawer.press(.delete, viewport: wide)
        #expect(drawer.isPeeking)
        #expect(drawer.selectedRecord?.id == ids(3)[1])
    }

    @Test("deleting the last tile there is ends the preview")
    func deleteTheOnlyTile() {
        let drawer = model(1)
        _ = drawer.press(.peek, viewport: wide)

        _ = drawer.press(.delete, viewport: wide)
        #expect(drawer.selected == nil)
        #expect(!drawer.isPeeking)
    }

    @Test("deleting by a click a tile that is not selected leaves the preview as it is")
    func clickDeleteElsewhere() {
        let drawer = model(3)
        _ = drawer.press(.peek, viewport: wide)

        _ = drawer.click(2, on: .delete)
        #expect(drawer.isPeeking)
        #expect(drawer.selectedRecord?.id == ids(3)[0])
    }

    @Test("a click that deletes the previewed tile ends the preview when nothing readable follows")
    func clickDeleteThePreviewed() {
        // The tile that takes its place cannot be read.
        let damaged = model(3, damaged: [1])
        _ = damaged.press(.peek, viewport: wide)
        _ = damaged.click(0, on: .delete)
        #expect(damaged.selected == 0)
        #expect(!damaged.isPeeking)

        // No tile takes its place.
        let only = model(1)
        _ = only.press(.peek, viewport: wide)
        _ = only.click(0, on: .delete)
        #expect(only.selected == nil)
        #expect(!only.isPeeking)
    }

    @Test("a pointer that takes the selection takes the preview with it")
    func pointerTakesItAlong() {
        let drawer = model(3)
        _ = drawer.press(.peek, viewport: wide)
        drawer.pointerMoved(to: CGPoint(x: 10, y: 10), over: 0)
        drawer.pointerMoved(to: CGPoint(x: 400, y: 10), over: 2)

        #expect(drawer.selected == 2)
        #expect(drawer.isPeeking)
    }

    @Test("a pointer that takes the selection onto a damaged tile ends the preview")
    func pointerOntoDamaged() {
        let drawer = model(3, damaged: [2])
        _ = drawer.press(.peek, viewport: wide)
        drawer.pointerMoved(to: CGPoint(x: 10, y: 10), over: 0)
        drawer.pointerMoved(to: CGPoint(x: 400, y: 10), over: 2)

        #expect(drawer.selected == 2)
        #expect(!drawer.isPeeking)
    }

    @Test("Space after the wheel left the selection out of sight only brings it back")
    func spaceAfterTheWheel() {
        let drawer = model(20)
        drawer.wheelScrolled()
        let away = DrawerViewport(offset: 2000, width: 1280)

        #expect(drawer.press(.peek, viewport: away) == [])
        #expect(!drawer.isPeeking)
        #expect(drawer.selected != 0)
        #expect(drawer.press(.peek, viewport: away) == [])
        #expect(drawer.isPeeking)
    }

    @Test("Space takes the preview away at once, wherever the wheel scrolled the row to")
    func spaceClosesAfterTheWheel() {
        let drawer = model(20)
        _ = drawer.press(.peek, viewport: wide)
        drawer.wheelScrolled()
        let away = DrawerViewport(offset: 2000, width: 1280)

        _ = drawer.press(.peek, viewport: away)
        #expect(!drawer.isPeeking)
        #expect(drawer.selected == 0)
    }

    @Test("a list that changes under the preview keeps it, unless its tile turned out damaged")
    func replaceSettlesIt() {
        let drawer = model(3)
        _ = drawer.press(.peek, viewport: wide)

        drawer.replace(records: DrawerFixtures.records(3))
        #expect(drawer.isPeeking)
        drawer.replace(records: DrawerFixtures.records(3, damaged: [0]))
        #expect(!drawer.isPeeking)
        drawer.replace(records: DrawerFixtures.records(3))
        #expect(!drawer.isPeeking)
    }

    @Test("a list that becomes empty ends the preview")
    func replaceWithNothingEndsIt() {
        let drawer = model(3)
        _ = drawer.press(.peek, viewport: wide)

        drawer.replace(records: [])
        #expect(!drawer.isPeeking)
    }

    @Test("ending the preview takes it away, and does nothing when there is none")
    func endingIt() {
        let drawer = model(3)
        drawer.endPeek()
        #expect(!drawer.isPeeking)

        _ = drawer.press(.peek, viewport: wide)
        drawer.endPeek()
        #expect(!drawer.isPeeking)
        #expect(drawer.selected == 0)
    }

    // MARK: - The pointer

    @Test("the first move of the pointer only says where it is")
    func firstMove() {
        let drawer = model(5)
        drawer.pointerMoved(to: CGPoint(x: 300, y: 80), over: 1)
        #expect(drawer.selected == 0)
        #expect(drawer.owner == .keyboard)
    }

    @Test("a pointer that moves less than 4 points all in all takes nothing")
    func jostle() {
        let drawer = model(5)
        drawer.pointerMoved(to: CGPoint(x: 300, y: 80), over: 1)
        drawer.pointerMoved(to: CGPoint(x: 302, y: 80), over: 1)
        drawer.pointerMoved(to: CGPoint(x: 301, y: 80), over: 1)
        #expect(drawer.selected == 0)
        #expect(drawer.owner == .keyboard)
    }

    @Test("4 points all in all is a take-over: the tile under the pointer is selected")
    func takeOver() {
        let drawer = model(5)
        drawer.pointerMoved(to: CGPoint(x: 300, y: 80), over: 1)
        drawer.pointerMoved(to: CGPoint(x: 303, y: 80), over: 1)
        #expect(drawer.owner == .keyboard)
        drawer.pointerMoved(to: CGPoint(x: 304, y: 80), over: 1)
        #expect(drawer.selected == 1)
        #expect(drawer.owner == .mouse)
    }

    @Test("a diagonal counts by its length")
    func diagonal() {
        let drawer = model(5)
        drawer.pointerMoved(to: CGPoint(x: 300, y: 80), over: 1)
        drawer.pointerMoved(to: CGPoint(x: 303, y: 84), over: 1)
        #expect(drawer.owner == .mouse)
    }

    @Test("once it has the selection the pointer selects each tile it is over, and none in a gap")
    func pointerFollows() {
        let drawer = model(5)
        drawer.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        drawer.pointerMoved(to: CGPoint(x: 300, y: 80), over: 1)
        #expect(drawer.selected == 1)
        drawer.pointerMoved(to: CGPoint(x: 500, y: 80), over: 2)
        #expect(drawer.selected == 2)
        drawer.pointerMoved(to: CGPoint(x: 580, y: 80), over: nil)
        #expect(drawer.selected == 2)
        #expect(drawer.owner == .mouse)
    }

    @Test("a key takes the selection back, and the pointer has to move again")
    func keyTakesItBack() {
        let drawer = model(6)
        drawer.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        drawer.pointerMoved(to: CGPoint(x: 700, y: 80), over: 3)
        #expect(drawer.selected == 3)
        #expect(drawer.press(.next, viewport: wide) == [.reveal(4)])
        #expect(drawer.owner == .keyboard)
        // A jostle over the old tile does not take it.
        drawer.pointerMoved(to: CGPoint(x: 702, y: 80), over: 3)
        #expect(drawer.selected == 4)
        #expect(drawer.owner == .keyboard)
        drawer.pointerMoved(to: CGPoint(x: 706, y: 80), over: 3)
        #expect(drawer.selected == 3)
        #expect(drawer.owner == .mouse)
    }

    @Test("the wheel starts the count of the pointer's travel again, and moves no selection")
    func wheel() {
        let drawer = model(6)
        drawer.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        drawer.pointerMoved(to: CGPoint(x: 103, y: 80), over: 0)
        drawer.wheelScrolled()
        drawer.pointerMoved(to: CGPoint(x: 106, y: 80), over: 2)
        #expect(drawer.selected == 0)
        #expect(drawer.owner == .keyboard)
        #expect(drawer.scrolledByWheel)
        drawer.pointerMoved(to: CGPoint(x: 110, y: 80), over: 2)
        #expect(drawer.selected == 2)
        #expect(drawer.owner == .mouse)
        #expect(!drawer.scrolledByWheel)
    }

    @Test("the wheel does not change who has the selection")
    func wheelKeepsTheOwner() {
        let drawer = model(6)
        drawer.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        drawer.pointerMoved(to: CGPoint(x: 300, y: 80), over: 1)
        drawer.wheelScrolled()
        #expect(drawer.owner == .mouse)
        #expect(drawer.selected == 1)
    }

    // MARK: - Pulling back

    @Test(
        "after the wheel the first key brings a selection that is out of sight back, and does nothing"
    )
    func pullBack() {
        let drawer = model(20)
        let names = ids(20)
        // The wheel has scrolled to 1000: tiles 6 … 11 show whole.
        let scrolled = DrawerViewport(offset: 1000, width: 1280)
        drawer.wheelScrolled()
        #expect(drawer.press(.copy, viewport: scrolled) == [])
        #expect(drawer.selected == 6)
        #expect(!drawer.scrolledByWheel)
        #expect(drawer.press(.copy, viewport: scrolled) == [.copy(names[6])])
    }

    @Test("a key that deletes does not delete a tile that is out of sight")
    func pullBackInsteadOfDelete() {
        let drawer = model(20)
        let scrolled = DrawerViewport(offset: 1000, width: 1280)
        drawer.wheelScrolled()
        #expect(drawer.press(.delete, viewport: scrolled) == [])
        #expect(drawer.records.count == 20)
        #expect(drawer.selected == 6)
    }

    @Test("a key that pins does not pin a tile that is out of sight")
    func pullBackInsteadOfPin() {
        let drawer = model(20)
        let names = ids(20)
        let scrolled = DrawerViewport(offset: 1000, width: 1280)
        drawer.wheelScrolled()
        #expect(drawer.press(.pin, viewport: scrolled) == [])
        #expect(drawer.selected == 6)
        #expect(drawer.press(.pin, viewport: scrolled) == [.pin(names[6])])
    }

    @Test("the selection is pulled to the nearest whole tile from either side")
    func pullBackFromTheOtherSide() {
        let drawer = model(20)
        _ = drawer.press(.last, viewport: wide)
        #expect(drawer.selected == 19)
        drawer.wheelScrolled()
        // Back at the start: tiles 0 … 5 show whole.
        #expect(drawer.press(.next, viewport: wide) == [])
        #expect(drawer.selected == 5)
        #expect(drawer.press(.next, viewport: wide) == [.reveal(6)])
    }

    @Test("a selection that is in sight after the wheel is handled like at any other time")
    func noPullBackInSight() {
        let drawer = model(20)
        drawer.wheelScrolled()
        #expect(drawer.press(.next, viewport: wide) == [.reveal(1)])
        #expect(!drawer.scrolledByWheel)
        #expect(drawer.selected == 1)
    }

    @Test("a selection that is cut off at an edge is out of sight, too")
    func cutOff() {
        let drawer = model(20)
        // At 100 the first tile is cut at the left edge; tiles 1 … 6 show whole.
        let scrolled = DrawerViewport(offset: 100, width: 1280)
        drawer.wheelScrolled()
        #expect(drawer.press(.copy, viewport: scrolled) == [])
        #expect(drawer.selected == 1)
    }

    @Test("Esc closes even when the selection is out of sight")
    func closeAfterTheWheel() {
        let drawer = model(20)
        drawer.wheelScrolled()
        #expect(
            drawer.press(.close, viewport: DrawerViewport(offset: 1000, width: 1280)) == [.close])
    }

    @Test("a scroll that keys made is not the wheel's: eight keys in a row are never pulled back")
    func keysAreNotPulledBack() {
        let drawer = model(20)
        // The row has not caught up with the selection yet: it is still at the start.
        for step in 1...8 {
            #expect(drawer.press(.next, viewport: wide) == [.reveal(step)])
        }
        #expect(drawer.selected == 8)
        #expect(!drawer.scrolledByWheel)
    }

    @Test("a pointer that moves far enough takes the mark of the wheel away")
    func pointerClearsTheMark() {
        let drawer = model(20)
        drawer.pointerMoved(to: CGPoint(x: 100, y: 80), over: 0)
        drawer.wheelScrolled()
        #expect(drawer.scrolledByWheel)
        drawer.pointerMoved(to: CGPoint(x: 110, y: 80), over: 0)
        #expect(!drawer.scrolledByWheel)
    }

    // MARK: - Clicks

    @Test("a click does to its tile what its target says, whichever tile is selected")
    func clicks() {
        let drawer = model(3)
        let names = ids(3)
        #expect(drawer.click(1, on: .body) == [.edit(names[1])])
        #expect(drawer.click(1, on: .copy) == [.copy(names[1])])
        #expect(drawer.selected == 0)
        #expect(drawer.click(7, on: .body) == [])
        #expect(drawer.click(-1, on: .delete) == [])
    }

    @Test("a click on delete takes the tile out and does not scroll")
    func clickDelete() {
        let drawer = model(4)
        let names = ids(4)
        #expect(drawer.click(0, on: .delete) == [.delete(names[0])])
        #expect(drawer.selected == 0)
        #expect(drawer.selectedRecord?.id == names[1])
        // A tile before the selection goes: the selection stays on its record.
        _ = drawer.press(.last, viewport: wide)
        #expect(drawer.selectedRecord?.id == names[3])
        _ = drawer.click(0, on: .delete)
        #expect(drawer.selectedRecord?.id == names[3])
        #expect(drawer.selected == 1)
    }

    // MARK: - The list changes

    @Test("when records go the selection stays on its own, or on what took its place")
    func replace() {
        let drawer = model(6)
        let names = ids(6)
        var current = DrawerFixtures.records(6)
        _ = drawer.press(.next, viewport: wide)
        _ = drawer.press(.next, viewport: wide)
        // An older record goes: the selected one is where it was.
        current.removeAll { $0.id == names[4] }
        drawer.replace(records: current)
        #expect(drawer.selectedRecord?.id == names[2])
        #expect(drawer.selected == 2)
        // A newer one goes: the selected one moves up in the row.
        current.removeAll { $0.id == names[0] }
        drawer.replace(records: current)
        #expect(drawer.selectedRecord?.id == names[2])
        #expect(drawer.selected == 1)
        // The selected one goes: the next older one takes its place.
        current.removeAll { $0.id == names[2] }
        drawer.replace(records: current)
        #expect(drawer.selected == 1)
        #expect(drawer.selectedRecord?.id == names[3])
    }

    @Test("when the selected one was the last and goes, the selection moves up")
    func replaceTheLast() {
        let drawer = model(3)
        _ = drawer.press(.last, viewport: wide)
        drawer.replace(records: Array(DrawerFixtures.records(3).prefix(2)))
        #expect(drawer.selected == 1)
    }

    @Test("an empty list selects nothing, and a list that was empty selects the first")
    func replaceWithNothing() {
        let drawer = model(3)
        drawer.replace(records: [])
        #expect(drawer.selected == nil)
        drawer.replace(records: DrawerFixtures.records(2))
        #expect(drawer.selected == 0)
    }
}
