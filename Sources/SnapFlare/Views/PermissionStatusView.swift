import SwiftUI

/// Shows the Screen Recording permission status and the actions that fix it.
struct PermissionStatusView: View {
    @ObservedObject var state: PermissionState

    private var isGranted: Bool { state.status == .granted }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(
                    systemName: isGranted
                        ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                )
                .foregroundStyle(isGranted ? Color.green : Color.orange)
                Text("permission.screenRecording.title", bundle: .snapflare)
                    .fontWeight(.medium)
                Spacer()
                Text(
                    isGranted
                        ? LocalizedStringKey("permission.status.granted")
                        : LocalizedStringKey("permission.status.denied"),
                    bundle: .snapflare
                )
                .foregroundStyle(.secondary)
            }

            if !isGranted {
                Text("permission.hint.denied", bundle: .snapflare)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Button {
                        state.requestAccess()
                    } label: {
                        Text("permission.action.request", bundle: .snapflare)
                    }
                    Button {
                        state.openSystemSettings()
                    } label: {
                        Text("permission.action.openSettings", bundle: .snapflare)
                    }
                }

                if state.showsRestartHint {
                    Text("permission.hint.restart", bundle: .snapflare)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

#Preview("Granted") {
    PermissionStatusView(state: PermissionState(permission: .fixed(.granted)))
        .padding()
        .frame(width: 320)
}

#Preview("Denied") {
    PermissionStatusView(state: PermissionState(permission: .fixed(.denied)))
        .padding()
        .frame(width: 320)
}

#Preview("Denied after request") {
    let state = PermissionState(permission: .fixed(.denied))
    state.requestAccess()
    return PermissionStatusView(state: state)
        .padding()
        .frame(width: 320)
}

#Preview("Denied dark") {
    PermissionStatusView(state: PermissionState(permission: .fixed(.denied)))
        .padding()
        .frame(width: 320)
        .preferredColorScheme(.dark)
}

#Preview("Denied 简体中文") {
    let state = PermissionState(permission: .fixed(.denied))
    state.requestAccess()
    return PermissionStatusView(state: state)
        .padding()
        .frame(width: 320)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
