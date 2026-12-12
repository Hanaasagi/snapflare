// Draws the 1024 x 1024 master of the app icon: the logo on the rounded plate a macOS icon is,
// with the margin and the soft shadow of the icon grid. scripts/make-icon.sh runs it and cuts
// the master down to the sizes an .icns holds.
//
//   make-icon <logo.png> <master.png>
//
// The logo is the drawing alone, on a transparent ground. macOS 26 keeps an icon that fills the
// plate of the grid as it is, and puts one that does not (a drawing on nothing) on a plate of its
// own, which is why the plate is drawn here and is opaque.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The sizes of the grid, in pixels of a canvas that is 1024 on a side: the plate is 824, which
/// leaves 100 round it for the shadow.
enum Grid {
    static let canvas = 1024
    static let plate = 824.0
    /// How tall the drawing is, as a part of the plate. It reaches the bottom edge of the plate,
    /// where the logo is cut off, so the cut reads as the edge of the icon and not as a floor.
    static let drawingHeight = 0.90
    /// The exponent of the superellipse of the plate: 5 is the roundness of the icon shape, with
    /// the continuous corner that a circular arc does not have.
    static let squircle = 5.0
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: make-icon <logo.png> <master.png>\n".utf8))
    exit(2)
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("make-icon: \(message)\n".utf8))
    exit(1)
}

guard
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: arguments[1]) as CFURL, nil),
    let logo = CGImageSourceCreateImageAtIndex(source, 0, nil)
else { fail("cannot read \(arguments[1])") }

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let bitmap = CGImageAlphaInfo.premultipliedLast.rawValue

/// The rows (counted from the top) and columns that hold what is drawn, which is what is not
/// transparent: the drawing is placed by it, and not by the canvas it came on.
func inkBox(of image: CGImage) -> (left: Int, right: Int, top: Int, bottom: Int) {
    let width = image.width
    let height = image.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let context = CGContext(
        data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: space, bitmapInfo: bitmap)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    var box = (left: width, right: 0, top: height, bottom: 0)
    for row in 0..<height {
        for column in 0..<width where pixels[(row * width + column) * 4 + 3] > 16 {
            box.left = min(box.left, column)
            box.right = max(box.right, column)
            box.top = min(box.top, row)
            box.bottom = max(box.bottom, row)
        }
    }
    return box
}

/// The plate: a superellipse, whose corners are continuous with its sides.
func plateShape(in rect: CGRect) -> CGPath {
    let path = CGMutablePath()
    let steps = 720
    for step in 0...steps {
        let angle = Double(step) / Double(steps) * 2 * .pi
        let cosine = cos(angle)
        let sine = sin(angle)
        let x = rect.midX + rect.width / 2 * (cosine < 0 ? -1 : 1) * pow(abs(cosine), 2 / Grid.squircle)
        let y = rect.midY + rect.height / 2 * (sine < 0 ? -1 : 1) * pow(abs(sine), 2 / Grid.squircle)
        if step == 0 {
            path.move(to: CGPoint(x: x, y: y))
        } else {
            path.addLine(to: CGPoint(x: x, y: y))
        }
    }
    path.closeSubpath()
    return path
}

guard
    let context = CGContext(
        data: nil, width: Grid.canvas, height: Grid.canvas, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: bitmap)
else { fail("cannot make a canvas") }
context.interpolationQuality = .high

let margin = (Double(Grid.canvas) - Grid.plate) / 2
let plate = CGRect(x: margin, y: margin, width: Grid.plate, height: Grid.plate)
let shape = plateShape(in: plate)

// The shadow falls below the plate; the plate is drawn once for it and once more for the face.
context.saveGState()
context.setShadow(
    offset: CGSize(width: 0, height: -14), blur: 28,
    color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.30))
context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
context.addPath(shape)
context.fillPath()
context.restoreGState()

context.saveGState()
context.addPath(shape)
context.clip()

// The face: white, a little darker towards the bottom.
let face = CGGradient(
    colorsSpace: space,
    colors: [
        CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
        CGColor(srgbRed: 0.935, green: 0.940, blue: 0.950, alpha: 1),
    ] as CFArray, locations: [0, 1])!
context.drawLinearGradient(
    face, start: CGPoint(x: plate.midX, y: plate.maxY), end: CGPoint(x: plate.midX, y: plate.minY),
    options: [])

// The drawing: as tall as the grid says, in the middle from side to side, with the bottom of what
// is drawn on the bottom edge of the plate. The plate clips it there and at the corners.
let ink = inkBox(of: logo)
let scale = Grid.plate * Grid.drawingHeight / Double(ink.bottom - ink.top + 1)
let inkWidth = Double(ink.right - ink.left + 1) * scale
let belowInk = Double(logo.height - 1 - ink.bottom) * scale
context.draw(
    logo,
    in: CGRect(
        x: plate.midX - inkWidth / 2 - Double(ink.left) * scale, y: plate.minY - belowInk,
        width: Double(logo.width) * scale, height: Double(logo.height) * scale))
context.restoreGState()

// A hairline round the plate, so that it has an edge on a white window.
context.addPath(shape)
context.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.10))
context.setLineWidth(2)
context.strokePath()

guard let master = context.makeImage(),
    let destination = CGImageDestinationCreateWithURL(
        URL(fileURLWithPath: arguments[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fail("cannot write \(arguments[2])") }
CGImageDestinationAddImage(destination, master, nil)
guard CGImageDestinationFinalize(destination) else { fail("cannot write \(arguments[2])") }
