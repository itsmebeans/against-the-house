class_name CollectionScreen
extends Control
## "Looking down": every card slot laid out on felt. Empty until discovered; dimmed until owned;
## gold pips show copies. Click a card to buy a copy with cardboard.

signal closed

const CARD := Vector2(78, 109)
const ROW_ICON := 34

var _views: Dictionary = {}   # card_id -> CardView
var _suit_icons: Dictionary = {}   # suit -> TextureRect at the start of its row
var _count_label: Label
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var felt := Panel.new()
	felt.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.05, 0.16, 0.09, 0.96), Color(0.3, 0.18, 0.09)))
	felt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 40)
	felt.offset_top = 60
	felt.offset_bottom = -20
	add_child(felt)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	felt.add_child(root)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	root.add_child(head)
	head.add_child(UiKit.label("CARD COLLECTION", 24, UiKit.GOLD))
	_count_label = UiKit.label("", 16, UiKit.DIM)
	head.add_child(_count_label)
	_hint = UiKit.label("", 14, UiKit.DIM)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_hint)
	head.add_child(UiKit.button("Back  [W]", func(): closed.emit()))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 22)   # room for the copy pips under each card
	center.add_child(rows)

	for suit in Data.SUIT_ORDER:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := UiKit.icon(UiKit.UNKNOWN_ICON, ROW_ICON, UiKit.DIM)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_suit_icons[suit] = ic
		row.add_child(ic)
		for id in Data.cards:
			if Data.cards[id].suit == suit:
				row.add_child(_make_view(id))
		rows.add_child(row)
	var majors: Array = Data.cards.keys().filter(func(id): return Data.cards[id].type == "major")
	for start in [0, 11]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		# the Major Arcana symbol is always shown
		var mic := UiKit.icon(load("res://art/icons/suits/major.png"), ROW_ICON, Data.suit_color("major"))
		mic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(mic)
		for i in range(start, mini(start + 11, majors.size())):
			row.add_child(_make_view(majors[i]))
		rows.add_child(row)

	GameState.card_changed.connect(func(id, _c):
		_refresh_card(id)
		_refresh_suit_icons()
		_refresh_header())
	GameState.currency_changed.connect(func(id, _v): if id == "cardboard": _refresh_header())
	GameState.state_reset.connect(refresh_all)
	refresh_all()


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
