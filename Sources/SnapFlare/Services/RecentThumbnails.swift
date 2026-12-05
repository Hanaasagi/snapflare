import AppKit

/// Gives a list the picture of a record when it comes into view, and keeps the latest pictures.
/// See F-013 (TD-4).
///
/// A week of screenshots can be hundreds of records, and decoding all their thumbnails would take
/// hundreds of megabytes. So a list asks for the pictures it is about to draw and for a few more
/// on both sides of them. Each is decoded off the main thread, at no more than `maxPixel` pixels
/// on the longer side, and the latest are kept in a cache that never takes more than its budget:
/// when the budget is exceeded, the picture that was used longest ago goes.
///
/// - A picture that is asked for twice is decoded once, and one that is asked for while it is
///   being decoded is decoded once for everyone who asked.
/// - At most `concurrency` pictures are decoded at the same time. Pictures somebody waits for are
///   decoded before the ones that were only prefetched.
/// - A request that is taken back before its decoding starts is never decoded, unless it is also
///   prefetched.
/// - A thumbnail that cannot be decoded gives a failure, not a crash. Failures are not kept: a
///   later request tries again.
///
/// Everything here runs on the main actor except the decoding itself.
@MainActor
final class RecentThumbnails {
    /// The longer side of a picture, in pixels. A tile of the drawer is 352 pixels wide on a 2x
    /// display, and the rest is room to spare.
    nonisolated static let maxPixel = 448
    /// What the cache may take by default, in bytes.
    nonisolated static let defaultBudget = 32 * 1024 * 1024
    /// How many pictures are decoded at the same time by default.
    nonisolated static let defaultConcurrency = 3

    /// Makes the picture of a record, or nil when it cannot be made. It runs off the main actor.
    typealias Decoder = @Sendable (_ id: String) async -> CGImage?

    /// What `request` hands back, so that the request can be taken back with `cancel`.
    struct Ticket: Hashable, Sendable {
        fileprivate let id: String
        fileprivate let number: Int
    }

    private struct Entry {
        let image: CGImage
        let bytes: Int
        var lastUsed: Int
    }

    private struct Job {
        /// The requests that wait for the picture, in the order they were made.
        var waiters: [(number: Int, completion: @MainActor (CGImage?) -> Void)] = []
        /// Whether a prefetch wants the picture.
        var isPrefetched = false
        var isRunning = false

        var isWanted: Bool { isRunning || isPrefetched || !waiters.isEmpty }
    }

    /// How many bytes the cache may take.
    let budget: Int
    private let concurrency: Int
    private let decoder: Decoder

    private var cache: [String: Entry] = [:]
    /// What the pictures in the cache take, in bytes.
    private(set) var cachedBytes = 0
    /// Counts the uses of pictures, to tell which was used longest ago.
    private var uses = 0
    private var jobs: [String: Job] = [:]
    /// The pictures that wait for a free decoder, in the order they were asked for.
    private var queue: [String] = []
    private var running = 0
    private var tickets = 0

    /// - Parameters:
    ///   - budget: The most the cached pictures may take together, in bytes. A picture that is
    ///     bigger than that is handed over but not kept.
    ///   - concurrency: How many pictures are decoded at the same time.
    ///   - decode: Makes the picture of a record. Tests replace it; the app uses `live(store:)`.
    init(
        budget: Int = RecentThumbnails.defaultBudget,
        concurrency: Int = RecentThumbnails.defaultConcurrency,
        decode: @escaping Decoder
    ) {
        self.budget = budget
        self.concurrency = max(1, concurrency)
        self.decoder = decode
    }

    /// What a picture takes in the cache, in bytes.
    nonisolated static func bytes(of image: CGImage) -> Int {
        image.bytesPerRow * image.height
    }

    // MARK: - Asking

    /// Whether the picture is in the cache. Asking does not count as using it.
    func isCached(_ id: String) -> Bool {
        cache[id] != nil
    }

    /// The picture, if it is in the cache. It never waits for a decoder. Getting a picture counts
    /// as using it, so it is the last one to go.
    func image(for id: String) -> CGImage? {
        guard var entry = cache[id] else { return nil }
        uses += 1
        entry.lastUsed = uses
        cache[id] = entry
        return entry.image
    }

