"""Build the low-poly props in Blender and export them as .glb for Godot.

Run (from the project root):
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup --python tools/blender/build_props.py
Also saves art/blender/props.blend so the models can be edited by hand.
Units: metres. Godot imports +Y up, so the table top is at y = 0.95.
"""
import json
import math
import os
import sys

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


def build_table_rot():
    """Rotwood (Ace of Spades, 4 copies): the same table, its planks rotted. Each plank is built from 10 cm cells so
    chunks can be gone: bites out of the planks' edges, the odd hole right through between the stations, soft
    patches sunk a little, and a ragged apron. The middle of the segment (where a station's felt sits) keeps its
    top whole, so nothing sits over a hole. Same materials as the table (Wood / WoodDark), so the Table Wood
    setting colours it too; it carries the rot texture itself."""
    import random
    rng = random.Random(21)
    wood = material("Wood", image="wood_rot.png", rough=0.95)
    dark = material("WoodDark", color=(0.12, 0.1, 0.07), rough=0.95)
    bm = bmesh.new()
    planks, cell = 5, 0.1
    pd = TABLE_DEPTH / planks
    cells = round(TABLE_LEN / cell)
    for i in range(planks):
        y0 = -TABLE_DEPTH / 2 + pd * (i + 0.5)
        outer = i in (0, planks - 1)
        edge_sign = -1 if i == 0 else 1          # the table's own edge side of an outer plank
        for c in range(cells):
            x = -TABLE_LEN / 2 + cell * (c + 0.5)
            centre = abs(x) < 0.62               # under a station: keep it whole
            between = abs(x) > 0.9
            r = rng.random()
            if between and not outer and r < 0.12:
                continue                         # a hole right through
            width, shift, top = pd - 0.008, 0.0, TABLE_TOP - 0.03
            if not centre:
                if outer and r < 0.45:           # the table's edge, bitten away
                    bite = rng.uniform(0.25, 0.6) * pd
                    width -= bite
                    shift = -edge_sign * bite / 2
                elif r < 0.25:                   # a bite from one side of an inner plank
                    bite = rng.uniform(0.15, 0.4) * pd
                    width -= bite
                    shift = rng.choice((-1, 1)) * bite / 2
                if rng.random() < 0.2:           # a soft patch, sunk
                    top -= rng.uniform(0.008, 0.02)
            f = box(bm, x, y0 + shift, top, cell, width, 0.06, 0, uv_scale=0.9)
            uv = bm.loops.layers.uv.verify()
            for face in f:
                for loop in face.loops:
                    loop[uv].uv = (loop[uv].uv.x + i * 0.37, loop[uv].uv.y + i * 0.25)
    # the apron, rotted ragged along its bottom, a piece missing here and there
    for y in (-TABLE_DEPTH / 2 + 0.06, TABLE_DEPTH / 2 - 0.06):
        for c in range(cells):
            x = -TABLE_LEN / 2 + cell * (c + 0.5)
            r = rng.random()
            if r < 0.1:
                continue
            h = 0.16 if r > 0.5 else rng.uniform(0.07, 0.14)
            box(bm, x, y, TABLE_TOP - 0.06 - h / 2, cell, 0.04, h, 1)
    # legs: whole, but eaten thin partway down
    for y in (-TABLE_DEPTH / 2 + 0.12, TABLE_DEPTH / 2 - 0.12):
        lx, lh = -TABLE_LEN / 2 + 0.1, TABLE_TOP - 0.06
        box(bm, lx, y, lh * 0.8, 0.09, 0.09, lh * 0.4, 1)
        box(bm, lx + 0.012, y - 0.01, lh * 0.475, 0.06, 0.065, lh * 0.25, 1)
        box(bm, lx, y, lh * 0.175, 0.09, 0.09, lh * 0.35, 1)
    ob = new_obj("TableSegmentRot", bm, (wood, dark))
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


D6_SIZE = 0.045


