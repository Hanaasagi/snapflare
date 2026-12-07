import Combine
import CoreGraphics
import Foundation

/// What the drawer needs of the recent screenshots: the list, the three things a tile does, the
/// original for its preview, and the expiry. A protocol, so that a test of the drawer can use a
/// list of its own; the app's list is `RecentShotsState`.
@MainActor
protocol DrawerRecents: AnyObject {
    /// The records, newest first.
    var records: [RecentRecord] { get }
    /// The record whose copy has just succeeded, for a moment; nil otherwise.
    var copiedID: String? { get }
    /// How long records are kept, as the setting has it now. It is asked each time it is needed,
    /// because the days can change while the app runs.
    var retention: RecentRetention { get }

    /// Deletes the records that have expired and takes them out of `records`.
    func prune() async
    /// The original of the record, decoded and ready to be drawn, for the preview of its tile.
    /// Nil when there is no original to show: the record is damaged or gone, the file cannot be
    /// read, or the caller no longer waits.
    func original(of id: String) async -> CGImage?
    /// Puts the original on the clipboard. `copiedID` is set when it is there.
    func copy(_ id: String)
    /// Opens the original in the editor.
    func edit(_ id: String)
    /// Pins the original to the screen: it is read in the background and handed to Pin, which
    /// slides it from `tile`, where the picture of the record is on the screen, to the corner.
    func pin(_ id: String, from tile: CGRect)
    /// What a drag out of the record carries: the promise of a file with the original in it. Nil
    /// for a record that is damaged or gone.
    func dragPromise(for id: String) -> ScreenshotFilePromise?
    /// Deletes the record, and moves the screenshot file it knows to the Trash.
    func delete(_ id: String)

    /// Calls `handler` with the new list each time `records` is about to change. Stops when the
    /// returned object is released.
    func observeRecords(
        _ handler: @escaping @MainActor ([RecentRecord]) -> Void
    ) -> AnyCancellable
    /// Calls `handler` with the new value each time `copiedID` is about to change. Stops when the
    /// returned object is released.
    func observeCopied(_ handler: @escaping @MainActor (String?) -> Void) -> AnyCancellable
}

extension RecentShotsState: DrawerRecents {
    func observeRecords(
        _ handler: @escaping @MainActor ([RecentRecord]) -> Void
    ) -> AnyCancellable {
        // A published value arrives before the property has it, so the handler gets the new value
        // as an argument and does not read the property.
        $records.dropFirst().sink { records in MainActor.assumeIsolated { handler(records) } }
    }

    func observeCopied(_ handler: @escaping @MainActor (String?) -> Void) -> AnyCancellable {
        $copiedID.dropFirst().sink { id in MainActor.assumeIsolated { handler(id) } }
    }
}
