"""DevSpace icon: generates src/gui/res/*.ico (and a preview PNG) from the
vector source below.

Run:  python tools/icon/make_icon.py [preview.png]
Needs Pillow. Output is committed, so the build does not need Python.

The source is `shapes(u)`: a 256-unit design (dark rounded tile, orange
chevrons "< >" joined by a link "o-o" in the middle: code plus a
connection). Sizes from 40 px up are drawn from it at 8x and scaled down.
16, 20, 24 and 32 px are tuned by hand: strokes snapped to whole pixels,
the link reduced to one dot where two would blur. Edit `shapes` and the
SMALL table, run the script, rebuild.

Tray variants (tray-running/connecting/error.ico) add a status dot at the
lower right with a dark ring, so it reads on light and dark taskbars.
"""
import math
import os
import struct
import sys
from io import BytesIO

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "src", "gui", "res")

TILE = (0x1C, 0x1F, 0x24, 255)      # theme card_bg (dark)
EDGE = (0x3A, 0x40, 0x48, 255)      # theme edge
ORANGE = (0xF0, 0x8A, 0x24, 255)    # theme accent
STATUS = {"running": (0x4C, 0xC2, 0x5A, 255), "connecting": (0xF2, 0xC9, 0x4C, 255), "error": (0xF2, 0x6B, 0x6B, 255)}

SIZES = [16, 20, 24, 32, 40, 48, 64, 128, 256]
TRAY_SIZES = [16, 20, 24, 32, 40, 48, 64]


# ------------------------------------------------------------ vector source

def shapes(u):
    """The design in 256 units; `u` maps units to pixels."""
    return {
        "tile": dict(inset=10 * u, radius=56 * u, edge=4 * u),
        "chevrons": [
            [(100 * u, 72 * u), (48 * u, 128 * u), (100 * u, 184 * u)],
            [(156 * u, 72 * u), (208 * u, 128 * u), (156 * u, 184 * u)],
        ],
        "stroke": 24 * u,
        "link": dict(a=(112 * u, 128 * u), b=(144 * u, 128 * u), r=12 * u, w=8 * u),
    }


def stroke_poly(d, pts, width, fill):
    d.line(pts, fill=fill, width=int(round(width)), joint="curve")
    r = width / 2
    for x, y in (pts[0], pts[-1]):
        d.ellipse([x - r, y - r, x + r, y + r], fill=fill)


def draw_vector(size):
    ss = 8
    big = size * ss
    im = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    s = shapes(big / 256)
    t = s["tile"]
    d.rounded_rectangle([t["inset"], t["inset"], big - t["inset"], big - t["inset"]], radius=t["radius"], fill=EDGE)
    e = t["edge"]
    d.rounded_rectangle([t["inset"] + e, t["inset"] + e, big - t["inset"] - e, big - t["inset"] - e], radius=t["radius"] - e, fill=TILE)
    for ch in s["chevrons"]:
        stroke_poly(d, ch, s["stroke"], ORANGE)
    lk = s["link"]
    d.line([lk["a"], lk["b"]], fill=ORANGE, width=int(lk["w"]))
    for x, y in (lk["a"], lk["b"]):
        d.ellipse([x - lk["r"], y - lk["r"], x + lk["r"], y + lk["r"]], fill=ORANGE)
    return im.resize((size, size), Image.LANCZOS)


# ------------------------------------------------- hand-tuned small sizes

# Pixel coordinates (centres of whole pixels), stroke width in pixels.
SMALL = {
    # Chevrons at exactly 45 degrees, so their edges land on the pixel grid.
    16: dict(inset=0, radius=3, chev_l=[(5, 3.5), (1, 7.5), (5, 11.5)], chev_r=[(10, 3.5), (14, 7.5), (10, 11.5)], stroke=2, dot=(7.5, 7.5, 1.0), link=False),
    20: dict(inset=0, radius=4, chev_l=[(6.5, 5), (2, 9.5), (6.5, 14)], chev_r=[(12.5, 5), (17, 9.5), (12.5, 14)], stroke=2, dot=(9.5, 9.5, 1.5), link=False),
    24: dict(inset=0, radius=5, chev_l=[(8.5, 6), (3, 11.5), (8.5, 17)], chev_r=[(14.5, 6), (20, 11.5), (14.5, 17)], stroke=2.5, dot=(11.5, 11.5, 1.8), link=False),
    32: dict(inset=1, radius=7, chev_l=[(11.5, 9), (5, 15.5), (11.5, 22)], chev_r=[(19.5, 9), (26, 15.5), (19.5, 22)], stroke=3, dot=None, link=((13.5, 15.5), (17.5, 15.5), 1.8, 1.5)),
}


