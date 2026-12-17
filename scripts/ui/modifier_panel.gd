class_name ModifierPanel
extends PanelContainer
## The standard "what can this game be upgraded with" list, shown in a game's close-up.
## One row per active Card Modifiers row for the game:
##   owned  -> the card's suit icon, its value now, and 4 level pips
##   locked -> a padlock and empty pips (Locked Modifier rule: you can see there's more to earn)

const PIP_ON := Color(1.0, 0.82, 0.32)
const PIP_OFF := Color(0.3, 0.22, 0.14)

var game := ""
## stat -> [is_on: Callable, set_on: Callable(bool)]: an on/off switch on that row once its card is owned
## (e.g. Coin Flip's Automation).
var toggles: Dictionary = {}
var _list: VBoxContainer


func _init(game_id: String) -> void:
	game = game_id


func _ready() -> void:
	UiKit.anchor(self, 1.0, 0.0, Vector2(-UiKit.SAFE_RIGHT, UiKit.SAFE_TOP), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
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
	# the automation cost on a toggle turns red when you can't cover it
	GameState.currency_changed.connect(func(id, _v):
		if not toggles.is_empty() and GameState.automation_cost().any(func(c): return c[0] == id):
			_rebuild())
	_rebuild()


## Active Card Modifiers rows for a game, in sheet order.
static func rows_for(game_id: String) -> Array:
	return Data.card_modifiers.filter(func(r): return r.get("active", false) and str(r.game) == game_id)


static func format_value(v: float, fmt: String) -> String:
	match fmt:
		"seconds":
			return "%.1fs" % v
		"sec":
			return "%ssec" % Data.format_amount(v)
		"mult":
			return "x%s" % Data.format_amount(v)
		"hands":
			return "%s hands" % Data.format_amount(v)
		"felt":
			return Felt.NAMES[clampi(int(v) - 1, 0, Felt.NAMES.size() - 1)]
		"wood":
			return TableWood.NAMES[clampi(int(v) - 1, 0, TableWood.NAMES.size() - 1)]
		"rerolls":
			return "None" if v <= 0.0 else ("1 Re-Roll" if v == 1.0 else "%s Re-Rolls" % Data.format_amount(v))
		"locks":
			return "None" if v <= 0.0 else ("1 Lock" if v == 1.0 else "%s Locks" % Data.format_amount(v))
		"odds":
			return TwentyOneStation.odds_text(v)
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
	# which card drives this row: its rank and suit ("2" + Pentacles); a padlock while it's locked
	var tag: Control = UiKit.card_tag(card_id, 20) if owned else UiKit.lock_overlay(20)
	tag.custom_minimum_size.x = 38
	row.add_child(tag)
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
	var stat_name := str(r.stat)
	if owned and toggles.has(stat_name):
		var on: bool = toggles[stat_name][0].call()
		var b := UiKit.button("ON" if on else "OFF", func():
			toggles[stat_name][1].call(not on)
			_rebuild(), 13)
		b.custom_minimum_size = Vector2(44, 0)
		b.add_theme_color_override("font_color", UiKit.GOLD if on else UiKit.DIM)
		b.tooltip_text = "Switch %s on or off" % str(r.get("name", stat_name))
		row.add_child(b)
		# what each automated play costs (game-wide, e.g. 1 Glass): red when you can't cover it
		for cost in GameState.automation_cost():
			var short := GameState.get_currency(cost[0]) < float(cost[1])
			row.add_child(UiKit.icon(Data.currency_icon(cost[0]), 16, UiKit.currency_tint(cost[0])))
			row.add_child(UiKit.label(Data.format_amount(cost[1]), 14, UiKit.BAD if short else UiKit.INK))
		if not on:
			val.text = "Off"
			val.add_theme_color_override("font_color", UiKit.DIM)
	# tooltip: what the next copy does (locked rows stay a mystery)
	if owned:
		var tip := "%s - level %d/%d" % [str(c.get("name", card_id)), copies, maxc]
		if copies < maxc:
			tip += "\nNext copy: " + format_value(float(r.get("L%d" % (copies + 1), 0.0)), fmt)
		row.tooltip_text = tip
	else:
		row.tooltip_text = "Locked"
	return row
