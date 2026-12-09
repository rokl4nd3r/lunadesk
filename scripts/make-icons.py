#!/usr/bin/env python3
"""Builds each flavor's icon set from one source image (branding/src/<flavor>.png).

    python3 scripts/make-icons.py            # every flavor
    python3 scripts/make-icons.py luna       # one flavor

The outputs are committed, so the build never needs this script, Pillow or numpy.

Two styles:
- plain: the artwork on a transparent square, everywhere (Leopards).
- tile: the app icon is the artwork on a dark rounded tile with a white cursor arrow at the
  bottom-right; the tray icon and the in-app logo are the artwork alone (LunaDesk).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ICO_SIZES = [16, 24, 32, 48, 64, 128, 256]
STYLE = {"luna": "tile"}  # anything not listed is "plain"


def trim(src: Image.Image) -> Image.Image:
    """The artwork cut to its visible pixels. Faint glow (alpha < 40) does not count, so a soft
    halo around the art cannot shrink it inside the square."""
    mask = src.getchannel("A").point(lambda a: 255 if a >= 40 else 0)
    return src.crop(mask.getbbox())


def square(src: Image.Image, size: int, pad: float) -> Image.Image:
    """The artwork centered on a transparent square, `pad` of the side left on each edge."""
    art = trim(src)
    inner = round(size * (1 - 2 * pad))
    art.thumbnail((inner, inner), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(art, ((size - art.width) // 2, (size - art.height) // 2), art)
    return out


def tile(src: Image.Image, size: int = 1024) -> Image.Image:
    """The app icon: dark rounded tile (radial #2b2370 -> #0d0b1a), the artwork at 52/72 of the
    tile, a white cursor arrow at the bottom-right. Proportions follow the approved mockup."""
    margin = round(size * 0.03)
    side = size - 2 * margin
    u = side / 72  # the mockup draws the tile at 72 px

    # Radial gradient centered at 30% / 20% of the tile, reaching the dark color at 70%.
    yy, xx = np.mgrid[0:side, 0:side].astype(np.float32)
    d = np.hypot(xx - 0.30 * side, yy - 0.20 * side) / (0.70 * side)
    t = np.clip(d, 0, 1)[..., None]
    inner = np.array([0x2B, 0x23, 0x70], np.float32)
    outer = np.array([0x0D, 0x0B, 0x1A], np.float32)
    rgb = (inner * (1 - t) + outer * t).astype(np.uint8)
    bg = Image.fromarray(np.dstack([rgb, np.full((side, side), 255, np.uint8)]), "RGBA")

    shape = Image.new("L", (side, side), 0)
    radius = round(18 * u)
    ImageDraw.Draw(shape).rounded_rectangle((0, 0, side - 1, side - 1), radius, fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(bg, (margin, margin), shape)
    # 1 px (at 72) violet rim, as in the mockup's inset shadow.
    rim = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    ImageDraw.Draw(rim).rounded_rectangle(
        (0, 0, side - 1, side - 1), radius, outline=(160, 130, 255, 90), width=max(1, round(u)))
    out.alpha_composite(rim, (margin, margin))

    art = trim(src)
    art.thumbnail((round(52 * u), round(52 * u)), Image.LANCZOS)
    out.alpha_composite(art, ((size - art.width) // 2, (size - art.height) // 2))

    # Cursor: the mockup's path M6 4 L18 12 L12 13.5 L9 19 Z in a 24-unit box, 22 px wide,
    # 12 px from the right and 14 px from the bottom of the tile. Filled, so it survives 16 px.
    box = 22 * u
    x0 = margin + side - 12 * u - box
    y0 = margin + side - 14 * u - box
    k = box / 24
    pts = [(x0 + x * k, y0 + y * k) for x, y in [(6, 4), (18, 12), (12, 13.5), (9, 19)]]
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(glow).polygon(pts, fill=(140, 90, 255, 230))
    glow = glow.filter(ImageFilter.GaussianBlur(4 * u))
    out.alpha_composite(glow)
    arrow = ImageDraw.Draw(out)
    arrow.polygon(pts, fill=(255, 255, 255, 255))
    arrow.line(pts + [pts[0]], fill=(13, 11, 26, 255), width=max(1, round(1.2 * u)), joint="curve")
    return out


def build(source: Path) -> None:
    flavor = source.stem
    dest = ROOT / "branding" / flavor
    dest.mkdir(parents=True, exist_ok=True)
    src = Image.open(source).convert("RGBA")

    if STYLE.get(flavor) == "tile":
        master = tile(src)
    else:
        master = square(src, 1024, 0.06)
    master.resize((256, 256), Image.LANCZOS).save(
        dest / "icon.ico", sizes=[(s, s) for s in ICO_SIZES])
    # The tray draws at 16-32 px: the bare artwork, with no padding, stays readable.
    square(src, 256, 0.0).save(dest / "tray-icon.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48)])
    master.resize((512, 512), Image.LANCZOS).save(dest / "icon.png")
    for name, px in [("32x32.png", 32), ("64x64.png", 64), ("128x128.png", 128), ("128x128@2x.png", 256)]:
        master.resize((px, px), Image.LANCZOS).save(dest / name)
    # In-app header logo: the app scales it into at most 300x60.
    square(src, 120, 0.0).save(dest / "logo.png")
    print(f"{flavor}: {len(list(dest.iterdir()))} files")


wanted = set(sys.argv[1:])
for source in sorted((ROOT / "branding" / "src").glob("*.png")):
    if not wanted or source.stem in wanted:
        build(source)
