import AppKit
import Foundation
import Testing
import os

@testable import SnapFlare

/// The promise is all a drag out of the thumbnail carries. The handshake with a receiving app
/// cannot be reproduced inside a test process (ADR-012), so these tests play the receiver: they
/// ask the promise for its delegate and call it the way AppKit does, on the queue it asks for.
/// AppKit asks for the file name and the queue on the main thread, so the suite runs there.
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
        onFailure: @escaping @Sendable (Error) -> Void = { _ in }
    ) -> ScreenshotFilePromise {
        ScreenshotFilePromise(
            png: png, capturedAt: moment, template: template, timeZone: zone, onFailure: onFailure)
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

    @Test(
        "making the promise and putting it on a pasteboard neither waits for the encoding nor writes"
    )
    func startingADragIsFree() throws {
        let gate = DispatchSemaphore(value: 0)
        // Bounded, so a promise that does wait fails the test instead of hanging it.
        let png = EncodedPNG {
            _ = gate.wait(timeout: .now() + 5)
            return Data("late".utf8)
        }
        defer { gate.signal() }
        let pasteboard = NSPasteboard(
            name: NSPasteboard.Name("io.github.hanaasagi.snapflare.tests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }

        let started = ContinuousClock.now
        let promise = Self.promise(png: png)
        pasteboard.clearContents()
        let written = pasteboard.writeObjects([promise])
        let elapsed = ContinuousClock.now - started

        #expect(written)
        #expect(elapsed < .seconds(2))
    }
}
