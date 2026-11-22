import SwiftUI

/// The About tab of Settings: the app's name and version (F-009).
struct AboutSettingsView: View {
    let info: AboutInfo
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 8) {
            // The menu bar icon, large, until the app has an icon of its own.
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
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

#Preview("About: with a version") {
    AboutSettingsView(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
        ]))
}

#Preview("About: version unknown") {
    AboutSettingsView(info: AboutInfo(infoDictionary: nil))
}

#Preview("About: dark") {
    AboutSettingsView(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
        ])
    )
    .preferredColorScheme(.dark)
}

#Preview("About: Simplified Chinese") {
    AboutSettingsView(
        info: AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
        ])
    )
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("About: version unknown, Simplified Chinese") {
    AboutSettingsView(info: AboutInfo(infoDictionary: nil))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
