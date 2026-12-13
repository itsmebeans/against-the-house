"""Build the low-poly props in Blender and export them as .glb for Godot.

Run (from the project root):
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup --python tools/blender/build_props.py
Also saves art/blender/props.blend so the models can be edited by hand.
Units: metres. Godot imports +Y up, so the table top is at y = 0.95.
"""
import math
import os

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX = os.path.join(ROOT, "art", "textures")
OUT = os.path.join(ROOT, "art", "models")
BLEND = os.path.join(ROOT, "art", "blender", "props.blend")

TABLE_LEN = 2.6     # one segment = one station spacing
TABLE_DEPTH = 1.4
TABLE_TOP = 0.95


# ---------------------------------------------------------------- helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color=(1, 1, 1), image=None, rough=0.85, metal=0.0, emit=None):
    mat = bpy.data.materials.new(name)
    try:
        mat.use_nodes = True
    except AttributeError:
        pass
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*emit, 1)
        bsdf.inputs["Emission Strength"].default_value = 2.0
    if image:
        img = bpy.data.images.load(os.path.join(TEX, image))
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.interpolation = "Closest"
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def new_obj(name, bm, mats=()):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def box(bm, cx, cy, cz, sx, sy, sz, mat=0, uv_scale=1.0):
    """Axis-aligned box in Blender coords (Z up). Returns faces. Box UVs from world position."""
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    for v in verts:
        v.co = Vector((cx + v.co.x * sx, cy + v.co.y * sy, cz + v.co.z * sz))
    faces = {f for v in verts for f in v.link_faces}
    uv = bm.loops.layers.uv.verify()
    for f in faces:
        f.material_index = mat
        n = f.normal
        for loop in f.loops:
            co = loop.vert.co
            if abs(n.z) > 0.5:
                u, w = co.x, co.y
            elif abs(n.y) > 0.5:
                u, w = co.x, co.z
            else:
                u, w = co.y, co.z
            loop[uv].uv = (u * uv_scale, w * uv_scale)
    return faces


def export(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, name + ".glb"),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
    )


def coll(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def move_to(objs, c):
    for o in objs:
        for old in o.users_collection:
            old.objects.unlink(o)
        c.objects.link(o)


# ---------------------------------------------------------------- props
def build_table():
    wood = material("Wood", image="wood_planks.png", rough=0.9)
    dark = material("WoodDark", color=(0.16, 0.08, 0.04), rough=0.9)
    bm = bmesh.new()
    planks = 5
    pd = TABLE_DEPTH / planks
    for i in range(planks):
        y = -TABLE_DEPTH / 2 + pd * (i + 0.5)
        f = box(bm, 0, y, TABLE_TOP - 0.03, TABLE_LEN, pd - 0.008, 0.06, 0, uv_scale=0.9)
        # shift each plank's UVs so neighbouring planks don't match
        uv = bm.loops.layers.uv.verify()
        for face in f:
            for loop in face.loops:
                loop[uv].uv = (loop[uv].uv.x + i * 0.37, loop[uv].uv.y + i * 0.25)
    # apron (the skirt under the top) front and back
    for y in (-TABLE_DEPTH / 2 + 0.06, TABLE_DEPTH / 2 - 0.06):
        box(bm, 0, y, TABLE_TOP - 0.14, TABLE_LEN, 0.04, 0.16, 1)
    # one pair of legs per segment (at the segment's left end so tiling stays even)
    for y in (-TABLE_DEPTH / 2 + 0.12, TABLE_DEPTH / 2 - 0.12):
        box(bm, -TABLE_LEN / 2 + 0.1, y, (TABLE_TOP - 0.06) / 2, 0.09, 0.09, TABLE_TOP - 0.06, 1)
    ob = new_obj("TableSegment", bm, (wood, dark))
    return [ob]


def build_coin():
    face = material("CoinFace", image="coin_faces.png", rough=0.4, metal=0.6)
    rim = material("CoinRim", color=(0.65, 0.48, 0.15), rough=0.4, metal=0.7)
    bm = bmesh.new()
    r, t, seg = 0.045, 0.008, 14
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r, radius2=r, depth=t)
    uv = bm.loops.layers.uv.verify()
    bm.normal_update()
    for f in bm.faces:
        if f.normal.z > 0.9:          # heads (top, +Z) -> left half
            f.material_index = 0
            for l in f.loops:
                l[uv].uv = (0.25 + l.vert.co.x / r * 0.24, 0.5 + l.vert.co.y / r * 0.48)
        elif f.normal.z < -0.9:       # tails (bottom) -> right half, mirrored
            f.material_index = 0
            for l in f.loops:
                l[uv].uv = (0.75 - l.vert.co.x / r * 0.24, 0.5 + l.vert.co.y / r * 0.48)
        else:
            f.material_index = 1
    ob = new_obj("Coin", bm, (face, rim))
    return [ob]


