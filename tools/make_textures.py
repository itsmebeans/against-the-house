"""Generate the small pixel-art textures used by the Blender models.

Usage:  python tools/make_textures.py   (requires: pip install pillow)
Writes art/textures/*.png. Run before tools/blender/build_props.py.
"""
import math
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "textures")
ICONS = os.path.join(ROOT, "art", "icons")
rng = random.Random(7)


def clamp(v):
    return max(0, min(255, int(v)))


def wood(w=64, h=64):
    """Plank texture: grain runs along U (x). 4 planks stacked in V."""
    im = Image.new("RGB", (w, h))
    px = im.load()
    planks = 4
    ph = h // planks
    for p in range(planks):
        base = [(104, 62, 34), (92, 54, 30), (112, 68, 38), (98, 58, 31)][p]
        phase = rng.random() * 10
        knot_x, knot_y = rng.randrange(w), p * ph + rng.randrange(2, ph - 2)
        for y in range(p * ph, (p + 1) * ph):
            for x in range(w):
                g = math.sin((y * 1.7 + phase) + math.sin(x * 0.18 + phase) * 1.3)
                d = math.hypot((x - knot_x) * 0.6, (y - knot_y) * 1.6)
                knot = max(0, 1 - d / 4) * 40
                n = rng.randint(-6, 6)
                k = 1 + g * 0.09
                px[x, y] = (clamp(base[0] * k - knot + n), clamp(base[1] * k - knot * 0.7 + n), clamp(base[2] * k - knot * 0.5 + n))
            if y == p * ph:
                for x in range(w):
                    px[x, y] = (40, 22, 12)
    return im


def coin_faces():
    """64x32: heads on the left half, tails on the right half."""
    im = Image.new("RGB", (64, 32), (150, 112, 40))
    d = ImageDraw.Draw(im)
    for cx in (16, 48):
        d.ellipse([1, 1, 30, 30] if cx == 16 else [33, 1, 62, 30], fill=(214, 170, 64), outline=(120, 86, 28))
        d.ellipse([cx - 12, 4, cx + 12, 28], outline=(170, 128, 44))
    # Heads: a hooded profile with a hat brim (a nod to the man).
    d.polygon([(9, 13), (23, 13), (20, 10), (12, 10)], fill=(92, 64, 22))      # hat crown
    d.rectangle([7, 13, 25, 14], fill=(92, 64, 22))                              # brim
    d.ellipse([11, 14, 21, 24], fill=(150, 108, 36))                             # face
    d.rectangle([11, 22, 21, 26], fill=(110, 78, 26))                            # collar
    # Tails: a big "1" with stars.
    d.rectangle([47, 9, 49, 23], fill=(120, 86, 28))
    d.polygon([(44, 12), (47, 9), (47, 12)], fill=(120, 86, 28))
    d.rectangle([45, 23, 51, 24], fill=(120, 86, 28))
    for sx, sy in ((40, 16), (56, 16), (48, 6)):
        d.point([(sx, sy), (sx - 1, sy), (sx + 1, sy), (sx, sy - 1), (sx, sy + 1)], fill=(250, 214, 110))
    return im


def card_back():
    im = Image.new("RGB", (32, 44), (120, 22, 30))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 31, 43], outline=(235, 220, 190))
    d.rectangle([2, 2, 29, 41], outline=(70, 10, 16))
    for y in range(4, 40, 4):
        for x in range(4, 28, 4):
            if (x + y) % 8 == 0:
                d.point((x, y), fill=(200, 160, 90))
    d.ellipse([10, 16, 21, 27], outline=(200, 160, 90))
    return im


def card_front(color=(236, 226, 204)):
    im = Image.new("RGB", (32, 44), color)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 31, 43], outline=(40, 30, 24))
    d.rectangle([2, 2, 29, 41], outline=(180, 166, 140))
    return im


def fool_card():
    """Card face for The Fool used in the intro (icon pasted on a purple Major Arcana face)."""
    im = Image.new("RGBA", (64, 88), (58, 24, 120, 255))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 63, 87], outline=(20, 10, 30))
    d.rectangle([3, 3, 60, 84], outline=(230, 200, 90))
    icon = Image.open(os.path.join(ICONS, "major", "major_00.png")).convert("RGBA")
    icon = icon.resize((48, 48), Image.Resampling.NEAREST)
    im.alpha_composite(icon, (8, 22))
    # "0" numeral at the top
    d.rectangle([29, 7, 34, 15], outline=(230, 200, 90))
    return im.convert("RGB")


def fabric(base, w=32, h=32, var=10):
    im = Image.new("RGB", (w, h))
    px = im.load()
    for y in range(h):
        for x in range(w):
            n = rng.randint(-var, var) + (6 if (x + y) % 4 == 0 else 0)
            px[x, y] = tuple(clamp(c + n) for c in base)
    return im


def main():
    os.makedirs(OUT, exist_ok=True)
    wood().save(os.path.join(OUT, "wood_planks.png"))
    coin_faces().save(os.path.join(OUT, "coin_faces.png"))
    card_back().save(os.path.join(OUT, "card_back.png"))
    card_front().save(os.path.join(OUT, "card_front.png"))
    fool_card().save(os.path.join(OUT, "card_fool.png"))
    fabric((58, 48, 36)).save(os.path.join(OUT, "coat.png"))
    fabric((24, 22, 22), var=6).save(os.path.join(OUT, "hat.png"))
    fabric((26, 26, 30), var=8).save(os.path.join(OUT, "metal_dark.png"))
    print("Textures written to", os.path.relpath(OUT, ROOT))


if __name__ == "__main__":
    main()
