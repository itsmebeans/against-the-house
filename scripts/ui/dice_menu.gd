class_name DiceMenu
extends PanelContainer
## Choose which dice to roll. Every die slot is shown: 4 per suit + the d20.
## A suit's usable dice = copies owned of that suit's 6. The d20 needs Judgement.

signal confirmed(selection: Dictionary)
signal cancelled

const KINDS := ["hearts", "spades", "diamonds", "clubs", "cups", "swords", "pentacles", "wands"]

var selection: Dictionary = {}    # kind -> number selected, "d20" -> 0/1
var _toggles: Dictionary = {}     # kind -> Array[DieToggle]
var _ante_box: HBoxContainer
var _confirm: Button


func _init(current: Dictionary) -> void:
	for k in KINDS + ["d20"]:
		selection[k] = mini(int(current.get(k, 0)), DiceMenu.available(k))


static func available(kind: String) -> int:
	if kind == "d20":
		return 1 if GameState.get_copies("major_20") > 0 else 0
	return GameState.get_copies("6_" + kind)


static func max_slots(kind: String) -> int:
	return 1 if kind == "d20" else 4


## [[currency, amount], ...] for rolling this selection once.
static func ante_for(sel: Dictionary) -> Array:
	var totals := {}
	for k in sel:
		var n := int(sel[k])
		if n <= 0:
			continue
		var cur := Die.ante_currency(k)
		var per := GameState.stat("dice", "ante_d20") if k == "d20" else \
				(GameState.stat("dice", "ante_basic") if cur == "cash" else GameState.stat("dice", "ante_minor"))
		totals[cur] = totals.get(cur, 0.0) + per * n
	var out: Array = []
	for cur in ["cash", "glass", "steel", "blood", "karma"]:
		if totals.has(cur):
			out.append([cur, totals[cur]])
	return out


static func count(sel: Dictionary) -> int:
	var n := 0
	for k in sel:
		n += int(sel[k])
	return n


func _ready() -> void:
	UiKit.anchor(self, 0.5, 0.5, Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UiKit.label("CHOOSE YOUR DICE", 24, UiKit.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiKit.button("All", _select_all, 14))
	head.add_child(UiKit.button("None", _select_none, 14))
	v.add_child(UiKit.label("Each copy of a suit's 6 gives you one of its dice.", 13, UiKit.DIM))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for k in KINDS:
		grid.add_child(_row(k))
	var d20_row := _row("d20")
	v.add_child(d20_row)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	foot.add_child(UiKit.label("Ante:", 16, UiKit.DIM))
	_ante_box = HBoxContainer.new()
	_ante_box.add_theme_constant_override("separation", 6)
	_ante_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_ante_box)
	foot.add_child(UiKit.button("Cancel  [Esc]", func(): cancelled.emit()))
	_confirm = UiKit.button("To the tray", func(): confirmed.emit(selection.duplicate()))
	foot.add_child(_confirm)
	_refresh()


