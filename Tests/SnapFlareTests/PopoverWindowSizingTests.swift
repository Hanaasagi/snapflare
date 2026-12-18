import Foundation
import Testing

/// Guards the menu bar scene of the app: that there is none while the popover is parked (M11.1,
/// F-015), and, for the day it is brought back, how its window is sized.
///
/// `MenuBarExtra` in window style only ever grows its window by default: the window keeps the
/// tallest height the content has had, and a shorter content floats in the middle of it, away
/// from the menu bar (found in the M1.3 acceptance: clearing the recent screenshots, then
/// capturing again). `.windowResizability(.contentSize)` on the scene makes the window follow
/// the content in both directions.
///
/// A window cannot be created in a unit test, so this reads the source of the app scene. It
/// proves how the scene is declared; that the app has no icon in the menu bar, and that a
/// window shrinks and stays under it when there is one, is checked on the real app (L4, F-015
/// and F-007).
struct PopoverWindowSizingTests {
    private func packageRoot(file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()  // SnapFlareTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // package root
    }

    @Test("The app declares no menu bar scene while the popover is parked")
    func appSceneHasNoMenuBarExtra() throws {
        let file = packageRoot().appendingPathComponent("Sources/SnapFlare/App/SnapFlareApp.swift")
        let source = try String(contentsOf: file, encoding: .utf8)

        #expect(
            MenuBarSceneScan.declares(.settings, in: source),
            "No Settings scene found: this reads the wrong file, and would pass without checking anything"
        )
        #expect(
            MenuBarSceneScan.declaration(in: source) == nil,
            "The app has no icon in the menu bar (M11.1, F-015). To bring the popover back, take the MenuBarExtra scene out of its comment, and turn this test into one that checks .windowResizability(.contentSize) on it"
        )
    }

    @Test("A source with a MenuBarExtra scene is one that has it, and one with a comment is not")
    func findsASceneOnlyWhereItIsDeclared() {
        let declared = """
            var body: some Scene {
                MenuBarExtra {
                    ContentView()
                } label: {
                    Text("x")
                }
            }
            """
        let parked = """
            var body: some Scene {
                // MenuBarExtra {
                //     ContentView()
                // } label: {
                //     Text("x")
                // }
                Settings {
                    SettingsView()
                }
            }
            """
        #expect(MenuBarSceneScan.declaration(in: declared) != nil)
        #expect(MenuBarSceneScan.declaration(in: parked) == nil)
        #expect(MenuBarSceneScan.declares(.settings, in: parked))
        #expect(!MenuBarSceneScan.declares(.settings, in: declared))
    }

    @Test("The sizing the popover had is still known: the declaration of its scene is scanned")
    func scansTheSceneThatWasParked() throws {
        let source = """
            var body: some Scene {
                MenuBarExtra {
                    ContentView()
                } label: {
                    Text("x")
                }
                .menuBarExtraStyle(.window)
                .windowResizability(.contentSize)

                Settings {
                    SettingsView()
                }
            }
            """
        let declaration = try #require(MenuBarSceneScan.declaration(in: source))

        #expect(declaration.contains(".windowResizability(.contentSize)"))
        #expect(!declaration.contains("Settings"))
    }

    // MARK: - The scanner itself

    @Test("A modifier on the MenuBarExtra scene is found")
    func findsTheModifier() {
        let source = """
            var body: some Scene {
                MenuBarExtra {
                    ContentView()
                } label: {
                    Text("x")
                }
                .menuBarExtraStyle(.window)
                .windowResizability(.contentSize)

                Settings {
                    SettingsView()
                }
            }
            """
        #expect(MenuBarSceneScan.followsTheContentSize(source))
    }

    @Test("Without the modifier the scene does not follow the content size")
    func reportsAMissingModifier() {
        let source = """
            var body: some Scene {
                MenuBarExtra {
                    ContentView()
                } label: {
                    Text("x")
                }
                .menuBarExtraStyle(.window)
            }
            """
        #expect(!MenuBarSceneScan.followsTheContentSize(source))
    }

    @Test("A modifier on another scene does not count")
    func ignoresAnotherScene() {
        let source = """
            var body: some Scene {
                MenuBarExtra {
                    ContentView()
                } label: {
                    Text("x")
                }
                .menuBarExtraStyle(.window)

                Settings {
                    SettingsView()
                }
                .windowResizability(.contentSize)
            }
            """
        #expect(!MenuBarSceneScan.followsTheContentSize(source))
    }

    @Test("A modifier that is commented out does not count")
    func ignoresAComment() {
        let source = """
            var body: some Scene {
                MenuBarExtra {
                    ContentView()
                } label: {
                    Text("x")
                }
                .menuBarExtraStyle(.window)
                // .windowResizability(.contentSize)
            }
            """
        #expect(!MenuBarSceneScan.followsTheContentSize(source))
    }

    @Test("Another resizability does not count: the window still would not get shorter")
    func ignoresAnotherResizability() {
        for resizability in [".contentMinSize", ".automatic"] {
            let source = """
                var body: some Scene {
                    MenuBarExtra {
                        ContentView()
                    } label: {
                        Text("x")
                    }
                    .menuBarExtraStyle(.window)
                    .windowResizability(\(resizability))
                }
                """
            #expect(!MenuBarSceneScan.followsTheContentSize(source), "\(resizability)")
        }
    }

    @Test("The text of the modifier inside a string does not count")
    func ignoresAString() {
        let source = """
            var body: some Scene {
                MenuBarExtra {
                    Text(".windowResizability(.contentSize)")
                } label: {
                    Text("x")
                }
                .menuBarExtraStyle(.window)
            }
            """
        #expect(!MenuBarSceneScan.followsTheContentSize(source))
    }

    @Test("A source without a MenuBarExtra scene has no declaration to check")
    func reportsAMissingScene() {
        let source = """
            var body: some Scene {
                Settings {
                    SettingsView()
                }
                .windowResizability(.contentSize)
            }
            """
        #expect(MenuBarSceneScan.declaration(in: source) == nil)
        #expect(!MenuBarSceneScan.followsTheContentSize(source))
    }
}

