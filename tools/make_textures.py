"""Generate the small pixel-art textures used by the Blender models.

Usage:  python tools/make_textures.py   (requires: pip install pillow)
Writes art/textures/*.png. Run before tools/blender/build_props.py.
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFont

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


# Coin skins, picked by copies of 2 of Pentacles: (name, metal, scale, tails label)
COIN_SKINS = [
    ("penny", (184, 104, 52), "1c"),
    # silvers lean blue so they still read as silver under the warm lamps
    ("nickel", (138, 150, 156), "5c"),
    ("dime", (196, 212, 232), "10c"),
    ("quarter", (166, 182, 204), "25c"),
    ("dollar", (222, 176, 58), "$1"),
]


def _shade(rgb, k):
    return tuple(clamp(c * k) for c in rgb)


def coin_skin(metal, label):
    """128x64 atlas, heads left / tails right (64px each), matching the coin model's UVs.
    Heads: bright field with a dark embossed profile. Tails: dark field with a bright house
    ("the House") and the value - the swapped light/dark reads at a glance mid-table."""
    im = Image.new("RGB", (128, 64), _shade(metal, 0.55))
    hi, mid, lo, deep = _shade(metal, 1.15), metal, _shade(metal, 0.62), _shade(metal, 0.38)

    # heads
    h = Image.new("RGB", (64, 64), lo)
    d = ImageDraw.Draw(h)
    d.ellipse([1, 1, 62, 62], fill=hi, outline=deep)
    d.ellipse([5, 5, 58, 58], outline=mid)
    for i in range(24):                      # beaded border
        a = i / 24 * math.tau
        x, y = 32 + math.cos(a) * 27.5, 32 + math.sin(a) * 27.5
        d.point((round(x), round(y)), fill=lo)
    # profile bust facing left: trench-coat shoulders, popped collar, the man's hat
    d.polygon([(12, 62), (16, 50), (26, 43), (42, 43), (52, 51), (54, 62)], fill=lo)   # coat
    d.polygon([(26, 43), (33, 51), (30, 55), (22, 47)], fill=deep)                   # collar
    d.polygon([(42, 43), (36, 51), (40, 55), (47, 47)], fill=deep)
    d.rectangle([30, 34, 37, 44], fill=lo)                                            # neck
    d.ellipse([25, 18, 41, 37], fill=lo)                                              # head
    d.polygon([(26, 24), (19, 30), (26, 31)], fill=lo)                                # nose
    d.polygon([(26, 32), (27, 36), (31, 37)], fill=lo)                                # chin
    d.polygon([(25, 19), (43, 19), (40, 9), (28, 9)], fill=deep)                       # hat crown
    d.rectangle([17, 19, 49, 21], fill=deep)                                          # brim
    d.line([(28, 17), (40, 17)], fill=mid)                                            # hat band
    d.line([(34, 23), (34, 30)], fill=hi)                                             # ear
    d.point([(28, 25)], fill=hi)                                                      # eye glint
    mask = Image.new("L", (64, 64), 0)
    ImageDraw.Draw(mask).ellipse([1, 1, 62, 62], fill=255)
    im.paste(h, (0, 0), mask)

    # tails
    t = Image.new("RGB", (64, 64), lo)
    d = ImageDraw.Draw(t)
    d.ellipse([1, 1, 62, 62], fill=deep, outline=hi)
    d.ellipse([5, 5, 58, 58], outline=lo)
    d.polygon([(15, 30), (32, 13), (49, 30)], fill=hi)                      # roof
    d.rectangle([19, 30, 45, 44], fill=hi)                                 # house
    d.rectangle([29, 36, 35, 44], fill=deep)                               # door
    d.rectangle([22, 33, 26, 37], fill=deep)                               # window
    d.rectangle([38, 33, 42, 37], fill=deep)
    _pixel_text(d, (32, 50), label, 11, hi, anchor="mm")
    # The coin turns over about its X axis, so the tails half is stored upside down to read upright.
    t = t.rotate(180)
    im.paste(t, (64, 0), mask)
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


SUIT_RGB = {"hearts": (219, 33, 46), "diamonds": (245, 115, 26), "spades": (31, 31, 38), "clubs": (31, 51, 140)}
# Minor Arcana suits, same layout (colours from Data.SUIT_COLORS)
MINOR_RGB = {"cups": (199, 56, 219), "swords": (110, 114, 128), "pentacles": (158, 26, 31), "wands": (92, 107, 245)}
ROMAN = ["0", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI",
         "XVII", "XVIII", "XIX", "XX", "XXI"]


def major_card(n):
    """A Major Arcana face in The Fool's style: purple, gold inner border, its icon, its numeral at the top. 64x88."""
    im = Image.new("RGBA", (64, 88), (58, 24, 120, 255))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 63, 87], outline=(20, 10, 30))
    d.rectangle([3, 3, 60, 84], outline=(230, 200, 90))
    icon = Image.open(os.path.join(ICONS, "major", "major_%02d.png" % n)).convert("RGBA")
    icon = icon.resize((48, 48), Image.Resampling.NEAREST)
    im.alpha_composite(icon, (8, 24))
    _pixel_text(d, (32, 7), ROMAN[n], 12, (230, 200, 90), anchor="mt")
    return im.convert("RGB")
