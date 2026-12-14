class_name CollectionScreen
extends Control
## "Looking down": every card slot laid out in rows. Empty until discovered; dimmed until owned;
## gold pips show copies. Click a card to buy a copy with cardboard.
## It's drawn into a texture on the felt of a 3D tray held in front of you (CollectionTray3D), so it has a
## fixed size (SIZE_PX) and no background of its own; the tray forwards the mouse to it and shows the
## hover panels on screen (tooltip_text is left empty here so none are drawn inside the texture).

signal closed

const PX := 3
const TRAY := Vector2(407, 170) * PX     # the rendered area (keep in step with the 3D tray's felt)
const SIZE_PX := TRAY
const VISIBLE_ROWS := 3
const ROW_H := 154.0                # 3 rows fill the felt (no header: W / S to leave, like the rest)
const VIEW_POS := Vector2(24, 24)   # top-left of the row view
const VIEW_W := 1120.0
const CARD := Vector2(78, 108)
const ROW_ICON := 40
const CARD_GAP := 4

var _views: Dictionary = {}   # card_id -> CardView
var _suit_icons: Dictionary = {}   # suit -> TextureRect at the start of its row
var _strip: Control           # all rows stacked; moved up/down one row at a time
var _row_count := 0
var _row_index := 0
var _scroll_bar: RowScrollBar
var _scroll_tween: Tween


func _ready() -> void:
	size = SIZE_PX
	mouse_filter = Control.MOUSE_FILTER_STOP
	var tray := Control.new()
	tray.size = TRAY
	tray.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(tray)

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
		_refresh_suit_icons())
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


## Scrolls so the card's row is in view, one row down from the top where possible.
func scroll_to_card(id: String) -> void:
	var v: CardView = _views.get(id)
	if v:
		_set_row(roundi(v.get_parent().position.y / ROW_H) - 1)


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
	v.tooltip_builder = _tooltip_panel
	_views[id] = v
	return v


func refresh_all() -> void:
	for id in _views:
		_refresh_card(id)
	_refresh_suit_icons()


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
		ic.tooltip_text = ""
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
	v.tooltip_text = ""   # the tray shows hover panels on screen (CollectionTray3D / main.gd)


## The card under a point of this screen (the tray forwards the mouse), or "".
func card_at(p: Vector2) -> String:
	for id in _views:
		var v: CardView = _views[id]
		if v.is_visible_in_tree() and v.get_global_rect().has_point(p) and _strip.get_parent().get_global_rect().has_point(p):
			return id
	return ""


func _tooltip(id: String, st: CardView.State, _n: int) -> String:
	return "?" if st == CardView.State.HIDDEN else str(Data.card(id).name)   # the panel itself is _tooltip_panel


## The card's hover panel (inside the framed felt tooltip, UiKit.tooltip_style):
##   card name -> what it modifies (Card Modifiers 'tooltip label') -> its value now, with units
##   -> how to buy a copy -> collected pips at the bottom.
func _tooltip_panel(id: String) -> Control:
	var c := Data.card(id)
	var n := GameState.get_copies(id)
	var known := GameState.is_discovered(id) or n > 0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.custom_minimum_size = Vector2(240, 0)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(head)
	if known:
		head.add_child(UiKit.card_tag(id, 22))
	var suit := str(c.get("suit", ""))
	head.add_child(UiKit.label(str(c.name) if known else "Undiscovered card", 20,
			UiKit.suit_ui_color(suit) if known and suit != "major" else (UiKit.GOLD if known else UiKit.DIM)))

	var rows := _active_rows(id)
	if known and rows.size() > 1:
		# a card that changes more than one thing (10 of Hearts: speed-up and full-speed time): each, in turn
		for r in rows:
			v.add_child(_centred(UiKit.label(_row_label(r), 15, UiKit.INK), true))
			v.add_child(_level_row_of(r, id))
	elif known:
		var info := _modifies(id)
		v.add_child(_centred(UiKit.label(info[0], 15, UiKit.INK), true))
		var levels := _level_row(id)
		if levels:
			v.add_child(levels)
		elif info[1] != "":
			v.add_child(_centred(UiKit.label(info[1], 22, UiKit.GOLD if n > 0 else UiKit.DIM)))
	var buy := _buy_line(id).strip_edges()
	if buy != "":
		v.add_child(_centred(UiKit.label(buy, 12, UiKit.DIM)))

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 2)
	v.add_child(gap)
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 4)
	pips.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in Data.max_copies(id):
		var p := ColorRect.new()
		p.custom_minimum_size = Vector2(10, 10)
		p.color = ModifierPanel.PIP_ON if i < n else ModifierPanel.PIP_OFF
		pips.add_child(p)
	v.add_child(pips)
	return v