def build_d6():
    """Six-sided die. Godot swaps the texture per suit (art/textures/dice/d6_<suit>.png).
    Faces (Blender axes): +Z=1, -Z=6, +X=2, -X=5, -Y=3, +Y=4.
    In Godot (Y up, Blender -Y -> +Z): +Y=1, -Y=6, +X=2, -X=5, +Z=3, -Z=4."""
    mat = material("DiceFace", image="dice/d6_hearts.png", rough=0.5)
    face_of = {(0, 0, 1): 1, (0, 0, -1): 6, (1, 0, 0): 2, (-1, 0, 0): 5, (0, -1, 0): 3, (0, 1, 0): 4}
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=D6_SIZE)
    uv = bm.loops.layers.uv.verify()
    bm.normal_update()
    for f in bm.faces:
        n = f.normal
        key = tuple(int(round(c)) for c in n)
        num = face_of[key]
        col, row = (num - 1) % 3, (num - 1) // 3
        v_axis = Vector((0, 0, 1)) if abs(n.z) < 0.5 else Vector((0, 1, 0)) * (1 if n.z > 0 else -1)
        u_axis = v_axis.cross(n)
        for l in f.loops:
            p = l.vert.co
            fu = p.dot(u_axis) / D6_SIZE + 0.5
            fv = p.dot(v_axis) / D6_SIZE + 0.5
            l[uv].uv = ((col + fu) / 3.0, 1.0 - (row + 1.0 - fv) / 2.0)
    ob = new_obj("D6", bm, (mat,))
    for p in ob.data.polygons:
        p.use_smooth = False
    return [ob]


