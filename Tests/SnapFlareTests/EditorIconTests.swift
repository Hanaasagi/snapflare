import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The pictures on the buttons of the editor's bars (F-005, M10.1, M10.2, M10.3, M10.8, M11.3 and
/// M11.4, M11.9, M12.7): thirty-five drawings in the asset catalog, found by name, that take the color of the button
/// they are on. How they look is for the Previews (L3) and the real screen (L4); what is checked
/// here is that each is there, is a template, has something drawn, that the three of the crop are
/// what they say, that the spotlight has a drawing for the dark appearance, and that the pairs of
/// the attribute card are pairs: the solid shapes as large as their outlines, and the T on the box
/// the T of the text tool; and, on the card of a QR code, that copy and open are the same size.
@MainActor
@Suite("EditorIcon")
struct EditorIconTests {
    /// The thirty-five pictures of the specification, by name.
    private static let names = [
        "tool.select", "tool.arrow", "tool.line", "tool.rectangle", "tool.ellipse", "tool.pen",
        "tool.highlight", "tool.spotlight", "tool.text", "tool.step", "tool.mosaic",
        "tool.watermark", "tool.crop",
        "action.undo", "action.redo",
        "action.smartMosaic", "action.qrCode", "action.decorate", "action.zoomOut",
        "action.zoomIn", "action.cancel", "action.confirm", "fill.rectangle.solid",
        "fill.ellipse.solid", "fill.text.solid", "fill.text.callout", "effect.pixelate",
        "effect.blur", "attr.dim",
        "action.copy", "action.openLink", "action.chevronDown", "action.pin",
        "arrow.stroked", "arrow.tapered",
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

    /// The box of what is drawn, in the units of the drawing, from the top left: the optical
    /// size and place of the picture, not the canvas it is on (M11.7).
    private func inkBox(_ name: String) throws -> CGRect {
        let drawn = try alphas(of: try picture(name), under: .aqua)
        let side = 24 * Self.scale
        var minX = side
        var minY = side
        var maxX = -1
        var maxY = -1
        for row in 0..<side {
            for column in 0..<side where drawn[row * side + column] > 0.25 {
                minX = min(minX, column)
                maxX = max(maxX, column)
                minY = min(minY, row)
                maxY = max(maxY, row)
            }
        }
        guard maxX >= 0 else { return .zero }
        let s = Double(Self.scale)
        return CGRect(
            x: Double(minX) / s, y: Double(minY) / s,
            width: Double(maxX - minX + 1) / s, height: Double(maxY - minY + 1) / s)
    }

    /// The top of what is drawn in the left half, in units: the top edge of the frame, left of
    /// the bite the star sits in (M11.7).
    private func topLeft(_ name: String) throws -> Double {
        let drawn = try alphas(of: try picture(name), under: .aqua)
        let side = 24 * Self.scale
        for row in 0..<side {
            for column in 0..<(12 * Self.scale) where drawn[row * side + column] > 0.25 {
                return Double(row) / Double(Self.scale)
            }
        }
        return -1
    }

    @Test(
        "The smart mosaic is the mosaic with a bite and a star: edges align, bite is empty, star is ink"
    )
    func smartMosaicOpticalSize() throws {
        let ref = try inkBox("tool.mosaic")
        let smart = try inkBox("action.smartMosaic")
        // The shared frame's left, bottom and top-left edges are the mosaic's, to the pixel.
        #expect(abs(smart.minX - ref.minX) < 0.3, "left \(smart) vs \(ref)")
        #expect(abs(smart.maxY - ref.maxY) < 0.3, "bottom \(smart) vs \(ref)")
        #expect(abs(try topLeft("action.smartMosaic") - topLeft("tool.mosaic")) < 0.3, "top-left")
        // The bite is really empty and the star really drawn, as the renderer makes it.
        let smartAlphas = try alphas(of: try picture("action.smartMosaic"), under: .aqua)
        let biteAlpha = alpha(smartAlphas, x: 12.5, y: 10)
        let starAlpha = alpha(smartAlphas, x: 17.5, y: 7)
        #expect(biteAlpha < 0.1, "bite alpha \(biteAlpha)")
        #expect(starAlpha > 0.9, "star alpha \(starAlpha)")
        // Nothing leaves the canvas.
        #expect(
            smart.minX >= 0 && smart.minY >= 0 && smart.maxX <= 24 && smart.maxY <= 24, "\(smart)")
    }