func _row(kind: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	# Suit icon - or "?" while you own none of that suit's dice (Locked Modifier rule).
	var known := available(kind) > 0
	# Known rows show the card that gives the dice: "6" + suit, or "XX" + Judgement for the d20.
	var suit_icon: Control
	if not known:
		suit_icon = UiKit.icon(UiKit.UNKNOWN_ICON, 22, UiKit.DIM)
	elif kind == "d20":
		suit_icon = UiKit.card_tag("major_20", 22, Data.DICE_COLORS.d20[1])
	else:
		suit_icon = UiKit.card_tag("6_" + kind, 22, Data.SUIT_COLORS[kind].lightened(0.25))
	suit_icon.custom_minimum_size.x = 44
	row.add_child(suit_icon)
	var name_l := UiKit.label(("Major (d20)" if kind == "d20" else kind.capitalize()) if known else "???", 15,
			UiKit.INK if known else UiKit.DIM)
	name_l.custom_minimum_size = Vector2(96, 0)
	row.add_child(name_l)
	var list: Array = []
	for i in max_slots(kind):
		var t := DieToggle.new(kind, i)
		t.toggled_on.connect(_on_toggle.bind(kind, i))
		row.add_child(t)
		list.append(t)
	_toggles[kind] = list
	if kind != "d20" and known:   # an unknown suit's currency would give it away
		var cur := Die.ante_currency(kind)
		var hint := UiKit.icon(Data.currency_icon(cur), 16, Color(1, 0.4, 0.4) if cur == "blood" else Color.WHITE)
		hint.tooltip_text = "Ante paid in " + cur
		hint.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(hint)
	return row


## Clicking die i selects the first i+1 dice (or drops back to i if it was the last one lit).
func _on_toggle(kind: String, i: int) -> void:
	if i >= available(kind):
		return
	selection[kind] = i if int(selection[kind]) == i + 1 else i + 1
	_refresh()


func _select_all() -> void:
	for k in selection:
		selection[k] = available(k)
	_refresh()


func _select_none() -> void:
	for k in selection:
		selection[k] = 0
	_refresh()


func _refresh() -> void:
	for k in _toggles:
		var avail := available(k)
		for t in _toggles[k]:
			(t as DieToggle).set_state(t.index < avail, t.index < int(selection[k]))
	for ch in _ante_box.get_children():
		ch.queue_free()
	var ante := ante_for(selection)
	if ante.is_empty():
		_ante_box.add_child(UiKit.label("pick at least one die", 15, UiKit.DIM))
	for c in ante:
		_ante_box.add_child(UiKit.icon(Data.currency_icon(c[0]), 20, Color(1, 0.4, 0.4) if c[0] == "blood" else Color.WHITE))
		_ante_box.add_child(UiKit.label(Data.format_amount(c[1]), 16,
				UiKit.INK if GameState.can_afford(c[0], c[1]) else UiKit.BAD))
	_confirm.disabled = ante.is_empty()


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("back"):
		cancelled.emit()
		get_viewport().set_input_as_handled()
	elif ev.is_action_pressed("action") and not _confirm.disabled:
		confirmed.emit(selection.duplicate())
		get_viewport().set_input_as_handled()


## A single die slot drawn as a small die face.
class DieToggle:
	extends Control
	signal toggled_on

	const PIP_SPOTS := [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.5, 0.5), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]

	var kind := ""
	var index := 0
	var usable := false
	var selected := false

	func _init(k: String, i: int) -> void:
		kind = k
		index = i
		custom_minimum_size = Vector2(34, 34)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func set_state(is_usable: bool, is_selected: bool) -> void:
		usable = is_usable
		selected = is_selected
		# once you know the suit, the tooltip says how to get more; unknown suits stay a mystery
		if usable:
			tooltip_text = ""
		elif DiceMenu.available(kind) > 0:
			tooltip_text = "Locked - get another 6 of %s" % kind.capitalize()
		else:
			tooltip_text = "Locked"
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if usable else Control.CURSOR_ARROW
		queue_redraw()

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and usable:
			toggled_on.emit()

	func _draw() -> void:
		var r := Rect2(Vector2(3, 3), size - Vector2(6, 6))
		if not usable:
			# locked slot: dark socket with a padlock (Locked Modifier rule)
			draw_rect(r, Color(0, 0, 0, 0.35))
			draw_rect(r, Color(0.3, 0.25, 0.2, 0.6), false, 1.0)
			var lock_r := Rect2(r.get_center() - Vector2(9, 9), Vector2(18, 18))
			draw_texture_rect(UiKit.LOCK_ICON, lock_r, false, Color(UiKit.GOLD, 0.75))
			return
		var cols: Array = Data.DICE_COLORS[kind]
		var a := 1.0 if selected else 0.35
		if kind == "d20":
			var c := r.get_center()
			var pts := PackedVector2Array()
			for i in 6:
				pts.append(c + Vector2.from_angle(TAU * i / 6.0 - PI / 2) * r.size.x * 0.55)
			draw_colored_polygon(pts, Color(cols[0], a))
			draw_string(ThemeDB.fallback_font, c + Vector2(-8, 5), "20", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(cols[1], a))
		else:
			draw_rect(r, Color(cols[0], a))
			for p in PIP_SPOTS:
				draw_circle(r.position + p * r.size, 2.6, Color(cols[1], a))
		draw_rect(r.grow(2), UiKit.GOLD if selected else Color(0.1, 0.07, 0.05), false, 2.0)
