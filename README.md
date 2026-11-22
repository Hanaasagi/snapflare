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

Press **⌃⌥D** (or the shortcut you chose in Settings) to capture the display under the mouse. The screenshot goes to the clipboard, the display flashes white once, and a thumbnail slides in at the bottom right of that display. A PNG file is saved the way the macOS screenshot tool does it: into the folder chosen in System Settings (the Desktop unless you changed it), or into the folder you chose in SnapFlare's Settings, named like `Screenshot 2026-11-20 at 10.21.55.png`, or `截屏2026-11-20 10.21.55.png` on a Chinese system.

The thumbnail goes away after four seconds, and waits while the mouse is on it. Drag it into a Finder window, a note or a chat to drop a copy of the screenshot there; the file is only written when the place you drop it asks for it. The close button in its corner dismisses it at once.

Click the menu bar icon to see the last five screenshots, the newest one large and the older ones in a strip below it. Point at one to copy it again or delete it, or drag it out as you can with the thumbnail. Delete removes the entry and moves the PNG file that SnapFlare saved for it to the Trash; Clear does the same for all of them. SnapFlare keeps the pictures of these entries in its own folder under `~/Library/Application Support/io.github.hanaasagi.snapflare/Recents`, so they are still there after a restart. It never deletes anything from your screenshot folder by itself.

Click **Settings…** next to Quit in the menu (or press ⌘,) to open the Settings window. **General** shows the folder screenshots are saved in and lets you choose another one, or go back to the system's. **Shortcuts** records a new shortcut for the full-screen capture: click the field and press the combination, which needs ⌘, ⌃ or ⌥; Esc cancels, and Delete removes the shortcut. **Permission** shows the Screen Recording status and the buttons that fix it, and **About** the version.

SnapFlare needs the Screen Recording permission and asks for it on the first capture. While the permission is missing, the menu also shows its status and the buttons that fix it. The first time it saves into a protected folder such as the Desktop, or you drag a screenshot into one, macOS also asks whether SnapFlare may access that folder.

To see how long each capture and each save takes, stream the app's log. The `--level info` flag is required; the default level hides these lines. Use the full path `/usr/bin/log`, because `log` is a built-in command in zsh:

```bash
/usr/bin/log stream --level info --predicate 'subsystem == "io.github.hanaasagi.snapflare"'
```

## SwiftUI previews

Open `Package.swift` in Xcode and select the **SnapFlareKit** scheme before opening the Canvas. The `SnapFlare` and `SnapFlare-Package` schemes include the executable, and Xcode cannot preview code in an executable target (`DebugDylibNotEnabled`). That is why the app code lives in a library and the executable only starts it; keep views out of `Sources/SnapFlareLauncher/`.

## License

MIT — see [LICENSE](LICENSE).