    @Test("Each of the thirty-four pictures is in the catalog, as a template, 24 units square")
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
        #expect(EditorIcon.qrCode.assetName == "action.qrCode")
        #expect(EditorIcon.decorate.assetName == "action.decorate")
        #expect(EditorIcon.zoomOut.assetName == "action.zoomOut")
        #expect(EditorIcon.zoomIn.assetName == "action.zoomIn")
        #expect(EditorIcon.cancel.assetName == "action.cancel")
        #expect(EditorIcon.confirm.assetName == "action.confirm")
        #expect(EditorIcon.solidRectangle.assetName == "fill.rectangle.solid")
        #expect(EditorIcon.solidEllipse.assetName == "fill.ellipse.solid")
        #expect(EditorIcon.boxedText.assetName == "fill.text.solid")
        #expect(EditorIcon.calloutText.assetName == "fill.text.callout")
        #expect(EditorIcon.arrowStroked.assetName == "arrow.stroked")
        #expect(EditorIcon.arrowTapered.assetName == "arrow.tapered")
        #expect(EditorIcon.pixelate.assetName == "effect.pixelate")
        #expect(EditorIcon.blur.assetName == "effect.blur")
        #expect(EditorIcon.dim.assetName == "attr.dim")
        #expect(EditorIcon.copy.assetName == "action.copy")
        #expect(EditorIcon.openLink.assetName == "action.openLink")
        #expect(EditorIcon.chevronDown.assetName == "action.chevronDown")
        #expect(EditorIcon.pin.assetName == "action.pin")

        let used = EditorIcon.all.map(\.assetName)
        #expect(Set(used).count == used.count, "an icon is listed twice")
        #expect(Set(Self.names).isSuperset(of: used), "an icon without a picture")
        #expect(used.count == EditorTool.allCases.count + 22)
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

    @Test(
        "All the others are one drawing in both appearances: the color comes from the button"
    )
    func othersAreTheSameInBothAppearances() throws {
        for name in Self.names where name != "tool.spotlight" {
            let image = try picture(name)
            let light = try alphas(of: image, under: .aqua)
            let dark = try alphas(of: image, under: .darkAqua)
            #expect(light == dark, "\(name) differs between the appearances")
        }
    }

    @Test("The crop is two Ls that overlap, and ✕ and ✓ are a cross and a tick, not each other")
    func theCropPictures() throws {
        let crop = try alphas(of: try picture("tool.crop"), under: .aqua)
        // The ends of the first L (the stem and the foot) and of the second.
        for (x, y) in [(7.0, 10.0), (14.0, 17.0), (10.0, 7.0), (17.0, 14.0)] {
            #expect(alpha(crop, x: x, y: y) > 0.5, "the Ls at (\(x), \(y))")
        }
        // Not the corners the Ls turn their backs on, and not the middle between them.
        for (x, y) in [(3.0, 3.0), (21.0, 21.0), (12.0, 12.0)] {
            #expect(alpha(crop, x: x, y: y) < 0.05, "outside the Ls at (\(x), \(y))")
        }

        let cancel = try alphas(of: try picture("action.cancel"), under: .aqua)
        for (x, y) in [(8.0, 8.0), (16.0, 8.0), (8.0, 16.0), (16.0, 16.0), (12.0, 12.0)] {
            #expect(alpha(cancel, x: x, y: y) > 0.5, "the cross at (\(x), \(y))")
        }
        for (x, y) in [(12.0, 5.0), (5.0, 12.0), (19.0, 12.0), (12.0, 19.0)] {
            #expect(alpha(cancel, x: x, y: y) < 0.05, "outside the cross at (\(x), \(y))")
        }

        let confirm = try alphas(of: try picture("action.confirm"), under: .aqua)
        for (x, y) in [(7.25, 14.75), (9.5, 17.0), (14.25, 12.0), (18.0, 8.2)] {
            #expect(alpha(confirm, x: x, y: y) > 0.5, "the tick at (\(x), \(y))")
        }
        for (x, y) in [(5.0, 5.0), (19.0, 19.0), (12.0, 5.0), (5.0, 19.0)] {
            #expect(alpha(confirm, x: x, y: y) < 0.05, "outside the tick at (\(x), \(y))")
        }
    }

