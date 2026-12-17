class_name Hud
extends Control
## Always-on interface: currencies, escape goal, station panel, side arrows and view buttons.

signal step_requested(dir: int)
signal jump_requested(index: int)
signal nav_requested(dir: String)   # the up / down arrow buttons: same as W / S

const HOLD_TIME := 0.35

var world: World
var _currency_box: HBoxContainer
var _currency_labels: Dictionary = {}
var _currency_slots: Dictionary = {}
var _goal_label: Label
var _goal_bar: ProgressBar
var _station_panel: PanelContainer
var _station_title: Label
var _station_rows: GridContainer
var _station_hint: Label
var _arrows: Array[Button] = []
var _jump_menu: PanelContainer
var _hold_dir := 0
var _hold_t := 0.0
var _hold_opened := false
var _nav_up: Button
var _nav_down: Button
## main.gd's nav_state(): {up: bool, down: bool} - which of the up / down arrows apply right now.
var nav_state_func: Callable


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_currencies()
	_build_goal()
	_build_station_panel()
	_build_arrows()
	GameState.currency_changed.connect(func(_i, _v): _refresh_currencies())
	GameState.state_reset.connect(_refresh_currencies)
	_refresh_currencies()


func _process(delta: float) -> void:
	if nav_state_func.is_valid() and _nav_up:
		var st: Dictionary = nav_state_func.call()
		_nav_up.visible = st.up
		_nav_down.visible = st.down
	if _hold_dir != 0 and not _hold_opened:
		_hold_t += delta
		if _hold_t >= HOLD_TIME:
			_hold_opened = true
			_open_jump_menu(_hold_dir)


# ------------------------------------------------------------------ build
func _build_currencies() -> void:
	var p := PanelContainer.new()
	p.position = Vector2(14, 12)
	add_child(p)
	_currency_box = HBoxContainer.new()
	_currency_box.add_theme_constant_override("separation", 18)
	p.add_child(_currency_box)
	add_child(CashDisplay.new())   # cash has its own big counter
	for id in Data.currencies:
		if id == "cash":
			continue
		var slot := HBoxContainer.new()
		slot.add_theme_constant_override("separation", 6)
		slot.tooltip_text = "%s - %s" % [Data.currencies[id].name, Data.currencies[id].purpose]
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		slot.add_child(UiKit.icon(Data.currency_icon(id), 26, UiKit.currency_tint(id)))
		var l := UiKit.label("0", 20)
		slot.add_child(l)
		_currency_box.add_child(slot)
		_currency_labels[id] = l
		_currency_slots[id] = slot


func _build_goal() -> void:
	var box := VBoxContainer.new()
	UiKit.anchor(box, 0.5, 0.0, Vector2(0, 12), Control.GROW_DIRECTION_BOTH)
	box.custom_minimum_size = Vector2(300, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_goal_label = UiKit.label("", 14, UiKit.DIM)
	_goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_goal_label)
	_goal_bar = ProgressBar.new()
	_goal_bar.custom_minimum_size = Vector2(300, 6)
	_goal_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.03, 0.02, 0.8)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiKit.GOLD
	_goal_bar.add_theme_stylebox_override("background", bg)
	_goal_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_goal_bar)


