class_name CollectionTray3D
extends Node3D
## The Card Collection as a thing in the room: a mahogany-framed felt tray (art/models/collection_tray.glb)
## held in front of you, below the table's near edge, facing you when you look down. The CollectionScreen
## is drawn into a texture (a SubViewport) on its felt; the mouse is passed through to it (forward()), so
## clicking, the wheel and the scroll rail work as before. It slides up into view when you look down and
## back out of sight when you look up.
## Placed relative to the player rig and the Collection camera pose (World.EYE + 0.12 z, pitch -72, fov 62):
## the table's near edge stays visible at the top of the screen, the Cash display sits between that edge
## and the top of the tray.

const INNER := Vector2(0.80, 0.80 * 510.0 / 1221.0)   # felt size - build_props.py COLL_W / COLL_D
const RES := 2                                        # texture pixels per collection pixel
const CAM_POS := Vector3(0, 1.42, 1.12)               # World.EYE + the Collection view's 0.12 z
const PITCH := -72.0
const BELOW := 6.6                                    # the tray's centre sits this many degrees below the view's
const DIST := 0.48                                    # from the camera to the tray's centre
const SHOW_TIME := 0.45

var screen: CollectionScreen
var viewport: SubViewport
var _quad: MeshInstance3D
var _home: Transform3D
var _away: Transform3D
var _tween: Tween
var shown := false


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(CollectionScreen.SIZE_PX * RES)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.gui_embed_subwindows = true
	add_child(viewport)
	var holder := Control.new()
	holder.theme = UiKit.make_theme()
	holder.size = CollectionScreen.SIZE_PX
	holder.scale = Vector2.ONE * RES
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(holder)
	screen = CollectionScreen.new()
	holder.add_child(screen)

	add_child(Props.spawn("res://art/models/collection_tray.glb"))
	_quad = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = INNER
	_quad.mesh = pm
	_quad.position = Vector3(0, 0.0125, 0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = viewport.get_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# drawn at a fixed brightness just under the bloom threshold: lit, white cards were bright enough
	# for the scene's glow to put a halo round them. A warm tint keeps it in the lamplight.
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.9, 0.84, 0.76)
	_quad.material_override = m
	add_child(_quad)
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.85, 0.65)
	fill.light_energy = 0.9
	fill.omni_range = 1.0
	fill.position = Vector3(0, 0.4, -0.25)
	add_child(fill)

	# facing the camera: +Y toward it, -Z toward the top of the screen
	var a := deg_to_rad(PITCH - BELOW)
	var dir := Vector3(0, sin(a), -cos(a))
	var y := -dir
	var x := Vector3.RIGHT
	var z := x.cross(y)
	_home = Transform3D(Basis(x, y, z), CAM_POS + dir * DIST)
	_away = _home.translated(Vector3(0, -0.45, 0.25))   # down out of view, toward you
	transform = _away
	visible = false


## Slides into view (true) or away (false).
func set_shown(on: bool, dur := SHOW_TIME) -> void:
	if on == shown:
		return
	shown = on
	if _tween:
		_tween.kill()
	if on:
		visible = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_tween = create_tween()
	_tween.tween_property(self, "transform", _home if on else _away, maxf(dur, 0.01)) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if on else Tween.EASE_IN)
	if not on:
		_tween.tween_callback(func():
			visible = false
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED)


## Screen point (3D viewport coords) -> a point on the collection, or (-1, -1) if it misses the felt.
func screen_to_collection(cam: Camera3D, vp_pos: Vector2) -> Vector2:
	var origin := cam.project_ray_origin(vp_pos)
	var ray := cam.project_ray_normal(vp_pos)
	var gt := _quad.global_transform
	var plane := Plane(gt.basis.y.normalized(), gt.origin)
	var hit: Variant = plane.intersects_ray(origin, ray)
	if hit == null:
		return Vector2(-1, -1)
	var local: Vector3 = gt.affine_inverse() * (hit as Vector3)
	var uv := Vector2(local.x / INNER.x + 0.5, local.z / INNER.y + 0.5)
	if uv.x < 0 or uv.x > 1 or uv.y < 0 or uv.y > 1:
		return Vector2(-1, -1)
	return uv * CollectionScreen.SIZE_PX


## Passes a mouse event to the collection. Returns true if it landed on the tray.
func forward(ev: InputEvent, cam: Camera3D, vp_pos: Vector2) -> bool:
	if not shown or not (ev is InputEventMouse):
		return false
	var p := screen_to_collection(cam, vp_pos)
	var inside := p.x >= 0
	var e: InputEventMouse = ev.duplicate()
	var px := p * RES if inside else Vector2(-100, -100)
	e.position = px
	e.global_position = px
	viewport.push_input(e, true)
	return inside


## The card under the mouse, for the hover panel (main.gd shows it on screen).
func hovered_card(cam: Camera3D, vp_pos: Vector2) -> String:
	if not shown or (_tween and _tween.is_running()):
		return ""
	var p := screen_to_collection(cam, vp_pos)
	return screen.card_at(p * RES) if p.x >= 0 else ""


## Where a card is on the screen (3D viewport coords), e.g. for the tests' clicks.
func card_screen_pos(cam: Camera3D, id: String) -> Vector2:
	var v: Control = screen._views.get(id)
	if v == null:
		return Vector2.ZERO
	var c := v.get_global_rect().get_center() / (CollectionScreen.SIZE_PX * RES) - Vector2(0.5, 0.5)
	var world := _quad.global_transform * Vector3(c.x * INNER.x, 0, c.y * INNER.y)
	return cam.unproject_position(world)
