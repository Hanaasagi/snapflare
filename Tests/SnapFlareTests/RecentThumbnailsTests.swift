import AppKit
import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// A decoder the test controls. It writes down which pictures were asked for, in order, how many
/// were being decoded at once, and holds each decode until the test lets it go.
private actor Decodes {
    private(set) var started: [String] = []
    private(set) var mostRunning = 0
    private var running = 0
    private var held: [String: CheckedContinuation<Void, Never>] = [:]
    private var released: Set<String> = []
    private var releasedAll = false
    private let isHolding: Bool
    private let failing: Set<String>
    private let big: Set<String>
    private let image: CGImage
    private let bigImage: CGImage

    /// - Parameters:
    ///   - isHolding: Whether each decode waits for the test to release it.
    ///   - failing: The names of the pictures that cannot be decoded.
    ///   - big: The names of the pictures that come out as `bigImage`, not as `image`.
    init(
        isHolding: Bool, failing: Set<String>, big: Set<String>, image: CGImage,
        bigImage: CGImage
    ) {
        self.isHolding = isHolding
        self.failing = failing
        self.big = big
        self.image = image
        self.bigImage = bigImage
    }

    func decode(_ id: String) async -> CGImage? {
        started.append(id)
        running += 1
        mostRunning = max(mostRunning, running)
        if isHolding && !releasedAll && !released.contains(id) {
            await withCheckedContinuation { held[id] = $0 }
        }
        running -= 1
        return failing.contains(id) ? nil : (big.contains(id) ? bigImage : image)
    }

    func release(_ id: String) {
        if let waiting = held.removeValue(forKey: id) {
            waiting.resume()
        } else {
            released.insert(id)
        }
    }

    /// Lets go what is held now, and everything that is asked for from now on.
    func releaseAll() {
        releasedAll = true
        for waiting in held.values { waiting.resume() }
        held = [:]
    }
}

@MainActor
@Suite("RecentThumbnails", MainActorWorkload())
struct RecentThumbnailsTests {
    private let picture = TestImages.redBlue(width: 40, height: 30)
    /// Four times what `picture` takes in the cache.
    private let bigPicture = TestImages.redBlue(width: 80, height: 60)

    /// A loader whose decodes the test holds and releases, or lets through at once.
    private func loader(
        budget: Int = RecentThumbnails.defaultBudget, concurrency: Int = 3,
        holding: Bool = true, failing: Set<String> = [], big: Set<String> = []
    ) -> (thumbnails: RecentThumbnails, decodes: Decodes) {
        let decodes = Decodes(
            isHolding: holding, failing: failing, big: big, image: picture, bigImage: bigPicture)
        let thumbnails = RecentThumbnails(budget: budget, concurrency: concurrency) { id in
            await decodes.decode(id)
        }
        return (thumbnails, decodes)
    }

    /// Polls until `condition` holds. The limit only decides how long a test that is wrong takes
    /// to fail; one that is right returns as soon as the condition holds.
    private func wait(
        sourceLocation: SourceLocation = #_sourceLocation,
        until condition: @MainActor () async -> Bool
    ) async {
        let deadline = ContinuousClock.now + .seconds(30)
        while !(await condition()) {
            if ContinuousClock.now > deadline {
                Issue.record("timed out", sourceLocation: sourceLocation)
                return
            }
            try? await Task.sleep(for: .milliseconds(2))
        }
    }

    // MARK: - Asking

    @Test("a picture is decoded once, and the next request is answered from the cache at once")
    func decodedOnceThenCached() async {
        let (thumbnails, decodes) = loader(holding: false)
        let answers = CallLog<Int>()

        thumbnails.request("a") { answers.append($0?.width ?? -1) }
        await wait { answers.values.count == 1 }
        // The second request is answered before `request` returns, so there is no ticket.
        let ticket = thumbnails.request("a") { answers.append($0?.width ?? -1) }

        #expect(ticket == nil)
        #expect(answers.values == [40, 40])
        #expect(await decodes.started == ["a"])
        #expect(thumbnails.isCached("a"))
        #expect(thumbnails.image(for: "a")?.width == 40)
    }

