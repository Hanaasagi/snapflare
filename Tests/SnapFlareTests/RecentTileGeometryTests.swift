import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("RecentTileGeometry")
struct RecentTileGeometryTests {
    /// The hero in a popover: 340 points wide, the picture 164 tall, the caption below it.
    private let hero = CGRect(x: 0, y: 0, width: 340, height: 196)
    /// A cell of the strip: (340 - 3 * 4) / 4 = 82 points wide.
    private let cell = CGRect(x: 0, y: 0, width: 82, height: 84)

    @Test("the picture of the hero is 164 points tall and fills the tile's width inside the inset")
    func heroPicture() {
        let frame = RecentTileGeometry.pictureFrame(for: .hero, in: hero)

        // At the top, 5 points from the edges.
        #expect(frame == CGRect(x: 5, y: 196 - 5 - 164, width: 330, height: 164))
    }

    @Test("the picture of a cell is 104 : 66 inside the inset")
    func cellPicture() {
        let frame = RecentTileGeometry.pictureFrame(for: .cell, in: cell)

        #expect(frame.minX == 3)
        #expect(frame.width == 76)
        // 76 wide at 104 : 66 is 48.23 tall.
        #expect(abs(frame.height - 76.0 * 66.0 / 104.0) < 0.0001)
        #expect(abs(frame.maxY - (84 - 3)) < 0.0001)
    }

