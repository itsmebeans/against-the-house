"""Felt colour variants (Ace of Hearts: Felt Color), made in Blender from the green felt.

    blender --background --factory-startup --python tools/blender/build_felts.py

Reads art/textures/felt.png (the green fabric from tools/make_textures.py) as a Blender image, re-colours its
weave for each colour and saves art/textures/felt_<id>.png (green stays felt.png). The purple Tarot felt gets
a sparse pattern of little gold four-point stars woven in. Also renders art/textures/felt_swatches.png, the five
felts side by side on a lit plane, to check them together. Keep the ids in step with scripts/autoload/felt.gd.
"""
import os

import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX = os.path.join(ROOT, "art", "textures")
BASE = (22, 70, 40)          # the green fabric's base colour (make_textures.tray_felt)
FELTS = [                    # id, base colour (0-255): the weave's light and dark follow the green's
    ("red", (96, 16, 20)),
    ("blue", (18, 40, 100)),
    ("grey", (40, 41, 44)),
    ("purple", (54, 22, 80)),
]
STAR = (214, 170, 72)        # Tarot stars: old gold


def load_green():
    img = bpy.data.images.load(os.path.join(TEX, "felt.png"))
    w, h = img.size
    px = list(img.pixels)    # RGBA floats, bottom row first
    return w, h, px


def recolour(w, h, px, base):
    """Each pixel keeps its brightness relative to the green base, in the new colour."""
    out = [0.0] * (w * h * 4)
    lum0 = (BASE[0] * 0.3 + BASE[1] * 0.59 + BASE[2] * 0.11) / 255.0
    for i in range(w * h):
        r, g, b = px[i * 4:i * 4 + 3]
        k = (r * 0.3 + g * 0.59 + b * 0.11) / lum0
        for c in range(3):
            out[i * 4 + c] = min(1.0, base[c] / 255.0 * k)
        out[i * 4 + 3] = 1.0
    return out


def add_stars(w, h, px):
    """Small faint four-point stars (a centre and four short arms), two per tile, placed so they tile cleanly.
    Kept subtle: the felt tiles every 30 cm or so, so a bold star repeats loudly across a table."""
    spots = [(6, 7), (22, 23)]
    for sx, sy in spots:
        for dx, dy, a in [(0, 0, 0.75), (1, 0, 0.35), (-1, 0, 0.35), (0, 1, 0.35), (0, -1, 0.35)]:
            x, y = (sx + dx) % w, (sy + dy) % h
            i = (y * w + x) * 4
            for c in range(3):
                px[i + c] = px[i + c] * (1 - a) + STAR[c] / 255.0 * a
    return px


def save(name, w, h, px):
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.pixels = px
    img.filepath_raw = os.path.join(TEX, name + ".png")
    img.file_format = "PNG"
    img.save()
    return img


def render_swatches(images):
    """The five felts on planes under a soft light, for checking the colours side by side."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in
            bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 500, 100
    scene.render.filepath = os.path.join(TEX, "felt_swatches.png")
    for n, path in enumerate(images):
        bpy.ops.mesh.primitive_plane_add(size=0.9, location=(n - 2, 0, 0))
        ob = bpy.context.object
        m = bpy.data.materials.new("Felt%d" % n)
        m.use_nodes = True
        nt = m.node_tree
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(path)
        tex.interpolation = "Closest"
        bsdf = nt.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = 1.0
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
    sun.rotation_euler = (0.3, 0.2, 0)
    scene.collection.objects.link(sun)
    bpy.ops.render.render(write_still=True)


def main():
    w, h, green = load_green()
    paths = [os.path.join(TEX, "felt.png")]
    for fid, col in FELTS:
        px = recolour(w, h, green, col)
        if fid == "purple":
            px = add_stars(w, h, px)
        save("felt_" + fid, w, h, px)
        paths.append(os.path.join(TEX, "felt_%s.png" % fid))
        print("saved felt_%s.png" % fid)
    render_swatches(paths)
    print("rendered felt_swatches.png")


main()
