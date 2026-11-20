import SwiftUI

/// Menu bar popover content. Milestone M0 only shows the permission loop; M1 replaces it with the
/// real popover (capture actions and recent shots).
struct ContentView: View {
    @ObservedObject var permission: PermissionState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PermissionStatusView(state: permission)
            Divider()
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Text("menu.quit", bundle: .snapflare)
            }
            .keyboardShortcut("q")
        }
        .padding()
        .frame(width: 320)
        .onAppear { permission.refresh() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            permission.refresh()
        }
    }
}

#Preview("Granted") {
    ContentView(permission: PermissionState(permission: .fixed(.granted)))
}

#Preview("Denied") {
    ContentView(permission: PermissionState(permission: .fixed(.denied)))
}

#Preview("Denied dark") {
    ContentView(permission: PermissionState(permission: .fixed(.denied)))
        .preferredColorScheme(.dark)
}
