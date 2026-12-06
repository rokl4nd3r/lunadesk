#!/usr/bin/env python3
"""Builds each flavor's icon set from one source image (branding/src/<flavor>.png).

    python3 scripts/make-icons.py

The outputs are committed, so the build never needs this script or Pillow.
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ICO_SIZES = [16, 24, 32, 48, 64, 128, 256]


def square(src: Image.Image, size: int, pad: float) -> Image.Image:
    """The artwork trimmed to its visible pixels, centered on a transparent square."""
    art = src.crop(src.getbbox())
    inner = round(size * (1 - 2 * pad))
    art.thumbnail((inner, inner), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(art, ((size - art.width) // 2, (size - art.height) // 2), art)
    return out


for source in sorted((ROOT / "branding" / "src").glob("*.png")):
    flavor = source.stem
    dest = ROOT / "branding" / flavor
    dest.mkdir(parents=True, exist_ok=True)
    src = Image.open(source).convert("RGBA")

    master = square(src, 1024, 0.06)
    master.resize((256, 256), Image.LANCZOS).save(
        dest / "icon.ico", sizes=[(s, s) for s in ICO_SIZES])
    # The tray draws at 16-32 px: less padding keeps the mark readable.
    square(src, 256, 0.0).save(dest / "tray-icon.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48)])
    master.resize((512, 512), Image.LANCZOS).save(dest / "icon.png")
    for name, px in [("32x32.png", 32), ("64x64.png", 64), ("128x128.png", 128), ("128x128@2x.png", 256)]:
        master.resize((px, px), Image.LANCZOS).save(dest / name)
    # In-app header logo: the app scales it into at most 300x60.
    square(src, 120, 0.0).save(dest / "logo.png")
    print(f"{flavor}: {len(list(dest.iterdir()))} files")
