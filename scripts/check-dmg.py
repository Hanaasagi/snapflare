#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["dmgbuild==2.0.0"]
# ///
"""Reads the installer disk image of SnapFlare back and checks it against what F-016 says it is:

    uv run scripts/check-dmg.py <mount point> [--background <picture>]

scripts/make-dmg.sh runs it on the image it has just made, mounted read-only and hidden from
Finder, and keeps the image only when this passes. The numbers here are the ones of the spec, not
read from scripts/dmg-settings.py: a check that took its numbers from the settings could not tell
that the settings changed.

It prints one line for each thing it checked, and exits with 1 when something is wrong.
`dmgbuild` is in the header only because it brings `ds_store`, which reads the .DS_Store file that
tells Finder how to draw the window. Nothing is installed: `uv run` makes a temporary environment.
"""

from __future__ import annotations

import argparse
import hashlib
import plistlib
import subprocess
import sys
from pathlib import Path

from ds_store import DSStore

VOLUME_NAME = "SnapFlare"
APP = "SnapFlare.app"
# Everything the image holds, and nothing more. The first three are hidden.
EXPECTED_FILES = {".DS_Store", ".VolumeIcon.icns", ".background.png", "Applications", APP}

WINDOW_BOUNDS = "{{200, 200}, {640, 428}}"
ICON_SIZE = 128.0
TEXT_SIZE = 12.0
ICON_LOCATIONS = {APP: (170, 190), "Applications": (470, 190)}
# What the window does not show.
HIDDEN_PARTS = ["ShowSidebar", "ShowToolbar", "ShowPathbar", "ShowStatusBar", "ShowTabView"]
# No command of the check runs for longer than this, in seconds.
COMMAND_TIMEOUT = 60
# The bit of the Finder flags (kHasCustomIcon) that says the volume has an icon of its own.
HAS_CUSTOM_ICON = 0x0400


class Checks:
    def __init__(self) -> None:
        self.failures = 0

    def expect(self, condition: bool, what: str, detail: str = "") -> None:
        if condition:
            print(f"ok    {what}")
        else:
            self.failures += 1
            print(f"FAIL  {what}" + (f": {detail}" if detail else ""))


def read_store(path: Path) -> dict[tuple[str, str], object]:
    entries: dict[tuple[str, str], object] = {}
    with DSStore.open(str(path), "r") as store:
        for entry in store:
            code = entry.code.decode() if isinstance(entry.code, bytes) else entry.code
            entries[(entry.filename, code)] = entry.value
    return entries


def finder_flags(path: Path) -> int | None:
    """The Finder flags of a folder, from its com.apple.FinderInfo attribute (bytes 8 and 9)."""
    result = subprocess.run(
        ["/usr/bin/xattr", "-px", "com.apple.FinderInfo", str(path)],
        capture_output=True,
        text=True,
        timeout=COMMAND_TIMEOUT,
    )
    if result.returncode != 0:
        return None
    data = bytes.fromhex(result.stdout.replace("\n", "").replace(" ", ""))
    return int.from_bytes(data[8:10], "big") if len(data) >= 10 else None


def signature_problem(app: Path) -> str | None:
    """Why the signature of the app is not whole, or None when it is (the check `make app` does)."""
    result = subprocess.run(
        ["/usr/bin/codesign", "--verify", "--deep", "--strict", str(app)],
        capture_output=True,
        text=True,
        timeout=COMMAND_TIMEOUT,
    )
    return None if result.returncode == 0 else result.stderr.strip() or "codesign failed"


def volume_name(mount: Path) -> str | None:
    """The name of the volume mounted at `mount`, as diskutil says it in its property list."""
    result = subprocess.run(
        ["/usr/sbin/diskutil", "info", "-plist", str(mount)],
        capture_output=True,
        timeout=COMMAND_TIMEOUT,
    )
    if result.returncode != 0:
        return None
    return plistlib.loads(result.stdout).get("VolumeName")