    @Test("The QR picture is a code: a big square with its dot, small squares, a bar and two dots")
    func theQRCodePicture() throws {
        let qr = try alphas(of: try picture("action.qrCode"), under: .aqua)

        // The big square at the top left: its line in the middle of each side, the dot at its
        // heart, and the room between the two.
        for (x, y) in [(3.0, 7.5), (7.5, 3.0), (12.0, 7.5), (7.5, 12.0), (7.5, 7.5)] {
            #expect(alpha(qr, x: x, y: y) > 0.5, "the big square at (\(x), \(y))")
        }
        for (x, y) in [(5.0, 7.5), (7.5, 5.0), (10.0, 7.5), (7.5, 10.0)] {
            #expect(alpha(qr, x: x, y: y) < 0.05, "the room round the dot at (\(x), \(y))")
        }
        // The three small squares, at the other three corners: a line on each side and a hollow
        // that is as small as the bar is thick.
        for (left, top) in [(17.0, 3.0), (3.0, 17.0), (17.0, 17.0)] {
            for (x, y) in [
                (left, top + 2), (left + 2, top), (left + 4, top + 2), (left + 2, top + 4),
            ] {
                #expect(alpha(qr, x: x, y: y) > 0.5, "the small square at (\(x), \(y))")
            }
            #expect(
                alpha(qr, x: left + 2, y: top + 2) < 0.05,
                "the hollow of the small square at (\(left), \(top))")
        }
        // The bar under the small square at the top right, and the two dots between the squares
        // at the bottom.
        for (x, y) in [(17.5, 12.0), (19.0, 12.0), (20.5, 12.0), (12.0, 17.0), (12.0, 21.0)] {
            #expect(alpha(qr, x: x, y: y) > 0.5, "the bar and the dots at (\(x), \(y))")
        }
        // The room between the parts: the dots are two, and not a line.
        for (x, y) in [
            (14.5, 5.0), (14.5, 12.0), (19.0, 9.5), (12.0, 14.5), (12.0, 19.0), (9.5, 19.0),
            (14.5, 19.0),
        ] {
            #expect(alpha(qr, x: x, y: y) < 0.05, "between the parts at (\(x), \(y))")
        }
        // As large as the pictures round it, and in the middle of its square.
        let box = try #require(inkBox(qr), "the QR picture")
        #expect(same(box, CGRect(x: 2, y: 2, width: 20, height: 20)), "\(box)")
    }

    @Test("The copy picture is two squares, one behind the other, as large as the open one")
    func theCopyPicture() throws {
        let copy = try alphas(of: try picture("action.copy"), under: .aqua)

        // The square in front: a line in the middle of each side, and nothing inside.
        for (x, y) in [(9.0, 15.0), (15.0, 9.0), (21.0, 15.0), (15.0, 21.0)] {
            #expect(alpha(copy, x: x, y: y) > 0.5, "the front square at (\(x), \(y))")
        }
        #expect(alpha(copy, x: 15, y: 15) < 0.05, "inside the front square")
        // The square behind it: the top and the left side, which are all that is not hidden, and
        // the stem and the foot that meet the front square.
        for (x, y) in [(9.0, 3.0), (3.0, 9.0), (15.0, 7.0), (7.5, 15.0)] {
            #expect(alpha(copy, x: x, y: y) > 0.5, "the square behind at (\(x), \(y))")
        }
        // It has no sides where the front square is, and nothing inside.
        for (x, y) in [(7.0, 8.0), (12.0, 12.0), (22.5, 2.0), (1.0, 23.0)] {
            #expect(alpha(copy, x: x, y: y) < 0.05, "not drawn at (\(x), \(y))")
        }
        let box = try #require(inkBox(copy), "the copy picture")
        #expect(same(box, CGRect(x: 2, y: 2, width: 20, height: 20)), "\(box)")
    }

    @Test("The open picture is a box that is open at its corner, with an arrow that leaves by it")
    func theOpenPicture() throws {
        let open = try alphas(of: try picture("action.openLink"), under: .aqua)

        // The box: the left side, the bottom, the end of the right side and of the top, which are
        // as far as the arrow lets them go.
        for (x, y) in [(3.0, 12.0), (12.0, 21.0), (21.0, 15.5), (8.0, 3.0)] {
            #expect(alpha(open, x: x, y: y) > 0.5, "the box at (\(x), \(y))")
        }
        // The arrow: its head is the corner of two lines, and its shaft runs into the box.
        for (x, y) in [(18.0, 3.0), (21.0, 6.0), (21.0, 3.0), (16.0, 8.0), (12.0, 12.0)] {
            #expect(alpha(open, x: x, y: y) > 0.5, "the arrow at (\(x), \(y))")
        }
        // The room that the arrow takes out of the box, and the inside of it.
        for (x, y) in [(13.0, 3.0), (21.0, 11.0), (8.0, 16.0), (6.0, 12.0)] {
            #expect(alpha(open, x: x, y: y) < 0.05, "not drawn at (\(x), \(y))")
        }
        let box = try #require(inkBox(open), "the open picture")
        #expect(same(box, CGRect(x: 2, y: 2, width: 20, height: 20)), "\(box)")

        // Copy and open are two buttons side by side on a card: they are one size.
        let copy = try #require(inkBox(try alphas(of: try picture("action.copy"), under: .aqua)))
        #expect(same(copy, box), "copy is \(copy) and open \(box)")
    }

    @Test("The chevron is a V, a line thick, with round ends: wider than high")
    func theChevronPicture() throws {
        let chevron = try alphas(of: try picture("action.chevronDown"), under: .aqua)

        // The two ends, the middle of each arm, and the point.
        for (x, y) in [(6.0, 9.0), (18.0, 9.0), (9.0, 12.0), (15.0, 12.0), (12.0, 15.0)] {
            #expect(alpha(chevron, x: x, y: y) > 0.5, "the chevron at (\(x), \(y))")
        }
        // Not between the arms, and not under the point.
        for (x, y) in [(12.0, 9.0), (12.0, 5.0), (12.0, 19.0), (3.0, 15.0)] {
            #expect(alpha(chevron, x: x, y: y) < 0.05, "not drawn at (\(x), \(y))")
        }
        let box = try #require(inkBox(chevron), "the chevron")
        #expect(same(box, CGRect(x: 5, y: 8, width: 14, height: 8)), "\(box)")
    }

    @Test("The pin picture is a pin lying slanted: a cap, a neck, a plate and a needle")
    func thePinPicture() throws {
        let pin = try alphas(of: try picture("action.pin"), under: .aqua)

        // The cap at the top right, both edges of the neck, the edge of the plate that flares,
        // the plate itself, the other end of it, and the needle that leaves it at the bottom left.
        for (x, y) in [
            (17.1, 6.9), (12.9, 7.6), (16.4, 11.1), (7.8, 10.2), (9.4, 14.7), (13.8, 16.2),
            (6.7, 17.3),
        ] {
            #expect(alpha(pin, x: x, y: y) > 0.5, "the pin at (\(x), \(y))")
        }
        // The hollow of the neck, and the two corners that the pin turns its back on.
        for (x, y) in [(14.65, 9.35), (5.0, 5.0), (19.0, 19.0)] {
            #expect(alpha(pin, x: x, y: y) < 0.05, "not drawn at (\(x), \(y))")
        }
        // As large as the pictures round it, and in the middle of its square.
        let box = try #require(inkBox(pin), "the pin picture")
        #expect(same(box, CGRect(x: 3, y: 3, width: 18, height: 18)), "\(box)")
    }

    /// The smallest box, in units of the drawing, that holds every pixel of `alphas` over
    /// `threshold`; nil when there is none.
    private func inkBox(_ alphas: [Double], over threshold: Double = 0.5) -> CGRect? {
        let side = 24 * Self.scale
        var low = (x: side, y: side)
        var high = (x: -1, y: -1)
        for row in 0..<side {
            for column in 0..<side where alphas[row * side + column] > threshold {
                low = (min(low.x, column), min(low.y, row))
                high = (max(high.x, column), max(high.y, row))
            }
        }
        guard high.x >= 0 else { return nil }
        let unit = CGFloat(Self.scale)
        return CGRect(
            x: CGFloat(low.x) / unit, y: CGFloat(low.y) / unit,
            width: CGFloat(high.x - low.x + 1) / unit, height: CGFloat(high.y - low.y + 1) / unit)
    }

    /// Whether two boxes are the same, give or take `tolerance` units on each side.
    private func same(_ first: CGRect, _ second: CGRect, within tolerance: CGFloat = 0.3) -> Bool {
        abs(first.minX - second.minX) <= tolerance && abs(first.maxX - second.maxX) <= tolerance
            && abs(first.minY - second.minY) <= tolerance
            && abs(first.maxY - second.maxY) <= tolerance
    }

    @Test("The solid shapes are as large as their outlines: filling a shape does not resize it")
    func solidShapesAreAsLargeAsTheirOutlines() throws {
        let pairs = [
            ("tool.rectangle", "fill.rectangle.solid"), ("tool.ellipse", "fill.ellipse.solid"),
        ]
        for (outline, solid) in pairs {
            let outlined = try #require(
                inkBox(try alphas(of: try picture(outline), under: .aqua)), "\(outline)")
            let filled = try alphas(of: try picture(solid), under: .aqua)
            let box = try #require(inkBox(filled), "\(solid)")
            #expect(same(outlined, box), "\(solid) is \(box) and its outline \(outlined)")
            // Filled through, where the outline has an empty middle.
            #expect(alpha(filled, x: 12, y: 12) > 0.95, "\(solid) is not filled in")
        }
    }

    @Test("The two solid text icons share the same T and cap height, with a distinct tail")
    func alignedCallout() throws {
        let box = try alphas(of: try picture("fill.text.solid"), under: .aqua)
        let bubble = try alphas(of: try picture("fill.text.callout"), under: .aqua)
        for y in 4..<20 {
            for x in 4..<20 {
                let index = (y * 24 * Self.scale + x) * Self.scale
                #expect(abs(box[index] - bubble[index]) < 0.05)
            }
        }
        // The tail is at the bottom left, where the plain box has nothing. Its place moved when
        // the three T were redrawn (M12.6, 2027-01-02): at this row it spans 1…3.25 units.
        #expect(alpha(bubble, x: 2, y: 22.5) > 0.8)
        #expect(alpha(box, x: 2, y: 22.5) < 0.1)
    }

    @Test("The T on the box is the T of the text tool: the same size, in the same place, centered")
    func theTextOnTheBoxIsTheTextOfTheTool() throws {
        let plain = try alphas(of: try picture("tool.text"), under: .aqua)
        let boxed = try alphas(of: try picture("fill.text.solid"), under: .aqua)
        let side = 24 * Self.scale
        let unit = Double(Self.scale)
        // The part of the picture that is inside the box, half a unit round the T and clear of the
        // rounded corners of the box.
        func isInside(_ index: Int) -> Bool {
            let x = (Double(index % side) + 0.5) / unit
            let y = (Double(index / side) + 0.5) / unit
            return (3.5...20.5).contains(x) && (4...21).contains(y)
        }
        // The T on the box is what the box lacks.
        let cutOut = (0..<side * side).map { isInside($0) ? 1 - boxed[$0] : 0 }
        let letter = try #require(inkBox(plain), "the T of the tool")
        let hole = try #require(inkBox(cutOut), "the T cut out of the box")
        #expect(same(letter, hole), "the T of the tool is \(letter) and the one on the box \(hole)")

        // Pixel for pixel, ink where the other has none, give or take the edges.
        let inside = (0..<side * side).filter(isInside)
        let differing = inside.filter { abs(plain[$0] + boxed[$0] - 1) > 0.35 }
        #expect(differing.count * 100 < inside.count, "\(differing.count) of \(inside.count)")

        // The T is in the middle of its box, with a margin that shows the box.
        let box = try #require(inkBox(boxed), "the box")
        let margins = [
            letter.minX - box.minX, box.maxX - letter.maxX, letter.minY - box.minY,
            box.maxY - letter.maxY,
        ]
        #expect(margins.allSatisfy { $0 >= 1.5 }, "the margins of the T in its box: \(margins)")
        #expect(abs(margins[0] - margins[1]) <= 0.3, "the T is not in the middle: \(margins)")
        #expect(abs(margins[2] - margins[3]) <= 0.3, "the T is not in the middle: \(margins)")
    }

    @Test("The effects are drawn as they are named: blocks in a checker, an edge that fades out")
    func theEffects() throws {
        let pixelate = try alphas(of: try picture("effect.pixelate"), under: .aqua)
        // Three blocks of 6 units across: ink in the corners and in the middle, not between.
        for (column, row) in [(0, 0), (2, 0), (1, 1), (0, 2), (2, 2)] {
            let (x, y) = (6.0 + 6 * Double(column), 6.0 + 6 * Double(row))
            #expect(alpha(pixelate, x: x, y: y) > 0.95, "the block at (\(x), \(y))")
        }
        for (column, row) in [(1, 0), (0, 1), (2, 1), (1, 2)] {
            let (x, y) = (6.0 + 6 * Double(column), 6.0 + 6 * Double(row))
            #expect(alpha(pixelate, x: x, y: y) < 0.05, "between the blocks at (\(x), \(y))")
        }

        let blur = try alphas(of: try picture("effect.blur"), under: .aqua)
        // From the edge to the middle each step in is more solid than the one outside it.
        let steps = [0.5, 2, 4, 6, 12].map { alpha(blur, x: $0, y: 12) }
        #expect(steps == steps.sorted(), "the edge does not fade out: \(steps)")
        #expect(steps[0] < 0.05 && (0.08...0.22).contains(steps[1]), "the edge: \(steps)")
        #expect(steps[4] > 0.95, "the middle: \(steps)")
    }

    @Test("The dim is a circle with its right half solid")
    func theDim() throws {
        let dim = try alphas(of: try picture("attr.dim"), under: .aqua)
        #expect(alpha(dim, x: 15, y: 12) > 0.95, "the solid half")
        #expect(alpha(dim, x: 9, y: 12) < 0.05, "the half that is empty")
        #expect(alpha(dim, x: 3, y: 12) > 0.5, "the ring on the empty half")
        #expect(alpha(dim, x: 1, y: 1) < 0.05, "outside the circle")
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
