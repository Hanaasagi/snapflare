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

    // MARK: The save panel

    @Test("the save panel starts with the name of a screenshot of this moment, and its folder")
    func suggestions() {
        let folder = URL(fileURLWithPath: "/tmp/somewhere", isDirectory: true)
        let exporter = exporter(folder: folder)
        #expect(exporter.suggestedFileName == "Shot 2026-11-23 at 10.21.55.png")
        #expect(exporter.suggestedFolder == folder)
    }
}
