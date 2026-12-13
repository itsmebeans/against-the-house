"""Make low-res, pixelated in-game icons from the reference icons.

The references (white fill, black outline) become 48 px greyscale icons with hard edges.
The game tints them (white areas take the tint, outlines stay dark).
Usage:  python tools/make_icons.py      (requires: pip install pillow)
"""
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art style references", "icon refs")
DST = os.path.join(ROOT, "art", "icons")
SIZE = 48
LEVELS = 4  # grey levels after posterising

JOBS = {
    "suits": [("Basic Suits/hearts.png", "hearts"), ("Basic Suits/spades.png", "spades"),
              ("Basic Suits/diamonds.png", "diamonds"), ("Basic Suits/clubs (4).png", "clubs"),
              ("Minor Arcana/cups.png", "cups"), ("Minor Arcana/swords.png", "swords"),
              ("Minor Arcana/pentacles.png", "pentacles"), ("Minor Arcana/wands.png", "wands"),
              ("Major Arcana.png", "major")],
    "currency": [(f"Currency/{n}.png", n) for n in ["cash", "cardboard", "glass", "steel", "blood", "karma"]],
}


def pixelate(path):
    im = Image.open(path).convert("RGBA")
    small = im.resize((SIZE, SIZE), Image.Resampling.BOX)
    px = small.load()
    for y in range(SIZE):
        for x in range(SIZE):
            r, g, b, a = px[x, y]
            if a < 110:
                px[x, y] = (0, 0, 0, 0)
                continue
            lum = (r * 299 + g * 587 + b * 114) // 1000
            step = 255 // (LEVELS - 1)
            q = min(255, round(lum / step) * step)
            px[x, y] = (q, q, q, 255)
    # 1 px dark outline so the shape reads on any background.
    src = small.copy().load()
    for y in range(SIZE):
        for x in range(SIZE):
            if src[x, y][3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < SIZE and 0 <= ny < SIZE and src[nx, ny][3] and src[nx, ny][0] > 0:
                    px[x, y] = (20, 16, 14, 255)
                    break
    return small


def main():
    for group, items in JOBS.items():
        os.makedirs(os.path.join(DST, group), exist_ok=True)
        for rel, name in items:
            pixelate(os.path.join(SRC, rel)).save(os.path.join(DST, group, name + ".png"))
    os.makedirs(os.path.join(DST, "major"), exist_ok=True)
    major_dir = os.path.join(SRC, "Major Arcana")
    for fn in sorted(os.listdir(major_dir)):
        if fn.lower().endswith(".png"):
            num = fn.split("-")[1]
            pixelate(os.path.join(major_dir, fn)).save(os.path.join(DST, "major", f"major_{num}.png"))
    print("Icons written to", os.path.relpath(DST, ROOT))


if __name__ == "__main__":
    main()
