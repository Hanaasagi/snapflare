# SnapFlare

Menu bar screenshot utility for macOS 14+, built with SwiftUI and Swift Package Manager.

## Requirements

- macOS 14.0+
- Swift 6.0+ (Xcode 16+)

## Project layout

```
Package.swift
Sources/SnapFlare/     # App target (App, Views, Models, Services, Utils)
Tests/SnapFlareTests/  # Unit tests
Resources/             # Packaging / design assets
```

## Build & run

```bash
swift build
swift run SnapFlare
```

Packaging into a signed `.app` bundle can be added later via a build script (see SPM macOS app packaging guides).

## License

MIT — see [LICENSE](LICENSE).