def build_d20():
    """Twenty-sided die. Opposite faces add to 21. Writes art/models/d20_faces.json:
    each face's outward normal in Godot coordinates and the number printed on it."""
    mat = material("D20Face", image="dice/d20.png", rough=0.45)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.032)
    bm.normal_update()
    faces = list(bm.faces)
    value = {}
    k = 1
    for f in faces:
        if f in value:
            continue
        opp = min((g for g in faces if g not in value and g is not f), key=lambda g: g.normal.dot(f.normal))
        value[f] = k
        value[opp] = 21 - k
        k += 1
    uv = bm.loops.layers.uv.verify()
    cell, W, H = 32, 160, 128
    out = []
    for f in faces:
        n = value[f]
        cx, cy = ((n - 1) % 5) * cell, ((n - 1) // 5) * cell
        bl = ((cx + 1) / W, 1 - (cy + cell - 2) / H)
        br = ((cx + cell - 2) / W, 1 - (cy + cell - 2) / H)
        top = ((cx + cell / 2) / W, 1 - (cy + 1) / H)
        for l, t in zip(f.loops, (bl, br, top)):   # loops run counter-clockwise seen from outside
            l[uv].uv = t
        nn = f.normal
        out.append({"value": n, "normal": [round(nn.x, 5), round(nn.z, 5), round(-nn.y, 5)]})
    with open(os.path.join(OUT, "d20_faces.json"), "w") as fh:
        json.dump({"faces": out}, fh, indent=1)
    ob = new_obj("D20", bm, (mat,))
    for p in ob.data.polygons:
        p.use_smooth = False
    return [ob]


TRAY_W, TRAY_D, TRAY_H, TRAY_T = 0.84, 0.5, 0.05, 0.025


def build_tray(tray_w=None, tray_d=None, name="DiceTray"):
    """Dice tray: felt floor inside a wooden frame. Origin at the bottom centre.
    Inner size TRAY_W x TRAY_D (Godot X x Z)."""
    TRAY_W = tray_w or globals()["TRAY_W"]
    TRAY_D = tray_d or globals()["TRAY_D"]
    wood = material("TrayWood", image="tray_wood.png", rough=0.8)   # darker than the table
    felt = material("TrayFelt", image="felt.png", rough=1.0)
    bm = bmesh.new()
    box(bm, 0, 0, 0.005, TRAY_W, TRAY_D, 0.01, 1, uv_scale=3.0)
    ow, od = TRAY_W + TRAY_T * 2, TRAY_D + TRAY_T * 2
    for y in (-(TRAY_D + TRAY_T) / 2, (TRAY_D + TRAY_T) / 2):
        box(bm, 0, y, TRAY_H / 2, ow, TRAY_T, TRAY_H, 0, uv_scale=1.5)
    for x in (-(TRAY_W + TRAY_T) / 2, (TRAY_W + TRAY_T) / 2):
        box(bm, x, 0, TRAY_H / 2, TRAY_T, TRAY_D, TRAY_H, 0, uv_scale=1.5)
    ob = new_obj(name, bm, (wood, felt))
    return [ob]


# Bones' small tray (inner size) - keep in step with scripts/world/bones_game.gd
BONES_W, BONES_D = 0.44, 0.28


def build_bones_tray():
    return build_tray(BONES_W, BONES_D, "BonesTray")


# Yacht's tray, a little bigger than Bones' (inner size) - keep in step with scripts/world/yacht_game.gd
YACHT_W, YACHT_D = 0.54, 0.34


def build_yacht_tray():
    return build_tray(YACHT_W, YACHT_D, "YachtTray")


# The Card Collection's tray, held in front of you when you look down. Inner size matches the
# collection's rendered area (1221 x 510 px) - keep in step with scripts/world/collection_tray.gd.
COLL_W = 0.80
COLL_D = COLL_W * 510 / 1221


def build_collection_tray():
    return build_tray(COLL_W, COLL_D, "CollectionTray")


# ---- Bones counter (a pewter tally counter; see "art style references/item_refs/ref_bones counter.jpg")
# Written in Godot coordinates (x right, y up, z toward the player) - G() converts to Blender's.
# Keep in step with scripts/world/tally_counter.gd.
CTR_W, CTR_H, CTR_D = 0.30, 0.15, 0.15        # body
CTR_PLATE = 0.0                               # no base plate: it sits right on the table
CTR_WIN_Y = CTR_PLATE + 0.088                 # window / wheel axis height
CTR_WIN_W, CTR_WIN_H = 0.232, 0.038           # window opening
CTR_PIVOT = (CTR_W / 2 + 0.022, CTR_PLATE + 0.075, 0.0)   # the lever's pivot


def G(x, y, z):
    return Vector((x, -z, y))


def gbox(bm, cx, cy, cz, sx, sy, sz, mat=0, uv_scale=1.0):
    """box() in Godot coordinates."""
    return box(bm, cx, -cz, cy, sx, sz, sy, mat, uv_scale)


def reproject_uv(bm, scale):
    """Box-projected UVs from each face's normal (for bevelled shapes)."""
    uv = bm.loops.layers.uv.verify()
    bm.normal_update()
    for f in bm.faces:
        n = f.normal
        for loop in f.loops:
            co = loop.vert.co
            if abs(n.z) > 0.57:
                u, w = co.x, co.y
            elif abs(n.y) > 0.57:
                u, w = co.x, co.z
            else:
                u, w = co.y, co.z
            loop[uv].uv = (u * scale, w * scale)


def gcyl(bm, centre, axis, radius, depth, seg, mat):
    """Cylinder (Godot coords) along axis 'x', 'y' or 'z'."""
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg,
                                radius1=radius, radius2=radius, depth=depth)
    verts = res["verts"]
    # create_cone is along Blender Z = Godot Y
    if axis == "x":
        bmesh.ops.rotate(bm, verts=verts, cent=(0, 0, 0), matrix=__import__("mathutils").Matrix.Rotation(math.pi / 2, 3, "Y"))
    elif axis == "z":
        bmesh.ops.rotate(bm, verts=verts, cent=(0, 0, 0), matrix=__import__("mathutils").Matrix.Rotation(math.pi / 2, 3, "X"))
    bmesh.ops.translate(bm, verts=verts, vec=G(*centre))
    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat
    return verts


