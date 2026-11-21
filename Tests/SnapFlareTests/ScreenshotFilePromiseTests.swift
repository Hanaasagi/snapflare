import AppKit
import Foundation
import Testing
import os

@testable import SnapFlare

/// A drag out of the thumbnail carries a promise of a file and, next to it, a real file (ADR-013).
/// The handshake of the promise with a receiving app cannot be reproduced inside a test process
/// (ADR-012), so these tests play the receiver: they ask the promise for its delegate and call it
/// the way AppKit does, on the queue it asks for. The real file needs no handshake: it is written
/// when the drag item is put on a pasteboard, and read back from a private one, the way a
/// receiver reads files. AppKit asks for the file name, the queue and the file on the main
/// thread, so the suite runs there.
@MainActor
@Suite("ScreenshotFilePromise")
struct ScreenshotFilePromiseTests {
    private static let moment = ISO8601DateFormatter().date(from: "2026-11-20T10:21:55Z")!
    /// Not GMT, so a promise that ignored the time zone it was given would name the file wrong.
    private static let zone = TimeZone(identifier: "Asia/Shanghai")!

    private static func template(in language: String) throws -> String {
        let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        return bundle.localizedString(
            forKey: "file.screenshot.name", value: "<missing>", table: nil)
    }

    private static func promise(
        png: EncodedPNG = EncodedPNG { Data("png bytes".utf8) },
        template: String = "Screenshot %1$@ at %2$@",
        folder: DragOutFolder = .unused(),
        onFailure: @escaping @Sendable (Error) -> Void = { _ in }
    ) -> ScreenshotFilePromise {
        ScreenshotFilePromise(
            png: png, capturedAt: moment, template: template, timeZone: zone, folder: folder,
            onFailure: onFailure)
    }

    /// What a receiving app gets to work with: the delegate of the promise, and the queue the
    /// delegate asks to be called on. A promise without either fails the test that asks, instead
    /// of crashing the whole run.
    private static func receiver(of promise: ScreenshotFilePromise) throws
        -> (delegate: NSFilePromiseProviderDelegate, queue: OperationQueue)
    {
        let delegate = try #require(promise.delegate)
        let queue = try #require(delegate.operationQueue?(for: promise))
        return (delegate, queue)
    }

    /// Does what a receiving app makes AppKit do: asks the promise for its queue, and has the
    /// promise write the file to `url` there. Gives back the error the promise reported.
    private static func fulfil(_ promise: ScreenshotFilePromise, to url: URL) async throws -> Error?
    {
        nonisolated(unsafe) let promise = promise
        nonisolated(unsafe) let delegate = try receiver(of: promise).delegate
        let queue = try receiver(of: promise).queue
        return await withCheckedContinuation { continuation in
            queue.addOperation {
                delegate.filePromiseProvider(promise, writePromiseTo: url) { error in
                    continuation.resume(returning: error)
                }
            }
        }
    }

    /// The name the receiver is told to give the file.
    private static func promisedName(of promise: ScreenshotFilePromise) -> String? {
        promise.delegate?.filePromiseProvider(promise, fileNameForType: promise.fileType)
    }

    @Test("the promised file is a PNG")
    func fileTypeIsPNG() {
        let promise = Self.promise()

        #expect(promise.fileType == NSPasteboard.PasteboardType.png.rawValue)
        // The raw value is what receivers match on, so it is pinned here.
        #expect(promise.fileType == "public.png")
    }

    @Test(
        "the file is named like a saved screenshot, in the language of the app",
        arguments: [
            ("zh-Hans", "截屏2026-11-20 18.21.55.png"),
            ("en", "Screenshot 2026-11-20 at 18.21.55.png"),
        ])
    func fileName(language: String, expected: String) throws {
        let promise = Self.promise(template: try Self.template(in: language))

        #expect(Self.promisedName(of: promise) == expected)
    }

