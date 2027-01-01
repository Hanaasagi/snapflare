import Testing

/// Run suites that pump AppKit's run loop or wait for main-actor callbacks one at a time.
/// Swift Testing's .serialized only orders tests *within* a suite. Holding the turn for a
/// whole suite lets its tests run concurrently without another suite blocking their callbacks.
struct MainActorWorkload: SuiteTrait {}

// Swift Testing added suite scopes in Swift 6.1.
#if compiler(>=6.1)
    extension MainActorWorkload: TestScoping {
        private static let queue = Queue()

        func provideScope(
            for test: Test, testCase: Test.Case?,
            performing function: @Sendable () async throws -> Void
        ) async throws {
            try await Self.queue.run(function)
        }

        private actor Queue {
            private var busy = false
            private var waiting: [CheckedContinuation<Void, Never>] = []

            func run(_ work: @Sendable () async throws -> Void) async throws {
                if busy {
                    await withCheckedContinuation { waiting.append($0) }
                }
                busy = true
                defer {
                    if waiting.isEmpty {
                        busy = false
                    } else {
                        waiting.removeFirst().resume()
                    }
                }
                try await work()
            }
        }
    }
#endif
