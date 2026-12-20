import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The badge on a QR code (F-019, M11.3): how it is drawn, and what it does with the mouse. The
/// look in the two appearances, over a real code, is for the renders of the review.
@MainActor
@Suite("QRBadge")
struct QRBadgeTests {
    private let bleed = Int(QRBadgeFace.bleed)

    /// The face over white, the square at `bleed` points from every edge.
    private func render(hovered: Bool = false, scheme: ColorScheme = .light) -> RenderedImage? {
        RenderedImage(
            QRBadgeFace(isHovered: hovered).background(Color.white), colorScheme: scheme)
    }

    // MARK: The face

    @Test("it is blue, lighter at the top than at the bottom")
    func blue() throws {
        let image = try #require(render())
        let top = image.pixel(column: bleed + 14, row: bleed + 3)
        let bottom = image.pixel(column: bleed + 14, row: bleed + 25)

        for pixel in [top, bottom] {
            #expect(pixel.alpha == 255)
            #expect(Int(pixel.blue) > Int(pixel.red) + 100)
            #expect(pixel.blue > 200)
        }
        #expect(Int(top.red) > Int(bottom.red) + 30)
    }

    @Test("the blue is the same in the dark appearance, since it lies on a screenshot")
    func sameInDark() throws {
        let light = try #require(render())
        let dark = try #require(render(scheme: .dark))

        let frame = CGRect(x: bleed, y: bleed, width: 28, height: 28)
        // The white behind it is not the point: the square is.
        #expect(light.differences(from: dark, in: frame.insetBy(dx: 2, dy: 2), tolerance: 12) == 0)
    }

    @Test("a white edge round the square parts it from the code under it")
    func whiteEdge() throws {
        let image = try #require(render())
        let edge = image.pixel(column: bleed + 14, row: bleed)

        #expect(edge.red > 200 && edge.green > 200 && edge.blue > 220)
        // And the blue is inside it.
        let inside = image.pixel(column: bleed + 14, row: bleed + 3)
        #expect(Int(inside.blue) > Int(inside.red) + 100)
    }

    @Test("the picture of the QR tool is on it, in white")
    func glyph() throws {
        let image = try #require(render())
        var white = 0
        // The picture is 60% of the square, in the middle of it, and the blue is all round.
        for row in (bleed + 6)...(bleed + 21) {
            for column in (bleed + 6)...(bleed + 21) {
                let pixel = image.pixel(column: column, row: row)
                if pixel.red > 225 && pixel.green > 225 && pixel.blue > 225 { white += 1 }
            }
        }

        #expect(white > 20)
        // Not in the part of the square that is between the picture and the edge.
        for row in (bleed + 3)...(bleed + 24) {
            let pixel = image.pixel(column: bleed + 3, row: row)
            #expect(Int(pixel.blue) > Int(pixel.red) + 60)
        }
    }

    @Test("a shadow lifts it off the picture, below it more than above")
    func shadow() throws {
        let image = try #require(render())
        let below = image.pixel(column: bleed + 14, row: bleed + 28 + 2)
        let above = image.pixel(column: bleed + 14, row: bleed - 3)
        let far = image.pixel(column: 1, row: 1)

        #expect(below.red < 245)
        #expect(Int(below.red) < Int(above.red))
        #expect(far.isWhite)
    }

    @Test("the pointer on it makes it larger, with a wider shadow")
    func hovered() throws {
        let rest = try #require(render())
        let hovered = try #require(render(hovered: true))

        func marked(_ image: RenderedImage) -> Int {
            var count = 0
            for row in 0..<image.height {
                for column in 0..<image.width where image.pixel(column: column, row: row).red < 240
                {
                    count += 1
                }
            }
            return count
        }

        #expect(marked(hovered) > marked(rest))
    }

    /// How many pixels of `image` are the blue of the square, and how red they are on the
    /// average: the shadow, the white edge and the picture on the square are not.
    private func blue(_ image: RenderedImage) -> (count: Int, red: Double) {
        var count = 0
        var red = 0
        for row in 0..<image.height {
            for column in 0..<image.width {
                let pixel = image.pixel(column: column, row: row)
                if Int(pixel.blue) > Int(pixel.red) + 100 {
                    count += 1
                    red += Int(pixel.red)
                }
            }
        }
        return (count, count == 0 ? 0 : Double(red) / Double(count))
    }

