import SwiftUI

/// The Screen Recording card inside the General page (F-009, M11.10 v2). The left has two lines —
/// "Screen Recording" with a help button, and what the permission is for — and the status icon and
/// word on the right, vertically centered across both lines. No line is drawn between the two left
/// lines. Only when access is missing do the guide and a single main button appear. Detection keeps
/// the existing granted/denied states (`PermissionState`).
struct PermissionCard: View {
    @ObservedObject var state: PermissionState
    @Environment(\.locale) private var locale
    @State private var showsHelp = false

    private var isGranted: Bool { state.status == .granted }
    private var primary: PermissionPrimaryAction {
        .current(showsRestartHint: state.showsRestartHint)
    }
    private var paneName: String {
        let key =
            PermissionGuideVersion.current.hasAudioOnlyList
            ? "permission.pane.screen.modern" : "permission.pane.screen.legacy"
        return RecentsText.string(key, locale: locale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("permission.screenRecording.title", bundle: .snapflare)
                            .font(.system(size: 13))
                        helpButton
                    }
                    Text("settings.permission.purpose", bundle: .snapflare)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                statusBadge
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            if !isGranted {
                SettingsRowDivider()
                VStack(alignment: .leading, spacing: 10) {
                    Text("settings.permission.denied", bundle: .snapflare)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        if primary == .request {
                            state.requestAccess()
                        } else {
                            state.openSystemSettings()
                        }
                    } label: {
                        Text(
                            primary == .request
                                ? LocalizedStringKey("permission.action.request")
                                : LocalizedStringKey("permission.action.openSettings"),
                            bundle: .snapflare)
                    }
                    .buttonStyle(.borderedProminent)
                    if state.showsRestartHint {
                        Text("permission.hint.restart", bundle: .snapflare)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(isGranted ? Color.green : Color.orange)
            Text(
                isGranted
                    ? LocalizedStringKey("permission.status.granted")
                    : LocalizedStringKey("permission.status.denied"),
                bundle: .snapflare
            )
            .font(.system(size: 13))
            .foregroundStyle(.primary)
        }
    }

    private var helpButton: some View {
        Button {
            showsHelp.toggle()
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("settings.help.a11y", bundle: .snapflare))
        .popover(isPresented: $showsHelp, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                Text("settings.permission.help", bundle: .snapflare)
                Text(SettingsText.permissionGuide(pane: paneName, locale: locale))
                Button {
                    state.openSystemSettings()
                    showsHelp = false
                } label: {
                    Text("permission.action.openSettings", bundle: .snapflare)
                }
            }
            .font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(width: 300, alignment: .leading)
        }
    }
}

#Preview("Permission card: granted") {
    SettingsCard { PermissionCard(state: PermissionState(permission: .fixed(.granted))) }
        .padding(22).frame(width: 500)
}
#Preview("Permission card: denied") {
    SettingsCard { PermissionCard(state: PermissionState(permission: .fixed(.denied))) }
        .padding(22).frame(width: 500)
}
#Preview("Permission card: denied after a try, dark") {
    let state = PermissionState(permission: .fixed(.denied))
    state.requestAccess()
    return SettingsCard { PermissionCard(state: state) }
        .padding(22).frame(width: 500).preferredColorScheme(.dark)
}
#Preview("Permission card: denied, Simplified Chinese") {
    let state = PermissionState(permission: .fixed(.denied))
    state.requestAccess()
    return SettingsCard { PermissionCard(state: state) }
        .padding(22).frame(width: 500).environment(\.locale, Locale(identifier: "zh-Hans"))
}
