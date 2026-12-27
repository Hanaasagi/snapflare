import SwiftUI

/// The section of the General tab about the language the interface speaks (F-009, ADR-057): a
/// pop-up of "follow the system" and the languages the app ships, each under its own name, and a
/// line that says a choice takes effect at once.
///
/// A choice counts at once, as everything in Settings does, and needs no restart: the store
/// publishes the new language and every window speaks it (`LanguageRoot`).
struct LanguageSettingsView: View {
    @ObservedObject var store: LanguageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("settings.general.language.title", bundle: .snapflare)
                .font(.headline)

            HStack(spacing: 8) {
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
                Spacer(minLength: 0)
            }

            Text("settings.general.language.help", bundle: .snapflare)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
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
    LanguageSettingsView(store: .preview())
        .padding(20)
        .frame(width: SettingsView.width)
}

#Preview("Language: English") {
    LanguageSettingsView(store: .preview(.english))
        .padding(20)
        .frame(width: SettingsView.width)
}

#Preview("Language: Simplified Chinese") {
    LanguageSettingsView(store: .preview(.simplifiedChinese))
        .padding(20)
        .frame(width: SettingsView.width)
}

#Preview("Language: follow the system, dark") {
    LanguageSettingsView(store: .preview())
        .padding(20)
        .frame(width: SettingsView.width)
        .preferredColorScheme(.dark)
}

#Preview("Language: Simplified Chinese, dark") {
    LanguageSettingsView(store: .preview(.simplifiedChinese))
        .padding(20)
        .frame(width: SettingsView.width)
        .preferredColorScheme(.dark)
}

#Preview("Language: the page speaks Chinese") {
    LanguageSettingsView(store: .preview(.simplifiedChinese, systemLanguage: "zh-Hans"))
        .padding(20)
        .frame(width: SettingsView.width)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