    @Test("the pointer on it makes the square larger")
    func hoveredIsLarger() throws {
        let rest = blue(try #require(render()))
        let hovered = blue(try #require(render(hovered: true)))

        // A tenth more on each side is a fifth more in the area.
        #expect(Double(hovered.count) > Double(rest.count) * 1.1)
    }

    @Test("the pointer on it makes the blue lighter")
    func hoveredIsLighter() throws {
        let rest = blue(try #require(render()))
        let hovered = blue(try #require(render(hovered: true)))

        #expect(hovered.red > rest.red + 10)
    }

    // MARK: The view

    private func badge(side: CGFloat = 28) -> QRBadgeView {
        QRBadgeView(side: side)
    }

    @Test("the badge is the square: the room that holds the shadow does not take the mouse")
    func hitOnlyTheSquare() {
        let view = badge()

        #expect(view.frame.size == CGSize(width: 28, height: 28))
        #expect(view.hitTest(CGPoint(x: 14, y: 14)) === view)
        #expect(view.hitTest(CGPoint(x: 0.5, y: 0.5)) === view)
        #expect(view.hitTest(CGPoint(x: -3, y: 14)) == nil)
        #expect(view.hitTest(CGPoint(x: 14, y: 31)) == nil)
    }

    @Test("it takes the first click, and does not move the window")
    func firstClick() {
        let view = badge()

        #expect(view.acceptsFirstMouse(for: nil))
        #expect(!view.mouseDownCanMoveWindow)
    }

    @Test("it is told when the pointer comes and goes, wherever the window is in front or not")
    func tracking() throws {
        let view = badge()
        view.updateTrackingAreas()
        let area = try #require(view.trackingAreas.first)

        #expect(view.trackingAreas.count == 1)
        #expect(area.options.contains(.mouseEnteredAndExited))
        #expect(area.options.contains(.activeAlways))
        #expect(area.options.contains(.inVisibleRect))
        // Again: the old area is taken away, not added to.
        view.updateTrackingAreas()
        #expect(view.trackingAreas.count == 1)

        var told: [Bool] = []
        view.onHover = { told.append($0) }
        let event = try #require(
            NSEvent.enterExitEvent(
                with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        view.mouseEntered(with: event)
        view.mouseExited(with: event)
        #expect(told == [true, false])
    }

    @Test("a click is a press that is let go of on the badge")
    func press() throws {
        let view = badge()
        var presses = 0
        view.onPress = { presses += 1 }

        let down = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: CGPoint(x: 14, y: 14), modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1))
        let inside = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseUp, location: CGPoint(x: 14, y: 14), modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1))
        let outside = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseUp, location: CGPoint(x: 60, y: 14), modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1))

        view.mouseDown(with: down)
        #expect(presses == 0)
        view.mouseUp(with: outside)
        #expect(presses == 0)
        view.mouseUp(with: inside)
        #expect(presses == 1)
    }

    @Test("VoiceOver presses it and reads its name and its hint")
    func voiceOver() {
        let view = badge()
        var presses = 0
        view.onPress = { presses += 1 }
        view.setNames(label: "QR code 2 of 3", hint: "Shows what it says")

        #expect(view.isAccessibilityElement())
        #expect(view.accessibilityRole() == .button)
        #expect(view.accessibilityLabel() == "QR code 2 of 3")
        #expect(view.accessibilityHelp() == "Shows what it says")
        #expect(view.accessibilityPerformPress())
        #expect(presses == 1)
    }

    @Test("a badge without a press to tell of refuses the press")
    func noPress() {
        #expect(!badge().accessibilityPerformPress())
    }

    @Test("the hovered look is set, and set back")
    func hoverState() {
        let view = badge()
        #expect(!view.isHovered)

        view.setHovered(true)
        #expect(view.isHovered)
        view.setHovered(false)
        #expect(!view.isHovered)
    }

    @Test("a badge that is given another size draws for that size")
    func resized() throws {
        let view = badge()

        view.setFrameSize(CGSize(width: 20, height: 20))
        view.layoutSubtreeIfNeeded()

        #expect(view.frame.size == CGSize(width: 20, height: 20))
        let host = try #require(view.subviews.first)
        #expect(host.frame == CGRect(x: -12, y: -12, width: 44, height: 44))
    }
}
