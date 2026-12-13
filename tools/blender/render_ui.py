"""Renders 2D interface art from small Blender scenes, in the same wood + felt + brass style as the props.

Usage:  blender --background --factory-startup --python tools/blender/render_ui.py
Writes art/ui/*.png. 1 Blender unit = 1 texture pixel; the game draws these at 3x with nearest filtering,
matching the 3D view's pixel size.

  collection_tray.png  the Card Collection's felt tray (like the dice tray, seen from above)
  scroll_track.png     the Collection's scroll rail (a groove in a wooden strip with brass caps)
  scroll_thumb.png     the brass slider that rides in it
"""
import math
import os

import bpy
import bmesh
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TEX = os.path.join(ROOT, "art", "textures")
OUT = os.path.join(ROOT, "art", "ui")

# Sizes in texture pixels (shown at 3x in game) - keep in step with scripts/ui/collection.gd
TRAY = (407, 216)
FRAME = 9
TRACK = (10, 176)
THUMB = (10, 18)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.film_transparent = True
    sc.render.filter_size = 0.0
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("W")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.32, 0.26, 0.2, 1)
    bg.inputs[1].default_value = 0.6


def material(name, image=None, color=(0.8, 0.8, 0.8), rough=0.7, metal=0.0, uv_scale=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if image:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(os.path.join(TEX, image))
        tex.interpolation = "Closest"
        coord = nt.nodes.new("ShaderNodeTexCoord")
        mapping = nt.nodes.new("ShaderNodeMapping")
        mapping.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
        nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])
        nt.links.new(mapping.outputs["Vector"], tex.inputs["Vector"])
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*color, 1)
    return m


def box(name, x0, y0, x1, y1, z0, z1, mat, bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector(((x0 + x1) / 2 + v.co.x * (x1 - x0), (y0 + y1) / 2 + v.co.y * (y1 - y0), (z0 + z1) / 2 + v.co.z * (z1 - z0)))
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.verts[0].co.z > z1 - 0.01 and e.verts[1].co.z > z1 - 0.01],
                        offset=bevel, segments=1, affect="EDGES")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(mat)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def lights():
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.2
    sun.data.color = (1.0, 0.86, 0.66)
    sun.data.angle = math.radians(2)
    # light from the top-left (screen), so the frame throws a shadow onto the felt along its top and left
    sun.rotation_euler = (math.radians(-38), math.radians(-30), 0)
    bpy.context.scene.collection.objects.link(sun)


def render(name, w, h):
    sc = bpy.context.scene
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(w, h)
    cam.data.clip_end = 500
    cam.location = (w / 2, h / 2, 200)
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.resolution_percentage = 100
    sc.render.filepath = os.path.join(OUT, name)
    bpy.ops.render.render(write_still=True)
    print("rendered", name)


def collection_tray():
    reset()
    lights()
    w, h = TRAY
    wood = material("Wood", image="wood_planks.png", rough=0.8, uv_scale=1 / 48)
    felt = material("Felt", image="felt.png", rough=1.0, uv_scale=1 / 32)
    trim = material("Trim", color=(0.12, 0.07, 0.04), rough=0.9)
    brass = material("Brass", color=(0.78, 0.56, 0.2), rough=0.35, metal=0.5)
    box("Felt", FRAME - 2, FRAME - 2, w - FRAME + 2, h - FRAME + 2, -1, 0, felt)
    f = FRAME
    box("FrameB", 0, 0, w, f, 0, 9, wood, bevel=2)
    box("FrameT", 0, h - f, w, h, 0, 9, wood, bevel=2)
    box("FrameL", 0, f, f, h - f, 0, 9, wood, bevel=2)
    box("FrameR", w - f, f, w, h - f, 0, 9, wood, bevel=2)
    # a dark lip where the frame meets the felt
    box("LipB", f, f, w - f, f + 1, 0, 0.5, trim)
    box("LipT", f, h - f - 1, w - f, h - f, 0, 0.5, trim)
    box("LipL", f, f, f + 1, h - f, 0, 0.5, trim)
    box("LipR", w - f - 1, f, w - f, h - f, 0, 0.5, trim)
    # brass corner plates
    for cx, cy in ((0, 0), (w - 11, 0), (0, h - 11), (w - 11, h - 11)):
        box("Corner", cx, cy, cx + 11, cy + 11, 9, 9.8, brass, bevel=1.5)
    render("collection_tray.png", w, h)


def scroll_parts():
    reset()
    lights()
    wood = material("Wood", image="wood_planks.png", rough=0.8, uv_scale=1 / 48)
    groove = material("Groove", color=(0.06, 0.035, 0.02), rough=1.0)
    brass = material("Brass", color=(0.78, 0.56, 0.2), rough=0.35, metal=0.5)
    w, h = TRACK
    # two wooden sides with a dark groove between them
    box("RailL", 0, 0, 3.5, h, 0, 5, wood, bevel=0.8)
    box("RailR", w - 3.5, 0, w, h, 0, 5, wood, bevel=0.8)
    box("Groove", 3.5, 0, w - 3.5, h, 0, 1, groove)
    box("CapB", 0, 0, w, 4, 0, 5.8, brass, bevel=0.8)
    box("CapT", 0, h - 4, w, h, 0, 5.8, brass, bevel=0.8)
    render("scroll_track.png", w, h)

    reset()
    lights()
    brass = material("Brass", color=(0.82, 0.6, 0.22), rough=0.3, metal=0.5)
    dark = material("Grip", color=(0.25, 0.16, 0.06), rough=0.6)
    w, h = THUMB
    box("Thumb", 0, 0, w, h, 0, 4, brass, bevel=1.5)
    for y in (6, 9, 12):
        box("Grip", 2, y, w - 2, y + 1, 4, 4.3, dark)
    render("scroll_thumb.png", w, h)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    collection_tray()
    scroll_parts()
