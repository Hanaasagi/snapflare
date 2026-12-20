import AppKit

extension PermissionGuideLink {
    /// The link of the app. The guide may start where the app is installed: not in a read-only disk
    /// image and not where macOS has made a place up for it, which is where the move to
    /// Applications is offered (F-016).
    static func live(
        _ guide: PermissionGuideController,
        location: @escaping @MainActor () -> InstallLocation = { .of(Bundle.main.bundleURL) }
    ) -> PermissionGuideLink {
        PermissionGuideLink(
            isAvailable: { !location().asksToMove }, begin: { [unowned guide] in guide.begin() })
    }
}

/// The third way into the permission guide: the first start that finds the permission missing
/// opens it of itself (F-017).
///
/// It is asked as soon as the start is done, while the notice that says the app is running is
/// still up: the notice only passes, and System Settings does not wait for it (F-015). It starts
/// the guide as the user does when they ask for System Settings: that asks for the permission,
/// opens System Settings and puts the card beside it.
@MainActor
struct FirstLaunchGuide {
    let location: @MainActor () -> InstallLocation
    let permission: PermissionState
    let preferences: AppPreferences

    /// Whether the guide starts of itself, for an app that has just been started (a start, and not
    /// the user opening the app again, which is Settings). All four must hold: the app is where it
    /// is installed, the permission is missing, and the guide has never appeared.
    ///
    /// An app that is not installed does not open the guide, and does not use up the first time:
    /// what appears is what sets the flag (`AppPreferences.markPermissionGuideShown`), and a
    /// copy that is run from a disk image once does not take the guide away from the one that is
    /// installed. A permission that is there does not use it up either: a Mac that is reset later
    /// gets it then.
    static func shouldStart(
        location: InstallLocation, permissionGranted: Bool, alreadyShown: Bool
    ) -> Bool {
        !location.asksToMove && !permissionGranted && !alreadyShown
    }

    /// Reads the permission again, and starts the guide when `shouldStart` says so.
    func startIfNeeded() {
        permission.refresh()
        guard
            Self.shouldStart(
                location: location(), permissionGranted: permission.status == .granted,
                alreadyShown: preferences.permissionGuideShown)
        else { return }
        permission.openSystemSettings()
    }
}
