# Resources

Top-level assets for packaging (app icon sources, DMG backgrounds, etc.).

- `Info.plist` is the one `scripts/build.sh` puts in the app bundle.
- `AppIcon/` is the app icon. `logo.png` is the drawing, on a transparent ground; `AppIcon.icns`
  is what the app bundle holds, which `scripts/make-icon.sh` makes from it (the drawing on a
  rounded white plate, cut down to the sizes an icon has). The `.icns` is committed, so building
  the app does not need the script: run it when the drawing changes, and commit the new file.
  `CFBundleIconFile` in `Info.plist` names it.
- The app also draws the logo itself, on its own windows (the notice that says it is running).
  Dark lines on a transparent ground disappear on a dark window, so the asset catalog holds two
  pictures of the drawing, `Sources/SnapFlare/Resources/Icons.xcassets/brand.logo.imageset`: the
  drawing cut down to 256 pixels, and the same lines in a light color for the dark appearance.
  `scripts/make-logo-assets.py` makes both from `logo.png`: `uv run scripts/make-logo-assets.py`,
  which builds a temporary environment with Pillow for the run and throws it away. The pictures
  are committed, so building the app does not need it: run it when the drawing changes, and
  commit the new files.
- `DMG/background@2x.png` is the picture behind the icons in the installer disk image that
  `make dmg` makes (F-016): 1280 by 800 pixels, which Finder draws at 640 by 400 points. It has an
  arrow between the two icons and no words, and nothing else: not where Finder draws the icons (the
  app and the Applications folder), and not in the corners. `scripts/make-dmg-background.py`
  draws it: `uv run scripts/make-dmg-background.py`, which builds a temporary environment with
  Pillow for the run and throws it away. The picture is committed, so making the image does not
  need it: run it when the drawing changes, and commit the new file. `DMGBackgroundTests` reads
  the numbers of it back.
- The image file, in Finder, wears the app icon (`AppIcon/AppIcon.icns`, the drawing on its white
  plate) and not the generic icon of disk images. `make dmg` gives it that icon with
  `scripts/set-file-icon.swift`, which it compiles for the run, and looks for the icon in the kept
  file. The icon is kept by the file, as Finder keeps a pasted one; a download or an upload of the
  image does not carry it.

Runtime localizations and target-owned assets live under `Sources/SnapFlare/` when added.
