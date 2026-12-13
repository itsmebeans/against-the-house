class_name ModifierPanel
extends PanelContainer
## The standard "what can this game be upgraded with" list, shown in a game's close-up.
## One row per active Card Modifiers row for the game:
##   owned  -> the card's suit icon, its value now, and 4 level pips
##   locked -> a padlock and empty pips (Locked Modifier rule: you can see there's more to earn)

const PIP_ON := Color(1.0, 0.82, 0.32)
const PIP_OFF := Color(0.3, 0.22, 0.14)

var game := ""
var _list: VBoxContainer


func _init(game_id: String) -> void:
	game = game_id


func _ready() -> void:
	UiKit.anchor(self, 1.0, 0.0, Vector2(-16, 64), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	custom_minimum_size = Vector2(300, 0)
	mouse_filter = Control.MOUSE_FILTER_PASS
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	v.add_child(UiKit.label("MODIFIERS", 16, UiKit.DIM))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 5)
	v.add_child(_list)
	GameState.card_changed.connect(func(_id, _c): _rebuild())
	_rebuild()


## Active Card Modifiers rows for a game, in sheet order.
static func rows_for(game_id: String) -> Array:
	return Data.card_modifiers.filter(func(r): return r.get("active", false) and str(r.game) == game_id)


static func format_value(v: float, fmt: String) -> String:
	match fmt:
		"seconds":
			return "%.1fs" % v
		"cash":
			return "$%.2f" % v if v < 10.0 else "$" + Data.format_amount(v)
		"ratio":
			return "%s:1" % Data.format_amount(v)
		"auto":
			if v <= 0.0:
				return "Off"
			return "No delay" if v < 0.5 else "every %ss" % Data.format_amount(v)
		"percent":
			var p := v * 100.0
			return ("%d%%" % roundi(p)) if is_equal_approx(p, roundf(p)) else ("%.1f%%" % p)
	return Data.format_amount(v)


func _rebuild() -> void:
	if not is_instance_valid(_list):
		return
	for c in _list.get_children():
		c.queue_free()
	for r in rows_for(game):
		_list.add_child(_row(r))


func _row(r: Dictionary) -> Control:
	var card_id := str(r.card_id)
	var copies := GameState.get_copies(card_id)
	var owned := copies > 0
	var fmt := str(r.get("format", ""))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var c := Data.card(card_id)
	if owned:
		var suit := str(c.get("suit", "major"))
		row.add_child(UiKit.icon(Data.card_icon(card_id), 20, Data.suit_color(suit).lightened(0.3)))
	else:
		row.add_child(UiKit.lock_overlay(20))
	var name_l := UiKit.label(str(r.get("name", r.stat)), 16, UiKit.INK if owned else UiKit.DIM)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_l)
	var val := UiKit.label(format_value(GameState.stat(game, str(r.stat)), fmt), 16, UiKit.GOLD if owned else UiKit.DIM)
	val.custom_minimum_size = Vector2(62, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 3)
	var maxc := Data.max_copies(card_id)
	for i in maxc:
		var p := ColorRect.new()
		p.custom_minimum_size = Vector2(7, 7)
		p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		p.color = PIP_ON if i < copies else PIP_OFF
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pips.add_child(p)
	row.add_child(pips)
	# tooltip: what the next copy does (locked rows stay a mystery)
	if owned:
		var tip := "%s - level %d/%d" % [str(c.get("name", card_id)), copies, maxc]
		if copies < maxc:
			tip += "\nNext copy: " + format_value(float(r.get("L%d" % (copies + 1), 0.0)), fmt)
		row.tooltip_text = tip
	else:
		row.tooltip_text = "Locked"
	return row
