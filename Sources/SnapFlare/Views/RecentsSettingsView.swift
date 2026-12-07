import SwiftUI

/// The section of the General page about how long the recent screenshots are kept (F-009,
/// F-010): a number field in days with its unit after it, and under it what the number does.
///
/// What is typed counts when Return is pressed or the field is left, not at each key
/// (`RecentsSettings`); Escape gives the typing up.
struct RecentsSettingsView: View {
    @ObservedObject var settings: RecentsSettings
    @Environment(\.locale) private var locale
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("settings.general.recents.title", bundle: .snapflare)
                .font(.headline)

            HStack(spacing: 8) {
                Text("settings.general.recents.keep.label", bundle: .snapflare)
                TextField("", text: draft)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                    .focused($focused)
                    .onSubmit { settings.commit() }
                    .onExitCommand { settings.revert() }
                    .onChange(of: focused) { _, isFocused in
                        if !isFocused { settings.commit() }
                    }
                    .accessibilityLabel(
                        Text("settings.general.recents.field.a11y", bundle: .snapflare)
                    )
                    .help(Text("settings.general.recents.range", bundle: .snapflare))
                // The unit follows what is typed, so that "1" is followed by "day".
                Text(
                    SettingsText.retentionUnit(
                        days: Int(settings.draft) ?? settings.days, locale: locale))
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("settings.general.recents.range", bundle: .snapflare)
                Text("settings.general.recents.help", bundle: .snapflare)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        // A tab or a window that is left with a number typed counts it, as leaving the field does.
        .onDisappear { settings.commit() }
    }

    private var draft: Binding<String> {
        Binding(get: { settings.draft }, set: { settings.type($0) })
    }
}

extension RecentsSettings {
    /// A section for previews: nothing is stored, and nothing is deleted.
    ///
    /// - Parameter deletes: How many recent screenshots a shorter time would delete, for the
    ///   question that is asked then. Previews answer it with "Delete".
    static func preview(days: Int = RecentRetention.standardDays, deletes: Int = 0)
        -> RecentsSettings
    {
        RecentsSettings(
            days: days, save: { _ in }, affected: { _, _ in deletes }, confirm: { _, _ in true },
            applied: {})
    }
}

#Preview("Recents: a week") {
    RecentsSettingsView(settings: .preview())
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
}

#Preview("Recents: one day") {
    RecentsSettingsView(settings: .preview(days: 1))
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
}

#Preview("Recents: a year, dark") {
    RecentsSettingsView(settings: .preview(days: 365))
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
        .preferredColorScheme(.dark)
}

#Preview("Recents: a week, Simplified Chinese") {
    RecentsSettingsView(settings: .preview())
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
