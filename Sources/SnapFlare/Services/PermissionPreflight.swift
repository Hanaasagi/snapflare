import Foundation

/// The question the permission guide asks a fresh copy of the app, and the way it answers (F-017).
///
/// Once the user allows Screen Recording, the process that was running keeps reading "not
/// allowed" for as long as it lives; a process that has just started reads the truth. So the
/// guide starts the app with `--preflight`, which prints one line and quits, and reads the line.
enum PermissionPreflight {
    /// The line a copy prints when it is asked: `preflight=true` or `preflight=false`.
    static func line(granted: Bool) -> String {
        "preflight=\(granted)"
    }

    /// The answer in what a copy printed; nil when it printed none, which a copy that could not
    /// start, or was cut off, does not.
    static func granted(inOutput output: String) -> Bool? {
        for line in output.split(whereSeparator: \.isNewline) {
            switch line.trimmingCharacters(in: .whitespaces) {
            case Self.line(granted: true): return true
            case Self.line(granted: false): return false
            default: continue
            }
        }
        return nil
    }
}