def build_bones_counter():
    """Body (with window frame, base plate, top button, lever boss) and the Lever (origin at its pivot).
    The 5 digit wheels are made in Godot (tally_counter.gd) so they can spin."""
    pew = material("Pewter", image="pewter.png", rough=0.45, metal=0.75)
    dark = material("CounterDark", color=(0.05, 0.04, 0.035), rough=0.8)
    red = material("LeverBulb", color=(0.85, 0.06, 0.04), rough=0.25, emit=(0.5, 0.02, 0.01))
    # body: a bevelled box on a plate
    bm = bmesh.new()
    res = bmesh.ops.create_cube(bm, size=1.0)
    for v in res["verts"]:
        v.co = G(v.co.x * CTR_W, CTR_PLATE + (v.co.z + 0.5) * CTR_H, -v.co.y * CTR_D)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.018, segments=3, affect="EDGES", profile=0.5)
    reproject_uv(bm, 6.0)
    # window: dark backing just proud of the front, then a raised frame around it
    fz = CTR_D / 2
    gbox(bm, 0, CTR_WIN_Y, fz + 0.0006, CTR_WIN_W, CTR_WIN_H, 0.0012, 1)
    bar = 0.012
    for dy in (-1, 1):
        gbox(bm, 0, CTR_WIN_Y + dy * (CTR_WIN_H / 2 + bar / 2), fz + 0.004, CTR_WIN_W + bar * 2, bar, 0.008, 0, 6.0)
    for dx in (-1, 1):
        gbox(bm, dx * (CTR_WIN_W / 2 + bar / 2), CTR_WIN_Y, fz + 0.004, bar, CTR_WIN_H, 0.008, 0, 6.0)
    # top: the push button on its collar, and a raised slot rail like the reference
    top = CTR_PLATE + CTR_H
    gbox(bm, 0.05, top + 0.006, -0.01, 0.05, 0.012, 0.04, 0, 6.0)
    gcyl(bm, (0.05, top + 0.03, -0.01), "y", 0.01, 0.04, 10, 0)
    gcyl(bm, (0.05, top + 0.052, -0.01), "y", 0.032, 0.008, 16, 0)
    gbox(bm, -0.035, top + 0.003, 0.02, 0.15, 0.006, 0.012, 0, 6.0)
    # the lever's boss on the right side
    gcyl(bm, (CTR_W / 2 + 0.008, CTR_PIVOT[1], 0), "x", 0.028, 0.018, 14, 0)
    body = new_obj("CounterBody", bm, (pew, dark))
    # lever: arm up from the pivot, a red bulb on top. Origin = pivot, so Godot can rotate it.
    bm = bmesh.new()
    px = 0.012
    gcyl(bm, (px - 0.004, 0, 0), "x", 0.014, 0.014, 12, 0)                      # hub
    gbox(bm, px, 0.075, 0, 0.012, 0.15, 0.014, 0, 6.0)                          # arm
    sph = bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.026)
    bmesh.ops.translate(bm, verts=sph["verts"], vec=G(px, 0.162, 0))
    for f in {f for v in sph["verts"] for f in v.link_faces}:
        f.material_index = 1
    lever = new_obj("Lever", bm, (pew, red))
    lever.location = G(*CTR_PIVOT)
    return [body, lever]


# The Wheel: flat on the table. Keep these in step with scripts/world/wheel_station.gd.
WHL_R = 0.30            # face radius (the slivers)
WHL_RIM = 0.33          # rim outer radius
WHL_FACE_Y = 0.0385     # face height above the table
WHL_RIM_Y = 0.045       # rim top
WHL_PEG_R = 0.315       # pegs stand on the rim, one per 10 degrees
WHL_PEG_TOP = 0.075
WHL_PIVOT = (0.0, 0.059, 0.36)   # the flipper's pivot, just outside the rim nearest you (+Z)
FLIP_R0 = 0.013         # the flipper's round end (at the pivot)
FLIP_R1 = 0.0045        # its tip
FLIP_LEN = 0.05         # pivot to the tip's centre, just inside the pegs (wheel_station.gd FLIP_*)