/// Reads the declaration of the `MenuBarExtra` scene out of the source of the app scene.
private enum MenuBarSceneScan {
    /// The lines of the `MenuBarExtra` scene without comments: from the line that starts it to
    /// the line before the next statement at the same indentation (the next scene). The closing
    /// brace and the modifiers that follow it are at that indentation too, and belong to it.
    static func declaration(in source: String) -> String? {
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard
            let start = lines.firstIndex(where: {
                $0.trimmingCharacters(in: .whitespaces).hasPrefix("MenuBarExtra")
            })
        else { return nil }

        let indentation = indentation(of: lines[start])
        var scene: [String] = []
        for line in lines[start...] {
            let text = line.trimmingCharacters(in: .whitespaces)
            let startsAnotherStatement =
                !scene.isEmpty && !text.isEmpty && indentation == Self.indentation(of: line)
                && !text.hasPrefix("}") && !text.hasPrefix(".") && !text.hasPrefix("//")
            if startsAnotherStatement { break }
            if !text.hasPrefix("//") { scene.append(text) }
        }
        return scene.joined(separator: "\n")
    }

    enum Scene: String {
        case settings = "Settings"
    }

    /// Whether `scene` is declared, on a line of its own that is not a comment.
    static func declares(_ scene: Scene, in source: String) -> Bool {
        source.split(separator: "\n").contains {
            $0.trimmingCharacters(in: .whitespaces).hasPrefix("\(scene.rawValue) {")
        }
    }

    /// A modifier starts a line of its own, so the same text inside a string does not count.
    static func followsTheContentSize(_ source: String) -> Bool {
        declaration(in: source)?
            .split(separator: "\n")
            .contains { $0.hasPrefix(".windowResizability(.contentSize)") } ?? false
    }

    private static func indentation(of line: String) -> Int {
        line.prefix(while: { $0 == " " }).count
    }
}
