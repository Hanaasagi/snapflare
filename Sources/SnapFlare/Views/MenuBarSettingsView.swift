import SwiftUI

/// The section of the General tab about the icon in the menu bar: one switch and a line that says
/// what turning it off means (F-009, F-022).
///
/// On by default: the icon and its menu are how a new user reaches the captures, the recent
/// screenshots, Settings and Quit without knowing a shortcut. Off, the app is as it was in M11.1:
/// nothing in the menu bar, nothing in the Dock, and Settings by opening the app again.
struct MenuBarSettingsView: View {
    @ObservedObject var settings: MenuBarSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("settings.general.menuBar.title", bundle: .snapflare)
                .font(.headline)

            Toggle(isOn: isOn) {
                Text("settings.general.menuBar.toggle", bundle: .snapflare)
            }

            Text("settings.general.menuBar.help", bundle: .snapflare)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var isOn: Binding<Bool> {
        Binding(get: { settings.isOn }, set: { settings.set($0) })
    }
}

extension MenuBarSettings {
    /// A section for previews: nothing is stored.
    static func preview(isOn: Bool = true) -> MenuBarSettings {
        MenuBarSettings(isOn: isOn, save: { _ in })
    }
}

#Preview("Menu bar: on") {
    MenuBarSettingsView(settings: .preview())
        .padding(20)
        .frame(width: SettingsView.width)
}

#Preview("Menu bar: off") {
    MenuBarSettingsView(settings: .preview(isOn: false))
        .padding(20)
        .frame(width: SettingsView.width)
}

#Preview("Menu bar: on, dark") {
    MenuBarSettingsView(settings: .preview())
        .padding(20)
        .frame(width: SettingsView.width)
        .preferredColorScheme(.dark)
}

#Preview("Menu bar: off, dark") {
    MenuBarSettingsView(settings: .preview(isOn: false))
        .padding(20)
        .frame(width: SettingsView.width)
        .preferredColorScheme(.dark)
}

#Preview("Menu bar: on, Simplified Chinese") {
    MenuBarSettingsView(settings: .preview())
        .padding(20)
        .frame(width: SettingsView.width)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Menu bar: off, Simplified Chinese") {
    MenuBarSettingsView(settings: .preview(isOn: false))
        .padding(20)
        .frame(width: SettingsView.width)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
