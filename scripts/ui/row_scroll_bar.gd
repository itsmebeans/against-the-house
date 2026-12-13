class_name RowScrollBar
extends Control
## The Collection's scroll rail (Blender art: a grooved wooden strip with brass caps, and a brass slider).
## It only ever sits on whole rows: click the rail or drag the slider and it snaps to the nearest row.

signal index_requested(index: int)

const PX := 3
const SIZE := Vector2(10, 132) * PX   # 3 rows tall (render_ui.py TRACK)
const THUMB := Vector2(10, 18) * PX
const CAP := 4 * PX            # brass caps at each end of the rail

var _thumb: TextureRect
var _index := 0
var _max := 0
var _dragging := false
var _thumb_tween: Tween


func _ready() -> void:
	size = SIZE
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(_tex("res://art/ui/scroll_track.png", SIZE))
	_thumb = _tex("res://art/ui/scroll_thumb.png", THUMB)
	add_child(_thumb)


func _tex(path: String, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = load(path)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size = sz
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _travel() -> float:
	return SIZE.y - CAP * 2 - THUMB.y


func _thumb_y(i: int) -> float:
	return CAP + (0.0 if _max == 0 else _travel() * float(i) / float(_max))


func set_state(index: int, max_index: int) -> void:
	_index = index
	_max = max_index
	visible = _max > 0
	if _thumb_tween:
		_thumb_tween.kill()
	_thumb_tween = create_tween()
	_thumb_tween.tween_property(_thumb, "position:y", _thumb_y(index), 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## The row whose slider position is nearest to y (the slider's centre).
func _index_at(y: float) -> int:
	if _max == 0:
		return 0
	var k := (y - CAP - THUMB.y / 2.0) / _travel()
	return clampi(roundi(k * _max), 0, _max)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_dragging = ev.pressed
		if ev.pressed:
			index_requested.emit(_index_at(ev.position.y))
		accept_event()
	elif ev is InputEventMouseMotion and _dragging:
		var i := _index_at(ev.position.y)
		if i != _index:
			index_requested.emit(i)
		accept_event()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		index_requested.emit(_index + (-1 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
		accept_event()