    @Test("a picture that is not in the cache is not there to get, and nothing is decoded for it")
    func imageForAnUnknownPicture() async {
        let (thumbnails, decodes) = loader()

        #expect(thumbnails.image(for: "a") == nil)
        #expect(!thumbnails.isCached("a"))
        #expect(await decodes.started.isEmpty)
    }

    @Test("requests for a picture that is being decoded share the one decode")
    func requestsShareOneDecode() async {
        let (thumbnails, decodes) = loader()
        let answers = CallLog<String>()

        thumbnails.request("a") { _ in answers.append("first") }
        await wait { await decodes.started == ["a"] }
        thumbnails.request("a") { _ in answers.append("second") }
        await decodes.release("a")
        await wait { answers.values.count == 2 }

        #expect(answers.values == ["first", "second"])
        #expect(await decodes.started == ["a"])
    }

    @Test("no more pictures are decoded at the same time than the loader is allowed to")
    func decodesAreLimitedInNumber() async {
        let (thumbnails, decodes) = loader(concurrency: 2)
        let ids = ["a", "b", "c", "d"]
        let answers = CallLog<String>()
        for id in ids { thumbnails.request(id) { _ in answers.append(id) } }
        await wait { await decodes.started.count == 2 }

        await decodes.releaseAll()
        await wait { answers.values.count == 4 }

        #expect(await decodes.mostRunning == 2)
        #expect(await decodes.started == ids)
    }

    @Test("a picture is decoded away from the main thread, where the loader itself lives")
    func decodingLeavesTheMainThread() async {
        let onMainThread = CallLog<Bool>()
        let picture = picture
        let thumbnails = RecentThumbnails(budget: RecentThumbnails.defaultBudget, concurrency: 3) {
            _ in
            onMainThread.append(pthread_main_np() != 0)
            return picture
        }
        let answers = CallLog<Int>()

        thumbnails.request("a") { answers.append($0?.width ?? -1) }
        await wait { answers.values.count == 1 }

        #expect(onMainThread.values == [false])
        #expect(answers.values == [40])
    }

    // MARK: - Taking requests back

    @Test("a request that was taken back is not answered, and its picture is kept all the same")
    func cancelledRequestIsNotAnswered() async throws {
        let (thumbnails, decodes) = loader()
        let answers = CallLog<String>()
        let ticket = try #require(thumbnails.request("a") { _ in answers.append("a") })
        await wait { await decodes.started == ["a"] }

        thumbnails.cancel(ticket)
        await decodes.release("a")
        await wait { thumbnails.isCached("a") }

        #expect(answers.values.isEmpty)
    }

    @Test("a picture nobody wants any more is never decoded, if its turn has not come")
    func cancelledQueuedRequestIsNeverDecoded() async throws {
        let (thumbnails, decodes) = loader(concurrency: 1)
        let answers = CallLog<String>()
        thumbnails.request("a") { _ in answers.append("a") }
        let ticket = try #require(thumbnails.request("b") { _ in answers.append("b") })
        thumbnails.request("c") { _ in answers.append("c") }
        await wait { await decodes.started == ["a"] }

        thumbnails.cancel(ticket)
        await decodes.releaseAll()
        await wait { answers.values.count == 2 }

        #expect(answers.values == ["a", "c"])
        #expect(await decodes.started == ["a", "c"])
        #expect(!thumbnails.isCached("b"))
    }

    @Test("a picture is still decoded when only one of the requests for it is taken back")
    func otherRequestsKeepThePictureWanted() async throws {
        let (thumbnails, decodes) = loader(concurrency: 1)
        let answers = CallLog<String>()
        thumbnails.request("a") { _ in answers.append("a") }
        let first = try #require(thumbnails.request("b") { _ in answers.append("first") })
        thumbnails.request("b") { _ in answers.append("second") }
        await wait { await decodes.started == ["a"] }

        thumbnails.cancel(first)
        await decodes.releaseAll()
        await wait { answers.values.count == 2 }

        #expect(answers.values == ["a", "second"])
        #expect(await decodes.started == ["a", "b"])
    }

