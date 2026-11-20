# SnapFlare

Menu bar screenshot utility for macOS 14+, built with SwiftUI and Swift Package Manager.

## Requirements

- macOS 14.0+
- Swift 6.0+ (Xcode 16+)

## Project layout

```
Package.swift
Sources/SnapFlare/          # Library target with all app code (App, Core, Views, Models, Services, Utils, Resources)
Sources/SnapFlareLauncher/  # Executable target that only starts the app (main.swift)
Tests/SnapFlareTests/       # Unit tests
Resources/                  # Packaging / design assets
scripts/                    # Build and signing helpers
```

## Build & run

```bash
swift build
swift run SnapFlare
```

`swift run` is fine for quick checks, but macOS grants the Screen Recording permission per app, and a bare executable is usually attributed to the terminal that launched it. To test the real app, build a signed bundle:

```bash
scripts/setup-signing.sh   # once: creates a local self-signed code-signing identity
make app                   # builds and signs .build/app/SnapFlare.app
open .build/app/SnapFlare.app
```

Always sign with the same identity. An ad-hoc signature (`SNAPFLARE_SIGN_IDENTITY=- make app`) changes with every build, so macOS asks for the permission again after each rebuild.

## Usage

Press **⌃⌥D** to capture the display under the mouse. The screenshot goes to the clipboard and the display flashes white once. SnapFlare needs the Screen Recording permission and asks for it on the first capture.

To see how long each capture takes, stream the app's log. The `--level info` flag is required; the default level hides these lines:

```bash
log stream --level info --predicate 'subsystem == "io.github.hanaasagi.snapflare"'
```

## SwiftUI previews

Open `Package.swift` in Xcode and select the **SnapFlareKit** scheme before opening the Canvas. The `SnapFlare` and `SnapFlare-Package` schemes include the executable, and Xcode cannot preview code in an executable target (`DebugDylibNotEnabled`). That is why the app code lives in a library and the executable only starts it; keep views out of `Sources/SnapFlareLauncher/`.

## License

MIT — see [LICENSE](LICENSE).