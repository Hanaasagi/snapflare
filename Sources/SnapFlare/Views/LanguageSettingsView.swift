import SwiftUI

/// The language row of the General page (F-009, ADR-057, M11.10): a pop-up of "follow the system"
/// and the languages the app ships, each under its own name. A choice takes effect at once and
/// needs no restart (`LanguageRoot`); the redesign drops the old "takes effect at once" line.
struct LanguageSettingsView: View {
    @ObservedObject var store: LanguageStore

    var body: some View {
        SettingsRow(label: "settings.general.language.title") {
            Picker(selection: selection) {
                ForEach(LanguagePreference.allCases) { preference in
                    name(of: preference).tag(preference)
                }
            } label: {
                Text("settings.general.language.menu.a11y", bundle: .snapflare)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
    }

    /// A language is named in its own language; "follow the system" is a caption of the interface,
    /// so it is looked up like any other.
    @ViewBuilder
    private func name(of preference: LanguagePreference) -> some View {
        if let endonym = preference.endonym {
            Text(verbatim: endonym)
        } else {
            Text("settings.general.language.system", bundle: .snapflare)
        }
    }

    private var selection: Binding<LanguagePreference> {
        Binding(get: { store.snapshot.preference }, set: { store.select($0) })
    }
}

#Preview("Language: follow the system") {
    SettingsCard { LanguageSettingsView(store: .preview()) }.padding(20).frame(width: 468)
}
#Preview("Language: Simplified Chinese") {
    SettingsCard { LanguageSettingsView(store: .preview(.simplifiedChinese)) }
        .padding(20).frame(width: 468)
}
#Preview("Language: dark") {
    SettingsCard { LanguageSettingsView(store: .preview()) }
        .padding(20).frame(width: 468).preferredColorScheme(.dark)
}
#Preview("Language: the page speaks Chinese") {
    SettingsCard { LanguageSettingsView(store: .preview(.simplifiedChinese, systemLanguage: "zh-Hans")) }
        .padding(20).frame(width: 468).environment(\.locale, Locale(identifier: "zh-Hans"))
}