    @Test("taking a request back twice, or after it was answered, does nothing")
    func cancelIsHarmlessWhenThereIsNothingToCancel() async throws {
        let (thumbnails, decodes) = loader()
        let answers = CallLog<String>()
        let ticket = try #require(thumbnails.request("a") { _ in answers.append("a") })
        await decodes.releaseAll()
        await wait { answers.values.count == 1 }

        thumbnails.cancel(ticket)
        thumbnails.cancel(ticket)

        #expect(answers.values == ["a"])
        #expect(thumbnails.isCached("a"))
    }

    // MARK: - Prefetching

    @Test("a picture somebody waits for is decoded before the ones that were only prefetched")
    func requestsGoBeforePrefetches() async {
        let (thumbnails, decodes) = loader(concurrency: 1)
        let answers = CallLog<String>()
        thumbnails.prefetch(["p1", "p2"])
        await wait { await decodes.started == ["p1"] }
        thumbnails.request("v") { _ in answers.append("v") }

        await decodes.releaseAll()
        await wait { thumbnails.isCached("p2") }

        #expect(await decodes.started == ["p1", "v", "p2"])
        #expect(answers.values == ["v"])
    }

    @Test("a new prefetch gives up the pictures it no longer lists, if they have not started")
    func prefetchGivesUpWhatIsNoLongerListed() async {
        let (thumbnails, decodes) = loader(concurrency: 1)
        thumbnails.prefetch(["a", "b", "c"])
        await wait { await decodes.started == ["a"] }

        thumbnails.prefetch(["c", "d"])
        await decodes.releaseAll()
        await wait { thumbnails.isCached("d") }

        #expect(await decodes.started == ["a", "c", "d"])
        #expect(!thumbnails.isCached("b"))
    }

    @Test("a prefetch that no longer lists a picture does not take it from a request that waits")
    func prefetchKeepsWhatIsRequested() async {
        let (thumbnails, decodes) = loader(concurrency: 1)
        let answers = CallLog<String>()
        thumbnails.prefetch(["a", "b"])
        await wait { await decodes.started == ["a"] }
        thumbnails.request("b") { _ in answers.append("b") }

        thumbnails.prefetch([])
        await decodes.releaseAll()
        await wait { answers.values == ["b"] }

        #expect(await decodes.started == ["a", "b"])
    }

    @Test("a picture that is already cached is not prefetched")
    func prefetchSkipsWhatIsCached() async {
        let (thumbnails, decodes) = loader(holding: false)
        let answers = CallLog<String>()
        thumbnails.request("a") { _ in answers.append("a") }
        await wait { answers.values.count == 1 }

        thumbnails.prefetch(["a", "b"])
        await wait { thumbnails.isCached("b") }

        #expect(await decodes.started == ["a", "b"])
    }

    // MARK: - The cache

    @Test("when the cache is over its budget, the picture used longest ago goes")
    func leastRecentlyUsedGoesFirst() async {
        let bytes = RecentThumbnails.bytes(of: picture)
        let (thumbnails, _) = loader(budget: 2 * bytes + bytes / 2, holding: false)
        let done = CallLog<String>()
        for id in ["a", "b"] {
            thumbnails.request(id) { _ in done.append(id) }
            await wait { done.values.contains(id) }
        }

        // Using `a` makes `b` the one used longest ago.
        _ = thumbnails.image(for: "a")
        thumbnails.request("c") { _ in done.append("c") }
        await wait { done.values.contains("c") }

        #expect(thumbnails.isCached("a"))
        #expect(!thumbnails.isCached("b"))
        #expect(thumbnails.isCached("c"))
        #expect(thumbnails.cachedBytes == 2 * bytes)
    }