def draw_small(size):
    p = SMALL[size]
    ss = 8
    big = size * ss
    im = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    i = p["inset"] * ss
    d.rounded_rectangle([i, i, big - i - 1, big - i - 1], radius=p["radius"] * ss, fill=TILE)

    def px(pt):
        return ((pt[0] + 0.5) * ss, (pt[1] + 0.5) * ss)

    for ch in (p["chev_l"], p["chev_r"]):
        stroke_poly(d, [px(q) for q in ch], p["stroke"] * ss, ORANGE)
    if p["dot"]:
        x, y, r = p["dot"]
        cx, cy = px((x, y))
        d.ellipse([cx - r * ss, cy - r * ss, cx + r * ss, cy + r * ss], fill=ORANGE)
    if p["link"]:
        a, b, r, w = p["link"]
        d.line([px(a), px(b)], fill=ORANGE, width=int(w * ss))
        for q in (a, b):
            cx, cy = px(q)
            d.ellipse([cx - r * ss, cy - r * ss, cx + r * ss, cy + r * ss], fill=ORANGE)
    return im.resize((size, size), Image.BOX)


def render(size):
    return draw_small(size) if size in SMALL else draw_vector(size)


def with_status(im, colour):
    size = im.width
    ss = 8
    big = im.resize((size * ss, size * ss), Image.NEAREST)
    d = ImageDraw.Draw(big)
    r = max(3.0, size * 0.21) * ss
    ring = max(1.0, size / 16) * ss
    cx = cy = size * ss - r - ring
    d.ellipse([cx - r - ring, cy - r - ring, cx + r + ring, cy + r + ring], fill=(0x10, 0x11, 0x14, 255))
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=colour)
    small = big.resize((size, size), Image.BOX)
    # Keep the glyph pixels outside the dot exactly as they were.
    mask = Image.new("L", (size * ss, size * ss), 0)
    ImageDraw.Draw(mask).ellipse([cx - r - ring, cy - r - ring, cx + r + ring, cy + r + ring], fill=255)
    return Image.composite(small, im, mask.resize((size, size), Image.BOX))


# ------------------------------------------------------------- ICO writer

def write_ico(path, images):
    """PNG-compressed entries (Vista+), one per size."""
    blobs = []
    for im in images:
        b = BytesIO()
        im.save(b, "PNG", optimize=True)
        blobs.append(b.getvalue())
    head = struct.pack("<HHH", 0, 1, len(images))
    offset = 6 + 16 * len(images)
    entries = b""
    for im, blob in zip(images, blobs):
        w = im.width if im.width < 256 else 0
        entries += struct.pack("<BBBBHHII", w, w, 0, 0, 1, 32, len(blob), offset)
        offset += len(blob)
    with open(path, "wb") as f:
        f.write(head + entries + b"".join(blobs))


def main():
    os.makedirs(OUT, exist_ok=True)
    base = {s: render(s) for s in SIZES}
    write_ico(os.path.join(OUT, "devspace.ico"), [base[s] for s in SIZES])
    for name, colour in STATUS.items():
        write_ico(os.path.join(OUT, f"tray-{name}.ico"), [with_status(base[s], colour) for s in TRAY_SIZES])
    if len(sys.argv) > 1:
        preview(base, sys.argv[1])
    print("written:", OUT)


def preview(base, path):
    """All sizes at 1:1 and the small ones enlarged, on dark and light."""
    pad = 16
    zw = pad + sum(s * 8 + pad for s in (16, 20, 24, 32)) + 3 * (128 + pad)
    rows = []
    for bgc in ((0x14, 0x16, 0x19, 255), (0xF3, 0xF3, 0xF3, 255)):
        w = max(zw, sum(s + pad for s in SIZES) + pad)
        row = Image.new("RGBA", (w, 256 + 2 * pad), bgc)
        x = pad
        for s in SIZES:
            row.alpha_composite(base[s], (x, pad + 256 - s))
            x += s + pad
        rows.append(row)
    zoom = Image.new("RGBA", (max(rows[0].width, zw), 8 * 32 + 2 * pad), (0x14, 0x16, 0x19, 255))
    x = pad
    for s in (16, 20, 24, 32):
        zoom.alpha_composite(base[s].resize((s * 8, s * 8), Image.NEAREST), (x, pad))
        x += s * 8 + pad
    for name, colour in STATUS.items():
        t = with_status(base[16], colour).resize((128, 128), Image.NEAREST)
        zoom.alpha_composite(t, (x, pad))
        x += 128 + pad
    out = Image.new("RGBA", (zoom.width, sum(r.height for r in rows) + zoom.height), (0, 0, 0, 255))
    y = 0
    for r in rows + [zoom]:
        out.alpha_composite(r, (0, y))
        y += r.height
    out.save(path)


if __name__ == "__main__":
    main()
