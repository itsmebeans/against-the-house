class_name CollectionScreen
extends Control
## "Looking down": every card slot laid out on felt. Empty until discovered; dimmed until owned;
## gold pips show copies. Click a card to buy a copy with cardboard.

signal closed

const TRAY_TEX := preload("res://art/ui/collection_tray.png")
const PX := 3                       # the tray art is drawn at 3x, like the 3D view's pixels
const TRAY := Vector2(407, 216) * PX
const VISIBLE_ROWS := 4
const ROW_H := 132.0                # 4 rows fill the felt between the header and the bottom frame
const VIEW_POS := Vector2(36, 84)   # top-left of the row view inside the tray
const VIEW_W := 1100.0
const CARD := Vector2(72, 100)
const ROW_ICON := 40
const CARD_GAP := 8

var _views: Dictionary = {}   # card_id -> CardView
var _suit_icons: Dictionary = {}   # suit -> TextureRect at the start of its row
var _count_label: Label
var _hint: Label
var _strip: Control           # all rows stacked; moved up/down one row at a time
var _row_count := 0
var _row_index := 0
var _scroll_bar: RowScrollBar
var _scroll_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# the felt tray (rendered in Blender: tools/blender/render_ui.py), centred, a little below the top bar
	var tray := TextureRect.new()
	tray.texture = TRAY_TEX
	tray.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tray.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tray.stretch_mode = TextureRect.STRETCH_SCALE
	tray.custom_minimum_size = TRAY
	UiKit.anchor(tray, 0.5, 0.5, Vector2(-TRAY.x / 2, -TRAY.y / 2 + 27))
	tray.size = TRAY
	tray.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(tray)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	head.position = Vector2(40, 32)
	head.size = Vector2(TRAY.x - 80, 44)
	tray.add_child(head)
	head.add_child(UiKit.label("CARD COLLECTION", 24, UiKit.GOLD))
	_count_label = UiKit.label("", 16, UiKit.DIM)
	head.add_child(_count_label)
	_hint = UiKit.label("", 14, UiKit.DIM)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_hint)
	head.add_child(UiKit.button("Back  [W]", func(): closed.emit()))

	# the row view: clips to exactly VISIBLE_ROWS rows; each row has room for the pop and the pips
	var view := Control.new()
	view.clip_contents = true
	view.position = VIEW_POS
	view.size = Vector2(VIEW_W, ROW_H * VISIBLE_ROWS)
	view.mouse_filter = Control.MOUSE_FILTER_PASS
	tray.add_child(view)
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_PASS
	view.add_child(_strip)

	for suit in Data.SUIT_ORDER:
		var ic := UiKit.icon(UiKit.UNKNOWN_ICON, ROW_ICON, UiKit.DIM)
		_suit_icons[suit] = ic
		var ids: Array = Data.cards.keys().filter(func(id): return Data.cards[id].suit == suit)
		_add_row(ic, ids)
	var majors: Array = Data.cards.keys().filter(func(id): return Data.cards[id].type == "major")
	for start in [0, 11]:
		# the Major Arcana symbol is always shown
		var mic := UiKit.icon(load("res://art/icons/suits/major.png"), ROW_ICON, Data.suit_color("major"))
		_add_row(mic, majors.slice(start, mini(start + 11, majors.size())))

	_scroll_bar = RowScrollBar.new()
	_scroll_bar.position = Vector2(TRAY.x - 27 - 12 - RowScrollBar.SIZE.x, VIEW_POS.y)
	_scroll_bar.index_requested.connect(_set_row)
	tray.add_child(_scroll_bar)
	_set_row(0, true)

	GameState.card_changed.connect(func(id, _c):
		_refresh_card(id)
		_refresh_suit_icons()
		_refresh_header())
	GameState.currency_changed.connect(func(id, _v): if id == "cardboard": _refresh_header())
	GameState.state_reset.connect(refresh_all)
	refresh_all()