    @Test("the cache never holds more than its budget, however many pictures come")
    func cacheStaysWithinItsBudget() async {
        let bytes = RecentThumbnails.bytes(of: picture)
        let (thumbnails, _) = loader(budget: 3 * bytes, holding: false)
        let done = CallLog<String>()
        for number in 0..<10 {
            let id = "p\(number)"
            thumbnails.request(id) { _ in done.append(id) }
            await wait { done.values.contains(id) }
            #expect(thumbnails.cachedBytes <= 3 * bytes)
        }

        #expect(thumbnails.cachedBytes == 3 * bytes)
        #expect(["p7", "p8", "p9"].allSatisfy { thumbnails.isCached($0) })
        #expect(!thumbnails.isCached("p6"))
    }

    @Test("a picture bigger than the whole budget is handed over but not kept")
    func pictureBiggerThanTheBudgetIsNotKept() async {
        let bytes = RecentThumbnails.bytes(of: picture)
        let (thumbnails, _) = loader(budget: bytes - 1, holding: false)
        let answers = CallLog<Int>()

        thumbnails.request("a") { answers.append($0?.width ?? -1) }
        await wait { answers.values.count == 1 }

        #expect(answers.values == [40])
        #expect(!thumbnails.isCached("a"))
        #expect(thumbnails.cachedBytes == 0)
    }

    @Test("a picture bigger than the whole budget does not push the others out of the cache")
    func hugePictureLeavesTheCacheAlone() async {
        let bytes = RecentThumbnails.bytes(of: picture)
        let (thumbnails, _) = loader(budget: 2 * bytes, holding: false, big: ["huge"])
        let done = CallLog<String>()
        for id in ["a", "b", "huge"] {
            thumbnails.request(id) { _ in done.append(id) }
            await wait { done.values.contains(id) }
        }

        #expect(thumbnails.isCached("a"))
        #expect(thumbnails.isCached("b"))
        #expect(!thumbnails.isCached("huge"))
        #expect(thumbnails.cachedBytes == 2 * bytes)
    }

    @Test("a picture exactly as big as the whole budget is kept")
    func pictureAsBigAsTheBudgetIsKept() async {
        let bytes = RecentThumbnails.bytes(of: picture)
        let (thumbnails, _) = loader(budget: bytes, holding: false)
        let answers = CallLog<Int>()

        thumbnails.request("a") { answers.append($0?.width ?? -1) }
        await wait { answers.values.count == 1 }

        #expect(thumbnails.isCached("a"))
        #expect(thumbnails.cachedBytes == bytes)
    }

    @Test("a picture takes the bytes of its rows in the cache")
    func bytesCountTheRows() {
        #expect(RecentThumbnails.bytes(of: picture) == picture.bytesPerRow * 30)
        #expect(RecentThumbnails.bytes(of: picture) >= 40 * 30 * 4)
    }

    // MARK: - Pictures that cannot be decoded

    @Test("a picture that cannot be decoded is a failure, is not kept, and is tried again")
    func failureIsNotKept() async {
        let (thumbnails, decodes) = loader(holding: false, failing: ["bad"])
        let answers = CallLog<Int>()

        thumbnails.request("bad") { answers.append($0?.width ?? -1) }
        await wait { answers.values.count == 1 }
        thumbnails.request("bad") { answers.append($0?.width ?? -1) }
        await wait { answers.values.count == 2 }

        #expect(answers.values == [-1, -1])
        #expect(!thumbnails.isCached("bad"))
        #expect(await decodes.started == ["bad", "bad"])
    }

    @Test("one picture that fails does not stop the others")
    func failureDoesNotBlockTheQueue() async {
        let (thumbnails, _) = loader(concurrency: 1, holding: false, failing: ["bad"])
        let answers = CallLog<Int>()

        thumbnails.request("bad") { answers.append($0?.width ?? -1) }
        thumbnails.request("good") { answers.append($0?.width ?? -1) }
        await wait { answers.values.count == 2 }

        #expect(answers.values == [-1, 40])
    }

    // MARK: - The decoder of the app

    /// The color of a pixel in sRGB, which does not depend on how the pixels are stored.
    private func color(of image: CGImage, x: Int, y: Int) throws -> (red: CGFloat, blue: CGFloat) {
        let color = try #require(
            NSBitmapImageRep(cgImage: image).colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        return (color.redComponent, color.blueComponent)
    }

