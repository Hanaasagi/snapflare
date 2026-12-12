import Foundation
import ImageIO
import Testing

/// The app icon: the logo on a rounded white plate, as `Resources/AppIcon/AppIcon.icns`, which
/// `scripts/make-icon.sh` makes from `logo.png` and `scripts/build.sh` puts in the bundle, and
/// `CFBundleIconFile` in `Resources/Info.plist` names.
///
/// None of it runs in the tests, and the app bundle is not built here, so what is checked is that
/// the pieces fit: the name, the file, the copy, and what is in the file. How the icon looks in
/// the Finder, the Dock and Launchpad is for the person who builds the app (L4).
struct AppIconTests {
    private func packageRoot(file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()  // SnapFlareTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // package root
    }

    /// The name `Info.plist` gives the icon file, without the extension.
    private func iconName() throws -> String {
        let url = packageRoot().appendingPathComponent("Resources/Info.plist")
        let plist = try PropertyListSerialization.propertyList(
            from: Data(contentsOf: url), options: [], format: nil)
        let info = try #require(plist as? [String: Any])
        return try #require(info["CFBundleIconFile"] as? String)
    }

    private func iconURL() throws -> URL {
        packageRoot().appendingPathComponent("Resources/AppIcon/\(try iconName()).icns")
    }

    @Test("Info.plist names the icon, and the file is there")
    func named() throws {
        #expect(try iconName() == "AppIcon")
        #expect(FileManager.default.fileExists(atPath: try iconURL().path))
    }

    @Test("the packaging script copies that file into the Resources of the bundle")
    func copied() throws {
        let name = try iconName()
        let script = try String(
            contentsOf: packageRoot().appendingPathComponent("scripts/build.sh"), encoding: .utf8)
        let copies = script.split(separator: "\n").filter {
            $0.hasPrefix("cp ") && $0.contains("Resources/AppIcon/\(name).icns")
        }
        #expect(copies.count == 1)
        #expect(copies.first?.contains("$APP/Contents/Resources/\(name).icns") == true)
    }

    private func images() throws -> (source: CGImageSource, widths: [Int]) {
        let source = try #require(CGImageSourceCreateWithURL(try iconURL() as CFURL, nil))
        let widths = (0..<CGImageSourceGetCount(source)).compactMap { index -> Int? in
            let properties =
                CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            return properties?[kCGImagePropertyPixelWidth] as? Int
        }
        return (source, widths)
    }

    @Test("the file has every size macOS asks for, from 16 pixels to 1024")
    func sizes() throws {
        let widths = Set(try images().widths)
        for size in [16, 32, 64, 128, 256, 512, 1024] {
            #expect(widths.contains(size), "\(size)")
        }
    }

    @Test("the biggest picture is a plate on the grid, with the drawing on it and nothing round it")
    func plate() throws {
        let (source, widths) = try images()
        let index = try #require(widths.firstIndex(of: 1024))
        let picture = try #require(CGImageSourceCreateImageAtIndex(source, index, nil))
        let master = RenderedImage(picture)
        #expect(master.width == 1024 && master.height == 1024)

        // The plate is 824 points on the canvas of 1024, so its edge is 100 from the side. It is
        // opaque and light, and the drawing is on it.
        let middle = master.pixel(column: 512, row: 512)
        #expect(middle.alpha == 255)
        #expect(middle.red > 235 && middle.green > 235 && middle.blue > 235)
        let inside = master.pixel(column: 110, row: 512)
        #expect(inside.alpha == 255)
        // Outside it is clear, a little of the shadow apart, and so is the corner, which is round.
        #expect(master.pixel(column: 30, row: 512).alpha == 0)
        #expect(master.pixel(column: 0, row: 0).alpha == 0)
        #expect(master.pixel(column: 130, row: 130).alpha == 0)
        #expect(master.pixel(column: 512, row: 20).alpha == 0)

        var drawn = 0
        for row in stride(from: 0, to: master.height, by: 2) {
            for column in stride(from: 0, to: master.width, by: 2)
            where master.pixel(column: column, row: row).isDark {
                drawn += 1
            }
        }
        #expect(drawn > 5000, "the lines of the drawing: \(drawn)")
    }
}