def check(mount: Path, background: Path | None) -> int:
    checks = Checks()

    name = volume_name(mount)
    checks.expect(name == VOLUME_NAME, "the volume is named SnapFlare", f"found {name!r}")

    names = {item.name for item in mount.iterdir()}
    checks.expect(
        names == EXPECTED_FILES,
        "the image holds the app, the link, and the hidden files, and nothing else",
        f"found {sorted(names)}",
    )

    link = mount / "Applications"
    checks.expect(
        link.is_symlink() and str(link.readlink()) == "/Applications",
        "Applications is a link to /Applications",
    )
    problem = signature_problem(mount / APP)
    checks.expect(problem is None, "the app in the image has a whole signature", f"{problem}")

    icon = mount / ".VolumeIcon.icns"
    flags = finder_flags(mount)
    checks.expect(
        icon.is_file() and icon.stat().st_size > 0 and flags is not None and flags & HAS_CUSTOM_ICON != 0,
        "the volume has an icon of its own",
        f"icon file: {icon.is_file()}, Finder flags: {flags}",
    )

    picture = mount / ".background.png"
    if background is not None:
        same = picture.is_file() and (
            hashlib.sha256(picture.read_bytes()).digest() == hashlib.sha256(background.read_bytes()).digest()
        )
        checks.expect(same, "the picture behind the icons is the committed one")

    try:
        entries = read_store(mount / ".DS_Store")
    except Exception as error:  # a damaged or missing file says why it could not be read
        checks.expect(False, "the .DS_Store can be read", repr(error))
        return 1

    window = entries.get((".", "bwsp"))
    window = window if isinstance(window, dict) else {}
    checks.expect(
        window.get("WindowBounds") == WINDOW_BOUNDS,
        "the window is 640 x 428 points at (200, 200)",
        f"found {window.get('WindowBounds')!r}",
    )
    for part in HIDDEN_PARTS:
        checks.expect(window.get(part) is False, f"the window has no {part[4:].lower()}", f"{part} = {window.get(part)!r}")

    view = entries.get((".", "icvp"))
    view = view if isinstance(view, dict) else {}
    checks.expect(view.get("iconSize") == ICON_SIZE, "the icons are 128 points", f"found {view.get('iconSize')!r}")
    checks.expect(view.get("textSize") == TEXT_SIZE, "the names are 12 points", f"found {view.get('textSize')!r}")
    checks.expect(view.get("labelOnBottom") is True, "the names are under the icons")
    checks.expect(view.get("arrangeBy") == "none", "the icons are not arranged", f"found {view.get('arrangeBy')!r}")
    checks.expect(view.get("backgroundType") == 2, "the background is a picture", f"found {view.get('backgroundType')!r}")
    alias = view.get("backgroundImageAlias")
    checks.expect(
        isinstance(alias, (bytes, bytearray)) and b".background.png" in alias,
        "the background is the picture in the image",
    )
    checks.expect(
        not any(code == "pBBk" for (_, code) in entries),
        "there is no bookmark of the picture (macOS 26.2 does not show a picture that has one)",
    )

    for name, place in ICON_LOCATIONS.items():
        found = entries.get((name, "Iloc"))
        found = tuple(found[:2]) if isinstance(found, (tuple, list)) else found
        checks.expect(found == place, f"{name} is at {place}", f"found {found!r}")

    print("the image is as it should be" if checks.failures == 0 else f"{checks.failures} things are wrong")
    return 0 if checks.failures == 0 else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("mount", type=Path, help="where the image is mounted")
    parser.add_argument("--background", type=Path, help="the picture the image should hold")
    arguments = parser.parse_args()
    if not arguments.mount.is_dir():
        print(f"error: {arguments.mount} is not a folder", file=sys.stderr)
        return 2
    return check(arguments.mount, arguments.background)


if __name__ == "__main__":
    sys.exit(main())
