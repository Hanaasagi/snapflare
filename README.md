# SnapFlare

Menu bar screenshot utility for macOS 14+, built with SwiftUI and Swift Package Manager.

## Requirements

- macOS 14.0+
- Swift 6.0+ (Xcode 16+)

## Project layout

```
Package.swift
Sources/SnapFlare/          # Library target with all app code (App, Core, Editor, Intelligence, Tools, Views, Models, Services, Utils, Resources)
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

On macOS 26 and later, a build by SwiftPM records the minimum macOS version where Xcode would record the SDK version, and macOS draws such an app in the compatibility look it keeps for older apps: smaller window buttons, a shorter title bar. `SNAPFLARE_LINK_SDK=1 make app` records the SDK the app was built with, so its windows look like those of an app built in Xcode.

## Usage

SnapFlare has four captures. Two have a shortcut from the start, which you can change in Settings; the region capture also reaches the other two, and they can have a shortcut of their own too:

- **⌃⌥A** captures a region. The screen freezes and dims; drag out a rectangle and let go. Rest the mouse on a window for a moment and that window lights up, with the rest of the screen as dim as it was: click it, without dragging, to capture that window alone, with transparent corners and no shadow; press and drag from it, as from anywhere else, to capture a region. Esc or a right click gives up. Before you press the mouse button, Space switches to a scrolling capture, which has no window to click, and Space again switches back; Space does nothing while the button is down.
- **⌃⌥D** captures the display under the mouse at once.
- **Window capture** is the click on a window of the region capture, and has no shortcut until you record one in Settings. A shortcut of its own starts a capture that highlights the window under the mouse at once, without waiting for the mouse to rest; click it to capture that window alone. Esc or a right click gives up.
- **Scrolling capture** captures a page that scrolls, as one tall picture. Press ⌃⌥A and then Space: a hint at the top of the screen says that the rectangle you drag out is for scrolling. Drag out the part of the page that scrolls and let go: a thin frame appears round the area, with a small bar next to it. Scroll the page yourself, with the trackpad, the wheel or the keyboard; the bar says how much has been captured, and what to do when the pictures stop fitting together. **Done** finishes, **Reselect** chooses the area again, and **Cancel** or Esc gives up without keeping anything. The picture is at most 30,000 pixels high, and less than that when the area is very wide. A shortcut of its own, which you can record in Settings, starts the capture already in this mode; there is none until you record one.

The screenshot goes to the clipboard (the display flashes white once after a full-screen capture), and a thumbnail slides in at the bottom right of the display the mouse is on. A PNG file is saved the way the macOS screenshot tool does it: into the folder chosen in System Settings (the Desktop unless you changed it), or into the folder you chose in SnapFlare's Settings, named like `Screenshot 2026-11-20 at 10.21.55.png`, or `截屏2026-11-20 10.21.55.png` on a Chinese system.

The thumbnail goes away after four seconds, and waits while the mouse is on it. Click it to edit the screenshot (see below). Drag it into a Finder window, a note or a chat to drop a copy of the screenshot there; the file is only written when the place you drop it asks for it. The close button in its corner dismisses it at once, and the pin button next to it turns it into a pin (see below).

A pin keeps the screenshot on the screen: a small window that floats above the other windows on every desktop until you unpin it or quit SnapFlare. A new pin slides to the top-right corner of the screen, and the pins you add after it line up below and beside it instead of covering each other. Point at a pin and a border appears around it. Drag the picture to move it. Drag a corner, pinch, or scroll with ⌘ held to resize it and keep its shape; drag an edge to stretch the picture in one direction only (the edge or corner under the pointer lights up). The size shows as a percentage, or two when the picture is stretched, and it clicks into place at 100% and back at the original shape. Drag from the handle at the bottom (or hold ⌥ and drag the picture) to drop a copy of the screenshot into another app; the copy is always the original screenshot, however the pin is stretched, and the pin stays where it is. Right-click a pin for Copy, Actual Size and Unpin, or use the unpin button in its corner. Pins step aside while you choose a region or a window to capture, they are not part of any screenshot, and they are not saved: nothing is written when you pin a screenshot, and they are gone when SnapFlare quits.

Click the menu bar icon to see the last five screenshots, the newest one large and the older ones in a strip below it. Click one to edit it. Point at one to copy it again or delete it, or drag it out as you can with the thumbnail. Delete removes the entry and moves the PNG file that SnapFlare saved for it to the Trash; Clear does the same for every entry SnapFlare has kept, not only for the five you see. SnapFlare keeps the pictures of these entries in its own folder under `~/Library/Application Support/io.github.hanaasagi.snapflare/Recents`, so they are still there after a restart. It deletes them by itself a number of days after the screenshot was taken (a week unless you change it in Settings), and the oldest ones sooner when together they take more than 1 GB. It never deletes anything from your screenshot folder by itself.

The editor opens the original of a screenshot in a window of its own, one new window for each click. Pick Select, Arrow, Line, Rectangle, Ellipse, Pen, Spotlight, Text, Mosaic or Crop in the top bar and drag to draw; hold ⇧ for arrows and lines at multiples of 45°, squares and circles. The pen draws a smooth line along the way the mouse goes, and its cursor, like the mosaic's, is a ring as wide as the line or the brush. The mosaic is a brush: whatever it goes over, annotations drawn before it included, turns into blocks or a blur, and the picture you copy or save has none of the original pixels there. The spotlight darkens the whole picture except the boxes you drag out with it (weak, medium or strong, set in the second bar); all spotlights share one darkness, so a second box lights a second place instead of darkening the rest twice. What was drawn before the first spotlight is darkened with the picture, and what is drawn after it is not. The text tool puts words where you click: type, press Return for a new line, and click somewhere else or press Esc to finish. The text stays and is selected; while you type, ⌘Z, ⌘X, ⌘C, ⌘V and ⌘A work on the words. A new arrow, line, rectangle, ellipse or spotlight stays selected and the tool stays on; a pen line or a mosaic is left unselected, so that scribbling does not leave an outline behind each stroke. With the Select tool, click an annotation to select it, drag it or its handles to move or resize it (a pen line, a mosaic or a text has no handles and can only be moved; click a text with the Text tool, or double-click it with the Select tool, to type in it again), and press Delete to remove it. A spotlight is picked up by its edge only: a click inside its box or in the darkened part goes through to what is under it. The crop tool keeps a part of the picture: drag out the part to keep, move it or change it by its handles, then click ✓ under it, or ✕ to give up. A crop cuts the picture and does not change it: the annotations stay where they were drawn, what is outside the crop is not shown, copied or saved, and ⌘Z takes the crop back. Crop again to keep less; to keep more, undo. The second bar sets the color, the line width and, for rectangles and ellipses, the fill; for a spotlight it sets how dark the rest of the picture is; for a mosaic it sets the effect (pixelate or blur), the strength and the width of the brush, and for a text the color, the size and a background, on which the words turn black or white so that they can be read. Each tool keeps what you last chose for it: a new window starts with the colors, widths, sizes and effects you left on each tool, and there is nothing to reset, you just choose again. **Decorate** is a panel and not a tool: point at the tab on the right edge of the window and the panel slides out over the picture, and goes back a moment after the pointer has left it; click the tab to keep the panel open beside the picture, and click it again to let it go. The switch in the panel's title turns the decoration on or off, whether the panel is out or not, and a new window starts with it off. With it on, the panel sets a background (none, which is transparent, one of six colors, one of eight gradients, or the wallpaper of this Mac), padding, round corners and a shadow that follows the outline of the picture. The canvas shows what you copy or save, a PNG that is larger by the padding; the panel shows its size in pixels and takes some of the padding back when the picture would pass 80 million pixels, and a background of none keeps its transparency. Turn the switch off to copy or save the plain picture. The wallpaper is taken when the panel slides out, at most once in a few seconds, with the Screen Recording permission SnapFlare already asks for, and is not saved anywhere; if it cannot be taken, the panel says so. The decoration is not an annotation: ⌘Z does not undo it and closing the window does not ask about it. The crop tool shows the picture as it is and has no panel. A new window remembers the background, padding, corners and shadow you left. **Smart Mosaic**, the wand next to undo and redo (point at it to see its name), looks for ID numbers, phone numbers, email addresses, bank card numbers, addresses, secrets such as tokens, keys and passwords, and names that stand next to a label such as “Contact” in the picture and covers each one with a region of strong pixelated mosaic. The looking is done on this Mac and takes a second or two, longer for a very tall picture: a veil sweeps over the picture meanwhile, and **Stop** in its capsule gives up. The button, Copy and Save are dimmed meanwhile. A region is an annotation like the others, and sits under all of them: select it to move it, resize it, give it another effect or delete it. A dashed line round a region means that Smart Mosaic put it there and you have not touched it; the dashed lines are not in the picture you copy or save, and closing the window does not ask about regions you have not touched. Click the button again to take those regions off, and once more to put the same ones back without looking again. Detection can miss things or cover what is not sensitive, so check the picture before you copy or save it, and cover what it missed with the Mosaic tool. ⌘Z and ⇧⌘Z undo and redo; ⌘+, ⌘−, ⌘0 (fit the window) and ⌘1 (100%) or a pinch zoom. **Copy** puts the annotated picture on the clipboard and closes the window, and so does ⌘C when no annotation is selected; with one selected, ⌘C copies that annotation and ⌘V pastes it, a step further down and to the right each time, and turns on the Select tool so that you can drag the copy into place. **Save** (⌘S) asks where to write a PNG and closes the window. Nothing is saved on its own: the annotations and the crop are gone when the window closes, and closing it asks first if there are any you have not copied or saved. The editor never changes the screenshots in the menu or the files SnapFlare saved.

Click **Settings…** next to Quit in the menu (or press ⌘,) to open the Settings window. **General** shows the folder screenshots are saved in and lets you choose another one, or go back to the system's, and sets how long SnapFlare keeps the recent screenshots (a week unless you change it): choose 1, 7, 30, 60 or 90 days from the pop-up menu (a number of days saved by an earlier version stays in the menu), and if keeping fewer days would delete some of them, SnapFlare asks first. **Shortcuts** records a new shortcut for each capture: click a field and press the combination, which needs ⌘, ⌃ or ⌥, or can be a single key from F1 to F20 (F1 to F12 need “Use F1, F2, etc. keys as standard function keys” turned on in System Settings); Esc cancels, and Delete removes the shortcut. A combination another capture already uses moves to the one you are recording, and the other one is left without a shortcut. The window capture and the scrolling capture have no shortcut until you record one. **Permission** shows the Screen Recording status and the buttons that fix it, and **About** the version.

SnapFlare needs the Screen Recording permission and asks for it on the first capture. While the permission is missing, the menu also shows its status and the buttons that fix it. The first time it saves into a protected folder such as the Desktop, or you drag a screenshot into one, macOS also asks whether SnapFlare may access that folder.

To see how long each capture and each save takes, stream the app's log. The `--level info` flag is required; the default level hides these lines. Use the full path `/usr/bin/log`, because `log` is a built-in command in zsh:

```bash
/usr/bin/log stream --level info --predicate 'subsystem == "io.github.hanaasagi.snapflare"'
```

A dev build can also keep the pictures that a scrolling capture takes, to tune the stitching on real pages: start the app with the environment variable `SNAPFLARE_SCROLL_FRAMES` set to a folder, and each capture saves its pictures, numbered in the order they were taken, into a folder of its own in it. Nothing is saved without the variable, and a release build does not have it.

## SwiftUI previews

Open `Package.swift` in Xcode and select the **SnapFlareKit** scheme before opening the Canvas. The `SnapFlare` and `SnapFlare-Package` schemes include the executable, and Xcode cannot preview code in an executable target (`DebugDylibNotEnabled`). That is why the app code lives in a library and the executable only starts it; keep views out of `Sources/SnapFlareLauncher/`.

## License

MIT — see [LICENSE](LICENSE).