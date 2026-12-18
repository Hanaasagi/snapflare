import SwiftUI

/// The section of the General page about how long the recent screenshots are kept (F-009,
/// F-010): a pop-up of a few lengths of time, under it what the time does, and the button that
/// clears all of them.
///
/// A choice counts at once (`RecentsSettings`), as everything in a Settings window does. When the
/// question that comes with a shorter time is declined, the pop-up goes back to the days in
/// effect.
struct RecentsSettingsView: View {
    @ObservedObject var settings: RecentsSettings
    @Environment(\.locale) private var locale
    /// The choice the user has just made and the setting has not answered yet; nil the rest of
    /// the time. The pop-up shows it for that moment, and the days in effect otherwise: nothing
    /// is kept here that could be out of date when the window builds the tab again, and a choice
    /// that is declined is put back by the choice going away, which the pop-up can notice (the
    /// setting alone changes nothing it could see).
    @State private var pending: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("settings.general.recents.title", bundle: .snapflare)
                .font(.headline)

            HStack(spacing: 8) {
                Text("settings.general.recents.keep.label", bundle: .snapflare)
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
                Spacer(minLength: 0)
            }

            Text("settings.general.recents.help", bundle: .snapflare)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // Asks first (`RecentsSettings.clear`), so a click is not the end of anything. Off
            // when there is nothing to clear.
            Button {
                settings.clear()
            } label: {
                Text("settings.general.recents.clear", bundle: .snapflare)
            }
            .disabled(settings.recentCount == 0)
        }
        .onChange(of: pending) { _, chosen in
            guard let chosen else { return }
            settings.choose(chosen)
            pending = nil
        }
    }

    private var selection: Binding<Int> {
        Binding(get: { pending ?? settings.days }, set: { pending = $0 })
    }
}

extension RecentsSettings {
    /// A section for previews: nothing is stored, and nothing is deleted.
    ///
    /// - Parameters:
    ///   - deletes: How many recent screenshots a shorter time would delete, for the question
    ///     that is asked then. Previews answer it with "Delete".
    ///   - count: How many recent screenshots there are to clear; none turns the button off.
    static func preview(
        days: Int = RecentRetention.standardDays, deletes: Int = 0, count: Int = 5
    ) -> RecentsSettings {
        RecentsSettings(
            days: days, save: { _ in }, affected: { _, _ in deletes }, confirm: { _, _ in true },
            applied: {}, count: { count })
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

#Preview("Recents: ninety days, dark") {
    RecentsSettingsView(settings: .preview(days: 90))
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
        .preferredColorScheme(.dark)
}

#Preview("Recents: days that are none of the five") {
    RecentsSettingsView(settings: .preview(days: 14))
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
}

#Preview("Recents: a week, Simplified Chinese") {
    RecentsSettingsView(settings: .preview())
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Recents: none to clear, the button is off") {
    RecentsSettingsView(settings: .preview(count: 0))
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
}

#Preview("Recents: none to clear, dark, Simplified Chinese") {
    RecentsSettingsView(settings: .preview(count: 0))
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
        .preferredColorScheme(.dark)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
