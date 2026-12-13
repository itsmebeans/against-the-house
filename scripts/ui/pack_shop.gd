class_name PackShop
extends Control
## The man's wares. Buying a pack shows its cards face down; click each to turn it over.

signal closed
signal bought(pack_id: String, cards: Array)
signal cannot_afford

var _list: HBoxContainer
var _opening: Control
var _reveal_row: HBoxContainer
var _done_btn: Button
var _pending: Array = []
var _shop_panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_panel = PanelContainer.new()
	UiKit.anchor(_shop_panel, 0.5, 1.0, Vector2(0, -16), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	_shop_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shop_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_shop_panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UiKit.label("PACK SHOP", 24, UiKit.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiKit.button("Back  [S]", func(): closed.emit()))
	_list = HBoxContainer.new()
	_list.add_theme_constant_override("separation", 12)
	v.add_child(_list)
	_build_opening()
	GameState.currency_changed.connect(func(_i, _v): if visible: refresh())
	GameState.pack_unlocked.connect(func(_p): refresh())
	GameState.state_reset.connect(refresh)
	refresh()


func refresh() -> void:
	for ch in _list.get_children():
		ch.queue_free()
	for pid in Data.packs_in_order():
		_list.add_child(_pack_tile(pid))


func _pack_tile(pid: String) -> Control:
	var p: Dictionary = Data.packs[pid]
	var tile := VBoxContainer.new()
	tile.add_theme_constant_override("separation", 4)
	tile.custom_minimum_size = Vector2(108, 0)
	var art := PanelContainer.new()
	art.custom_minimum_size = Vector2(108, 120)
	art.add_theme_stylebox_override("panel", UiKit.panel_style(_pack_color(pid), Color(0.08, 0.05, 0.04)))
	art.tooltip_text = str(p.get("notes", ""))
	tile.add_child(art)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(center)
	center.add_child(UiKit.icon(_pack_icon(pid), 56, _pack_icon_tint(pid)))
	var name_l := UiKit.label(str(p.name), 15)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.add_child(name_l)
	if pid not in GameState.unlocked_packs:
		tile.modulate = Color(1, 1, 1, 0.45)
		var by := Data.card(str(p.get("unlocked_by", "")))
		var lock := UiKit.label("Locked\n" + str(by.get("name", "?")), 13, UiKit.DIM)
		lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(lock)
		return tile
	var b := Button.new()
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(_buy.bind(pid))
	b.disabled = not GameState.can_buy_pack(pid)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for c in GameState.pack_cost(pid):
		var ic := UiKit.icon(Data.currency_icon(c[0]), 18, Color(1, 0.4, 0.4) if c[0] == "blood" else Color.WHITE)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		var l := UiKit.label(Data.format_amount(c[1]), 15)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(l)
	b.custom_minimum_size = Vector2(0, 34)
	b.add_child(row)
	tile.add_child(b)
	return tile


func _pack_color(pid: String) -> Color:
	if pid.begins_with("suited_") or pid.begins_with("minor_"):
		return Data.suit_color(pid.split("_")[1]).darkened(0.35)
	if pid == "major":
		return Color(0.2, 0.08, 0.4)
	return Color(0.82, 0.78, 0.7)


func _pack_icon(pid: String) -> Texture2D:
	if pid.begins_with("suited_") or pid.begins_with("minor_"):
		return load("res://art/icons/suits/%s.png" % pid.split("_")[1])
	if pid == "major":
		return load("res://art/icons/suits/major.png")
	return load("res://art/icons/suits/spades.png")


func _pack_icon_tint(pid: String) -> Color:
	if pid == "basic":
		return Color(0.25, 0.25, 0.28)
	if pid == "major":
		return Data.suit_color("major")
	return Color(1, 1, 1, 0.9)


func _buy(pid: String) -> void:
	if not GameState.can_buy_pack(pid):
		cannot_afford.emit()
		return
	var cards := GameState.buy_pack(pid)
	bought.emit(pid, cards)
	_show_opening(cards)


# ------------------------------------------------------------------ opening
func _build_opening() -> void:
	_opening = ColorRect.new()
	(_opening as ColorRect).color = Color(0, 0, 0, 0.78)
	_opening.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_opening.mouse_filter = Control.MOUSE_FILTER_STOP
	_opening.visible = false
	add_child(_opening)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	UiKit.anchor(v, 0.5, 0.5, Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	v.add_theme_constant_override("separation", 26)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_opening.add_child(v)
	var t := UiKit.label("Click a card to turn it over", 18, UiKit.DIM)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_reveal_row = HBoxContainer.new()
	_reveal_row.add_theme_constant_override("separation", 30)
	_reveal_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_reveal_row)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	v.add_child(btns)
	btns.add_child(UiKit.button("Reveal all", _reveal_all))
	_done_btn = UiKit.button("Done", func(): _opening.visible = false; refresh())
	btns.add_child(_done_btn)


func _show_opening(cards: Array) -> void:
	for ch in _reveal_row.get_children():
		ch.queue_free()
	_pending = cards.duplicate()
	for id in cards:
		var slot := VBoxContainer.new()
		slot.add_theme_constant_override("separation", 8)
		var cv := CardView.new(id, Vector2(120, 168))
		cv.setup(id, CardView.State.BACK)
		cv.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cv.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_reveal(cv))
		slot.add_child(cv)
		var name_l := UiKit.label(" ", 15)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.custom_minimum_size = Vector2(120, 0)
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD
		slot.add_child(name_l)
		_reveal_row.add_child(slot)
	_opening.visible = true
	_done_btn.disabled = true


func _reveal(cv: CardView) -> void:
	if cv.state != CardView.State.BACK:
		return
	cv.pivot_offset = cv.size * 0.5
	var t := cv.create_tween()
	t.tween_property(cv, "scale:x", 0.0, 0.12).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func():
		cv.setup(cv.card_id, CardView.State.OWNED)
		var name_l: Label = cv.get_parent().get_child(1)
		var n := GameState.get_copies(cv.card_id)
		name_l.text = "%s\n%s" % [Data.card(cv.card_id).name, "NEW!" if n == 1 else "copy %d/%d" % [n, Data.max_copies(cv.card_id)]]
		name_l.add_theme_color_override("font_color", UiKit.GOLD if n == 1 else UiKit.INK))
	t.tween_property(cv, "scale:x", 1.0, 0.12).set_trans(Tween.TRANS_SINE)
	_pending.erase(cv.card_id)
	if _pending.is_empty():
		_done_btn.disabled = false


func _reveal_all() -> void:
	for slot in _reveal_row.get_children():
		_reveal(slot.get_child(0))


func is_opening() -> bool:
	return _opening.visible
