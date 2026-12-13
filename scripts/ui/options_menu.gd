class_name OptionsMenu
extends PanelContainer
## Options, opened from the title screen or the pause menu. Changes apply straight away.

signal closed

var _rows: Dictionary = {}   # option key -> its row control (to enable/disable)
var _size_pick: OptionButton


func _ready() -> void:
	custom_minimum_size = Vector2(560, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	v.add_child(UiKit.label("OPTIONS", 28, UiKit.GOLD))
	v.add_child(_section("Screen"))

	var modes := OptionButton.new()
	for m in Settings.MODES:
		modes.add_item(Settings.MODE_NAMES[m])
	modes.selected = Settings.MODES.find(Settings.display_mode)
	modes.item_selected.connect(func(i): Settings.set_option("display_mode", Settings.MODES[i]))
	v.add_child(_row("Display mode", modes, "display_mode"))

	_size_pick = OptionButton.new()
	_fill_sizes()
	_size_pick.item_selected.connect(func(i): Settings.set_option("window_size", _size_pick.get_item_metadata(i)))
	v.add_child(_row("Window size", _size_pick, "window_size"))

	if DisplayServer.get_screen_count() > 1:
		var screens := OptionButton.new()
		for i in DisplayServer.get_screen_count():
			var s := DisplayServer.screen_get_size(i)
			screens.add_item("Screen %d  (%dx%d)" % [i + 1, s.x, s.y])
		screens.selected = DisplayServer.window_get_current_screen()
		screens.item_selected.connect(func(i): Settings.set_option("screen", i))
		v.add_child(_row("Monitor", screens, "screen"))

	var vs := CheckButton.new()
	vs.button_pressed = Settings.vsync
	vs.toggled.connect(func(on): Settings.set_option("vsync", on))
	v.add_child(_row("VSync", vs, "vsync"))

	var fps := OptionButton.new()
	for f in Settings.FPS_LIMITS:
		fps.add_item("Unlimited" if f == 0 else str(f))
	fps.selected = maxi(0, Settings.FPS_LIMITS.find(Settings.max_fps))
	fps.item_selected.connect(func(i): Settings.set_option("max_fps", Settings.FPS_LIMITS[i]))
	v.add_child(_row("Frame limit", fps, "max_fps"))

	var px := OptionButton.new()
	var px_keys: Array = Settings.PIXEL_SIZES.keys()
	for k in px_keys:
		px.add_item(Settings.PIXEL_SIZES[k])
	px.selected = px_keys.find(Settings.pixel_size)
	px.item_selected.connect(func(i): Settings.set_option("pixel_size", px_keys[i]))
	v.add_child(_row("Pixel size", px, "pixel_size"))

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(foot)
	foot.add_child(UiKit.button("Back  [Esc]", func(): closed.emit()))
	Settings.changed.connect(_refresh)
	_refresh()


func _section(text: String) -> Control:
	var l := UiKit.label(text.to_upper(), 15, UiKit.DIM)
	return l


func _row(text: String, control: Control, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := UiKit.label(text, 18)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	control.custom_minimum_size = Vector2(240, 0)
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.focus_mode = Control.FOCUS_NONE
	row.add_child(control)
	_rows[key] = row
	return row


func _fill_sizes() -> void:
	_size_pick.clear()
	var sel := 0
	var sizes: Array = Settings.fitting_sizes()
	for i in sizes.size():
		var s: Vector2i = sizes[i]
		_size_pick.add_item("%d x %d" % [s.x, s.y])
		_size_pick.set_item_metadata(i, s)
		if s == Settings.window_size:
			sel = i
	_size_pick.selected = sel


## Window size only matters in Windowed mode.
func _refresh() -> void:
	var windowed := Settings.display_mode == "windowed"
	_size_pick.disabled = not windowed
	_rows["window_size"].modulate.a = 1.0 if windowed else 0.45


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("back"):
		closed.emit()
		get_viewport().set_input_as_handled()