def _ring(bm, rin, rout, y0, y1, seg, mat):
    """A flat ring (Godot coords, about the Y axis): top, bottom, inner and outer walls."""
    def p(r, a, y):
        return bm.verts.new(G(r * math.sin(a), y, r * math.cos(a)))
    rows = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        rows.append((p(rin, a, y0), p(rout, a, y0), p(rout, a, y1), p(rin, a, y1)))
    made = []
    for i in range(seg):
        a, b = rows[i], rows[(i + 1) % seg]
        for k in range(4):
            f = bm.faces.new((a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4]))
            f.material_index = mat
            made.append(f)
    bm.normal_update()
    # outward normals: flip any of the ring's faces that points toward the ring's middle
    for f in made:
        c = f.calc_center_median()
        n = f.normal
        radial = Vector((c.x, c.y, 0))
        if abs(n.z) > 0.5:
            want = 1 if c.z > (y0 + y1) / 2 + 1e-6 else -1
            if n.z * want < 0:
                f.normal_flip()
        else:
            outer = radial.length > (rin + rout) / 2
            if (n.dot(radial) > 0) != outer:
                f.normal_flip()


def build_wheel():
    """WheelBase (plinth, flipper post), Wheel (underside, rim, pegs, hub - spins about its origin),
    WheelFace (the slivers: polar UVs, u = angle / 360 from +Z, v = radius / WHL_R; Godot paints it)
    and Flipper (origin at its pivot, pointing at the wheel's centre)."""
    wood = material("TrayWood", image="tray_wood.png", rough=0.8)
    brass = material("Brass", color=(0.78, 0.56, 0.2), rough=0.35, metal=0.6)
    face = material("WheelFace", color=(0.2, 0.5, 0.25), rough=0.9)
    leather = material("Flipper", color=(0.85, 0.1, 0.07), rough=0.6)

    # base: a low plinth under the hub, and the flipper's post + bracket outside the rim
    bm = bmesh.new()
    gcyl(bm, (0, 0.011, 0), "y", 0.11, 0.022, 32, 0)
    px, py, pz = WHL_PIVOT
    gcyl(bm, (0, (py - 0.009) / 2, pz), "y", 0.011, py - 0.009, 16, 0)        # the flipper's post, under its pivot
    gcyl(bm, (0, 0.004, pz), "y", 0.018, 0.008, 16, 0)                          # foot
    reproject_uv(bm, 8.0)
    base = new_obj("WheelBase", bm, (wood, brass))

    # the wheel: underside disc, rim, pegs, hub
    bm = bmesh.new()
    gcyl(bm, (0, 0.03, 0), "y", WHL_RIM, 0.016, 72, 0)
    reproject_uv(bm, 8.0)
    _ring(bm, WHL_R, WHL_RIM, 0.038, WHL_RIM_Y, 72, 0)
    reproject_uv(bm, 8.0)
    _ring(bm, WHL_R - 0.002, WHL_R + 0.003, WHL_RIM_Y - 0.001, WHL_RIM_Y + 0.0015, 72, 1)   # brass bead round the face
    for k in range(36):
        a = math.radians(k * 10)
        x, z = WHL_PEG_R * math.sin(a), WHL_PEG_R * math.cos(a)
        gcyl(bm, (x, (WHL_RIM_Y + WHL_PEG_TOP) / 2, z), "y", 0.0045, WHL_PEG_TOP - WHL_RIM_Y, 8, 1)
        cap = bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=4, radius=0.0055)
        bmesh.ops.translate(bm, verts=cap["verts"], vec=G(x, WHL_PEG_TOP, z))
        for f in {f for v in cap["verts"] for f in v.link_faces}:
            f.material_index = 1
    gcyl(bm, (0, WHL_FACE_Y + 0.006, 0), "y", 0.055, 0.012, 24, 1)              # hub
    gcyl(bm, (0, WHL_FACE_Y + 0.016, 0), "y", 0.03, 0.01, 16, 1)
    sph = bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=6, radius=0.016)
    bmesh.ops.translate(bm, verts=sph["verts"], vec=G(0, WHL_FACE_Y + 0.022, 0))
    for f in {f for v in sph["verts"] for f in v.link_faces}:
        f.material_index = 1
    wheel = new_obj("Wheel", bm, (wood, brass))

    # the face: rings of quads with polar UVs (each quad has its own UVs, so the seam is clean)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    seg, rings = 180, 4
    radii = [0.05 + (WHL_R - 0.05) * i / rings for i in range(rings + 1)]
    for i in range(seg):
        a0, a1 = 2 * math.pi * i / seg, 2 * math.pi * (i + 1) / seg
        for j in range(rings):
            r0, r1 = radii[j], radii[j + 1]
            pts = [(r0, a0), (r1, a0), (r1, a1), (r0, a1)]
            vs = [bm.verts.new(G(r * math.sin(a), WHL_FACE_Y, r * math.cos(a))) for r, a in pts]
            f = bm.faces.new(vs)
            for loop, (r, a) in zip(f.loops, pts):
                loop[uv].uv = (a / (2 * math.pi), r / WHL_R)
    bm.normal_update()
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)   # share corners; UVs stay per face
    face_ob = new_obj("WheelFace", bm, (face,))

    # the flipper: a pinball flipper - a round end at the pivot tapering to a small round tip that points at
    # the centre (-Z) - ivory, with a red rubber band round its edge and a brass cap on the pivot
    bm = bmesh.new()

    def hull(pts):
        pts = sorted(set(pts))
        def half(seq):
            out = []
            for q in seq:
                while len(out) >= 2 and (out[-1][0] - out[-2][0]) * (q[1] - out[-2][1]) - (out[-1][1] - out[-2][1]) * (q[0] - out[-2][0]) <= 0:
                    out.pop()
                out.append(q)
            return out
        lo, hi = half(pts), half(list(reversed(pts)))
        return lo[:-1] + hi[:-1]

    def outline(grow):
        pts = []
        for k in range(32):
            a = 2 * math.pi * k / 32
            for cz, rr in ((0.0, FLIP_R0), (-FLIP_LEN, FLIP_R1)):
                pts.append((round((rr + grow) * math.cos(a), 6), round(cz + (rr + grow) * math.sin(a), 6)))
        return hull(pts)

    def prism(poly, y0, y1, mat):
        top = [bm.verts.new(G(x, y1, z)) for x, z in poly]
        bot = [bm.verts.new(G(x, y0, z)) for x, z in poly]
        made = [bm.faces.new(top), bm.faces.new(list(reversed(bot)))]
        n = len(poly)
        for k in range(n):
            made.append(bm.faces.new((bot[k], bot[(k + 1) % n], top[(k + 1) % n], top[k])))
        for f in made:
            f.material_index = mat
        return made

    h = 0.016
    prism(outline(0.0), -h / 2, h / 2, 0)                      # ivory body
    prism(outline(0.0018), -0.0035, 0.0035, 1)                 # red rubber band round the edge
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    gcyl(bm, (0, h / 2 + 0.002, 0), "y", 0.006, 0.004, 12, 2)  # brass cap on the pivot
    ivory = material("FlipperBody", color=(0.42, 0.37, 0.3), rough=0.85)
    flip = new_obj("Flipper", bm, (ivory, leather, brass))
    flip.location = G(*WHL_PIVOT)
    return [base, wheel, face_ob, flip]


