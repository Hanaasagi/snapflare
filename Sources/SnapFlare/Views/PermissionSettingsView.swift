import SwiftUI

/// The Permission tab of Settings: the Screen Recording status, always, whether or not it is
/// granted, and what to know about the permission (F-009).
struct PermissionSettingsView: View {
    @ObservedObject var state: PermissionState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PermissionStatusView(state: state)

            VStack(alignment: .leading, spacing: 4) {
                Text("settings.permission.name", bundle: .snapflare)
                Text("settings.permission.reapproval", bundle: .snapflare)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .refreshing(state)
    }
}

#Preview("Permission: granted") {
    PermissionSettingsView(state: PermissionState(permission: .fixed(.granted)))
}

#Preview("Permission: not granted") {
    PermissionSettingsView(state: PermissionState(permission: .fixed(.denied)))
}

#Preview("Permission: not granted, after a try") {
    let state = PermissionState(permission: .fixed(.denied))
    state.requestAccess()
    return PermissionSettingsView(state: state)
}

#Preview("Permission: granted, dark") {
    PermissionSettingsView(state: PermissionState(permission: .fixed(.granted)))
        .preferredColorScheme(.dark)
}

#Preview("Permission: not granted, after a try, dark") {
    let state = PermissionState(permission: .fixed(.denied))
    state.requestAccess()
    return PermissionSettingsView(state: state)
        .preferredColorScheme(.dark)
}

#Preview("Permission: not granted, after a try, Simplified Chinese") {
    let state = PermissionState(permission: .fixed(.denied))
    state.requestAccess()
    return PermissionSettingsView(state: state)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
