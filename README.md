<p align="center">
  <img src="Resources/README/icon.png" width="120" alt="">
</p>

<h1 align="center">SnapFlare</h1>

<p align="center">
  SnapFlare is a native macOS app for capturing scrolling pages, annotating screenshots in place, and pinning images above other windows.
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="https://github.com/Hanaasagi/snapflare/releases">Download for Apple silicon</a> · <a href="#build-from-source">Build from source</a>
</p>

![Quick Edit with the arrow tool selected](Resources/README/quick-edit.png)

## Take a screenshot

Click the SnapFlare icon in the menu bar or use a keyboard shortcut. By default, SnapFlare copies each screenshot to the clipboard and saves it as a PNG. Click the thumbnail to open the editor, or drag it into another app.

| Capture mode | How to use it |
| --- | --- |
| Region | Press **⌃⌥A** and drag to select an area. |
| Window | Press **⌃⌥A**, move the pointer over a window, and click when its outline appears. |
| Full screen | Press **⌃⌥D** to capture the entire display under the pointer. |
| Scrolling | Press **⌃⌥A**, then **Space**. Select the part of the page that scrolls, then scroll through it. SnapFlare stitches the screenshots into one tall image. |

Use the magnifier to line up edges as you select an area. Press **C** to copy the color under the pointer, **F** to switch color formats, or **R** to cycle through aspect ratios.

You can change the default shortcuts in **Settings → Shortcuts**.

## Quick Edit

To annotate a screenshot before saving it, turn on **Quick edit after capture** in **Settings → General**. When you capture a region, a window, or an entire display, you can adjust the selection, draw arrows, or obscure sensitive information right on the screen. Click **✓** to copy and save the screenshot.

If you only need a temporary reference, click **Pin to Screen**. The annotated screenshot stays in place. SnapFlare leaves your clipboard unchanged and skips saving the image to disk or adding it to your history.

## Screenshot editor

Click a thumbnail to open the editor in a separate window. You can also select an image in **Recent screenshots** and press **E**. Zoom in to make precise edits, crop the image, then copy the edited screenshot or save it as a new PNG. Click **Crop** again in the same window to adjust the previous selection on the full image. Your annotations stay in place. The original stays in **Recent screenshots**.

![Numbered arrows in the editor point to the shortcut settings for window and scrolling captures](Resources/README/editor-en.png)

The following tools are available in both Quick Edit and the screenshot editor.

| Tool | How to use it |
| --- | --- |
| Select | Move or resize an annotation. |
| Arrow, Line, Rectangle, Ellipse | Point out details or outline an area. Drag the middle handle of an arrow to bend it. |
| Pen, Text | Draw freehand or add a note. |
| Step Counter | Click to place a number or drag to draw a numbered arrow. Each new step gets the next number. |
| Spotlight | Draw boxes around one or more areas to dim everything else. |
| Mosaic | Brush over details to pixelate or blur them. |
| Smart Mosaic | Use on-device text recognition to mask phone numbers, email addresses, and other sensitive information. Check for anything it missed before sharing. |
| QR codes | Read a QR code in a screenshot, copy its contents, or open a link. |
| Watermark | Repeat text across the image and adjust its color, opacity, and spacing. |

## Pin to Screen

Click **Pin to Screen** in Quick Edit or on a thumbnail, or select an image in **Recent screenshots** and press **P**. The screenshot floats above other windows and stays visible when you switch desktops.

<img src="Resources/README/pin.png" width="616" alt="Pinned chart with the Drag out button at the bottom">

- Drag the screenshot to move it. Pinch or drag a corner to resize it.
- Hold **Option** and drag the screenshot into another app to share a copy. The pinned image stays in place.
- Right-click the image and choose **Actual Size** or **Unpin**. Quitting SnapFlare closes all pinned images.

## Recent screenshots

Press **⌃⌥R** to open **Recent screenshots**. Use the left and right arrow keys to browse. Press **Space** to preview, **Return** to copy, **E** to edit, or **P** to pin.

By default, SnapFlare keeps local copies for up to seven days, with a 1 GB storage limit. In **Settings → Save & History**, you can choose where to save screenshots and how long to keep these copies.

Automatic cleanup removes only the local copies. **Manually deleting a screenshot or clearing your history also moves the corresponding PNG files to the Trash.**

## Build from source

You’ll need macOS 14 or later, a full installation of Xcode, and Swift 6.0 or later.

```sh
git clone https://github.com/Hanaasagi/snapflare.git
cd snapflare
scripts/setup-signing.sh
make app
open .build/app/SnapFlare.app
```

Run the [signing script](scripts/setup-signing.sh) only once, before your first build. It imports a local signing certificate and private key into your login keychain. Reusing the same signing identity helps macOS remember your Screen Recording permission across builds.

On first launch, follow the prompts to allow **Screen Recording** in System Settings. To open Settings while SnapFlare is running, open the app again. This works even if you’ve hidden the menu bar icon.

To install SnapFlare in `/Applications`, quit the app and run `make install`. This replaces any existing copy in that folder.

## License

SnapFlare is licensed under the [GNU General Public License version 3](LICENSE) (`GPL-3.0-only`).

Copyright © 2026 Hanaasagi.
