import SwiftUI

/// The General tab of Settings: where screenshot files are saved, how long the recent
/// screenshots are kept, whether a selection is edited in place, whether the menu bar keeps an
/// icon of the app, and at the bottom the way to quit the app (F-009, F-014, F-015, F-022).
struct GeneralSettingsView: View {
    @ObservedObject var settings: GeneralSettings
    @Environment(\.locale) private var locale

    var body: some View {
        let location = settings.location
        VStack(alignment: .leading, spacing: 12) {
            Text("settings.general.location.title", bundle: .snapflare)
                .font(.headline)

            // The folder in use. A long path loses its middle, and the tooltip has all of it.
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .foregroundStyle(.secondary)
                Text(location.path)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(location.path)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))

            Text(
                location.source == .system
                    ? LocalizedStringKey("settings.general.location.source.system")
                    : LocalizedStringKey("settings.general.location.source.custom"),
                bundle: .snapflare
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button {
                    settings.choose()
                } label: {
                    Text("settings.general.location.choose", bundle: .snapflare)
                }
                if location.source == .custom {
                    Button {
                        settings.useSystem()
                    } label: {
                        Text("settings.general.location.useSystem", bundle: .snapflare)
                    }
                }
                if location.revealURL != nil {
                    Button {
                        settings.reveal()
                    } label: {
                        Text("settings.general.location.reveal", bundle: .snapflare)
                    }
                }
            }

            if let using = location.fallbackPath {
                Label {
                    Text(SettingsText.locationMissing(using: using, locale: locale))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.callout)
                .foregroundStyle(.orange)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("settings.general.location.format", bundle: .snapflare)
                Text("settings.general.location.protected", bundle: .snapflare)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            Divider()
                .padding(.vertical, 4)

            RecentsSettingsView(settings: settings.recents)

            Divider()
                .padding(.vertical, 4)

            QuickEditSettingsView(settings: settings.quickEdit)

            Divider()
                .padding(.vertical, 4)

            MenuBarSettingsView(settings: settings.menuBar)

            Divider()
                .padding(.vertical, 4)

            LanguageSettingsView(store: settings.language)

            Divider()
                .padding(.vertical, 4)

            // With the icon in the menu bar turned off this is where the app is quit. A plain button, not a
            // prominent one: it is for the end of the day, not for the page's main business. It
            // asks nothing, and says what follows from it.
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    settings.quit()
                } label: {
                    Text("settings.general.quit.button", bundle: .snapflare)
                }
                Text("settings.general.quit.note", bundle: .snapflare)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        // A folder can be renamed, removed or put back, and the system setting can change, while
        // another app is in front. The recent screenshots come and go with a capture or in the
        // drawer while this window waits, with the app in front all the time, so the page also
        // looks again when a window of the app becomes key: this one, after the capture or the
        // drawer is over.
        .onAppear { settings.refresh() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            settings.refresh()
        }
        .onReceive(
            NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)
        ) { _ in
            settings.refresh()
        }
    }
}

extension GeneralSettings {
    /// A page for previews: no real folder or preference is read or written.
    ///
    /// - Parameters:
    ///   - custom: The folder the user chose, written as a path.
    ///   - exists: Whether folders exist.
    ///   - recents: The section about the days the recent screenshots are kept.
    ///   - quickEdit: The section about editing a selection in place.
    ///   - quit: What the Quit button does; nothing in a preview.
    static func preview(
        custom: String? = nil, exists: Bool = true, recents: RecentsSettings = .preview(),
        quickEdit: QuickEditSettings = .preview(), menuBar: MenuBarSettings = .preview(),
        language: LanguageStore = .preview(),
        quit: @escaping @MainActor () -> Void = {}
    ) -> GeneralSettings {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let state = PreviewFolder(custom: custom)
        return GeneralSettings(
            location: ScreenshotLocation(
                preference: { nil },
                desktop: { home.appendingPathComponent("Desktop", isDirectory: true) },
                isFolder: { _ in exists }, custom: { state.custom }),
            setFolder: { state.custom = $0 },
            pickFolder: { nil }, reveal: { _ in }, recents: recents, quickEdit: quickEdit,
            menuBar: menuBar, language: language, quit: quit)
    }

    /// The folder a preview page has chosen, which a button of the page can change.
    private final class PreviewFolder: @unchecked Sendable {
        var custom: String?
        init(custom: String?) { self.custom = custom }
    }
}

private let previewHome = FileManager.default.homeDirectoryForCurrentUser.path

#Preview("General: follows the system") {
    GeneralSettingsView(settings: .preview())
}

#Preview("General: a chosen folder") {
    GeneralSettingsView(settings: .preview(custom: previewHome + "/Pictures/Screenshots"))
}

#Preview("General: a long path") {
    GeneralSettingsView(
        settings: .preview(
            custom: previewHome
                + "/Documents/Projects/Clients/A Client With A Very Long Name/Marketing/Website Screenshots For The Spring Campaign"
        ))
}

#Preview("General: the chosen folder is gone") {
    GeneralSettingsView(settings: .preview(custom: previewHome + "/Pictures/Gone", exists: false))
}

#Preview("General: dark") {
    GeneralSettingsView(settings: .preview(custom: previewHome + "/Pictures/Screenshots"))
        .preferredColorScheme(.dark)
}

#Preview("General: the chosen folder is gone, dark") {
    GeneralSettingsView(settings: .preview(custom: previewHome + "/Pictures/Gone", exists: false))
        .preferredColorScheme(.dark)
}

#Preview("General: follows the system, Simplified Chinese") {
    GeneralSettingsView(settings: .preview())
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("General: the chosen folder is gone, Simplified Chinese") {
    GeneralSettingsView(settings: .preview(custom: previewHome + "/Pictures/Gone", exists: false))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