func _add_row(icon: TextureRect, ids: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", CARD_GAP)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	# card sits in the middle of the row's height, leaving room above for the buy pop and below for the pips
	var pad_top := (ROW_H - CARD.y - 12.0) / 2.0
	row.position = Vector2(0, _row_count * ROW_H + pad_top)
	row.size = Vector2(VIEW_W, CARD.y)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.custom_minimum_size = Vector2(ROW_ICON, ROW_ICON)
	row.add_child(icon)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(4, 0)
	row.add_child(gap)
	for id in ids:
		row.add_child(_make_view(id))
	# the shorter Major Arcana rows: pad so cards line up with the 13-card rows above
	for i in 13 - ids.size():
		var filler := Control.new()
		filler.custom_minimum_size = CARD
		row.add_child(filler)
	_strip.add_child(row)
	_row_count += 1


# ------------------------------------------------------------------ row-locked scrolling
func scroll_to_row(i: int) -> void:
	_set_row(i)


## A card just added by the story (The Fool in the opening): a bigger pop and a glint.
func celebrate(id: String) -> void:
	var v: CardView = _views.get(id)
	if v == null:
		return
	v.pivot_offset = v.size * 0.5
	v.modulate = Color(2.2, 2.0, 1.5)
	var t := v.create_tween()
	t.tween_property(v, "scale", Vector2(1.18, 1.18), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(v, "modulate", Color.WHITE, 0.9)
	t.tween_property(v, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_SINE)


func max_row() -> int:
	return maxi(0, _row_count - VISIBLE_ROWS)


func _set_row(i: int, instant := false) -> void:
	_row_index = clampi(i, 0, max_row())
	var y := -_row_index * ROW_H
	if _scroll_tween:
		_scroll_tween.kill()
	if instant:
		_strip.position.y = y
	else:
		_scroll_tween = create_tween()
		_scroll_tween.tween_property(_strip, "position:y", y, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_scroll_bar.set_state(_row_index, max_row())


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_row(_row_index - 1)
			accept_event()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_row(_row_index + 1)
			accept_event()


func _make_view(id: String) -> CardView:
	var v := CardView.new(id, CARD)
	v.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	v.gui_input.connect(_on_card_input.bind(id))
	_views[id] = v
	return v


func refresh_all() -> void:
	for id in _views:
		_refresh_card(id)
	_refresh_suit_icons()
	_refresh_header()


## A suit's row shows its icon once any card of that suit is discovered; "?" until then.
func _refresh_suit_icons() -> void:
	for suit in _suit_icons:
		var known := false
		for id in Data.cards:
			if Data.cards[id].suit == suit and GameState.is_discovered(id):
				known = true
				break
		var ic: TextureRect = _suit_icons[suit]
		ic.texture = load("res://art/icons/suits/%s.png" % suit) if known else UiKit.UNKNOWN_ICON
		ic.modulate = Data.suit_color(suit).lightened(0.15) if known else UiKit.DIM
		ic.tooltip_text = suit.capitalize() if known else "Undiscovered suit"
		ic.mouse_filter = Control.MOUSE_FILTER_PASS


func _refresh_card(id: String) -> void:
	var v: CardView = _views.get(id)
	if v == null:
		return
	var n := GameState.get_copies(id)
	var st := CardView.State.HIDDEN
	if n > 0:
		st = CardView.State.OWNED
	elif GameState.is_discovered(id):
		st = CardView.State.DIM
	v.setup(id, st, n, true)
	v.tooltip_text = _tooltip(id, st, n)


func _tooltip(id: String, st: CardView.State, n: int) -> String:
	if st == CardView.State.HIDDEN:
		return "Undiscovered card" + _buy_line(id)
	var c := Data.card(id)
	var lines := [str(c.name), "Copies: %d / %d" % [n, Data.max_copies(id)]]
	var game := str(c.get("linked_game", ""))
	if game != "" and game != "TBD":
		lines.append("Game: " + (Data.game_name(game) if Data.games.has(game) else game))
	if str(c.get("effect_summary", "")) != "":
		lines.append(str(c.effect_summary))
	if str(c.get("unlocks", "")) != "":
		lines.append("Unlocks: " + str(c.unlocks).replace("game:", "").replace("pack:", "pack ").replace("_", " "))
	return "\n".join(lines) + _buy_line(id)


func _buy_line(id: String) -> String:
	if GameState.is_maxed(id) or GameState.get_currency("cardboard") <= 0.0:
		return ""
	return "\nClick: buy a copy for %s cardboard" % Data.format_amount(GameState.card_cardboard_cost(id))


func _refresh_header() -> void:
	var found := 0
	for id in Data.cards:
		if GameState.is_discovered(id):
			found += 1
	_count_label.text = "Discovered %d / %d" % [found, Data.cards.size()]
	var cb := GameState.get_currency("cardboard")
	_hint.text = ("Cardboard: %s  -  click a card to buy a copy" % Data.format_amount(cb)) if cb > 0 else ""


func _on_card_input(ev: InputEvent, id: String) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if GameState.buy_card_with_cardboard(id):
			var v: CardView = _views[id]
			var t := v.create_tween()
			v.pivot_offset = v.size * 0.5
			t.tween_property(v, "scale", Vector2(1.15, 1.15), 0.08)
			t.tween_property(v, "scale", Vector2.ONE, 0.12)
