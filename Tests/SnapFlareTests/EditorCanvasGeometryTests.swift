import CoreGraphics
import Testing

@testable import SnapFlare

/// Where the picture is on the canvas (F-005, M10.2), as arithmetic: the canvas is the picture
/// with a border of 24 points, and the picture is the whole screenshot or the part of it that is
/// kept. The annotations keep their places on the screenshot, so the corner of the picture is the
/// corner of the border, wherever it is on the screenshot.
@Suite("EditorCanvasGeometry")
struct EditorCanvasGeometryTests {
    private let padding = EditorGeometry.canvasPadding
    private let whole = CGRect(x: 0, y: 0, width: 800, height: 500)
    private let cut = CGRect(x: 300, y: 200, width: 200, height: 150)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    // MARK: The canvas

    @Test("the canvas is the picture with the border all round it")
    func size() {
        #expect(
            EditorCanvasGeometry.canvasSize(forPicture: whole) == CGSize(width: 848, height: 548))
        #expect(
            EditorCanvasGeometry.canvasSize(forPicture: cut) == CGSize(width: 248, height: 198))
    }

    @Test("the corner of the picture is at the corner of the border, wherever it is")
    func corner() {
        #expect(
            EditorCanvasGeometry.canvasPoint(forImagePoint: point(0, 0), picture: whole)
                == point(24, 24))
        #expect(
            EditorCanvasGeometry.canvasPoint(forImagePoint: point(300, 200), picture: cut)
                == point(24, 24))
        #expect(
            EditorCanvasGeometry.canvasPoint(forImagePoint: point(500, 350), picture: cut)
                == point(224, 174))
    }

    @Test("a point of the screenshot that is left of the picture is left of the border")
    func outsideThePicture() {
        #expect(
            EditorCanvasGeometry.canvasPoint(forImagePoint: point(100, 50), picture: cut)
                == point(-176, -126))
    }

    @Test("a point goes to the canvas and comes back")
    func roundTrip() {
        for picture in [whole, cut] {
            for imagePoint in [point(0, 0), point(123.5, 77.25), point(799, 499), point(-10, 900)] {
                let there = EditorCanvasGeometry.canvasPoint(
                    forImagePoint: imagePoint, picture: picture)
                let back = EditorCanvasGeometry.imagePoint(forCanvasPoint: there, picture: picture)
                #expect(back == imagePoint)
            }
        }
    }

    @Test("the canvas point of the middle of the picture is the middle of the canvas")
    func middle() {
        for picture in [whole, cut] {
            let size = EditorCanvasGeometry.canvasSize(forPicture: picture)
            let middle = EditorCanvasGeometry.canvasPoint(
                forImagePoint: point(picture.midX, picture.midY), picture: picture)
            #expect(middle == point(size.width / 2, size.height / 2))
        }
    }

    @Test("a rectangle moves with its corner, and keeps its size")
    func rectangle() {
        let box = CGRect(x: 320, y: 220, width: 40, height: 30)
        #expect(
            EditorCanvasGeometry.canvasRect(forImageRect: box, picture: cut)
                == CGRect(x: 44, y: 44, width: 40, height: 30))
        #expect(
            EditorCanvasGeometry.canvasRect(forImageRect: box, picture: whole)
                == CGRect(x: 344, y: 244, width: 40, height: 30))
    }

    @Test("what is drawn on the canvas is moved by the border less the corner of the picture")
    func offset() {
        #expect(EditorCanvasGeometry.offset(forPicture: whole) == CGVector(dx: 24, dy: 24))
        #expect(EditorCanvasGeometry.offset(forPicture: cut) == CGVector(dx: -276, dy: -176))
    }

    // MARK: Where the visible part is after a crop

    /// The part of the canvas that is on the screen, 100 × 80 points of it.
    private let visible = CGSize(width: 100, height: 80)

    @Test("a crop keeps the picture where it was on the screen: the visible part moves with it")
    func staysInPlace() {
        // The image point (330, 230) is at (354, 254) of the canvas, and at (54, 54) of the part
        // that is visible from (300, 200).
        let origin = EditorCanvasGeometry.visibleOrigin(
            point(300, 200), visibleSize: visible, afterPictureChangeFrom: whole, to: cut)

        // It is at (54, 54) of the canvas of the crop, which has it at (54, 54) of the screen.
        #expect(origin == point(0, 0))
        let canvas = EditorCanvasGeometry.canvasPoint(
            forImagePoint: point(330, 230), picture: cut)
        #expect(point(canvas.x - origin.x, canvas.y - origin.y) == point(54, 54))
    }

    @Test("the visible part keeps its distance from the corner of the picture")
    func keepsItsDistance() {
        // The picture begins at (300, 200) of the screenshot, which is (324, 224) of the canvas of
        // the whole screenshot, and the visible part is 40 points right and 30 down from there.
        let origin = EditorCanvasGeometry.visibleOrigin(
            point(364, 254), visibleSize: CGSize(width: 40, height: 30),
            afterPictureChangeFrom: whole, to: cut)

        // The corner of the picture is at (24, 24) of the canvas of the crop.
        #expect(origin == point(64, 54))
    }

    @Test("an undo of the crop moves the visible part the other way")
    func undone() {
        let origin = EditorCanvasGeometry.visibleOrigin(
            point(40, 30), visibleSize: visible, afterPictureChangeFrom: cut, to: whole)

        #expect(origin == point(340, 230))
    }

    @Test("the visible part does not go past the canvas")
    func notPastTheCanvas() {
        // Moved up and left by the corner of the picture, it would be before the canvas.
        let before = EditorCanvasGeometry.visibleOrigin(
            point(10, 10), visibleSize: visible, afterPictureChangeFrom: whole, to: cut)
        #expect(before == point(0, 0))

        // And moved down and right: it would be at (700, 500), and the canvas is 848 × 548, so
        // that is as far down as the visible part goes: 548 less 80.
        let after = EditorCanvasGeometry.visibleOrigin(
            point(400, 300), visibleSize: visible, afterPictureChangeFrom: cut, to: whole)
        #expect(after == point(700, 468))
    }

    @Test("a canvas that is smaller than what is visible is in the middle of it")
    func centered() {
        let origin = EditorCanvasGeometry.visibleOrigin(
            point(0, 0), visibleSize: CGSize(width: 1000, height: 700),
            afterPictureChangeFrom: whole, to: cut)

        #expect(origin == point((248 - 1000) / 2, (198 - 700) / 2))
    }

    @Test("a picture that does not move leaves the visible part where it is")
    func notMoved() {
        let origin = EditorCanvasGeometry.visibleOrigin(
            point(120, 75), visibleSize: visible, afterPictureChangeFrom: whole, to: whole)

        #expect(origin == point(120, 75))
    }
}