RANKS = ["a", "2", "3", "4", "5", "6", "7", "8", "9", "10", "j", "q", "k"]


def _tinted_icon(path, size, rgb):
    """Greyscale icon -> tinted, hard-edged RGBA (white parts take the tint, dark outline stays dark)."""
    icon = Image.open(path).convert("RGBA").resize((size, size), Image.Resampling.NEAREST)
    px = icon.load()
    for y in range(size):
        for x in range(size):
            r, g, b, a = px[x, y]
            if a < 128:
                px[x, y] = (0, 0, 0, 0)
                continue
            k = r / 255.0
            px[x, y] = (clamp(rgb[0] * k), clamp(rgb[1] * k), clamp(rgb[2] * k), 255)
    return icon


def _pixel_text(d, xy, text, size, fill, anchor="la"):
    """Text without anti-aliasing (drawn as a 1-bit mask)."""
    try:
        font = ImageFont.truetype("arialbd.ttf", size)
    except OSError:
        font = ImageFont.load_default()
    box = d.textbbox((0, 0), text, font=font, anchor=anchor)
    mask = Image.new("1", (box[2] - box[0] + 2, box[3] - box[1] + 2), 0)
    ImageDraw.Draw(mask).text((-box[0] + 1, -box[1] + 1), text, font=font, fill=1, anchor=anchor)
    d.bitmap((xy[0] + box[0] - 1, xy[1] + box[1] - 1), mask, fill=fill)


