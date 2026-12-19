#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10"]
# ///
"""Draws the background of the installer disk image (F-016):

    uv run scripts/make-dmg-background.py

The picture is Resources/DMG/background@2x.png: 1280 x 800 pixels, which Finder shows as 640 x 400
points because the file says it is a 2x picture (144 dots per inch). The window of the image is
640 x 428 points, the 28 points more being the title bar of macOS 14 and 15. It has no words: the
icons and their names are Finder's, and where they are is in the .DS_Store that scripts/dmg-settings.py
makes, so this picture is only what is behind them. A hand-drawn ink arrow runs from the place of the
app (x = 170 points) to the place of the Applications folder (x = 470 points), with a spark above its
head that nods at the name, and faint corner marks like those of a viewfinder.

The ground is light on purpose. With a picture behind them, Finder draws the names of the icons in
black, and it cannot be told otherwise, so a dark ground would lose them.

Nothing is drawn by hand: the picture is made by this script, from numbers, so that it can be made
again and gives the same picture. `uv run` makes a temporary environment with Pillow for the run
and throws it away; nothing is installed, and building the app or the image needs none of this,
because the picture is committed. When this changes, run it again and commit the new picture.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

# The picture, in points. Finder shows 1280 x 800 pixels as 640 x 400 points.
WIDTH_PT = 640
HEIGHT_PT = 400
SCALE = 2  # pixels to a point in the picture that is kept
SUPERSAMPLE = 4  # the drawing is made this many times as large and cut down, which smooths it
DPI = 144.018  # a 2x picture: Finder reads 5670 pixels to the meter as "shown at half the size"

PAPER_TOP = (255, 255, 255)
PAPER_BOTTOM = (240, 242, 245)  # #F0F2F5
INK = (43, 43, 45)  # #2B2B2D, the color of the lines of the logo
MARK = (201, 204, 211)  # #C9CCD3

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "Resources" / "DMG" / "background@2x.png"

# The arrow: a curve that rises a little in the middle, from the app's side to the Applications side.
# Each end is 34 points from the visible edge of an icon of 128 points (icons are at x = 170 and 470).
ARROW_START = (255.0, 202.0)
ARROW_BEND = (329.5, 149.0)
ARROW_TIP = (374.0, 190.0)
ARROW_WIDTH = 7.0  # at its thickest, in points
HEAD_LENGTH = 26.0
HEAD_SPREAD_DEGREES = 32.0
HEAD_WIDTH = 4.4

# The sparks above the head, as (center x, center y, reach) in points.
SPARKS = [(338.0, 146.0, 10.5), (359.0, 156.0, 5.5)]

CORNER_INSET = 19.0
CORNER_LENGTH = 19.0
CORNER_WIDTH = 1.0


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def paper() -> Image.Image:
    """The ground: white at the top, a little blue-gray at the bottom, in the pixels that are kept."""
    width, height = WIDTH_PT * SCALE, HEIGHT_PT * SCALE
    picture = Image.new("RGB", (width, height))
    pixels = picture.load()
    for y in range(height):
        t = y / (height - 1)
        color = tuple(round(lerp(top, bottom, t)) for top, bottom in zip(PAPER_TOP, PAPER_BOTTOM))
        for x in range(width):
            pixels[x, y] = color
    return picture


def bend(t: float) -> tuple[float, float]:
    """A point of the curve of the arrow, t from 0 at the start to 1 at the tip."""
    u = 1 - t
    return (
        u * u * ARROW_START[0] + 2 * u * t * ARROW_BEND[0] + t * t * ARROW_TIP[0],
        u * u * ARROW_START[1] + 2 * u * t * ARROW_BEND[1] + t * t * ARROW_TIP[1],
    )


def heading(t: float) -> tuple[float, float]:
    """The direction the curve goes in at t, as a unit vector."""
    u = 1 - t
    dx = 2 * u * (ARROW_BEND[0] - ARROW_START[0]) + 2 * t * (ARROW_TIP[0] - ARROW_BEND[0])
    dy = 2 * u * (ARROW_BEND[1] - ARROW_START[1]) + 2 * t * (ARROW_TIP[1] - ARROW_BEND[1])
    length = math.hypot(dx, dy)
    return dx / length, dy / length


def stroke(
    draw: ImageDraw.ImageDraw,
    points: list[tuple[float, float]],
    widths: list[float],
    ink: tuple[int, int, int],
    scale: float,
) -> None:
    """Fills a pen stroke along `points`, as wide as `widths` says at each, with round ends."""
    left: list[tuple[float, float]] = []
    right: list[tuple[float, float]] = []
    for index, (x, y) in enumerate(points):
        before = points[max(index - 1, 0)]
        after = points[min(index + 1, len(points) - 1)]
        dx, dy = after[0] - before[0], after[1] - before[1]
        length = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / length, dx / length
        half = widths[index] / 2
        left.append(((x + nx * half) * scale, (y + ny * half) * scale))
        right.append(((x - nx * half) * scale, (y - ny * half) * scale))
    draw.polygon(left + right[::-1], fill=ink)
    for (x, y), width in ((points[0], widths[0]), (points[-1], widths[-1])):
        radius = width / 2 * scale
        draw.ellipse(
            [x * scale - radius, y * scale - radius, x * scale + radius, y * scale + radius],
            fill=ink,
        )


def draw_arrow(draw: ImageDraw.ImageDraw, scale: float) -> None:
    """The shaft, thin where the pen lands, thick in the middle and thin again, and the head: two
    strokes that open from the tip."""
    steps = 96
    shaft = [bend(i / steps) for i in range(steps + 1)]
    widths = [
        max(1.4, ARROW_WIDTH * math.sin(math.pi * (i / steps) ** 0.85) ** 0.55) for i in range(steps + 1)
    ]
    widths[-1] = max(widths[-1], 2.6)
    stroke(draw, shaft, widths, INK, scale)

    # The head opens backwards from the tip, on both sides of the way back along the shaft.
    hx, hy = heading(1.0)
    back = math.atan2(-hy, -hx)
    for sign in (-1, 1):
        angle = back + sign * math.radians(HEAD_SPREAD_DEGREES)
        end = (
            ARROW_TIP[0] + math.cos(angle) * HEAD_LENGTH,
            ARROW_TIP[1] + math.sin(angle) * HEAD_LENGTH,
        )
        points = [
            (lerp(ARROW_TIP[0], end[0], i / 24), lerp(ARROW_TIP[1], end[1], i / 24))
            for i in range(25)
        ]
        widths = [lerp(HEAD_WIDTH, 1.6, (i / 24) ** 0.8) for i in range(25)]
        stroke(draw, points, widths, INK, scale)


def draw_spark(draw: ImageDraw.ImageDraw, x: float, y: float, reach: float, scale: float) -> None:
    """A star of four points, thin at the waist."""
    waist = reach * 0.2
    outline: list[tuple[float, float]] = []
    for index in range(8):
        angle = math.radians(index * 45 - 90)
        radius = reach if index % 2 == 0 else waist
        outline.append(((x + math.cos(angle) * radius) * scale, (y + math.sin(angle) * radius) * scale))
    draw.polygon(outline, fill=INK)


def draw_corners(draw: ImageDraw.ImageDraw, scale: float) -> None:
    """Four marks like those of a viewfinder, one in each corner."""
    for right in (False, True):
        for bottom in (False, True):
            x = (WIDTH_PT - CORNER_INSET) if right else CORNER_INSET
            y = (HEIGHT_PT - CORNER_INSET) if bottom else CORNER_INSET
            dx = -CORNER_LENGTH if right else CORNER_LENGTH
            dy = -CORNER_LENGTH if bottom else CORNER_LENGTH
            for end in ((x + dx, y), (x, y + dy)):
                draw.line(
                    [(x * scale, y * scale), (end[0] * scale, end[1] * scale)],
                    fill=MARK,
                    width=round(CORNER_WIDTH * scale),
                )


def main() -> int:
    big = SCALE * SUPERSAMPLE
    layer = Image.new("RGBA", (WIDTH_PT * big, HEIGHT_PT * big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    draw_corners(draw, big)
    draw_arrow(draw, big)
    for x, y, reach in SPARKS:
        draw_spark(draw, x, y, reach, big)
    drawing = layer.resize((WIDTH_PT * SCALE, HEIGHT_PT * SCALE), Image.Resampling.LANCZOS)

    picture = paper()
    picture.paste(drawing, (0, 0), drawing)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    picture.save(OUTPUT, dpi=(DPI, DPI), optimize=True)
    print(f"wrote {OUTPUT.relative_to(ROOT)}: {picture.width} x {picture.height} pixels")
    return 0


if __name__ == "__main__":
    sys.exit(main())
