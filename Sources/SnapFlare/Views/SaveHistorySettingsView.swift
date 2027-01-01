import AppKit
import SwiftUI

/// The Save & History page (F-009, M11.10 v2): the screenshot save location as a "Save to" menu
/// (Follow System / Other Location… / the chosen folder) with the effective path and a Finder
/// button under it, the clipboard copy switch, then the recent screenshots' retention, capacity
/// and clearing.
///
/// The location supports an independent folder and can return to following the system, and changing
/// it does not touch the system screenshot setting (`ScreenshotLocation`), so the menu branch of the
/// redesign applies. Clearing keeps the current confirmation and behavior.
struct SaveHistoryPage: View {
    @ObservedObject var settings: GeneralSettings
    @Environment(\.locale) private var locale
    @State private var pathHover = false

    var body: some View {
        let location = settings.location
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                SettingsGroup(
                    title: "settings.general.location.title",
                    help: "settings.general.location.format",
                    helpExtra: "settings.general.location.protected",
                    helpNote: "settings.general.location.followSystem.help",
                ) {
                    SettingsRow(label: "settings.general.location.saveTo") {
                        // A menu of actions, not a picker of values: "Other Location…" opens the
                        // folder panel directly from its action (as any Mac app does), and the
                        // checkmark is drawn from the real state so it never lands on the action.
                        Menu {
                            Button {
                                settings.useSystem()
                            } label: {
                                HStack {
                                    Text(
                                        "settings.general.location.followSystem", bundle: .snapflare
                                    )
                                    if location.source == .system {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                            Button {
                                settings.choose()
                            } label: {
                                Text("settings.general.location.other", bundle: .snapflare)
                            }
                            if location.source == .custom {
                                Button {
                                } label: {
                                    HStack {
                                        Text(verbatim: folderName(location.path))
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        } label: {
                            saveToLabel
                        }
                        .fixedSize()
                        .accessibilityLabel(
                            Text("settings.general.location.saveTo.a11y", bundle: .snapflare))
                    }
                    SettingsRowDivider()
                    HStack(spacing: 8) {
                        Image(systemName: "folder").foregroundStyle(.secondary)
                        Text(location.path)
                            .font(.system(size: 13))
                            .foregroundStyle(
                                pathHover && location.revealURL != nil
                                    ? Color.accentColor : Color.primary
                            )
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(location.path)
                            .contentShape(Rectangle())
                            .onHover { pathHover = $0 }
                            .onTapGesture {
                                if location.revealURL != nil { settings.reveal() }
                            }
                        Spacer(minLength: 8)
                        Button {
                            settings.reveal()
                        } label: {
                            Image(systemName: "folder")
                                .font(.system(size: 14))
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 8, weight: .bold))
                                        .padding(1.5)
                                        .background(
                                            Circle().fill(Color(nsColor: .controlBackgroundColor))
                                        )
                                        .offset(x: 3, y: 3)
                                }
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .disabled(location.revealURL == nil)
                        .help(Text("settings.general.location.reveal", bundle: .snapflare))
                        .accessibilityLabel(
                            Text("settings.general.location.reveal", bundle: .snapflare))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(minHeight: 44, alignment: .center)
                }
                if let using = location.fallbackPath {
                    Label {
                        Text(SettingsText.locationMissing(using: using, locale: locale))
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                } else if location.source == .custom {
                    // Following the system is explained in the group's help; only an independent
                    // folder needs a standing note here, to say it does not touch the system.
                    Text("settings.general.location.source.custom", bundle: .snapflare)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SettingsGroup(title: "settings.general.clipboard.title") {
                SettingsRow(
                    label: "settings.general.clipboard.toggle",
                    help: "settings.general.clipboard.help",
                    labelAction: { settings.setCopyToClipboard(!settings.copyToClipboard) },
                    control: {
                        Toggle("", isOn: copyToClipboard).labelsHidden().toggleStyle(.switch)
                    }
                )
            }

            RecentsSettingsView(settings: settings.recents)
        }
        .onAppear { settings.refresh() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in settings.refresh() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)
        ) { _ in settings.refresh() }
    }

    private var copyToClipboard: Binding<Bool> {
        Binding(get: { settings.copyToClipboard }, set: { settings.setCopyToClipboard($0) })
    }

    /// The menu's closed label: the state in effect (follow the system, or the chosen folder).
    @ViewBuilder private var saveToLabel: some View {
        if settings.location.source == .system {
            Text("settings.general.location.followSystem", bundle: .snapflare)
        } else {
            Text(verbatim: folderName(settings.location.path))
        }
    }

    private func folderName(_ path: String) -> String {
        (path as NSString).lastPathComponent
    }
}

#Preview("Save & History: follows the system") {
    SaveHistoryPage(settings: .preview()).padding(22).frame(width: 500)
}
#Preview("Save & History: a chosen folder") {
    SaveHistoryPage(settings: .preview(custom: "/Users/Shared/Pictures/Screenshots"))
        .padding(22).frame(width: 500)
}
#Preview("Save & History: the chosen folder is gone") {
    SaveHistoryPage(settings: .preview(custom: "/Users/Shared/Pictures/Gone", exists: false))
        .padding(22).frame(width: 500)
}
#Preview("Save & History: clipboard copy off") {
    SaveHistoryPage(settings: .preview(copyToClipboard: false)).padding(22).frame(width: 500)
}
#Preview("Save & History: clipboard copy off, dark") {
    SaveHistoryPage(settings: .preview(copyToClipboard: false)).padding(22).frame(width: 500)
        .preferredColorScheme(.dark)
}
#Preview("Save & History: dark") {
    SaveHistoryPage(settings: .preview()).padding(22).frame(width: 500).preferredColorScheme(.dark)
}
#Preview("Save & History: Simplified Chinese") {
    SaveHistoryPage(settings: .preview()).padding(22).frame(width: 500)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
