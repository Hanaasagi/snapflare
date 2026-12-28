import SwiftUI

/// The menu-bar row of the General page (F-009, F-022, M11.10): one switch, with the way back into
/// Settings shown under it only while the icon is hidden.
struct MenuBarSettingsView: View {
    @ObservedObject var settings: MenuBarSettings

    var body: some View {
        SettingsRow(
            label: "settings.general.menuBar.toggle",
            help: "settings.general.menuBar.help",
            showsHelp: !settings.isOn,
            labelAction: { settings.set(!settings.isOn) },
            control: { Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch) }
        )
    }

    private var isOn: Binding<Bool> {
        Binding(get: { settings.isOn }, set: { settings.set($0) })
    }
}

extension MenuBarSettings {
    /// A row for previews: nothing is stored.
    static func preview(isOn: Bool = true) -> MenuBarSettings {
        MenuBarSettings(isOn: isOn, save: { _ in })
    }
}

#Preview("Menu bar: on") {
    SettingsCard { MenuBarSettingsView(settings: .preview()) }.padding(20).frame(width: 468)
}
#Preview("Menu bar: off") {
    SettingsCard { MenuBarSettingsView(settings: .preview(isOn: false)) }.padding(20).frame(
        width: 468)
}
#Preview("Menu bar: off, dark") {
    SettingsCard { MenuBarSettingsView(settings: .preview(isOn: false)) }
        .padding(20).frame(width: 468).preferredColorScheme(.dark)
}
#Preview("Menu bar: off, Simplified Chinese") {
    SettingsCard { MenuBarSettingsView(settings: .preview(isOn: false)) }
        .padding(20).frame(width: 468).environment(\.locale, Locale(identifier: "zh-Hans"))
}
