import AppKit
import ImageIO
import Testing

@testable import SnapFlare

/// Every test writes to a private, uniquely named pasteboard and to a folder of its own in the
/// system temporary directory. The user's clipboard and files are never touched.
@MainActor
@Suite("EditorExporter")
struct EditorExporterTests {
    /// 200 × 120 pixels at scale 2: left half red, right half blue.
    private func shot(displayP3: Bool = false) -> Shot {
        Shot(image: TestImages.redBlue(width: 200, height: 120, displayP3: displayP3), scale: 2)
    }

    /// A filled green rectangle, which covers the pixel (80, 50).
    private var rectangle: Annotation {
        Annotation(
            id: 1, kind: .rectangle, start: CGPoint(x: 20, y: 10), end: CGPoint(x: 60, y: 40),
            style: AnnotationStyle(color: .green, width: .thin, isFilled: true))
    }

    /// A green pen stroke along the middle of the image, from the red side to the blue side.
    private var penStroke: Annotation {
        let points = [CGPoint(x: 20, y: 30), CGPoint(x: 50, y: 30), CGPoint(x: 80, y: 30)]
        return Annotation(
            id: 2, kind: .pen, start: points[0], end: points[2], points: points,
            style: AnnotationStyle(color: .green, width: .thin))
    }

    /// A mosaic of pixels below the pen stroke, over the line where red meets blue.
    private var mosaic: Annotation {
        let points = [CGPoint(x: 30, y: 48), CGPoint(x: 50, y: 48), CGPoint(x: 70, y: 48)]
        return Annotation(
            id: 3, kind: .mosaic, start: points[0], end: points[2], points: points,
            style: AnnotationStyle(width: .thin, effect: .pixelate, strength: .medium))
    }

    /// The pixel in the middle of the mosaic, where the red and the blue meet. The 200 pixels are
    /// 9 blocks, and the one in the middle is centered on that line: half red and half blue,
    /// which neither side is.
    private func isMixedBlock(_ pixel: RenderedImage.Pixel) -> Bool {
        abs(Int(pixel.red) - 128) <= 6 && pixel.green <= 3 && abs(Int(pixel.blue) - 128) <= 6
    }

    private func makePasteboard() -> NSPasteboard {
        NSPasteboard(
            name: NSPasteboard.Name("io.github.hanaasagi.snapflare.tests.\(UUID().uuidString)"))
    }

    /// The folder where the save panel would start, as a test decides it.
    private func location(_ folder: URL) -> ScreenshotLocation {
        ScreenshotLocation(preference: { nil }, desktop: { folder }, isFolder: { _ in true })
    }

    private func exporter(
        pasteboard: NSPasteboard? = nil,
        folder: URL = URL(fileURLWithPath: "/nonexistent/snapflare-tests")
    ) -> EditorExporter {
        EditorExporter(
            clipboard: ClipboardWriter(pasteboard: pasteboard ?? makePasteboard()),
            location: location(folder),
            template: { "Shot %1$@ at %2$@" },
            // 2026-11-23 10:21:55 UTC
            now: { Date(timeIntervalSince1970: 1_795_429_315) },
            timeZone: TimeZone(identifier: "UTC")!)
    }

    /// Decodes image bytes the way another app would, through ImageIO.
    private func decode(_ data: Data?) throws -> CGImage {
        let data = try #require(data)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    private func isGreen(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - 52) <= 3 && abs(Int(pixel.green) - 199) <= 3
            && abs(Int(pixel.blue) - 89) <= 3
    }

    private func isRed(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red >= 252 && pixel.green <= 3 && pixel.blue <= 3
    }

    private func isBlue(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red <= 3 && pixel.green <= 3 && pixel.blue >= 252
    }

    private func density(of data: Data) throws -> Double? {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return properties[kCGImagePropertyDPIWidth] as? Double
    }

    // MARK: Copy

