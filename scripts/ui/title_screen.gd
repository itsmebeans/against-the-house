class_name TitleScreen
extends Control
## Title screen, drawn over the 3D room (the man waits behind it).

signal new_game_pressed
signal debug_pressed
signal options_pressed
signal quit_pressed

var _buttons: VBoxContainer
var _column: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# dark band down the left so the text reads over the room
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.015, 0.01, 0.0)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.material = _left_fade_material()
	add_child(shade)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_column = v
	UiKit.anchor(v, 0.0, 0.5, Vector2(90, 0), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH)
	add_child(v)
	for line in ["AGAINST", "THE HOUSE"]:
		var t := UiKit.label(line, 64, UiKit.GOLD)
		t.add_theme_constant_override("outline_size", 10)
		t.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02))
		v.add_child(t)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 36)
	v.add_child(gap)

	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 10)
	v.add_child(_buttons)
	_add("New Game", func(): new_game_pressed.emit())
	_add("Play (DEBUG)", func(): debug_pressed.emit())
	_add("Options", func(): options_pressed.emit())
	_add("Quit", func(): quit_pressed.emit())

	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.8)


func _add(text: String, cb: Callable) -> void:
	var b := UiKit.button(text, cb, 26)
	b.custom_minimum_size = Vector2(260, 0)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_buttons.add_child(b)


## Hides the title and buttons (while Options is open over it).
func set_menu_visible(v: bool) -> void:
	_column.visible = v


func _left_fade_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	COLOR = vec4(0.02, 0.015, 0.01, 0.85 * smoothstep(0.62, 0.0, UV.x));
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("action") and _column.visible:
		new_game_pressed.emit()
		get_viewport().set_input_as_handled()
