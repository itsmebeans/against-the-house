class_name SpeechBubble
extends PanelContainer
## The man's speech bubble. say(lines) shows them one at a time; click / Space / E to continue.
## Text comes from the spreadsheet's Dialogue tab ([placeholder] until written).

signal finished

## Returns the screen position the bubble should point at (set by main.gd).
var anchor_func: Callable
var _lines: Array = []
var _label: Label
var _more: Label
var _typing: Tween


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UiKit.panel_style(Color(0.93, 0.89, 0.8, 0.97), Color(0.1, 0.07, 0.05))
	style.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(320, 0)
	var v := VBoxContainer.new()
	add_child(v)
	_label = UiKit.label("", 19, Color(0.1, 0.07, 0.05))
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_label.custom_minimum_size = Vector2(300, 0)
	v.add_child(_label)
	_more = UiKit.label("click to continue", 12, Color(0.4, 0.3, 0.25))
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_more)
	gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			advance())


func _process(_d: float) -> void:
	if visible and anchor_func.is_valid():
		var p: Vector2 = anchor_func.call()
		var vp := get_viewport_rect().size
		position = Vector2(clampf(p.x, 10, vp.x - size.x - 10), clampf(p.y - size.y, 10, vp.y - size.y - 10))


func _unhandled_input(ev: InputEvent) -> void:
	if visible and (ev.is_action_pressed("action") or ev.is_action_pressed("ui_accept")):
		advance()
		get_viewport().set_input_as_handled()


func say(lines: Array) -> void:
	_lines = lines.duplicate()
	visible = true
	_next()


func say_trigger(trigger: String) -> void:
	say(Data.lines(trigger))


func is_talking() -> bool:
	return visible


func advance() -> void:
	if _typing and _typing.is_running():
		_typing.kill()
		_label.visible_ratio = 1.0
		return
	_next()


func _next() -> void:
	if _lines.is_empty():
		visible = false
		finished.emit()
		return
	_label.text = str(_lines.pop_front())
	_label.visible_ratio = 0.0
	_typing = create_tween()
	_typing.tween_property(_label, "visible_ratio", 1.0, clampf(_label.text.length() * 0.025, 0.15, 1.6))
