// Gives a file an icon of its own in Finder (F-016):
//
//   set-file-icon set ICON FILE       FILE shows the picture in ICON from now on
//   set-file-icon verify ICON FILE    exits 0 only if the icon that FILE carries is that picture
//
// ICON is an .icns file, or any picture that macOS reads. A disk image shows the generic icon of
// disk images, whatever is in it, and `make dmg` gives the file the icon of the app instead
// (scripts/make-dmg.sh). The system keeps the icon with the file, as Finder does when an icon is
// pasted onto it: in the resource fork, as the 'icns' resource -16455, and with the flag of a custom
// icon in the Finder info. A copy or a move on this Mac takes it along; an upload, a zip, or a disk
// that is not formatted for macOS does not.
//
// `verify` reads those two things from the file, and draws the picture in the resource and ICON at
// 64 x 64 pixels, and compares them: a file with no icon of its own, or with another, fails. It
// does not ask the system what Finder would show (NSWorkspace), because that answer comes from a
// service that a script that runs where it has no window server, or no access to it, does not get.
// It opens no window and asks for no permission. Only what comes with macOS is used;
// scripts/make-dmg.sh compiles this with swiftc, as scripts/make-icon.sh does make-icon.swift.
import AppKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("set-file-icon: \(message)\n".utf8))
    exit(1)
}

/// The side of the pictures that `verify` compares, in pixels.
let side = 64

/// How far two pictures may be apart, as the mean difference per color byte, 0 to 255, for them to
/// be told the same. The picture in the file is the one that was set, packed and unpacked again,
/// which may move a byte of a pixel by one; another picture is far from it.
let tolerance = 6.0

/// The bit of the Finder flags that says that the file has an icon of its own (`kHasCustomIcon`).
let customIconFlag: UInt16 = 0x0400

/// The id that Finder gives the 'icns' resource of the custom icon of a file.
let customIconID: Int16 = -16455

/// The extended attribute `name` of `path`, or nil if it has none.
func attribute(_ name: String, of path: String) -> Data? {
    let size = getxattr(path, name, nil, 0, 0, 0)
    guard size >= 0 else { return nil }
    var data = Data(count: size)
    let read = data.withUnsafeMutableBytes { getxattr(path, name, $0.baseAddress, size, 0, 0) }
    return read == size ? data : nil
}

/// The data of the resource of the type `type` and the id `id` in a resource fork, or nil.
/// A resource fork is a header, the data of the resources, and a map that says which is which;
/// every number in it is big-endian.
func resource(in fork: Data, type: String, id: Int16) -> Data? {
    func number(_ at: Int, _ bytes: Int) -> Int? {
        guard at >= 0, at + bytes <= fork.count else { return nil }
        return fork[at..<at + bytes].reduce(0) { ($0 << 8) | Int($1) }
    }
    guard let dataStart = number(0, 4), let map = number(4, 4),
        let typesAt = number(map + 24, 2), let typeCount = number(map + typesAt, 2)
    else { return nil }
    let types = map + typesAt
    // The count in the map is one less than the number of types, and 0xFFFF is none.
    for index in 0..<((typeCount + 1) & 0xFFFF) {
        let entry = types + 2 + index * 8
        guard entry + 8 <= fork.count,
            String(decoding: fork[entry..<entry + 4], as: UTF8.self) == type,
            let last = number(entry + 4, 2), let listAt = number(entry + 6, 2)
        else { continue }
        for position in 0...last {
            let reference = types + listAt + position * 12
            guard let found = number(reference, 2), let packed = number(reference + 4, 4),
                Int16(truncatingIfNeeded: found) == id,
                let length = number(dataStart + (packed & 0x00FF_FFFF), 4)
            else { continue }
            let start = dataStart + (packed & 0x00FF_FFFF) + 4
            guard start + length <= fork.count else { return nil }
            return fork.subdata(in: start..<start + length)
        }
    }
    return nil
}

/// `image` drawn at `side` x `side` pixels, as the bytes of a premultiplied RGBA bitmap.
func pixels(of image: NSImage) -> [UInt8]? {
    guard
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: side * 4, bitsPerPixel: 32),
        let context = NSGraphicsContext(bitmapImageRep: bitmap),
        let data = bitmap.bitmapData
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    image.draw(
        in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .sourceOver,
        fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    return Array(UnsafeBufferPointer(start: data, count: side * side * 4))
}

let arguments = CommandLine.arguments
guard arguments.count == 4, arguments[1] == "set" || arguments[1] == "verify" else {
    fail("usage: set-file-icon set|verify ICON FILE")
}
let iconPath = arguments[2]
let file = arguments[3]
guard FileManager.default.fileExists(atPath: file) else { fail("\(file) does not exist") }
guard let icon = NSImage(contentsOfFile: iconPath), !icon.representations.isEmpty else {
    fail("\(iconPath) is not a picture that macOS reads")
}

if arguments[1] == "set" {
    guard NSWorkspace.shared.setIcon(icon, forFile: file, options: []) else {
        fail("the icon of \(file) could not be set")
    }
    print("the icon of \(file) is set")
} else {
    // The Finder flags are the two bytes at 8 of the 32 that the Finder info is.
    guard let info = attribute("com.apple.FinderInfo", of: file), info.count >= 10,
        (UInt16(info[8]) << 8 | UInt16(info[9])) & customIconFlag != 0
    else { fail("\(file) is not flagged as having an icon of its own") }
    guard let fork = attribute("com.apple.ResourceFork", of: file),
        let packed = resource(in: fork, type: "icns", id: customIconID),
        let carried = NSImage(data: packed)
    else { fail("\(file) holds no icon of its own") }
    guard let wanted = pixels(of: icon), let found = pixels(of: carried) else {
        fail("the icons could not be drawn to be compared")
    }
    var total = 0
    for (a, b) in zip(wanted, found) { total += abs(Int(a) - Int(b)) }
    let difference = Double(total) / Double(wanted.count)
    guard difference <= tolerance else {
        fail("the icon of \(file) is not \(iconPath): \(difference) apart, \(tolerance) is the most")
    }
    print("the icon of \(file) is \(iconPath) (\(difference) apart)")
}
