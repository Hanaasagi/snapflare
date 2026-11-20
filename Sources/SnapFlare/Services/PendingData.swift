import Foundation

/// The result of a background job that any thread can wait for.
///
/// The job starts as soon as this is created. Every `wait()` gets the same result, whichever
/// thread asks and however many times.
final class PendingData: @unchecked Sendable {
    private let finished = DispatchSemaphore(value: 0)
    private var data: Data?

    init(encode: @escaping @Sendable () -> Data?) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            data = encode()
            finished.signal()
        }
    }

    /// Blocks until the job has finished. Safe to call more than once.
    func wait() -> Data? {
        finished.wait()
        finished.signal()
        return data
    }
}