def playing_card(rank, suit):
    """Standard card in the same layout as The Fool: dark outline, coloured inner border,
    big centre icon, rank in the corners. 64x88."""
    rgb = SUIT_RGB.get(suit) or MINOR_RGB[suit]
    court = rank in ("j", "q", "k")
    im = Image.new("RGBA", (64, 88), (236, 226, 204, 255))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 63, 87], outline=(20, 10, 30))
    # court cards get The Fool's gold border; the rest use their suit colour
    d.rectangle([3, 3, 60, 84], outline=(200, 160, 60) if court else rgb)
    icon = _tinted_icon(os.path.join(ICONS, "suits", suit + ".png"), 40 if rank in ("a", "j", "q", "k") else 32, rgb)
    im.alpha_composite(icon, ((64 - icon.width) // 2, (88 - icon.height) // 2))
    # corner: rank + small pip, drawn on its own so the centre icon never gets copied into it
    corner = Image.new("RGBA", (18, 28), (0, 0, 0, 0))
    _pixel_text(ImageDraw.Draw(corner), (1, 0), rank.upper(), 13, rgb)
    corner.alpha_composite(_tinted_icon(os.path.join(ICONS, "suits", suit + ".png"), 10, rgb), (2, 16))
    im.alpha_composite(corner, (5, 5))
    im.alpha_composite(corner.rotate(180), (64 - 5 - 18, 88 - 5 - 28))
    return im.convert("RGB")


def lock_icon():
    """48px padlock in the icon style (white body, dark outline) - tinted in game."""
    im = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    dark = (17, 17, 17, 255)
    d.arc([12, 4, 35, 30], 180, 360, fill=dark, width=8)      # shackle outline
    d.arc([14, 6, 33, 28], 180, 360, fill=(170, 170, 170, 255), width=4)
    d.rectangle([14, 16, 16, 22], fill=(170, 170, 170, 255))
    d.rectangle([31, 16, 33, 22], fill=(170, 170, 170, 255))
    d.rectangle([8, 20, 39, 44], fill=dark)                  # body
    d.rectangle([10, 22, 37, 42], fill=(255, 255, 255, 255))
    d.rectangle([10, 22, 37, 25], fill=(220, 220, 220, 255))
    d.ellipse([20, 28, 27, 35], fill=dark)                   # keyhole
    d.rectangle([22, 33, 25, 39], fill=dark)
    return im


def unknown_icon():
    """48px "?" in the icon style, for things not discovered yet."""
    im = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    try:
        font = ImageFont.truetype("arialbd.ttf", 40)
    except OSError:
        font = ImageFont.load_default()
    for ox in (-2, 0, 2):
        for oy in (-2, 0, 2):
            d.text((24 + ox, 25 + oy), "?", font=font, fill=(17, 17, 17, 255), anchor="mm")
    d.text((24, 25), "?", font=font, fill=(255, 255, 255, 255), anchor="mm")
    return Image.eval(im, lambda v: 255 if v > 127 else 0) if False else im.quantize(colors=4).convert("RGBA")


def fabric(base, w=32, h=32, var=10):
    im = Image.new("RGB", (w, h))
    px = im.load()
    for y in range(h):
        for x in range(w):
            n = rng.randint(-var, var) + (6 if (x + y) % 4 == 0 else 0)
            px[x, y] = tuple(clamp(c + n) for c in base)
    return im


# Dice colours, taken from art style references/dice refs: (body, pips)
DICE = {
    "hearts": ((240, 236, 228), (230, 20, 20)),
    "diamonds": ((240, 236, 228), (255, 72, 8)),
    "spades": ((240, 236, 228), (16, 16, 18)),
    "clubs": ((240, 236, 228), (10, 16, 128)),
    "cups": ((176, 24, 236), (176, 8, 16)),
    "swords": ((70, 70, 74), (78, 80, 150)),
    "pentacles": ((124, 10, 10), (34, 32, 32)),
    "wands": ((66, 66, 220), (200, 196, 18)),
}
D20_BODY = (78, 26, 150)
D20_INK = (255, 214, 58)
PIPS = {1: [(1, 1)], 2: [(0, 0), (2, 2)], 3: [(0, 0), (1, 1), (2, 2)], 4: [(0, 0), (2, 0), (0, 2), (2, 2)],
        5: [(0, 0), (2, 0), (1, 1), (0, 2), (2, 2)], 6: [(0, 0), (2, 0), (0, 1), (2, 1), (0, 2), (2, 2)]}
CELL = 24


def d6_atlas(body, pip):
    """3x2 grid of faces 1..6 (left-to-right, top-to-bottom), CELL px each."""
    im = Image.new("RGB", (CELL * 3, CELL * 2), body)
    d = ImageDraw.Draw(im)
    edge = tuple(max(0, c - 40) for c in body)
    for n in range(1, 7):
        cx, cy = ((n - 1) % 3) * CELL, ((n - 1) // 3) * CELL
        d.rectangle([cx, cy, cx + CELL - 1, cy + CELL - 1], outline=edge)
        for gx, gy in PIPS[n]:
            px, py = cx + 6 + gx * 6, cy + 6 + gy * 6
            d.ellipse([px - 2, py - 2, px + 2, py + 2], fill=pip)
    return im


def d20_atlas():
    """5x4 grid of triangles numbered 1..20. Each face is UV-mapped onto its cell's triangle:
    top-centre, bottom-left, bottom-right (see build_props.py)."""
    cell = 32
    im = Image.new("RGB", (cell * 5, cell * 4), D20_BODY)
    d = ImageDraw.Draw(im)
    try:
        font = ImageFont.truetype("arialbd.ttf", 12)
    except OSError:
        font = ImageFont.load_default()
    edge = (40, 10, 84)
    for n in range(1, 21):
        cx, cy = ((n - 1) % 5) * cell, ((n - 1) // 5) * cell
        d.polygon([(cx + cell / 2, cy + 1), (cx + 1, cy + cell - 2), (cx + cell - 2, cy + cell - 2)], outline=edge)
        text = str(n)
        w = d.textlength(text, font=font)
        d.text((cx + cell / 2 - w / 2, cy + cell * 0.42), text, font=font, fill=D20_INK)
        if n in (6, 9):   # underline so 6 and 9 can be told apart
            d.line([(cx + cell / 2 - w / 2, cy + cell * 0.42 + 13), (cx + cell / 2 + w / 2, cy + cell * 0.42 + 13)], fill=D20_INK)
    # hard pixels: no anti-aliased grey edges
    return im.quantize(colors=6).convert("RGB")


def tray_felt():
    return fabric((22, 70, 40), 32, 32, 7)


def tray_wood():
    """The dice trays' frame: the table's planks re-coloured as mahogany (deep red-brown), so the tray
    stands out against the table's orange-brown."""
    im = Image.open(os.path.join(OUT, "wood_planks.png")).convert("RGB")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b = px[x, y]
            lum = (r * 0.3 + g * 0.59 + b * 0.11) / 70.0          # the grain's light and dark, ~1 on average
            px[x, y] = (clamp(112 * lum), clamp(38 * lum), clamp(30 * lum))
    return im


def pewter(w=32, h=32):
    """Hammered pewter for the Bones counter: grey with soft dents and specks."""
    r = random.Random(11)
    im = Image.new("RGB", (w, h))
    px = im.load()
    dents = [(r.randrange(w), r.randrange(h), r.uniform(2, 4)) for _ in range(14)]
    for y in range(h):
        for x in range(w):
            v = 128 + r.randint(-7, 7)
            for dx, dy, rad in dents:
                d = math.hypot(min(abs(x - dx), w - abs(x - dx)), min(abs(y - dy), h - abs(y - dy)))
                if d < rad:
                    v += (1 - d / rad) * 22 * (1 if (x - dx) + (y - dy) < 0 else -1)
            px[x, y] = (clamp(v * 0.98), clamp(v * 0.98), clamp(v * 0.95))
    return im


def counter_digits(cw=48, ch=34):
    """Digit wheel strip for the counter: 0 at the top to 9 at the bottom, one cell each.
    Bronze numerals on dark, a thin line between digits, darker rims at the wheel's sides."""
    im = Image.new("RGB", (cw, ch * 10), (34, 28, 22))
    d = ImageDraw.Draw(im)
    for n in range(10):
        y0 = n * ch
        d.line([(0, y0), (cw, y0)], fill=(18, 14, 11))
        _pixel_text(d, (cw // 2, y0 + ch // 2 + 1), str(n), 32, (246, 222, 178), anchor="mm")
    for x in (0, 1, cw - 2, cw - 1):
        d.line([(x, 0), (x, ch * 10)], fill=(20, 16, 12))
    return im


def counter_set():
    tray_wood().save(os.path.join(OUT, "tray_wood.png"))
    pewter().save(os.path.join(OUT, "pewter.png"))
    counter_digits().save(os.path.join(OUT, "counter_digits.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    wood().save(os.path.join(OUT, "wood_planks.png"))
    coin_faces().save(os.path.join(OUT, "coin_faces.png"))
    card_back().save(os.path.join(OUT, "card_back.png"))
    card_front().save(os.path.join(OUT, "card_front.png"))
    major_card(0).save(os.path.join(OUT, "card_fool.png"))
    for n in range(22):
        major_card(n).save(os.path.join(OUT, "cards", "major_%02d.png" % n))
    for suit in MINOR_RGB:
        for rank in RANKS:
            playing_card(rank, suit).save(os.path.join(OUT, "cards", f"{rank}_{suit}.png"))
    fabric((58, 48, 36)).save(os.path.join(OUT, "coat.png"))
    fabric((24, 22, 22), var=6).save(os.path.join(OUT, "hat.png"))
    fabric((26, 26, 30), var=8).save(os.path.join(OUT, "metal_dark.png"))
    os.makedirs(os.path.join(OUT, "dice"), exist_ok=True)
    for suit, (body, pip) in DICE.items():
        d6_atlas(body, pip).save(os.path.join(OUT, "dice", f"d6_{suit}.png"))
    d20_atlas().save(os.path.join(OUT, "dice", "d20.png"))
    tray_felt().save(os.path.join(OUT, "felt.png"))
    os.makedirs(os.path.join(OUT, "coins"), exist_ok=True)
    for name, metal, label in COIN_SKINS:
        coin_skin(metal, label).save(os.path.join(OUT, "coins", f"{name}.png"))
    os.makedirs(os.path.join(OUT, "cards"), exist_ok=True)
    for suit in SUIT_RGB:
        for rank in RANKS:
            playing_card(rank, suit).save(os.path.join(OUT, "cards", f"{rank}_{suit}.png"))
    os.makedirs(os.path.join(ICONS, "ui"), exist_ok=True)
    lock_icon().save(os.path.join(ICONS, "ui", "lock.png"))
    unknown_icon().save(os.path.join(ICONS, "ui", "unknown.png"))
    counter_set()
    print("Textures written to", os.path.relpath(OUT, ROOT))


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["counter"]:     # only the Bones counter / tray textures
        counter_set()
    else:
        main()
