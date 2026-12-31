import AppKit
import SwiftUI

/// The About page of the redesigned Settings (F-009, M11.10): the app icon, name and version,
/// centered in the space under the title and biased a little upward. No card. The version can be
/// selected and copied.
struct AboutPage: View {
    /// The side of the icon, in points.
    static let iconSide: CGFloat = 80

    let info: AboutInfo
    /// The picture: the icon in the bundle of the app (ADR-039). A bare executable has none.
    var icon: NSImage = NSApplication.shared.applicationIconImage ?? NSImage()
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: Self.iconSide, height: Self.iconSide)
                .accessibilityHidden(true)
            Text("app.name", bundle: .snapflare)
                .font(.system(size: 24, weight: .bold))
                .padding(.top, 12)
            Text(SettingsText.version(info, locale: locale))
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(.top, 6)
            if let commit = info.commit {
                Text(SettingsText.commit(commit, locale: locale))
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension AboutPage {
    /// The icon in `Resources/AppIcon`, for the Previews. A Preview does not run from an app bundle.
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
    AboutPage(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
            "SnapFlareGitCommit": "8e56dd5",
        ]), icon: AboutPage.previewIcon()
    ).frame(width: 516, height: 400)
}
#Preview("About: version unknown") {
    AboutPage(info: AboutInfo(infoDictionary: nil), icon: AboutPage.previewIcon())
        .frame(width: 516, height: 400)
}
#Preview("About: no commit") {
    AboutPage(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
        ]), icon: AboutPage.previewIcon()
    ).frame(width: 516, height: 400)
}
#Preview("About: dark") {
    AboutPage(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
            "SnapFlareGitCommit": "8e56dd5",
        ]), icon: AboutPage.previewIcon()
    ).frame(width: 516, height: 400).preferredColorScheme(.dark)
}
#Preview("About: Simplified Chinese") {
    AboutPage(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
            "SnapFlareGitCommit": "8e56dd5",
        ]), icon: AboutPage.previewIcon()
    ).frame(width: 516, height: 400).environment(\.locale, Locale(identifier: "zh-Hans"))
}