    @Test("the buttons sit in the top right corner of the tile: Edit, Copy, Delete in the corner")
    func buttonFrames() {
        #expect(
            RecentTileGeometry.deleteButtonFrame(for: .hero, in: hero)
                == CGRect(x: 340 - 8 - 22, y: 196 - 8 - 22, width: 22, height: 22))
        #expect(
            RecentTileGeometry.copyButtonFrame(for: .hero, in: hero)
                == CGRect(x: 340 - 8 - 22 - 4 - 22, y: 196 - 8 - 22, width: 22, height: 22))
        #expect(
            RecentTileGeometry.editButtonFrame(for: .hero, in: hero)
                == CGRect(
                    x: 340 - 8 - 22 - 4 - 22 - 4 - 22, y: 196 - 8 - 22, width: 22, height: 22))
        #expect(
            RecentTileGeometry.deleteButtonFrame(for: .cell, in: cell)
                == CGRect(x: 82 - 5 - 18, y: 84 - 5 - 18, width: 18, height: 18))
        #expect(
            RecentTileGeometry.copyButtonFrame(for: .cell, in: cell)
                == CGRect(x: 82 - 5 - 18 - 3 - 18, y: 84 - 5 - 18, width: 18, height: 18))
        #expect(
            RecentTileGeometry.editButtonFrame(for: .cell, in: cell)
                == CGRect(x: 82 - 5 - 18 - 3 - 18 - 3 - 18, y: 84 - 5 - 18, width: 18, height: 18))
    }

    @Test("the three buttons lie inside the tile and on its picture, for both styles")
    func buttonsAreOnThePicture() {
        for (style, bounds) in [(RecentTileGeometry.Style.hero, hero), (.cell, cell)] {
            let picture = RecentTileGeometry.pictureFrame(for: style, in: bounds)
            let edit = RecentTileGeometry.editButtonFrame(for: style, in: bounds)
            let copy = RecentTileGeometry.copyButtonFrame(for: style, in: bounds)
            let delete = RecentTileGeometry.deleteButtonFrame(for: style, in: bounds)

            for frame in [edit, copy, delete] {
                #expect(bounds.contains(frame))
                #expect(picture.contains(frame))
            }
            #expect(!edit.intersects(copy))
            #expect(!copy.intersects(delete))
            #expect(!edit.intersects(delete))
        }
    }

    @Test("the hit areas of the three buttons never overlap")
    func hitAreasAreApart() {
        for (style, bounds) in [(RecentTileGeometry.Style.hero, hero), (.cell, cell)] {
            let slop = RecentTileGeometry.buttonHitSlop
            let edit = RecentTileGeometry.editButtonFrame(for: style, in: bounds)
                .insetBy(dx: -slop, dy: -slop)
            let copy = RecentTileGeometry.copyButtonFrame(for: style, in: bounds)
                .insetBy(dx: -slop, dy: -slop)
            let delete = RecentTileGeometry.deleteButtonFrame(for: style, in: bounds)
                .insetBy(dx: -slop, dy: -slop)

            #expect(!edit.intersects(copy))
            #expect(!copy.intersects(delete))
            #expect(!edit.intersects(delete))
        }
    }

    @Test("a press on a shown button hits it")
    func hitsShownButtons() {
        let all: RecentTileGeometry.Buttons = [.edit, .copy, .delete]
        let edit = RecentTileGeometry.editButtonFrame(for: .hero, in: hero)
        let copy = RecentTileGeometry.copyButtonFrame(for: .hero, in: hero)
        let delete = RecentTileGeometry.deleteButtonFrame(for: .hero, in: hero)

        #expect(
            RecentTileGeometry.target(
                at: CGPoint(x: edit.midX, y: edit.midY), style: .hero, in: hero, buttons: all)
                == .edit)
        #expect(
            RecentTileGeometry.target(
                at: CGPoint(x: copy.midX, y: copy.midY), style: .hero, in: hero, buttons: all)
                == .copy)
        #expect(
            RecentTileGeometry.target(
                at: CGPoint(x: delete.midX, y: delete.midY), style: .hero, in: hero, buttons: all)
                == .delete)
    }

    @Test("a button that is not shown is not there: the press hits the body")
    func hiddenButtonsAreBody() {
        let edit = RecentTileGeometry.editButtonFrame(for: .cell, in: cell)
        let copy = RecentTileGeometry.copyButtonFrame(for: .cell, in: cell)
        let delete = RecentTileGeometry.deleteButtonFrame(for: .cell, in: cell)
        let overEdit = CGPoint(x: edit.midX, y: edit.midY)
        let overCopy = CGPoint(x: copy.midX, y: copy.midY)
        let overDelete = CGPoint(x: delete.midX, y: delete.midY)

        for point in [overEdit, overCopy, overDelete] {
            #expect(
                RecentTileGeometry.target(at: point, style: .cell, in: cell, buttons: []) == .body)
        }
        // A damaged tile only has Delete; where Edit and Copy would be is body.
        #expect(
            RecentTileGeometry.target(at: overEdit, style: .cell, in: cell, buttons: [.delete])
                == .body)
        #expect(
            RecentTileGeometry.target(at: overCopy, style: .cell, in: cell, buttons: [.delete])
                == .body)
        #expect(
            RecentTileGeometry.target(at: overDelete, style: .cell, in: cell, buttons: [.delete])
                == .delete)
        // The buttons are shown one by one: a missing one leaves the others where they are.
        #expect(
            RecentTileGeometry.target(
                at: overEdit, style: .cell, in: cell, buttons: [.copy, .delete])
                == .body)
        #expect(
            RecentTileGeometry.target(
                at: overCopy, style: .cell, in: cell, buttons: [.edit, .delete])
                == .body)
    }

    @Test(
        "a press less than a point outside a button still hits it, and one 1.5 points out does not")
    func slop() {
        let delete = RecentTileGeometry.deleteButtonFrame(for: .hero, in: hero)
        let justOutside = CGPoint(x: delete.maxX + 0.99, y: delete.midY)
        let farOutside = CGPoint(x: delete.maxX + 1.5, y: delete.midY)

        #expect(
            RecentTileGeometry.target(
                at: justOutside, style: .hero, in: hero, buttons: [.delete]) == .delete)
        #expect(
            RecentTileGeometry.target(
                at: farOutside, style: .hero, in: hero, buttons: [.delete]) == .body)
    }

    @Test("a point outside the tile hits nothing")
    func outside() {
        let all: RecentTileGeometry.Buttons = [.edit, .copy, .delete]

        #expect(
            RecentTileGeometry.target(
                at: CGPoint(x: -1, y: 10), style: .hero, in: hero, buttons: all) == nil)
        #expect(
            RecentTileGeometry.target(
                at: CGPoint(x: 10, y: 196.5), style: .hero, in: hero, buttons: all) == nil)
    }

    @Test("the middle of the picture is the body")
    func body() {
        #expect(
            RecentTileGeometry.target(
                at: CGPoint(x: 170, y: 100), style: .hero, in: hero,
                buttons: [.edit, .copy, .delete]) == .body)
    }
}
