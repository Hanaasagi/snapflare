# Resources

Top-level assets for packaging (app icon sources, DMG backgrounds, etc.).

- `Info.plist` is the one `scripts/build.sh` puts in the app bundle.
- `AppIcon/` is the app icon. `logo.png` is the drawing, on a transparent ground; `AppIcon.icns`
  is what the app bundle holds, which `scripts/make-icon.sh` makes from it (the drawing on a
  rounded white plate, cut down to the sizes an icon has). The `.icns` is committed, so building
  the app does not need the script: run it when the drawing changes, and commit the new file.
  `CFBundleIconFile` in `Info.plist` names it.

Runtime localizations and target-owned assets live under `Sources/SnapFlare/` when added.
