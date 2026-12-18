#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10"]
# ///
"""Makes the two pictures of the logo that the app draws on its own windows (F-015):

    uv run scripts/make-logo-assets.py

The drawing, Resources/AppIcon/logo.png, is dark lines on a transparent ground. That reads on a
light window and disappears on a dark one, so the asset catalog holds two pictures of it, and the
system picks one by the appearance the window is drawn in:

    brand.logo.imageset/logo.png        the drawing as it is, cut down to SIZE pixels
    brand.logo.imageset/logo-dark.png   the same lines in a light color, for the dark appearance

Both come from the one drawing and have the same shape: the dark one takes the transparency of
the light one and gives every pixel the color LIGHT. Nothing is drawn or retouched by hand, so
when the drawing changes this is run again and the new files are committed.

`uv run` makes a temporary environment with Pillow for the run and throws it away; nothing is
installed, and building the app needs none of this, because the pictures are committed.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image

# The longest side of the pictures in the catalog, in pixels. The logo is shown at about 40 points,
# which is 80 pixels on a 2x display; 256 is three times that, room for a larger place later, and
# far from the 1254 pixels of the drawing, which nothing needs at run time.
SIZE = 256

# The color of the lines on the dark appearance: the light gray the system's own primary label is
# drawn in on a dark window.
LIGHT = (242, 242, 242)

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "Resources" / "AppIcon" / "logo.png"
CATALOG = ROOT / "Sources" / "SnapFlare" / "Resources" / "Icons.xcassets" / "brand.logo.imageset"

CONTENTS = {
    "images": [
        {"filename": "logo.png", "idiom": "universal"},
        {
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "filename": "logo-dark.png",
            "idiom": "universal",
        },
    ],
    "info": {"author": "xcode", "version": 1},
}


def light_picture(drawing: Image.Image) -> Image.Image:
    """The drawing cut down to SIZE pixels. The color of a pixel that is see-through is not
    meaningful, so the cutting down is done on premultiplied pixels: the transparent ground does
    not leak its color into the edge of a line."""
    scale = SIZE / max(drawing.size)
    size = (round(drawing.width * scale), round(drawing.height * scale))
    premultiplied = drawing.convert("RGBa")
    return premultiplied.resize(size, Image.Resampling.LANCZOS).convert("RGBA")


def dark_picture(light: Image.Image) -> Image.Image:
    """The same lines in LIGHT: the transparency of `light`, and one color for every pixel."""
    picture = Image.new("RGBA", light.size, LIGHT + (0,))
    picture.putalpha(light.getchannel("A"))
    return picture


def main() -> int:
    if not SOURCE.is_file():
        print(f"error: the drawing is not at {SOURCE}", file=sys.stderr)
        return 1
    light = light_picture(Image.open(SOURCE))
    dark = dark_picture(light)

    CATALOG.mkdir(parents=True, exist_ok=True)
    light.save(CATALOG / "logo.png", optimize=True)
    dark.save(CATALOG / "logo-dark.png", optimize=True)
    (CATALOG / "Contents.json").write_text(json.dumps(CONTENTS, indent=2) + "\n", encoding="utf-8")

    print(f"Wrote {CATALOG.relative_to(ROOT)} ({light.width} x {light.height})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