    /// A thumbnail as the store keeps it: 720 pixels on the longer side.
    private static let largeThumbnailPNG: Data = {
        let screenshot = TestImages.redBlue(width: 3024, height: 1964)
        return RecentThumbnail.encode(RecentThumbnail.make(from: screenshot)!)!
    }()

    @Test("a thumbnail file is decoded at no more than 448 pixels on the longer side")
    func fileIsDecodedSmall() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("thumbnail.png")
        try Self.largeThumbnailPNG.write(to: file)

        let image = try #require(RecentThumbnails.decode(at: file))

        #expect(RecentThumbnails.maxPixel == 448)
        #expect(image.width == 448)
        // 720 x 468 scaled by 448 / 720, with the same proportions.
        #expect(abs(image.height - 291) <= 1)
        // The halves keep their colors: left red, right blue, not flipped or shifted.
        let left = try color(of: image, x: 10, y: 100)
        let right = try color(of: image, x: 440, y: 100)
        #expect(left.red > 0.9 && left.blue < 0.1)
        #expect(right.red < 0.1 && right.blue > 0.9)
    }

    @Test("the color profile of the thumbnail is kept", arguments: [false, true])
    func colorProfileIsKept(displayP3: Bool) throws {
        let screenshot = TestImages.redBlue(width: 3024, height: 1964, displayP3: displayP3)
        let thumbnail = try #require(RecentThumbnail.make(from: screenshot))
        let data = try #require(RecentThumbnail.encode(thumbnail))
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("thumbnail.png")
        try data.write(to: file)

        let image = try #require(RecentThumbnails.decode(at: file))

        #expect(image.colorSpace?.name == screenshot.colorSpace?.name)
    }

    @Test("a thumbnail that is already small is not enlarged")
    func smallFileIsNotEnlarged() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("thumbnail.png")
        try RecentFixtures.thumbnailPNG.write(to: file)

        let image = try #require(RecentThumbnails.decode(at: file))

        #expect(image.width == 120)
        #expect(image.height == 76)
    }

    @Test("a file that is not an image, an empty one, and a missing one have no picture")
    func damagedFileHasNoPicture() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let text = folder.url.appendingPathComponent("text.png")
        let empty = folder.url.appendingPathComponent("empty.png")
        try Data("not an image".utf8).write(to: text)
        try Data().write(to: empty)

        #expect(RecentThumbnails.decode(at: text) == nil)
        #expect(RecentThumbnails.decode(at: empty) == nil)
        #expect(RecentThumbnails.decode(at: folder.url.appendingPathComponent("none.png")) == nil)
    }

    @Test("the loader of the app decodes the thumbnail of a record from the store, small")
    func liveLoaderReadsTheStore() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        try await store.add(
            RecentStore.NewRecord(
                id: id, original: Data("the original".utf8), thumbnail: Self.largeThumbnailPNG,
                pixelWidth: 3024, pixelHeight: 1964, scale: 2))
        let thumbnails = RecentThumbnails.live(store: store)
        let answers = CallLog<Int>()

        thumbnails.request(id) { answers.append($0?.width ?? -1) }
        await wait { answers.values.count == 1 }

        #expect(answers.values == [448])
        #expect(thumbnails.isCached(id))
        #expect(thumbnails.budget == RecentThumbnails.defaultBudget)
    }

    @Test("the loader of the app gives a failure for a record whose thumbnail is damaged")
    func liveLoaderFailsOnADamagedThumbnail() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = RecentStore.test(in: folder)
        let id = RecentFixtures.id()
        try await store.add(RecentFixtures.record(id))
        try Data("not an image".utf8).write(to: store.thumbnailURL(for: id))
        let thumbnails = RecentThumbnails.live(store: store)
        let answers = CallLog<Int>()

        thumbnails.request(id) { answers.append($0?.width ?? -1) }
        await wait { answers.values.count == 1 }

        #expect(answers.values == [-1])
        #expect(!thumbnails.isCached(id))
    }
}
