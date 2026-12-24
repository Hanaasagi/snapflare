import AppKit

/// The clipboard the magnifier's C key writes to. The session is given it, so a test can use a
/// private pasteboard or a stand-in instead of the user's general one.
struct MagnifierClipboard {
    var copy: @MainActor (_ string: String) -> Void
}

extension MagnifierClipboard {
    /// The system's general pasteboard, as plain text.
    static var live: MagnifierClipboard {
        MagnifierClipboard { string in
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(string, forType: .string)
        }
    }
}
