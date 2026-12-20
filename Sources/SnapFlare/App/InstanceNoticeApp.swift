import AppKit

/// What a second copy of the app is until it quits (F-018): an app of its own, with no
/// interface but the notice that another copy runs, which asks the user to quit that one first,
/// and names its process when that is known.
///
/// It is not the app: no shortcut is registered, no folder is cleared, no notice says that it
/// runs, and nothing is looked up about the copy that does. It shows the notice, and when the
/// notice is gone it exits.
@MainActor
final class InstanceNoticeApp: NSObject, NSApplicationDelegate {
    /// How long after the notice should have gone the copy exits anyway, in case it never says
    /// so: a copy that stays would be a second copy of the app that does nothing.
    private static let leeway: TimeInterval = 2

    private let notice: LaunchNoticeController

    /// `holder` is the process number of the copy that runs, nil when it is not known.
    private init(holder: Int32?) {
        notice = LaunchNoticeController.alreadyRunning(holder: holder)
        super.init()
    }

    /// Runs the notice, which names the copy that runs by its process `holder`, and does not
    /// return.
    static func run(holder: Int32?) {
        let app = NSApplication.shared
        // The copy has no Dock icon and no menu: it is only a notice.
        app.setActivationPolicy(.accessory)
        let delegate = InstanceNoticeApp(holder: holder)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        notice.show(onGone: { exit(0) })
        DispatchQueue.main.asyncAfter(
            deadline: .now() + LaunchNoticeController.alreadyRunningDuration + Self.leeway
        ) { exit(0) }
    }
}
