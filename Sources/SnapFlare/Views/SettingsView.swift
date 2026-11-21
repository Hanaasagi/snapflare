import SwiftUI

/// The content of the Settings scene until M1.4 brings the real settings: the permission status.
///
/// Unlike the popover, which only shows the permission block while the permission is missing,
/// this shows the status row always, granted or not. Nothing in the app opens this window yet.
/// See F-007.
struct SettingsView: View {
    @ObservedObject var permission: PermissionState

    var body: some View {
        PermissionStatusView(state: permission)
            .padding()
            .frame(width: 320)
            .refreshing(permission)
    }
}

#Preview("Granted") {
    SettingsView(permission: PermissionState(permission: .fixed(.granted)))
}

#Preview("Denied") {
    SettingsView(permission: PermissionState(permission: .fixed(.denied)))
}

#Preview("Denied, dark") {
    SettingsView(permission: PermissionState(permission: .fixed(.denied)))
        .preferredColorScheme(.dark)
}

#Preview("Granted, Simplified Chinese") {
    SettingsView(permission: PermissionState(permission: .fixed(.granted)))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
