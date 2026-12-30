import SwiftUI

/// The "Recent screenshots" group of the Save & History page (F-009, F-010, M11.10): the retention
/// pop-up, the local-copies row with the Clear button, and the standing note under the card about
/// what expiry deletes and the 1 GB cap.
///
/// A choice counts at once (`RecentsSettings`). When the question that comes with a shorter time is
/// declined, the pop-up goes back to the days in effect. Clearing keeps the existing confirmation
/// and behavior (the saved files go to the Trash); the redesign only changes how it is laid out.
struct RecentsSettingsView: View {
    @ObservedObject var settings: RecentsSettings
    @Environment(\.locale) private var locale
    /// The choice the user has just made and the setting has not answered yet; nil the rest of the
    /// time. The pop-up shows it for that moment, and the days in effect otherwise.
    @State private var pending: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsGroup(title: "settings.general.recents.title") {
                SettingsRow(label: "settings.general.recents.keep.label") {
                    Picker(selection: selection) {
                        ForEach(settings.choices, id: \.self) { days in
                            Text(SettingsText.retentionChoice(days: days, locale: locale)).tag(days)
                        }
                    } label: {
                        Text("settings.general.recents.menu.a11y", bundle: .snapflare)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                SettingsRowDivider()
                SettingsRow(label: "settings.general.recents.local") {
                    Button {
                        Task { await settings.clear() }
                    } label: {
                        Text("settings.general.recents.clear", bundle: .snapflare)
                    }
                    .disabled(settings.recentCount == 0)
                }
            }
            Text("settings.general.recents.help", bundle: .snapflare)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: pending) { _, chosen in
            guard let chosen else { return }
            Task {
                await settings.choose(chosen)
                pending = nil
            }
        }
    }

    private var selection: Binding<Int> {
        Binding(get: { pending ?? settings.days }, set: { pending = $0 })
    }
}

extension RecentsSettings {
    /// A section for previews: nothing is stored, and nothing is deleted.
    static func preview(
        days: Int = RecentRetention.standardDays, deletes: Int = 0, count: Int = 5
    ) -> RecentsSettings {
        RecentsSettings(
            days: days, save: { _ in }, affected: { _, _ in deletes }, confirm: { _, _ in true },
            applied: {}, count: { count })
    }
}

#Preview("Recents: a week") {
    RecentsSettingsView(settings: .preview()).padding(24).frame(width: 516)
}
#Preview("Recents: one day, dark") {
    RecentsSettingsView(settings: .preview(days: 1)).padding(24).frame(width: 516)
        .preferredColorScheme(.dark)
}
#Preview("Recents: none to clear, the button is off") {
    RecentsSettingsView(settings: .preview(count: 0)).padding(24).frame(width: 516)
}
#Preview("Recents: Simplified Chinese") {
    RecentsSettingsView(settings: .preview()).padding(24).frame(width: 516)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