    @Test("the promise keeps its delegate alive, because a provider only holds it weakly")
    func keepsItsDelegate() {
        let promise = Self.promise()

        #expect(promise.delegate != nil)
    }

    @Test("the file holds exactly the bytes of the screenshot, which were encoded only once")
    func writesTheBytesItWasHanded() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        // Not an image at all: a promise that encoded anything itself would not produce it.
        let handedOver = Data("bytes that no encoder would produce".utf8)
        let encodings = OSAllocatedUnfairLock(initialState: 0)
        let promise = Self.promise(
            png: EncodedPNG {
                encodings.withLock { $0 += 1 }
                return handedOver
            })
        let url = folder.url.appendingPathComponent("shot.png")

        let first = try await Self.fulfil(promise, to: url)
        let second = try await Self.fulfil(
            promise, to: folder.url.appendingPathComponent("again.png"))

        #expect(first == nil)
        #expect(second == nil)
        #expect(try Data(contentsOf: url) == handedOver)
        #expect(try Data(contentsOf: folder.url.appendingPathComponent("again.png")) == handedOver)
        #expect(encodings.withLock { $0 } == 1)
    }

    @Test("a screenshot that is still being encoded is waited for, not turned into a failure")
    func waitsForTheEncoding() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])
        let promise = Self.promise(
            png: EncodedPNG {
                Thread.sleep(forTimeInterval: 0.2)
                return Data("slow bytes".utf8)
            },
            onFailure: { error in failures.withLock { $0.append(error) } })
        let url = folder.url.appendingPathComponent("shot.png")

        let error = try await Self.fulfil(promise, to: url)

        #expect(error == nil)
        #expect(try Data(contentsOf: url) == Data("slow bytes".utf8))
        #expect(failures.withLock { $0.isEmpty })
    }

    @Test("a screenshot that cannot be encoded fails the write and tells the owner once")
    func encodingFailure() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])
        let promise = Self.promise(
            png: EncodedPNG { nil },
            onFailure: { error in failures.withLock { $0.append(error) } })

        let error = try await Self.fulfil(
            promise, to: folder.url.appendingPathComponent("shot.png"))

        #expect(error as? EncodedPNG.Failure == .encodingFailed)
        let reported = failures.withLock { $0 }
        #expect(reported.count == 1)
        #expect(reported.first as? EncodedPNG.Failure == .encodingFailed)
        #expect(try folder.fileNames().isEmpty)
    }

    @Test("a folder that does not exist fails the write and tells the owner once")
    func missingFolder() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])
        let promise = Self.promise(
            onFailure: { error in failures.withLock { $0.append(error) } })
        let url = folder.url.appendingPathComponent("missing").appendingPathComponent("shot.png")

        let error = try await Self.fulfil(promise, to: url)

        #expect(error != nil)
        #expect(failures.withLock { $0.count } == 1)
    }

    @Test("a folder without write permission fails the write and tells the owner once")
    func folderWithoutPermission() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o500], ofItemAtPath: folder.url.path)
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])
        let promise = Self.promise(
            onFailure: { error in failures.withLock { $0.append(error) } })

        let error = try await Self.fulfil(
            promise, to: folder.url.appendingPathComponent("shot.png"))

        #expect(error != nil)
        #expect(failures.withLock { $0.count } == 1)
    }

    @Test("the owner hears nothing about a write that worked")
    func successIsNotAFailure() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])
        let promise = Self.promise(
            onFailure: { error in failures.withLock { $0.append(error) } })

        let error = try await Self.fulfil(
            promise, to: folder.url.appendingPathComponent("shot.png"))

        #expect(error == nil)
        #expect(failures.withLock { $0.isEmpty })
    }

    @Test("the receiver is asked to work on a queue of its own, never the main one")
    func notTheMainQueue() async throws {
        let promise = Self.promise()
        let queue = try Self.receiver(of: promise).queue

        #expect(queue !== OperationQueue.main)
        #expect(queue.underlyingQueue !== DispatchQueue.main)
        let onMain = await withCheckedContinuation { continuation in
            queue.addOperation { continuation.resume(returning: Thread.isMainThread) }
        }
        #expect(!onMain)
    }

    @Test(
        "on its queue the write is finished when the call returns, never handed to the main thread")
    func writesOnTheCallingThread() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let promise = Self.promise()
        nonisolated(unsafe) let unsafePromise = promise
        nonisolated(unsafe) let delegate = try Self.receiver(of: promise).delegate
        let queue = try Self.receiver(of: promise).queue
        let url = folder.url.appendingPathComponent("shot.png")

        let finishedInline = await withCheckedContinuation { continuation in
            queue.addOperation {
                let caller = ObjectIdentifier(Thread.current)
                nonisolated(unsafe) var completedOnCaller = false
                delegate.filePromiseProvider(unsafePromise, writePromiseTo: url) { error in
                    completedOnCaller = error == nil && ObjectIdentifier(Thread.current) == caller
                }
                // Had the promise handed the work to another queue, the handler would not have
                // run yet, or would not have run on this thread.
                continuation.resume(returning: completedOnCaller && !Thread.isMainThread)
            }
        }

        #expect(finishedInline)
    }

    @Test("making the promise neither waits for the encoding nor writes anything")
    func makingThePromiseIsFree() {
        let gate = DispatchSemaphore(value: 0)
        // Bounded, so a promise that does wait fails the test instead of hanging it.
        let png = EncodedPNG {
            _ = gate.wait(timeout: .now() + 5)
            return Data("late".utf8)
        }
        defer { gate.signal() }
        let folder = DragOutFolder.unused()

        let started = ContinuousClock.now
        _ = Self.promise(png: png, folder: folder)
        let elapsed = ContinuousClock.now - started

        #expect(elapsed < .seconds(2))
        #expect(folder.exportedFiles().isEmpty)
    }

    // MARK: The real file next to the promise (ADR-013)

    /// A private pasteboard, which stands in for the drag pasteboard.
    private static func privatePasteboard() -> NSPasteboard {
        NSPasteboard(
            name: NSPasteboard.Name("io.github.hanaasagi.snapflare.tests.\(UUID().uuidString)"))
    }

    /// What a receiver that reads files gets: the file URLs on the pasteboard.
    private static func fileURLs(on pasteboard: NSPasteboard) -> [URL] {
        let urls = pasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        return urls as? [URL] ?? []
    }

    /// What an older receiver gets: a list of paths.
    private static let legacyFilenames = NSPasteboard.PasteboardType("NSFilenamesPboardType")

    private static func filenames(on pasteboard: NSPasteboard) -> [String] {
        pasteboard.propertyList(forType: legacyFilenames) as? [String] ?? []
    }

    private static func promiseReceivers(on pasteboard: NSPasteboard) -> Int {
        (pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) ?? [])
            .count
    }

    /// What starting a drag does: puts the drag item on the pasteboard.
    private static func put(_ promise: ScreenshotFilePromise, on pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        #expect(pasteboard.writeObjects([promise]))
    }

    @Test("the drag item carries a real file next to the promise, and the promise is still there")
    func offersARealFileNextToThePromise() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let pasteboard = Self.privatePasteboard()
        defer { pasteboard.releaseGlobally() }

        Self.put(Self.promise(folder: .test(in: parent)), on: pasteboard)

        let types = pasteboard.types ?? []
        #expect(types.contains(.fileURL))
        // The type AppKit adds for older receivers, such as chat apps that read paths.
        #expect(types.contains(Self.legacyFilenames))
        #expect(Self.promiseReceivers(on: pasteboard) == 1)
    }

    @Test("the real file is the screenshot, named like a saved one, readable by URL and by path")
    func theRealFile() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let pasteboard = Self.privatePasteboard()
        defer { pasteboard.releaseGlobally() }
        // Not an image at all: a promise that encoded anything itself would not produce it.
        let handedOver = Data("bytes that no encoder would produce".utf8)

        Self.put(
            Self.promise(
                png: EncodedPNG { handedOver }, template: try Self.template(in: "zh-Hans"),
                folder: .test(in: parent)),
            on: pasteboard)

        let urls = Self.fileURLs(on: pasteboard)
        let url = try #require(urls.first)
        #expect(urls.count == 1)
        #expect(url.lastPathComponent == "截屏2026-11-20 18.21.55.png")
        #expect(try Data(contentsOf: url) == handedOver)
        let paths = Self.filenames(on: pasteboard).map {
            URL(fileURLWithPath: $0).resolvingSymlinksInPath().path
        }
        #expect(paths == [url.resolvingSymlinksInPath().path])
    }

    @Test("the real file lives in the folder the promise was given, in a folder of its own")
    func theRealFileIsPrivate() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let pasteboard = Self.privatePasteboard()
        defer { pasteboard.releaseGlobally() }
        let folder = DragOutFolder.test(in: parent)

        Self.put(Self.promise(folder: folder), on: pasteboard)

        let url = try #require(Self.fileURLs(on: pasteboard).first)
        let container = url.deletingLastPathComponent().deletingLastPathComponent()
        #expect(
            container.resolvingSymlinksInPath().path == folder.root.resolvingSymlinksInPath().path)
    }

    @Test("two promises with the same name and moment get files that do not collide")
    func eachPromiseHasItsOwnFile() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let folder = DragOutFolder.test(in: parent)
        let first = Self.privatePasteboard()
        let second = Self.privatePasteboard()
        defer {
            first.releaseGlobally()
            second.releaseGlobally()
        }

        Self.put(
            Self.promise(png: EncodedPNG { Data("first".utf8) }, folder: folder), on: first)
        Self.put(
            Self.promise(png: EncodedPNG { Data("second".utf8) }, folder: folder), on: second)

        let firstURL = try #require(Self.fileURLs(on: first).first)
        let secondURL = try #require(Self.fileURLs(on: second).first)
        #expect(firstURL != secondURL)
        #expect(firstURL.lastPathComponent == secondURL.lastPathComponent)
        #expect(try Data(contentsOf: firstURL) == Data("first".utf8))
        #expect(try Data(contentsOf: secondURL) == Data("second".utf8))
    }

    @Test("the file URL goes onto the pasteboard with the item, not when a receiver asks")
    func theFileURLIsNotPromisedLazily() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let pasteboard = Self.privatePasteboard()
        defer { pasteboard.releaseGlobally() }
        let promise = Self.promise(folder: .test(in: parent))

        // Data that is only promised to the pasteboard could not be read by another process in
        // the probes of ADR-013, and a test in this process cannot tell: it reads lazy data too.
        #expect(promise.writingOptions(forType: .fileURL, pasteboard: pasteboard) == [])
    }

    @Test("the file is written when the drag item is put on a pasteboard, and only once")
    func theFileIsWrittenOnceWhenTheDragStarts() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let folder = DragOutFolder.test(in: parent)
        let first = Self.privatePasteboard()
        let second = Self.privatePasteboard()
        defer {
            first.releaseGlobally()
            second.releaseGlobally()
        }
        let encodings = OSAllocatedUnfairLock(initialState: 0)
        let promise = Self.promise(
            png: EncodedPNG {
                encodings.withLock { $0 += 1 }
                return Data("bytes".utf8)
            }, folder: folder)
        #expect(folder.exportedFiles().isEmpty)

        Self.put(promise, on: first)
        #expect(folder.exportedFiles().count == 1)
        Self.put(promise, on: second)

        #expect(folder.exportedFiles().count == 1)
        #expect(Self.fileURLs(on: first) == Self.fileURLs(on: second))
        #expect(encodings.withLock { $0 } == 1)
    }

    @Test("a screenshot that is still being encoded is waited for before the drag item is complete")
    func startingADragWaitsForTheEncoding() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let pasteboard = Self.privatePasteboard()
        defer { pasteboard.releaseGlobally() }
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])
        let promise = Self.promise(
            png: EncodedPNG {
                Thread.sleep(forTimeInterval: 0.2)
                return Data("slow bytes".utf8)
            }, folder: .test(in: parent),
            onFailure: { error in failures.withLock { $0.append(error) } })

        Self.put(promise, on: pasteboard)

        let url = try #require(Self.fileURLs(on: pasteboard).first)
        #expect(try Data(contentsOf: url) == Data("slow bytes".utf8))
        #expect(failures.withLock { $0.isEmpty })
    }

    @Test("a screenshot that cannot be encoded offers no real file, keeps the promise, tells once")
    func encodingFailureOffersNoFile() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let pasteboard = Self.privatePasteboard()
        defer { pasteboard.releaseGlobally() }
        let folder = DragOutFolder.test(in: parent)
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])

        Self.put(
            Self.promise(
                png: EncodedPNG { nil }, folder: folder,
                onFailure: { error in failures.withLock { $0.append(error) } }),
            on: pasteboard)

        // Not even the type: one that is offered without data is read as an empty URL.
        #expect(!(pasteboard.types ?? []).contains(.fileURL))
        #expect(Self.fileURLs(on: pasteboard).isEmpty)
        #expect(folder.exportedFiles().isEmpty)
        #expect(Self.promiseReceivers(on: pasteboard) == 1)
        let reported = failures.withLock { $0 }
        #expect(reported.count == 1)
        #expect(reported.first as? EncodedPNG.Failure == .encodingFailed)
    }

    @Test("a folder that cannot be written offers no real file, keeps the promise, tells once")
    func unwritableFolderOffersNoFile() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let pasteboard = Self.privatePasteboard()
        defer { pasteboard.releaseGlobally() }
        let folder = DragOutFolder.test(in: parent)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o500], ofItemAtPath: parent.url.path)
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])

        Self.put(
            Self.promise(
                folder: folder, onFailure: { error in failures.withLock { $0.append(error) } }),
            on: pasteboard)

        #expect(!(pasteboard.types ?? []).contains(.fileURL))
        #expect(Self.fileURLs(on: pasteboard).isEmpty)
        #expect(Self.promiseReceivers(on: pasteboard) == 1)
        #expect(failures.withLock { $0.count } == 1)
    }

    @Test("a failure is told once, however often the drag item is put on a pasteboard")
    func failureIsNotRepeated() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let first = Self.privatePasteboard()
        let second = Self.privatePasteboard()
        defer {
            first.releaseGlobally()
            second.releaseGlobally()
        }
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])
        let promise = Self.promise(
            png: EncodedPNG { nil }, folder: .test(in: parent),
            onFailure: { error in failures.withLock { $0.append(error) } })

        Self.put(promise, on: first)
        Self.put(promise, on: second)

        #expect(failures.withLock { $0.count } == 1)
    }

    @Test("the owner hears nothing when the real file was written")
    func writingTheRealFileIsNotAFailure() throws {
        let parent = try TemporaryFolder()
        defer { parent.remove() }
        let pasteboard = Self.privatePasteboard()
        defer { pasteboard.releaseGlobally() }
        let failures = OSAllocatedUnfairLock<[Error]>(initialState: [])

        Self.put(
            Self.promise(
                folder: .test(in: parent),
                onFailure: { error in failures.withLock { $0.append(error) } }),
            on: pasteboard)

        #expect(!Self.fileURLs(on: pasteboard).isEmpty)
        #expect(failures.withLock { $0.isEmpty })
    }
}
