import AppKit
import SwiftUI

/// The About tab of Settings: the app's icon, name and version (F-009).
struct AboutSettingsView: View {
    /// The side of the icon, in points. The picture has room round the plate for its shadow, so
    /// the plate itself is a little smaller.
    static let iconSide: CGFloat = 96

    let info: AboutInfo
    /// The picture at the top: the icon in the bundle of the app (ADR-039). A bare executable, such
    /// as `swift run` starts, has none, and the system gives it the generic one.
    var icon: NSImage = NSApplication.shared.applicationIconImage ?? NSImage()
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 8) {
            // The picture is far larger than the icon is shown, so it has to be told to shrink.
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: Self.iconSide, height: Self.iconSide)
                .accessibilityHidden(true)
            Text("app.name", bundle: .snapflare)
                .font(.title2.bold())
            Text(SettingsText.version(info, locale: locale))
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: SettingsView.width)
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension AboutSettingsView {
    /// The icon in `Resources/AppIcon`, for the Previews. A Preview does not run from an app bundle,
    /// which is where the system finds the icon of an app, so it would show the generic one. When
    /// the file cannot be read, that is what it shows.
    fileprivate static func previewIcon(file: StaticString = #filePath) -> NSImage {
        let root = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()  // Views
            .deletingLastPathComponent()  // SnapFlare
            .deletingLastPathComponent()  // Sources
            .deletingLastPathComponent()  // the package
        let icns = root.appendingPathComponent("Resources/AppIcon/AppIcon.icns")
        return NSImage(contentsOf: icns) ?? NSApplication.shared.applicationIconImage ?? NSImage()
    }
}

#Preview("About: with a version") {
    AboutSettingsView(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
        ]), icon: AboutSettingsView.previewIcon())
}

#Preview("About: version unknown") {
    AboutSettingsView(
        info: AboutInfo(infoDictionary: nil), icon: AboutSettingsView.previewIcon())
}

#Preview("About: dark") {
    AboutSettingsView(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
        ]), icon: AboutSettingsView.previewIcon()
    )
    .preferredColorScheme(.dark)
}

#Preview("About: Simplified Chinese") {
    AboutSettingsView(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
        ]), icon: AboutSettingsView.previewIcon()
    )
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("About: version unknown, Simplified Chinese") {
    AboutSettingsView(
        info: AboutInfo(infoDictionary: nil), icon: AboutSettingsView.previewIcon()
    )
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("About: the icon the system gives when there is none of its own") {
    AboutSettingsView(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
        ]))
}
