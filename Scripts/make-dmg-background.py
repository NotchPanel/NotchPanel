#!/usr/bin/env python3
"""Generate the Finder background for NotchPanel.dmg (app → Applications).

Renders crisp 1x + @2x PNGs, then packs a HiDPI TIFF via tiffutil so Retina
Finder windows stay sharp (no soft/pixelated type).
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

# Window content size in points (matches Finder bounds).
W, H = 660, 400
BG_TOP = (255, 255, 255)
BG_BOT = (236, 242, 248)
TITLE = (45, 55, 72)
SUB = (100, 116, 139)
ROOT = Path(__file__).resolve().parents[1]


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = []
    if bold:
        candidates += [
            "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
            "/Library/Fonts/Arial Bold.ttf",
            "/System/Library/Fonts/Supplemental/Helvetica Neue Bold.ttf",
            "/System/Library/Fonts/SFNS.ttf",
        ]
    else:
        candidates += [
            "/System/Library/Fonts/Supplemental/Arial.ttf",
            "/Library/Fonts/Arial.ttf",
            "/System/Library/Fonts/SFNS.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ]
    for path in candidates:
        try:
            return ImageFont.truetype(path, size=size, index=0)
        except OSError:
            continue
    return ImageFont.load_default()


def vertical_gradient(size: tuple[int, int]) -> Image.Image:
    w, h = size
    img = Image.new("RGB", size, BG_TOP)
    px = img.load()
    for y in range(h):
        t = y / max(h - 1, 1)
        r = int(BG_TOP[0] + (BG_BOT[0] - BG_TOP[0]) * t)
        g = int(BG_TOP[1] + (BG_BOT[1] - BG_TOP[1]) * t)
        b = int(BG_TOP[2] + (BG_BOT[2] - BG_TOP[2]) * t)
        for x in range(w):
            px[x, y] = (r, g, b)
    return img


def load_arrow(path: Path) -> Image.Image:
    """Load arrow.png and knock out the white plate to transparency."""
    src = Image.open(path).convert("RGBA")
    pixels = src.load()
    w, h = src.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = pixels[x, y]
            if r > 245 and g > 245 and b > 245:
                pixels[x, y] = (r, g, b, 0)
            elif r > 230 and g > 230 and b > 230:
                fade = int(a * (255 - min(r, g, b)) / 25)
                pixels[x, y] = (r, g, b, max(0, min(255, fade)))
    return src


def render(scale: int, arrow_src: Image.Image) -> Image.Image:
    """Render one resolution natively — never downscale text."""
    cw, ch = W * scale, H * scale
    canvas = vertical_gradient((cw, ch))
    draw = ImageDraw.Draw(canvas)

    title_font = load_font(28 * scale, bold=True)
    sub_font = load_font(13 * scale, bold=False)

    title = "Drag to Applications"
    tb = draw.textbbox((0, 0), title, font=title_font)
    tw = tb[2] - tb[0]
    # Anchor with integer coords for sharp glyphs.
    draw.text(((cw - tw) // 2, 22 * scale), title, font=title_font, fill=TITLE)

    target_w = 160 * scale
    ratio = target_w / arrow_src.size[0]
    arrow = arrow_src.resize(
        (target_w, max(1, int(round(arrow_src.size[1] * ratio)))),
        Image.Resampling.LANCZOS,
    )
    ax = (cw - arrow.size[0]) // 2
    ay = 168 * scale
    canvas.paste(arrow, (ax, ay), arrow)

    subtitle = "To install, drag the app into the Applications Folder"
    sb = draw.textbbox((0, 0), subtitle, font=sub_font)
    sw = sb[2] - sb[0]
    draw.text(((cw - sw) // 2, ch - 42 * scale), subtitle, font=sub_font, fill=SUB)

    return canvas


def save_png_with_dpi(img: Image.Image, path: Path, dpi: int) -> None:
    img.save(path, "PNG", optimize=True, dpi=(dpi, dpi))


def main() -> int:
    out = Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "logo/dmg-background.png")
    out.parent.mkdir(parents=True, exist_ok=True)

    arrow_path = ROOT / "logo/arrow.png"
    if not arrow_path.is_file():
        print(f"Missing {arrow_path}", file=sys.stderr)
        return 1

    arrow_src = load_arrow(arrow_path)

    img1 = render(1, arrow_src)
    img2 = render(2, arrow_src)

    png1 = out
    png2 = out.with_name(out.stem + "@2x.png")
    tiff = out.with_suffix(".tiff")

    # 72 dpi @1x and 144 dpi @2x — required for tiffutil HiDPI packing.
    save_png_with_dpi(img1, png1, 72)
    save_png_with_dpi(img2, png2, 144)

    # Apple HiDPI multi-res TIFF for sharp Finder backgrounds on Retina.
    subprocess.run(
        ["tiffutil", "-cathidpicheck", str(png1), str(png2), "-out", str(tiff)],
        check=True,
    )

    print(f"Wrote {png1} ({img1.size[0]}×{img1.size[1]}), {png2} ({img2.size[0]}×{img2.size[1]}), {tiff}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
