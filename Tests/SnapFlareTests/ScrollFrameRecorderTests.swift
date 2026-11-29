#if DEBUG
    import AppKit
    import Foundation
    import Testing

    @testable import SnapFlare

    @Suite("ScrollFrameRecorder")
    struct ScrollFrameRecorderTests {
        private func environment(_ folder: TemporaryFolder) -> [String: String] {
            [ScrollFrameRecorder.variable: folder.url.path]
        }

        @Test("without the variable, or with an empty one, nothing is recorded")
        func off() {
            #expect(ScrollFrameRecorder(environment: [:]) == nil)
            #expect(ScrollFrameRecorder(environment: [ScrollFrameRecorder.variable: ""]) == nil)
        }

        @Test("the pictures are saved in a folder of this capture, numbered in the order given")
        func saves() throws {
            let temporary = try TemporaryFolder()
            defer { temporary.remove() }
            let recorder = try #require(ScrollFrameRecorder(environment: environment(temporary)))

            recorder.record(TestImages.redBlue(width: 8, height: 6))
            recorder.record(TestImages.redBlue(width: 10, height: 7))
            recorder.flush()

            #expect(
                recorder.folder.deletingLastPathComponent().standardizedFileURL
                    == temporary.url.standardizedFileURL)
            let names = try FileManager.default.contentsOfDirectory(atPath: recorder.folder.path)
                .sorted()
            #expect(names == ["frame-0000.png", "frame-0001.png"])
            let first = try #require(
                NSBitmapImageRep(
                    data: Data(contentsOf: recorder.folder.appendingPathComponent(names[0]))))
            let second = try #require(
                NSBitmapImageRep(
                    data: Data(contentsOf: recorder.folder.appendingPathComponent(names[1]))))
            #expect(first.pixelsWide == 8 && first.pixelsHigh == 6)
            #expect(second.pixelsWide == 10 && second.pixelsHigh == 7)
        }

        @Test("two captures never share a folder, even a moment apart")
        func separateFolders() throws {
            let temporary = try TemporaryFolder()
            defer { temporary.remove() }
            let one = try #require(
                ScrollFrameRecorder(
                    environment: environment(temporary),
                    now: Date(timeIntervalSince1970: 1_800_000_000.100)))
            let two = try #require(
                ScrollFrameRecorder(
                    environment: environment(temporary),
                    now: Date(timeIntervalSince1970: 1_800_000_000.600)))

            #expect(one.folder != two.folder)
        }

        @Test("a folder that cannot be made means no recording, not a failed capture")
        func unusableFolder() throws {
            let temporary = try TemporaryFolder()
            defer { temporary.remove() }
            // A file where the folder would have to be made.
            let file = temporary.url.appendingPathComponent("file")
            try Data().write(to: file)

            #expect(
                ScrollFrameRecorder(environment: [ScrollFrameRecorder.variable: file.path]) == nil)
        }
    }
#endif