func _build_station_panel() -> void:
	_station_panel = PanelContainer.new()
	# bottom-right, inside the safe zones (the Ace of Hearts in your hand is bottom-left)
	UiKit.anchor(_station_panel, 1.0, 1.0, Vector2(-UiKit.SAFE_RIGHT, -UiKit.SAFE_BOTTOM),
			Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	_station_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_station_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_station_panel.add_child(v)
	_station_title = UiKit.label("", 22, UiKit.GOLD)
	v.add_child(_station_title)
	_station_rows = GridContainer.new()
	_station_rows.columns = 4
	_station_rows.add_theme_constant_override("h_separation", 18)
	v.add_child(_station_rows)
	_station_hint = UiKit.label("", 13, UiKit.DIM)
	# long close-up hints wrap, so the panel stays narrow
	_station_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_station_hint.custom_minimum_size = Vector2(340, 0)
	v.add_child(_station_hint)


func _build_arrows() -> void:
	for dir in [-1, 1]:
		var b := Button.new()
		b.text = "<" if dir < 0 else ">"
		b.add_theme_font_size_override("font_size", 34)
		b.custom_minimum_size = Vector2(46, 110)
		b.tooltip_text = "Click: next game.  Hold: list every game this way."
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if dir < 0:
			UiKit.anchor(b, 0.0, 0.5, Vector2(12, 0), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH)
		else:
			UiKit.anchor(b, 1.0, 0.5, Vector2(-12, 0), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BOTH)
		b.button_down.connect(_on_arrow_down.bind(dir))
		b.button_up.connect(_on_arrow_up.bind(dir))
		add_child(b)
		_arrows.append(b)
	# up (W): lean in to the game / back from the Collection; down (S): step back / look down at the Collection
	for d in ["up", "down"]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(110, 40)
		# the side arrows' ">" turned to point up / down, so all four match
		var glyph := Label.new()
		glyph.text = ">"
		glyph.add_theme_font_size_override("font_size", 34)
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.size = Vector2(40, 40)
		glyph.position = Vector2(35, 0)
		glyph.pivot_offset = Vector2(20, 20)
		glyph.rotation = -PI / 2 if d == "up" else PI / 2
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(glyph)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.focus_mode = Control.FOCUS_NONE
		if d == "up":
			UiKit.anchor(b, 0.5, 0.0, Vector2(0, 58), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
		else:
			UiKit.anchor(b, 0.5, 1.0, Vector2(0, -12), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
		b.pressed.connect(func(): nav_requested.emit(d))
		b.visible = false
		add_child(b)
		if d == "up":
			_nav_up = b
		else:
			_nav_down = b


# ------------------------------------------------------------------ refresh
func _refresh_currencies() -> void:
	for id in _currency_labels:
		var v := GameState.get_currency(id)
		var show := bool(Data.currencies[id].get("always_show", false)) or not is_zero_approx(v)
		_currency_slots[id].visible = show
		var l: Label = _currency_labels[id]
		l.text = ("$" if id == "cash" else "") + Data.format_amount(v)
		l.add_theme_color_override("font_color", UiKit.BAD if v < 0 else UiKit.INK)
	var goal := Data.cfg_f("win_cash", 1000000.0)
	var cash := GameState.get_currency("cash")
	_goal_label.text = "ESCAPE   $%s / $%s" % [Data.format_amount(cash), Data.format_amount(goal)]
	_goal_bar.value = clampf(cash / goal * 100.0, 0.0, 100.0)


func refresh_station() -> void:
	var s := world.current_station() if world else null
	# off the table (looking down at the Collection, up at the shop) the station's panel and arrows stay hidden
	var on_table := world != null and (world.view == World.View.TABLE or world.view == World.View.FOCUS)
	_station_panel.visible = s != null and s.show_panel() and on_table
	if s == null:
		return
	_station_title.text = s.display_name().to_upper()
	for ch in _station_rows.get_children():
		ch.queue_free()
	var rows := s.get_info()
	_station_rows.columns = 2
	for row in rows:
		# optional third item: the card behind this value -> its rank and suit before the name, once owned
		if row.size() > 2 and GameState.get_copies(str(row[2])) > 0:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 6)
			h.add_child(UiKit.card_tag(str(row[2]), 15))
			h.add_child(UiKit.label(str(row[0]), 15, UiKit.DIM))
			_station_rows.add_child(h)
		else:
			_station_rows.add_child(UiKit.label(str(row[0]), 15, UiKit.DIM))
		_station_rows.add_child(UiKit.label(str(row[1]), 17))
	_station_hint.text = s.focus_hint() if s.focused else s.action_hint()
	_station_hint.visible = _station_hint.text != ""
	var n := world.stations.size()
	_arrows[0].visible = world.current > 0 and not s.focused and on_table
	_arrows[1].visible = world.current < n - 1 and not s.focused and on_table


## Close-up on a station: keep its panel (with the close-up hint), hide the side arrows.
func set_focus_ui() -> void:
	for a in _arrows:
		a.visible = false
	refresh_station()


func set_table_ui_visible(v: bool) -> void:
	_station_panel.visible = v and world != null and world.current_station() != null and world.current_station().show_panel()
	for a in _arrows:
		a.visible = v
	if v:
		refresh_station()


# ------------------------------------------------------------------ arrows + jump menu
func _on_arrow_down(dir: int) -> void:
	_hold_dir = dir
	_hold_t = 0.0
	_hold_opened = false


func _on_arrow_up(dir: int) -> void:
	if _hold_dir == dir and not _hold_opened:
		step_requested.emit(dir)
	_hold_dir = 0


func _open_jump_menu(dir: int) -> void:
	close_jump_menu()
	var targets: Array = []
	var i := world.current + dir
	while i >= 0 and i < world.stations.size():
		targets.append(i)
		i += dir
	if targets.is_empty():
		return
	_jump_menu = PanelContainer.new()
	add_child(_jump_menu)
	var v := VBoxContainer.new()
	_jump_menu.add_child(v)
	v.add_child(UiKit.label("Games to the " + ("left" if dir < 0 else "right"), 14, UiKit.DIM))
	for idx in targets:
		var gid := world.stations[idx].game_id
		v.add_child(UiKit.button(Data.game_name(gid), func():
			close_jump_menu()
			jump_requested.emit(idx)))
	v.add_child(UiKit.button("Cancel", close_jump_menu, 14))
	await get_tree().process_frame
	var vp := get_viewport_rect().size
	var x := 70.0 if dir < 0 else vp.x - 70.0 - _jump_menu.size.x
	_jump_menu.position = Vector2(x, vp.y * 0.5 - _jump_menu.size.y * 0.5)


func close_jump_menu() -> void:
	if is_instance_valid(_jump_menu):
		_jump_menu.queue_free()
	_jump_menu = null
