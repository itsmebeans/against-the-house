"""Table wood variants (Ace of Spades: Table Wood), made in Blender from the hardwood planks.

    blender --background --factory-startup --python tools/blender/build_woods.py

Reads art/textures/wood_planks.png (the hardwood from tools/make_textures.py) as a Blender image and re-colours
its grain for each wood, saving art/textures/wood_<id>.png (hardwood stays wood_planks.png):
  white  Whitewood: pale birch, with birch's short dark marks across the grain
  dark   Darkwood: dark brown
  red    Redwood: deep reddish
  rot    Rotwood: grey-brown and soft, with pale mould blooms and black rot spots
Rotwood also has its own model, with chunks rotted out of the planks (build_props.py table_segment_rot).
Also renders art/textures/wood_swatches.png, the five woods side by side. Keep the ids in step with
scripts/world/table_wood.gd.
"""
import os
import random

import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX = os.path.join(ROOT, "art", "textures")
BASE = (102, 60, 33)         # the hardwood's average plank colour (make_textures.wood)
WOODS = [                    # id, base colour (0-255), grain contrast (1 = as the hardwood)
    ("white", (170, 150, 118), 0.55),
    ("dark", (46, 28, 18), 1.0),
    ("red", (70, 28, 19), 1.0),
    ("rot", (60, 54, 42), 1.25),
]
SEAM_DARK = {"white": (100, 84, 64), "dark": (22, 13, 8), "red": (52, 16, 10), "rot": (30, 26, 18)}


def load_hardwood():
    img = bpy.data.images.load(os.path.join(TEX, "wood_planks.png"))
    w, h = img.size
    return w, h, list(img.pixels)    # RGBA floats, bottom row first


def lum(r, g, b):
    return r * 0.3 + g * 0.59 + b * 0.11


def recolour(w, h, px, base, contrast, seam):
    """Each pixel keeps its brightness relative to the hardwood, in the new wood; plank seams get the wood's own
    dark."""
    out = [0.0] * (w * h * 4)
    lum0 = lum(*BASE) / 255.0
    for i in range(w * h):
        r, g, b = px[i * 4:i * 4 + 3]
        l = lum(r, g, b)
        if l < 0.12:                                   # the dark seam between planks
            col = [c / 255.0 for c in seam]
        else:
            k = 1 + (l / lum0 - 1) * contrast
            col = [min(1.0, base[c] / 255.0 * k) for c in range(3)]
        out[i * 4:i * 4 + 4] = [*col, 1.0]
    return out


def put(px, w, h, x, y, col, a):
    x, y = x % w, y % h
    i = (y * w + x) * 4
    for c in range(3):
        px[i + c] = px[i + c] * (1 - a) + col[c] / 255.0 * a


def birch_marks(w, h, px):
    """Birch's lenticels: short dark dashes running across the grain (the grain runs along x)."""
    rng = random.Random(3)
    for _ in range(26):
        x, y = rng.randrange(w), rng.randrange(h)
        for dx in range(rng.randint(2, 5)):
            put(px, w, h, x + dx, y, (70, 58, 46), 0.75)
    return px


def rot_marks(w, h, px):
    """Pale green-grey mould blooms and black soft-rot spots."""
    rng = random.Random(11)
    for _ in range(9):                                  # mould: fuzzy round blooms
        cx, cy, rad = rng.randrange(w), rng.randrange(h), rng.uniform(2.0, 4.5)
        for dy in range(-5, 6):
            for dx in range(-5, 6):
                d = (dx * dx + dy * dy) ** 0.5 / rad
                if d < 1 and rng.random() > d * 0.6:
                    put(px, w, h, cx + dx, cy + dy, (98, 122, 86), 0.55 * (1 - d * 0.5))
    for _ in range(14):                                 # rot: dark blotches, longer along the grain
        cx, cy = rng.randrange(w), rng.randrange(h)
        for dx in range(-3, 4):
            for dy in range(-1, 2):
                if rng.random() > 0.25:
                    put(px, w, h, cx + dx, cy + dy, (22, 18, 12), 0.8)
    return px


def save(name, w, h, px):
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.pixels = px
    img.filepath_raw = os.path.join(TEX, name + ".png")
    img.file_format = "PNG"
    img.save()


def render_swatches(paths):
    """The five woods on planes under a warm light, side by side."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 500, 100
    scene.render.filepath = os.path.join(TEX, "wood_swatches.png")
    for n, path in enumerate(paths):
        bpy.ops.mesh.primitive_plane_add(size=0.9, location=(n - 2, 0, 0))
        ob = bpy.context.object
        m = bpy.data.materials.new("Wood%d" % n)
        m.use_nodes = True
        nt = m.node_tree
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(path)
        tex.interpolation = "Closest"
        bsdf = nt.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = 0.9
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        ob.data.materials.append(m)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 5.0
    cam.location = (0, 0, 5)
    scene.collection.objects.link(cam)
    scene.camera = cam
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.0
    sun.data.color = (1.0, 0.9, 0.78)
    sun.rotation_euler = (0.3, 0.2, 0)
    scene.collection.objects.link(sun)
    bpy.ops.render.render(write_still=True)


def main():
    w, h, hard = load_hardwood()
    paths = [os.path.join(TEX, "wood_planks.png")]
    for wid, col, contrast in WOODS:
        px = recolour(w, h, hard, col, contrast, SEAM_DARK[wid])
        if wid == "white":
            px = birch_marks(w, h, px)
        elif wid == "rot":
            px = rot_marks(w, h, px)
        save("wood_" + wid, w, h, px)
        paths.append(os.path.join(TEX, "wood_%s.png" % wid))
        print("saved wood_%s.png" % wid)
    render_swatches(paths)
    print("rendered wood_swatches.png")


main()
