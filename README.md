# SnapFlare

Menu bar screenshot utility for macOS 14+, built with SwiftUI and Swift Package Manager.

## Requirements

- macOS 14.0+
- Swift 6.0+ (Xcode 16+)

## Project layout

```
Package.swift
Sources/SnapFlare/     # App target (App, Views, Models, Services, Utils, Resources)
Tests/SnapFlareTests/  # Unit tests
Resources/             # Packaging / design assets
scripts/               # Build and signing helpers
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

## License

MIT — see [LICENSE](LICENSE).