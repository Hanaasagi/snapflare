import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The pictures on the buttons of the editor's bars (F-005, M10.1): fourteen drawings in the
/// asset catalog, found by name, that take the color of the button they are on. How they look is
/// for the Previews (L3) and the real screen (L4); what is checked here is that each is there, is
/// a template, has something drawn, and that the spotlight has a drawing for the dark appearance.
@MainActor
@Suite("EditorIcon")
struct EditorIconTests {
    /// The fourteen pictures of the specification, by name.
    private static let names = [
        "tool.select", "tool.arrow", "tool.line", "tool.rectangle", "tool.ellipse", "tool.pen",
        "tool.spotlight", "tool.text", "tool.mosaic", "action.undo", "action.redo",
        "action.smartMosaic", "action.zoomOut", "action.zoomIn",
    ]

    /// Pixels to a unit of the drawing, which is 24 units wide and high.
    private static let scale = 4

    private func picture(_ name: String) throws -> NSImage {
        try #require(Bundle.snapflare.image(forResource: NSImage.Name(name)), "\(name)")
    }

    /// The alpha of each pixel of `image`, drawn as large as the grid says and under
    /// `appearance`, from the top left: what is drawn, whatever color it is.
    private func alphas(of image: NSImage, under appearance: NSAppearance.Name) throws -> [Double] {
        let side = 24 * Self.scale
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        let drawing = try #require(NSAppearance(named: appearance))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        drawing.performAsCurrentDrawingAppearance {
            image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        }
        NSGraphicsContext.restoreGraphicsState()
        var result: [Double] = []
        for row in 0..<side {
            for column in 0..<side {
                result.append(Double(rep.colorAt(x: column, y: row)?.alphaComponent ?? -1))
            }
        }
        return result
    }

    /// The alpha at a point of the drawing, which is in its units, from the top left.
    private func alpha(_ alphas: [Double], x: Double, y: Double) -> Double {
        let side = 24 * Self.scale
        return alphas[Int(y * Double(Self.scale)) * side + Int(x * Double(Self.scale))]
    }

    @Test("Each of the fourteen pictures is in the catalog, as a template, 24 units square")
    func catalog() throws {
        for name in Self.names {
            let image = try picture(name)
            #expect(image.isTemplate, "\(name) is not a template")
            #expect(image.size == NSSize(width: 24, height: 24), "\(name): \(image.size)")
        }
    }

    @Test("Each picture has something drawn: a line or more of ink, and not a filled square")
    func everyPictureHasInk() throws {
        let pixels = 24 * Self.scale * 24 * Self.scale
        for name in Self.names {
            let drawn = try alphas(of: try picture(name), under: .aqua)
            let ink = drawn.filter { $0 > 0.25 }.count
            // The least is the minus of the zoom: 14 units by 2.
            #expect(ink >= 14 * 2 * Self.scale * Self.scale / 2, "\(name): \(ink)")
            #expect(ink < pixels * 3 / 4, "\(name): \(ink)")
        }
    }

    @Test("The name of an icon is the one of its picture, and each of the bars' icons has one")
    func iconsAreNamedAfterTheirPictures() {
        #expect(EditorIcon.tool(.arrow).assetName == "tool.arrow")
        #expect(EditorIcon.tool(.mosaic).assetName == "tool.mosaic")
        #expect(EditorIcon.undo.assetName == "action.undo")
        #expect(EditorIcon.redo.assetName == "action.redo")
        #expect(EditorIcon.smartMosaic.assetName == "action.smartMosaic")
        #expect(EditorIcon.zoomOut.assetName == "action.zoomOut")
        #expect(EditorIcon.zoomIn.assetName == "action.zoomIn")

        let used = EditorIcon.all.map(\.assetName)
        #expect(Set(used).count == used.count, "an icon is listed twice")
        #expect(Set(Self.names).isSuperset(of: used), "an icon without a picture")
        #expect(used.count == EditorTool.allCases.count + 5)
        for tool in EditorTool.allCases {
            #expect(used.contains("tool.\(tool.rawValue)"), "\(tool) has no icon")
        }
    }

    @Test("The spotlight is drawn twice: the ring is shaded in light, the window in dark")
    func spotlightHasADarkDrawing() throws {
        let image = try picture("tool.spotlight")
        let light = try alphas(of: image, under: .aqua)
        let dark = try alphas(of: image, under: .darkAqua)
        // Between the frame and the window (4.5, 12) and in the middle of the window (12, 12).
        #expect(alpha(light, x: 4.5, y: 12) > 0.2 && alpha(light, x: 12, y: 12) < 0.05)
        #expect(alpha(dark, x: 4.5, y: 12) < 0.05 && alpha(dark, x: 12, y: 12) > 0.2)
    }

    @Test("The other thirteen are one drawing in both appearances: the color comes from the button")
    func othersAreTheSameInBothAppearances() throws {
        for name in Self.names where name != "tool.spotlight" {
            let image = try picture(name)
            let light = try alphas(of: image, under: .aqua)
            let dark = try alphas(of: image, under: .darkAqua)
            #expect(light == dark, "\(name) differs between the appearances")
        }
    }

    @Test("A picture takes the color it is given and keeps its shape")
    func takesTheColorOfTheButton() throws {
        let red = try #require(
            RenderedImage(EditorIconView(icon: .tool(.arrow)).foregroundStyle(Color.red)))
        let blue = try #require(
            RenderedImage(EditorIconView(icon: .tool(.arrow)).foregroundStyle(Color.blue)))
        let whole = CGRect(x: 0, y: 0, width: red.width, height: red.height)
        #expect(red.width == Int(EditorIcon.size) && red.height == Int(EditorIcon.size))
        // Somewhere there is ink, and it is not the same color.
        let ink = (0..<red.height).flatMap { row in
            (0..<red.width).map { red.pixel(column: $0, row: row) }
        }.filter { !$0.isEmpty }
        #expect(ink.count > 10)
        #expect(red.differences(from: blue, in: whole) > 10)
    }
}
