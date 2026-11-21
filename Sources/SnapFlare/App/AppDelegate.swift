import AppKit

/// Owns what lives as long as the app: the permission state, the capture flow and the hot key.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Shared with every scene, so the popover and Settings always agree.
    let permission = PermissionState()

    private let engine = CaptureEngine.live
    private let clipboard = ClipboardWriter()

    private lazy var coordinator = CaptureCoordinator(
        permission: permission,
        engine: engine,
        copyToClipboard: { [clipboard] in try clipboard.write($0, png: $1) },
        saver: .live
    )
    private lazy var hotKey = HotKey { [coordinator] in
        Task { await coordinator.captureFullScreen() }
    }
    private lazy var hotKeyController = HotKeyController(
        register: { [hotKey] in try hotKey.register($0) }
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        // TODO(M1.4): register the binding the user chose in Settings instead of the default.
        hotKeyController.apply(.fullScreen)

        // Warm the capture path, but only when that cannot show a permission prompt.
        if permission.status == .granted {
            let engine = engine
            Task { await engine.prewarm() }
        }

        // What an earlier run left in the drag-out folder is of no use to anyone (ADR-013).
        DragOutFolder.live.removeAll()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The system keeps the thumbnail's overlay Space until the user logs out, unless it is
        // destroyed (ADR-014).
        ThumbnailController.tearDown()
    }
}
