import SwiftUI

/// The section of the General tab of Settings about editing in place after a selection: one
/// switch and a line that says what it does (F-009, F-014).
struct QuickEditSettingsView: View {
    @ObservedObject var settings: QuickEditSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("settings.general.quickEdit.title", bundle: .snapflare)
                .font(.headline)

            Toggle(isOn: isOn) {
                Text("settings.general.quickEdit.toggle", bundle: .snapflare)
            }

            Text("settings.general.quickEdit.help", bundle: .snapflare)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var isOn: Binding<Bool> {
        Binding(get: { settings.isOn }, set: { settings.set($0) })
    }
}

extension QuickEditSettings {
    /// A section for previews: nothing is stored.
    static func preview(isOn: Bool = false) -> QuickEditSettings {
        QuickEditSettings(isOn: isOn, save: { _ in })
    }
}

#Preview("Quick edit: off") {
    QuickEditSettingsView(settings: .preview())
        .padding(20)
        .frame(width: SettingsView.width)
}

#Preview("Quick edit: on") {
    QuickEditSettingsView(settings: .preview(isOn: true))
        .padding(20)
        .frame(width: SettingsView.width)
}

#Preview("Quick edit: on, dark") {
    QuickEditSettingsView(settings: .preview(isOn: true))
        .padding(20)
        .frame(width: SettingsView.width)
        .preferredColorScheme(.dark)
}

#Preview("Quick edit: off, Simplified Chinese") {
    QuickEditSettingsView(settings: .preview())
        .padding(20)
        .frame(width: SettingsView.width)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Quick edit: on, Simplified Chinese, dark") {
    QuickEditSettingsView(settings: .preview(isOn: true))
        .padding(20)
        .frame(width: SettingsView.width)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