def build_card():
    """Card lying flat: front faces +Z (Godot +Y). Size 0.09 x 0.125."""
    front = material("CardFront", image="card_front.png", rough=0.7)
    back = material("CardBack", image="card_back.png", rough=0.7)
    edge = material("CardEdge", color=(0.85, 0.82, 0.75))
    w, h, t = 0.09, 0.125, 0.0015
    bm = bmesh.new()
    faces = box(bm, 0, 0, 0, w, h, t, 2)
    uv = bm.loops.layers.uv.verify()
    for f in faces:
        if f.normal.z > 0.5:
            f.material_index = 0
            for l in f.loops:
                l[uv].uv = (l.vert.co.x / w + 0.5, l.vert.co.y / h + 0.5)
        elif f.normal.z < -0.5:
            f.material_index = 1
            for l in f.loops:
                l[uv].uv = (0.5 - l.vert.co.x / w, l.vert.co.y / h + 0.5)
    ob = new_obj("Card", bm, (front, back, edge))
    return [ob]


def build_lamp():
    """Hanging lamp: cord, cone shade, glowing bulb. Origin at the bulb."""
    metal = material("LampShade", image="metal_dark.png", rough=0.6, metal=0.4)
    bulb = material("LampBulb", color=(1.0, 0.85, 0.55), emit=(1.0, 0.8, 0.45))
    cord = material("LampCord", color=(0.05, 0.05, 0.05))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=10, radius1=0.26, radius2=0.05, depth=0.2,
                          matrix=__import__("mathutils").Matrix.Translation((0, 0, 0.08)))
    for f in bm.faces:
        f.material_index = 0
    res = bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=5, radius=0.05)
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = 1
    box(bm, 0, 0, 1.2, 0.012, 0.012, 2.2, 2)
    # make the shade two-sided by adding inside faces
    ob = new_obj("Lamp", bm, (metal, bulb, cord))
    ob.data.materials[0].use_backface_culling = False
    return [ob]


def build_man():
    """The man in the trench coat, hat low. Origin at his feet. Pose: hands in coat pockets.
    He faces -Y in Blender, which becomes +Z in Godot (towards the player)."""
    coat = material("Coat", image="coat.png", rough=0.95)
    hat = material("Hat", image="hat.png", rough=0.9)
    skin = material("Skin", color=(0.22, 0.19, 0.17), rough=0.9)
    shadow = material("FaceShadow", color=(0.03, 0.03, 0.035), rough=1.0)
    trousers = material("Trousers", color=(0.08, 0.08, 0.09), rough=0.95)
    Matrix = __import__("mathutils").Matrix
    bm = bmesh.new()

    def part(r1, r2, depth, x, y, z, mat, seg=8, sx=1.0, sy=1.0, rot=None):
        m = Matrix.Translation((x, y, z))
        if rot:
            m = m @ rot
        res = bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r1, radius2=r2, depth=depth, matrix=m)
        uv = bm.loops.layers.uv.verify()
        for vv in res["verts"]:
            lx, ly = vv.co.x - x, vv.co.y - y
            vv.co.x = x + lx * sx
            vv.co.y = y + ly * sy
        for f in {f for vv in res["verts"] for f in vv.link_faces}:
            f.material_index = mat
            for l in f.loops:
                l[uv].uv = (l.vert.co.x * 3 + l.vert.co.y * 3, l.vert.co.z * 3)

    # legs + shoes
    for x in (-0.1, 0.1):
        part(0.07, 0.065, 0.6, x, 0, 0.3, 4, seg=6)
    # coat skirt (flares out), torso, chest
    part(0.34, 0.26, 0.55, 0, 0, 0.62, 0, seg=10, sy=0.75)
    part(0.26, 0.27, 0.45, 0, 0, 1.11, 0, seg=10, sy=0.68)
    part(0.27, 0.14, 0.16, 0, 0, 1.41, 0, seg=10, sy=0.68)   # shoulders
    # upturned collar
    part(0.15, 0.19, 0.17, 0, 0.01, 1.52, 0, seg=8, sy=0.85)
    # arms angled down into the pockets
    for side in (-1, 1):
        rot = Matrix.Rotation(side * 0.18, 4, "Y") @ Matrix.Rotation(-0.25, 4, "X")
        part(0.085, 0.06, 0.6, side * 0.29, -0.03, 1.1, 0, seg=8, rot=rot)
    # neck + head
    part(0.06, 0.06, 0.08, 0, 0, 1.58, 2, seg=6)
    part(0.095, 0.08, 0.2, 0, 0, 1.68, 2, seg=8, sy=1.05)
    # shadowed face band under the brim (no eyes visible)
    part(0.1, 0.1, 0.17, 0, -0.004, 1.69, 3, seg=8, sy=1.05)
    # hat: wide brim tilted down at the front, then crown
    tilt = Matrix.Rotation(-0.16, 4, "X")
    part(0.25, 0.25, 0.015, 0, -0.02, 1.775, 1, seg=12, sy=0.92, rot=tilt)
    part(0.115, 0.1, 0.13, 0, 0.0, 1.845, 1, seg=10, sy=0.9, rot=tilt)
    ob = new_obj("Man", bm, (coat, hat, skin, shadow, trousers))
    # flat shading suits the low-poly look
    for p in ob.data.polygons:
        p.use_smooth = False
    return [ob]


def main():
    reset()
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    builds = {
        "table_segment": build_table,
        "coin": build_coin,
        "card": build_card,
        "lamp": build_lamp,
        "man": build_man,
    }
    x = 0.0
    for name, fn in builds.items():
        objs = fn()
        export(objs, name)
        c = coll(name)
        move_to(objs, c)
        for o in objs:      # spread out in the .blend so they're easy to look at
            o.location.x += x
        x += 3.0
        print(f"exported {name}.glb")
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


main()
