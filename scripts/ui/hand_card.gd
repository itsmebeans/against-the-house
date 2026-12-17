class_name HandCard
extends Control
## The Ace of Hearts held in your left hand: bottom-left of the screen, tilted, mostly below the edge.
## It's the real card model with its face (art/models/card.glb + art/textures/cards/a_hearts.png), lit and
## rendered in its own little scene (a SubViewport), like The Fool in the opening.
## Shown from the moment any aesthetic upgrade (an Ace) is owned, on every screen with the HUD. It sits
## lowered, inside the bottom safe zone (UiKit.SAFE_BOTTOM), everywhere except standing at the table, where
## it rises higher. Hover: a yellow border and it lifts a little. Click: the Aesthetics menu (pressed).

signal pressed

const CARD := "a_hearts"
const SIZE := Vector2(150, 210)
const X := 70.0
const SHOWN := 118.0                         # how much of the card is above the bottom edge, at the table
const SHOWN_LOW := UiKit.SAFE_BOTTOM - 14.0  # lowered: its highest (tilted) corner stays in the bottom safe zone
const HOVER_LIFT := 22.0
const HOVER_LIFT_LOW := 12.0
const TILT := 0.2          # radians, top leaning right, as a left hand holds it
const CARD_H := 0.125      # the card model's height (build_props.py build_card: 0.09 x 0.125)

var _holder: Control
var _border: Panel
var _raised := false
var _hover := false
var _tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder = Control.new()
	_holder.size = SIZE
	_holder.pivot_offset = Vector2(SIZE.x * 0.5, SIZE.y)
	_holder.rotation = TILT
	_holder.mouse_filter = Control.MOUSE_FILTER_STOP
	_holder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(_holder)
	_holder.add_child(_render())
	_border = Panel.new()                  # the yellow hover border
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0, 0, 0, 0)
	s.border_color = UiKit.GOLD
	s.set_border_width_all(4)
	s.set_expand_margin_all(3)
	_border.add_theme_stylebox_override("panel", s)
	_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_border.visible = false
	_holder.add_child(_border)
	_holder.mouse_entered.connect(func(): _set_hover(true))
	_holder.mouse_exited.connect(func(): _set_hover(false))
	_holder.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			pressed.emit()
			accept_event())
	resized.connect(func(): _place(false))
	GameState.card_changed.connect(func(_id, _c): _update_shown())
	GameState.state_reset.connect(_update_shown)
	_update_shown()
	_place(false)


## The card model, face on to an orthographic camera that frames it exactly, under a warm light.
func _render() -> SubViewportContainer:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.size = SIZE
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	box.add_child(vp)
	var card := Props.spawn(Props.CARD)
	Props.set_card_face(card, load("res://art/textures/cards/%s.png" % CARD))
	card.rotation = Vector3(PI / 2, 0, 0)   # lying flat face up -> standing, face toward the camera, top up
	vp.add_child(card)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = CARD_H
	cam.position = Vector3(0, 0, 0.5)
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()     # the table lamp's warm light, from the upper left
	sun.light_color = Color(1.0, 0.9, 0.75)
	sun.light_energy = 1.15
	sun.rotation = Vector3(-0.35, -0.3, 0)
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.47, 0.4)
	env.environment.ambient_light_energy = 0.6
	vp.add_child(env)
	return box


func _update_shown() -> void:
	visible = AestheticsMenu.any_unlocked()


## Standing at the table the card rises out of the bottom safe zone; anywhere else it's lowered into it.
func set_raised(on: bool) -> void:
	if on != _raised:
		_raised = on
		_place(true)


func is_raised() -> bool:
	return _raised


func _set_hover(on: bool) -> void:
	_hover = on
	_border.visible = on
	_place(true)


func _target_y() -> float:
	var shown := SHOWN if _raised else SHOWN_LOW
	if _hover:
		shown += HOVER_LIFT if _raised else HOVER_LIFT_LOW
	return size.y - shown


func _place(animate: bool) -> void:
	if _tween:
		_tween.kill()
	var to := Vector2(X, _target_y())
	if not animate or not is_inside_tree():
		_holder.position = to
		return
	_tween = create_tween()
	_tween.tween_property(_holder, "position", to, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func is_hovered() -> bool:
	return _hover
