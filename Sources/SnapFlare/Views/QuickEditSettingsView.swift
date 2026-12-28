import SwiftUI

/// The edit-in-place row of the General page (F-009, F-014, M11.10): one switch, with what it does
/// shown under it only while it is on.
struct QuickEditSettingsView: View {
    @ObservedObject var settings: QuickEditSettings

    var body: some View {
        SettingsRow(
            label: "settings.general.quickEdit.toggle",
            help: "settings.general.quickEdit.help",
            showsHelp: settings.isOn,
            labelAction: { settings.set(!settings.isOn) },
            control: { Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch) }
        )
    }

    private var isOn: Binding<Bool> {
        Binding(get: { settings.isOn }, set: { settings.set($0) })
    }
}

extension QuickEditSettings {
    /// A row for previews: nothing is stored.
    static func preview(isOn: Bool = false) -> QuickEditSettings {
        QuickEditSettings(isOn: isOn, save: { _ in })
    }
}

#Preview("Quick edit: off") {
    SettingsCard { QuickEditSettingsView(settings: .preview()) }.padding(20).frame(width: 468)
}
#Preview("Quick edit: on") {
    SettingsCard { QuickEditSettingsView(settings: .preview(isOn: true)) }.padding(20).frame(
        width: 468)
}
#Preview("Quick edit: on, dark") {
    SettingsCard { QuickEditSettingsView(settings: .preview(isOn: true)) }
        .padding(20).frame(width: 468).preferredColorScheme(.dark)
}
#Preview("Quick edit: on, Simplified Chinese") {
    SettingsCard { QuickEditSettingsView(settings: .preview(isOn: true)) }
        .padding(20).frame(width: 468).environment(\.locale, Locale(identifier: "zh-Hans"))
}
