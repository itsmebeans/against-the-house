class_name SpeechBubble
extends PanelContainer
## The man's speech bubble. say(lines) shows them one at a time; click / Space / E to continue.
## Text comes from the spreadsheet's Dialogue tab ([placeholder] until written).

signal finished

## Returns the screen position the bubble should point at (set by main.gd).
var anchor_func: Callable
var _lines: Array = []
var _label: RichTextLabel
var _more: Label
var _typing: Tween
var lines_shown := 0    # for the tests: Play (DEBUG) must never show one


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UiKit.panel_style(Color(0.93, 0.89, 0.8, 0.97), Color(0.1, 0.07, 0.05))
	style.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(320, 0)
	var v := VBoxContainer.new()
	add_child(v)
	# rich text so lines can use <i>italics</i> (written that way in the Dialogue tab)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_label.custom_minimum_size = Vector2(300, 0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("default_color", Color(0.1, 0.07, 0.05))
	_label.add_theme_font_size_override("normal_font_size", 19)
	_label.add_theme_font_size_override("italics_font_size", 19)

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
	if GameState.debug:   # Play (DEBUG): no dialogue
		finished.emit.call_deferred()
		return
	_lines = lines.duplicate()
	visible = true
	_next()


func say_trigger(trigger: String) -> void:
	say(Data.lines(trigger))


## Drops whatever he was saying (e.g. his shop greeting when you open a pack).
func stop() -> void:
	if visible:
		_lines.clear()
		visible = false
		finished.emit()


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
	if not _label.has_theme_font_override("italics_font"):
		# a slanted copy of the font the bubble actually uses (only known once it's in the tree)
		var italic := FontVariation.new()
		italic.base_font = _label.get_theme_font("normal_font")
		italic.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.24, 1), Vector2.ZERO)
		_label.add_theme_font_override("italics_font", italic)
	lines_shown += 1
	if not _label.has_theme_font_override("bold_font"):
		var bold := FontVariation.new()
		bold.base_font = _label.get_theme_font("normal_font")
		bold.variation_embolden = 0.9
		_label.add_theme_font_override("bold_font", bold)
		_label.add_theme_font_size_override("bold_font_size", 19)
	# <i>italics</i> from the Dialogue tab; suit names bold and in their colour
	_label.text = UiKit.suit_bbcode(str(_lines.pop_front()).replace("<i>", "[i]").replace("</i>", "[/i]"))
	_label.visible_ratio = 0.0
	_typing = create_tween()
	_typing.tween_property(_label, "visible_ratio", 1.0, clampf(_label.get_parsed_text().length() * 0.035, 0.15, 1.6))