func _centred(l: Label, wrap := false) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size = Vector2(240, 0)
	return l


## Every level of the card's modifier, left to right, e.g. 2 of Spades with 1 copy: "1:1  3:1  ?  ?  ?".
##   white = the game's own value with no copies (left out if there isn't one, e.g. Automation's "Off")
##   gold  = a level you've reached;  gold "?" = a copy you haven't collected yet
##   the current value (your highest level, or the white base with no copies) is the brightest; past ones are dimmed
## null if the card has no active Card Modifiers row.
func _level_row(id: String) -> Control:
	var rows := _active_rows(id)
	return _level_row_of(rows[0], id) if rows.size() > 0 else null


## The card's active Card Modifiers rows the tooltip shows, in spreadsheet order.
func _active_rows(id: String) -> Array:
	return _tip_rows(id).filter(func(r): return r.get("active", false))


## The card's Card Modifiers rows for its tooltip: when some have a tooltip label, only those (10 of Hearts
## shows its Spin Time, not the speed-up and full-speed rows the game uses).
func _tip_rows(id: String) -> Array:
	var all := Data.card_modifiers.filter(func(r): return str(r.card_id) == id)
	var labelled := all.filter(func(r): return str(r.get("tooltip label", "")) != "")
	return labelled if labelled.size() > 0 else all


func _row_label(r: Dictionary) -> String:
	return str(r.get("tooltip label", "")) if str(r.get("tooltip label", "")) != "" else str(r.get("name", r.stat))


func _level_row_of(row: Dictionary, id: String) -> Control:
	var fmt := str(row.get("format", ""))
	var n := GameState.get_copies(id)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	# the value in effect now is full brightness; levels already passed are dimmed
	const PAST := Color(1, 1, 1, 0.45)
	var base := float(row.get("L0", 0.0))
	if base != 0.0:
		var l := UiKit.label(ModifierPanel.format_value(base, fmt), 18, Color.WHITE)
		if n > 0:
			l.modulate = PAST
		h.add_child(l)
	for lvl in range(1, Data.max_copies(id) + 1):
		var text := ModifierPanel.format_value(float(row.get("L%d" % lvl, 0.0)), fmt) if lvl <= n else "?"
		var l := UiKit.label(text, 18, UiKit.GOLD)
		if lvl < n:
			l.modulate = PAST
		h.add_child(l)
	return h


## [what the card modifies, its value now with units ("" = none)].
func _modifies(id: String) -> Array:
	var c := Data.card(id)
	var n := GameState.get_copies(id)
	for r in _tip_rows(id):
		var label := str(r.get("tooltip label", "")) if str(r.get("tooltip label", "")) != "" else str(r.get("name", r.stat))
		if not r.get("active", false):
			return [label, "Not in the game yet"]
		if n == 0:
			return [label, "Collect it to use it"]
		var game := str(r.game)
		var value := ModifierPanel.format_value(GameState.stat(game, str(r.stat)), str(r.get("format", "")))
		if str(r.stat) == "auto_interval" and GameState.flags.get("coin_auto_off", false):
			value = "Off (switched off)"
		return [label, value]
	# no Card Modifiers row: the card's own summary (a 6 gives dice; a Major unlocks something)
	var text := str(c.get("effect_summary", ""))
	if text == "" and str(c.get("unlocks", "")) != "":
		text = "Unlocks " + str(c.unlocks).replace("game:", "").replace("pack:", "pack ").replace("_", " ")
	if text == "":
		text = "No effect yet"
	if str(c.get("rank", "")) == "6" and str(c.get("linked_game", "")) == "dice":
		return [text, ("%d %s" % [n, "die" if n == 1 else "dice"]) if n > 0 else "Collect it to use it"]
	return [text, ""]


func _buy_line(id: String) -> String:
	if GameState.is_maxed(id) or GameState.get_currency("cardboard") <= 0.0:
		return ""
	return "\nClick: buy a copy for %s cardboard" % Data.format_amount(GameState.card_cardboard_cost(id))


func _on_card_input(ev: InputEvent, id: String) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if GameState.buy_card_with_cardboard(id):
			var v: CardView = _views[id]
			var t := v.create_tween()
			v.pivot_offset = v.size * 0.5
			t.tween_property(v, "scale", Vector2(1.15, 1.15), 0.08)
			t.tween_property(v, "scale", Vector2.ONE, 0.12)