    @Test("Copy puts the screenshot with the annotations on the pasteboard, at its own size")
    func copy() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard).copy(shot(), annotations: [rectangle])

        let data = try #require(pasteboard.data(forType: .png))
        let image = try decode(data)
        #expect(image.width == 200)
        #expect(image.height == 120)
        let pixels = RenderedImage(image)
        #expect(isGreen(pixels.pixel(column: 80, row: 50)))
        #expect(isRed(pixels.pixel(column: 10, row: 100)))
        // Two pixels to a point, so 144 pixels per inch, as for a screenshot.
        #expect(try density(of: data) == 144)
    }

    @Test("Copy puts the pen strokes and the mosaics on the pasteboard too")
    func copyDrawsStrokes() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard)
            .copy(shot(), annotations: [penStroke, mosaic])

        let pixels = RenderedImage(try decode(pasteboard.data(forType: .png)))
        #expect(isGreen(pixels.pixel(column: 60, row: 60)))
        #expect(isMixedBlock(pixels.pixel(column: 100, row: 96)))
        #expect(isRed(pixels.pixel(column: 10, row: 100)))
    }

    @Test("Copy keeps the color space of the screenshot")
    func copyKeepsTheColorSpace() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard)
            .copy(shot(displayP3: true), annotations: [rectangle])

        let image = try decode(pasteboard.data(forType: .png))
        #expect(
            image.colorSpace?.name as String? == CGColorSpace.displayP3 as String)
    }

    @Test("Copy with nothing drawn puts the screenshot as it is")
    func copyWithoutAnnotations() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard).copy(shot(), annotations: [])

        let pixels = RenderedImage(try decode(pasteboard.data(forType: .png)))
        #expect(isRed(pixels.pixel(column: 80, row: 50)))
    }

    // MARK: Save

    @Test("Save writes the screenshot with the annotations as a PNG file, and nothing else")
    func save() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("edited.png")

        try await exporter().save(shot(), annotations: [rectangle], to: file)

        let data = try Data(contentsOf: file)
        #expect(Array(data.prefix(8)) == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let image = try decode(data)
        #expect(image.width == 200)
        #expect(image.height == 120)
        let pixels = RenderedImage(image)
        #expect(isGreen(pixels.pixel(column: 80, row: 50)))
        #expect(isRed(pixels.pixel(column: 10, row: 100)))
        #expect(try density(of: data) == 144)
        // Written whole in one step: no temporary file is left next to it.
        #expect(try folder.fileNames() == ["edited.png"])
    }

    @Test("Save writes the pen strokes and the mosaics into the file too")
    func saveDrawsStrokes() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("edited.png")

        try await exporter().save(shot(), annotations: [penStroke, mosaic], to: file)

        let pixels = RenderedImage(try decode(Data(contentsOf: file)))
        #expect(isGreen(pixels.pixel(column: 60, row: 60)))
        #expect(isMixedBlock(pixels.pixel(column: 100, row: 96)))
        #expect(isRed(pixels.pixel(column: 10, row: 100)))
    }

    @Test("Save replaces a file that is there, which the save panel has asked about")
    func saveReplaces() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("edited.png")
        try Data("old".utf8).write(to: file)

        try await exporter().save(shot(), annotations: [rectangle], to: file)

        let image = try decode(Data(contentsOf: file))
        #expect(image.width == 200)
        #expect(try folder.fileNames() == ["edited.png"])
    }

    @Test("A folder that cannot be written to is a SaveFailure that names it, and nothing changes")
    func saveFails() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("edited.png")
        try Data("old".utf8).write(to: file)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555], ofItemAtPath: folder.url.path)

        do {
            try await exporter().save(shot(), annotations: [rectangle], to: file)
            Issue.record("Save should have failed")
        } catch let failure as SaveFailure {
            #expect(failure.folder.path == folder.url.path)
            #expect(failure.isPermissionDenied)
        }
        #expect(try Data(contentsOf: file) == Data("old".utf8))
        #expect(try folder.fileNames() == ["edited.png"])
    }

    // MARK: Cut pictures

    /// The part that is kept in the tests below: 40 × 30 points from (30, 20), which is 80 × 60
    /// pixels from (60, 40). The filled rectangle, line and all, covers from -22 to 62 across and
    /// from -22 to 42 down in pixels of the part. The red of the screenshot ends at the column 100,
    /// which is the column 40 of the part, but the rectangle is over that.
    private let crop = CGRect(x: 30, y: 20, width: 40, height: 30)

    /// Whether `pixels`, which are the part that is kept with the rectangle on it, have the
    /// rectangle where it was, and the screenshot round it.
    private func isCutAndDrawn(_ pixels: RenderedImage) -> Bool {
        isGreen(pixels.pixel(column: 20, row: 20)) && isGreen(pixels.pixel(column: 59, row: 20))
            && isGreen(pixels.pixel(column: 55, row: 35))
            && isBlue(pixels.pixel(column: 66, row: 20))
            && isBlue(pixels.pixel(column: 70, row: 50)) && isRed(pixels.pixel(column: 20, row: 50))
    }

    @Test("Copy with a crop puts the part that is kept on the pasteboard, at the same density")
    func copyCropped() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard)
            .copy(shot(), annotations: [rectangle], crop: crop)

        let data = try #require(pasteboard.data(forType: .png))
        let image = try decode(data)
        #expect(image.width == 80)
        #expect(image.height == 60)
        #expect(isCutAndDrawn(RenderedImage(image)))
        #expect(try density(of: data) == 144)
    }

    @Test("Copy with a crop and nothing drawn puts the pixels that were kept")
    func copyCroppedWithoutAnnotations() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard).copy(shot(), annotations: [], crop: crop)

        let data = try #require(pasteboard.data(forType: .png))
        let image = try decode(data)
        #expect(image.width == 80)
        #expect(image.height == 60)
        let pixels = RenderedImage(image)
        #expect(isRed(pixels.pixel(column: 39, row: 30)))
        #expect(isBlue(pixels.pixel(column: 40, row: 30)))
        #expect(try density(of: data) == 144)
    }

    @Test("a mosaic in a cut picture is made from the whole screenshot, so its blocks stay put")
    func copyCroppedMosaic() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard).copy(shot(), annotations: [mosaic], crop: crop)

        // The block that is half red and half blue is the pixel (100, 96) of the screenshot,
        // which is the pixel (40, 56) of the part. Blocks made from the part alone would not
        // have the red and the blue meet in the middle of one.
        let pixels = RenderedImage(try decode(pasteboard.data(forType: .png)))
        #expect(isMixedBlock(pixels.pixel(column: 40, row: 56)))
    }

    @Test("Save with a crop writes the part that is kept as a PNG file, and nothing else")
    func saveCropped() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("edited.png")

        try await exporter().save(shot(), annotations: [rectangle], crop: crop, to: file)

        let data = try Data(contentsOf: file)
        #expect(Array(data.prefix(8)) == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let image = try decode(data)
        #expect(image.width == 80)
        #expect(image.height == 60)
        #expect(isCutAndDrawn(RenderedImage(image)))
        #expect(try density(of: data) == 144)
        #expect(try folder.fileNames() == ["edited.png"])
    }

    @Test("Save with a crop and nothing drawn writes the pixels that were kept")
    func saveCroppedWithoutAnnotations() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("edited.png")

        try await exporter().save(shot(), annotations: [], crop: crop, to: file)

        let image = try decode(Data(contentsOf: file))
        #expect(image.width == 80)
        #expect(image.height == 60)
        let pixels = RenderedImage(image)
        #expect(isRed(pixels.pixel(column: 39, row: 30)))
        #expect(isBlue(pixels.pixel(column: 40, row: 30)))
    }

    @Test("a crop that is not on the screenshot is a picture that could not be made")
    func cropOffTheScreenshot() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let off = CGRect(x: 500, y: 500, width: 10, height: 10)

        await #expect(throws: EditorExporter.Failure.renderFailed) {
            try await exporter(pasteboard: pasteboard).copy(shot(), annotations: [], crop: off)
        }
        await #expect(throws: EditorExporter.Failure.renderFailed) {
            try await exporter().save(
                shot(), annotations: [], crop: off,
                to: folder.url.appendingPathComponent("edited.png"))
        }
        #expect(pasteboard.data(forType: .png) == nil)
        #expect(try folder.fileNames().isEmpty)
    }

    // MARK: Decoration

    /// The decoration of these tests: white, 10 points of margin all round, no corners and no
    /// shadow, so that every pixel of the result is known.
    private func plain(_ background: DecorationBackground = .solid(.white)) -> Decoration {
        Decoration(
            style: DecorationStyle(
                background: background, margin: 10, cornerRadius: 0, shadow: 0),
            wallpaper: nil)
    }

    private func isWhite(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red >= 253 && pixel.green >= 253 && pixel.blue >= 253
    }

    @Test("Copy with a decoration puts the larger picture on the pasteboard, at the same density")
    func copyDecorated() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard)
            .copy(shot(), annotations: [rectangle], decoration: plain())

        // 100 × 60 points and 10 points of margin each side, two pixels to a point.
        let data = try #require(pasteboard.data(forType: .png))
        let image = try decode(data)
        #expect(image.width == 240)
        #expect(image.height == 160)
        let pixels = RenderedImage(image)
        #expect(isWhite(pixels.pixel(column: 5, row: 5)))
        #expect(isWhite(pixels.pixel(column: 235, row: 155)))
        // The screenshot is 20 pixels in, as it was, with what is drawn on it.
        #expect(isGreen(pixels.pixel(column: 100, row: 70)))
        #expect(isRed(pixels.pixel(column: 30, row: 120)))
        #expect(isBlue(pixels.pixel(column: 210, row: 120)))
        #expect(try density(of: data) == 144)
    }

    @Test("Copy with a decoration keeps the color space of the screenshot")
    func copyDecoratedKeepsTheColorSpace() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard)
            .copy(shot(displayP3: true), annotations: [], decoration: plain())

        let image = try decode(pasteboard.data(forType: .png))
        #expect(image.colorSpace?.name as String? == CGColorSpace.displayP3 as String)
    }

    @Test("Save with a decoration writes the larger picture as a PNG file, and nothing else")
    func saveDecorated() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("decorated.png")

        try await exporter().save(
            shot(), annotations: [rectangle], decoration: plain(), to: file)

        let data = try Data(contentsOf: file)
        #expect(Array(data.prefix(8)) == [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let image = try decode(data)
        #expect(image.width == 240 && image.height == 160)
        let pixels = RenderedImage(image)
        #expect(isWhite(pixels.pixel(column: 5, row: 5)))
        #expect(isGreen(pixels.pixel(column: 100, row: 70)))
        #expect(try density(of: data) == 144)
        #expect(try folder.fileNames() == ["decorated.png"])
    }

    @Test("a background of none leaves the margin transparent in the PNG, and the picture opaque")
    func transparentBackground() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard)
            .copy(shot(), annotations: [], decoration: plain(.transparent))

        let pixels = RenderedImage(try decode(pasteboard.data(forType: .png)))
        #expect(pixels.pixel(column: 5, row: 5).alpha == 0)
        #expect(pixels.pixel(column: 235, row: 155).alpha == 0)
        #expect(isRed(pixels.pixel(column: 30, row: 120)))
    }

    @Test("with a crop, it is the part that is kept that is decorated")
    func copyCroppedAndDecorated() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }

        try await exporter(pasteboard: pasteboard)
            .copy(shot(), annotations: [rectangle], crop: crop, decoration: plain())

        // The crop is 40 × 30 points: 60 × 50 points with the margin.
        let image = try decode(pasteboard.data(forType: .png))
        #expect(image.width == 120 && image.height == 100)
        let pixels = RenderedImage(image)
        #expect(isWhite(pixels.pixel(column: 5, row: 5)))
        // What is drawn is cut where the crop is, and put where it is in the crop.
        #expect(isGreen(pixels.pixel(column: 30, row: 30)))
        #expect(isWhite(pixels.pixel(column: 115, row: 95)))
    }

    @Test(
        "a decoration on a crop that is not on the screenshot is a picture that could not be made"
    )
    func decoratedCropOffTheScreenshot() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let off = CGRect(x: 500, y: 500, width: 10, height: 10)

        await #expect(throws: EditorExporter.Failure.renderFailed) {
            try await exporter(pasteboard: pasteboard)
                .copy(shot(), annotations: [], crop: off, decoration: plain())
        }
        #expect(pasteboard.data(forType: .png) == nil)
    }

    @Test("with no decoration the picture is what it was: a copy and a save of the same picture")
    func noDecorationIsWhatItWas() async throws {
        let pasteboard = makePasteboard()
        defer { pasteboard.releaseGlobally() }
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("plain.png")

        try await exporter(pasteboard: pasteboard)
            .copy(shot(), annotations: [rectangle], decoration: nil)
        try await exporter().save(shot(), annotations: [rectangle], decoration: nil, to: file)

        let copied = try decode(pasteboard.data(forType: .png))
        let saved = try decode(Data(contentsOf: file))
        #expect(copied.width == 200 && copied.height == 120)
        #expect(saved.width == 200 && saved.height == 120)
        #expect(isGreen(RenderedImage(copied).pixel(column: 80, row: 50)))
    }

    // MARK: The save panel

    @Test("the save panel starts with the name of a screenshot of this moment, and its folder")
    func suggestions() {
        let folder = URL(fileURLWithPath: "/tmp/somewhere", isDirectory: true)
        let exporter = exporter(folder: folder)
        #expect(exporter.suggestedFileName == "Shot 2026-11-23 at 10.21.55.png")
        #expect(exporter.suggestedFolder == folder)
    }
}