    /// Asks for the picture. `completion` gets it, or nil when it cannot be decoded.
    ///
    /// When the picture is in the cache, `completion` is called before this returns and there is
    /// no ticket. Otherwise it is called later on the main actor, unless the request is taken
    /// back first.
    @discardableResult
    func request(_ id: String, completion: @escaping @MainActor (CGImage?) -> Void) -> Ticket? {
        if let image = image(for: id) {
            completion(image)
            return nil
        }
        tickets += 1
        let ticket = Ticket(id: id, number: tickets)
        if jobs[id] == nil {
            jobs[id] = Job()
            queue.append(id)
        }
        jobs[id]?.waiters.append((ticket.number, completion))
        pump()
        return ticket
    }

    /// Takes a request back: its completion is not called. A picture that nobody wants any more
    /// and that is not being decoded yet is never decoded. One that is being decoded finishes,
    /// and goes into the cache.
    func cancel(_ ticket: Ticket) {
        guard let index = jobs[ticket.id]?.waiters.firstIndex(where: { $0.number == ticket.number })
        else { return }
        jobs[ticket.id]?.waiters.remove(at: index)
        dropIfUnwanted(ticket.id)
    }

    /// Says which pictures are likely to be asked for soon. They are decoded after the ones
    /// somebody waits for, in the order they were first listed. Pictures that an earlier call
    /// listed and that this one does not, and whose decoding has not started, are given up.
    func prefetch(_ ids: [String]) {
        let wanted = Set(ids)
        for id in queue where !wanted.contains(id) {
            jobs[id]?.isPrefetched = false
            dropIfUnwanted(id)
        }
        for id in ids where cache[id] == nil {
            if jobs[id] == nil {
                jobs[id] = Job(isPrefetched: true)
                queue.append(id)
            } else {
                jobs[id]?.isPrefetched = true
            }
        }
        pump()
    }

    // MARK: - Decoding

    private func dropIfUnwanted(_ id: String) {
        guard let job = jobs[id], !job.isWanted else { return }
        jobs[id] = nil
        queue.removeAll { $0 == id }
    }

    /// The next picture to decode: one somebody waits for, else the first that was prefetched.
    private func nextInQueue() -> String? {
        queue.first { !(jobs[$0]?.waiters.isEmpty ?? true) } ?? queue.first
    }

    private func pump() {
        while running < concurrency, let id = nextInQueue() {
            queue.removeAll { $0 == id }
            jobs[id]?.isRunning = true
            running += 1
            let decode = decoder
            Task {
                let image = await decode(id)
                finish(id, image)
            }
        }
    }

    private func finish(_ id: String, _ image: CGImage?) {
        running -= 1
        let job = jobs.removeValue(forKey: id)
        if let image {
            keep(image, for: id)
        }
        for waiter in job?.waiters ?? [] {
            waiter.completion(image)
        }
        pump()
    }

    /// Puts a picture in the cache, and takes out the ones used longest ago until the cache is
    /// within its budget again.
    private func keep(_ image: CGImage, for id: String) {
        let bytes = Self.bytes(of: image)
        guard bytes <= budget else { return }
        if let old = cache[id] {
            cachedBytes -= old.bytes
        }
        uses += 1
        cache[id] = Entry(image: image, bytes: bytes, lastUsed: uses)
        cachedBytes += bytes
        while cachedBytes > budget,
            let oldest = cache.min(by: { $0.value.lastUsed < $1.value.lastUsed })
        {
            cache[oldest.key] = nil
            cachedBytes -= oldest.value.bytes
        }
    }
}

// MARK: - The app's decoder

extension RecentThumbnails {
    /// The picture in an image file, scaled down so that its longer side is at most `maxPixel`
    /// pixels, or nil when the file is not an image. ImageIO decodes it at that size straight
    /// away, on the calling thread, so it must not be the main thread.
    nonisolated static func decode(at url: URL, maxPixel: Int = RecentThumbnails.maxPixel)
        -> CGImage?
    {
        guard
            let source = CGImageSourceCreateWithURL(
                url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The loader the app uses: the picture of a record is its `thumbnail.png`, decoded small.
    static func live(
        store: RecentStore, budget: Int = RecentThumbnails.defaultBudget
    ) -> RecentThumbnails {
        RecentThumbnails(budget: budget) { id in
            decode(at: store.thumbnailURL(for: id))
        }
    }
}