# ---------------------------------------------------------------------- 21's Ante Chips
CHIP_R = 0.032          # a casino chip, at the cards' scale (keep in step with twenty_one_station.gd)
CHIP_H = 0.0075
CHIPS = [  # value, body colour (linear: these read as deep casino colours under the lamp), notch / print, metal
    (5, (0.3, 0.003, 0.005), (0.9, 0.88, 0.82), 0.0),
    (25, (0.004, 0.085, 0.014), (0.9, 0.88, 0.82), 0.0),
    (100, (0.0015, 0.0015, 0.002), (0.9, 0.88, 0.82), 0.0),
    (500, (0.045, 0.002, 0.13), (0.9, 0.88, 0.82), 0.0),
    (1000, (1.0, 0.7, 0.2), (0.01, 0.01, 0.01), 1.0),
]


def _text_mesh(bm, text, size, y, mat):
    """Flat raised lettering, centred on the chip's top (Godot +Y), reading from +Z (the player's side)."""
    cu = bpy.data.curves.new("t", type="FONT")
    cu.body = text
    cu.size = size
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.extrude = 0.0004
    cu.offset = 0.00035     # thicker strokes, so the value reads at a distance
    cu.body = text
    ob = bpy.data.objects.new("t", cu)
    bpy.context.scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    me = ob.evaluated_get(dg).to_mesh()
    tb = bmesh.new()
    tb.from_mesh(me)
    # Blender text lies in XY (Z up = Godot +Y): lift it onto the top face
    for v in tb.verts:
        v.co.z += y + 0.0004
    for f in tb.faces:
        f.material_index = mat
    tmp = bpy.data.meshes.new("tmp")
    tb.to_mesh(tmp)
    tb.free()
    bm.from_mesh(tmp)
    ob.evaluated_get(dg).to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)
    bpy.data.meshes.remove(tmp)


