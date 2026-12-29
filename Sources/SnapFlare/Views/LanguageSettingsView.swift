import SwiftUI

/// The language picker of the Settings window's toolbar (F-009, ADR-057, M11.10): a globe and the
/// current language in a pill at the top-right of the window, like the system settings' own picker.
/// A choice takes effect at once and needs no restart (`LanguageRoot`). It lives in the window
/// toolbar, not in a page, so it is reachable from every page. A `Menu` (not a `Picker(.menu)`) so
/// the globe shows inside the pill; the menu's checkmark marks the language in effect.
struct LanguageToolbarPicker: View {
    @ObservedObject var store: LanguageStore

    var body: some View {
        Menu {
            ForEach(LanguagePreference.allCases) { preference in
                Button {
                    store.select(preference)
                } label: {
                    HStack {
                        name(of: preference)
                        if preference == store.snapshot.preference {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe")
                currentName
            }
        }
        .fixedSize()
        .accessibilityLabel(Text("settings.general.language.menu.a11y", bundle: .snapflare))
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

    private var currentName: some View {
        name(of: store.snapshot.preference)
    }
}

#Preview("Language toolbar: follow the system") {
    LanguageToolbarPicker(store: .preview()).padding(20)
}
#Preview("Language toolbar: Simplified Chinese") {
    LanguageToolbarPicker(store: .preview(.simplifiedChinese)).padding(20)
}
#Preview("Language toolbar: dark") {
    LanguageToolbarPicker(store: .preview()).padding(20).preferredColorScheme(.dark)
}
#Preview("Language toolbar: the page speaks Chinese") {
    LanguageToolbarPicker(store: .preview(.simplifiedChinese, systemLanguage: "zh-Hans"))
        .padding(20).environment(\.locale, Locale(identifier: "zh-Hans"))
}