def build_ante_chips():
    """Chip5, Chip25, Chip100, Chip500, Chip1000: each at the origin, flat (Godot Y up), its value on top.
    Body, white (black on the gold chip) notches round the edge and onto both faces, a printed ring, raised value."""
    objs = []
    for value, body, notch, metal in CHIPS:
        bm = bmesh.new()
        gcyl(bm, (0, 0, 0), "y", CHIP_R, CHIP_H, 48, 0)
        # eight notches: blocks on the rim, wrapping a little onto the top and bottom
        for k in range(8):
            a = 2 * math.pi * k / 8
            v = gbox(bm, 0, 0, 0, 0.0115, CHIP_H + 0.0006, 0.007, 1)
            vs = list({vv for f in v for vv in f.verts})
            rot = __import__("mathutils").Matrix.Rotation(a, 3, "Z")
            bmesh.ops.translate(bm, verts=vs, vec=Vector((0, -(CHIP_R - 0.0028), 0)))
            bmesh.ops.rotate(bm, verts=vs, cent=(0, 0, 0), matrix=rot)
        # printed ring on both faces, inside the notches
        _ring(bm, CHIP_R * 0.7, CHIP_R * 0.73, -CHIP_H / 2 - 0.0002, CHIP_H / 2 + 0.0002, 48, 1)
        label = "$%d" % value
        _text_mesh(bm, label, {2: 0.024, 3: 0.021, 4: 0.0175, 5: 0.0142}[len(label)], CHIP_H / 2, 1)
        # clay chips are matte: the lamp is straight overhead, and a shine turns dark chips brown
        mats = (material("ChipBody%d" % value, color=body, rough=0.25 if metal else 1.0, metal=metal),
                material("ChipNotch%d" % value, color=notch, rough=0.55))
        objs.append(new_obj("Chip%d" % value, bm, mats))
    return objs


def main():
    reset()
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    builds = {
        "table_segment": build_table,
        "table_segment_rot": build_table_rot,
        "coin": build_coin,
        "card": build_card,
        "lamp": build_lamp,
        "man": build_man,
        "d6": build_d6,
        "d20": build_d20,
        "dice_tray": build_tray,
        "bones_tray": build_bones_tray,
        "yacht_tray": build_yacht_tray,
        "bones_counter": build_bones_counter,
        "collection_tray": build_collection_tray,
        "the_wheel": build_wheel,
        "ante_chips": build_ante_chips,
    }
    # build only some:  blender ... --python build_props.py -- bones_tray
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if only:
        builds = {k: v for k, v in builds.items() if k in only}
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
    if not only:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)


main()
