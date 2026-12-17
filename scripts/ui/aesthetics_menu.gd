class_name AestheticsMenu
extends Control
## The Aesthetics menu: opened by clicking the Ace of Hearts in your left hand (HandCard), over whatever is on
## screen (the game keeps running behind it). A scrolling list (mouse wheel or the bar), one panel per Ace
## (each Ace is an aesthetic upgrade), in suit order: its name in white, "Felt Color: Green" in gold, the options as swatches (locked ones under a
## padlock) and arrows either side to step through the unlocked options. Aces with no aesthetic yet show "?"
## for both (the Locked Modifier rule). The arrows don't wrap round: one shows only
## when there's an unlocked option that way. Changes apply game-wide at once. Esc, Close or a click outside
## closes it.

signal closed

const LIST_W := 640.0
const LIST_H := 400.0          # about four panels; the rest scroll (it all fits in the safe area)

var scroll: ScrollContainer
var _panels: Array = []        # [{entry, value: Label, swatches: HBoxContainer, left: Button, right: Button}]


## The Aces, in panel order (suit order).
const ACES := ["a_hearts", "a_spades", "a_diamonds", "a_clubs", "a_cups", "a_swords", "a_pentacles", "a_wands"]


## Every aesthetic upgrade: the Ace that unlocks it, what it changes, and how to read / set it.
## Add an Ace's aesthetic here; until then its panel shows "?".
static func entries() -> Array:
	return [{"card": "a_hearts", "label": "Felt Color", "names": Felt.NAMES, "unlocked": Felt.unlocked,
			"current": Felt.current, "choose": Felt.choose,
			"swatch": func(i: int) -> Texture2D: return load(Felt.texture_path(i))},
		{"card": "a_spades", "label": "Table Wood", "names": TableWood.NAMES, "unlocked": TableWood.unlocked,
			"current": TableWood.current, "choose": TableWood.choose,
			"swatch": func(i: int) -> Texture2D: return load(TableWood.texture_path(i))}]


static func entry_for(card: String) -> Dictionary:
	for e in entries():
		if e.card == card:
			return e
	return {}


## Once any aesthetic is owned, the Ace of Hearts stays in your hand from then on.
static func any_unlocked() -> bool:
	return entries().any(func(e): return GameState.get_copies(e.card) > 0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()          # the dimmed screen behind: a click on it closes the menu
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			closed.emit())
	add_child(dim)
	var center := CenterContainer.new()       # centred in the safe area (clear of the safe zones)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_left = UiKit.SAFE_LEFT
	center.offset_right = -UiKit.SAFE_RIGHT
	center.offset_top = UiKit.SAFE_TOP
	center.offset_bottom = -UiKit.SAFE_BOTTOM
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := PanelContainer.new()
	center.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	var title := UiKit.label("AESTHETICS", 26, UiKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.custom_minimum_size = Vector2(LIST_W, LIST_H)
	_style_bar(scroll.get_v_scroll_bar())
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for ace in ACES:
		list.add_child(_panel(entry_for(ace)))
	var close := UiKit.button("Close  [Esc]", func(): closed.emit(), 20)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(close)
	GameState.card_changed.connect(func(_id, _c): _refresh())
	_refresh()


## The list's scroll bar: a wooden groove with a gold grabber, wide enough to grab.
static func _style_bar(bar: VScrollBar) -> void:
	bar.custom_minimum_size = Vector2(14, 0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.03, 0.02, 0.9)
	track.set_corner_radius_all(3)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(UiKit.GOLD, 0.8)
	grab.set_corner_radius_all(3)
	var grab_hi := grab.duplicate() as StyleBoxFlat
	grab_hi.bg_color = UiKit.GOLD
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab_hi)
	bar.add_theme_stylebox_override("grabber_pressed", grab_hi)


## One Ace's panel. An Ace with no aesthetic yet (e = {}) shows "?" and no arrows or swatches.
func _panel(e: Dictionary) -> Control:
	var p := PanelContainer.new()
	var st := UiKit.panel_style(Color(0.06, 0.1, 0.07, 0.95))   # a thin frame: eight of these fit the safe area
	st.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", st)
	p.custom_minimum_size = Vector2(LIST_W - 24, 0)   # room for the scroll bar
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var left := _arrow("<", e, -1)
	h.add_child(left)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 4)
	h.add_child(mid)
	var known := not e.is_empty()
	# name, setting and swatches all centred in the panel, between the arrows
	var name_l := UiKit.label(str(Data.card(str(e.card)).get("name", e.card)) if known else "?", 24, Color.WHITE)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(name_l)
	var value := UiKit.label("" if known else "?", 20, UiKit.GOLD)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(value)
	var swatches := HBoxContainer.new()
	swatches.alignment = BoxContainer.ALIGNMENT_CENTER
	swatches.add_theme_constant_override("separation", 8)
	mid.add_child(swatches)
	var right := _arrow(">", e, 1)
	h.add_child(right)
	if known:
		_panels.append({"entry": e, "value": value, "swatches": swatches, "left": left, "right": right})
	else:
		for b in [left, right]:   # nothing to step through yet
			b.disabled = true
			b.modulate.a = 0.0
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatches.custom_minimum_size = Vector2(0, 34)
	return p


func _arrow(text: String, e: Dictionary, dir: int) -> Button:
	var b := UiKit.button(text, func(): step(e, dir), 34)
	b.custom_minimum_size = Vector2(44, 78)
	b.focus_mode = Control.FOCUS_NONE
	return b


## An arrow: the next / previous option, if it's unlocked (no wrapping).
func step(e: Dictionary, dir: int) -> void:
	var i: int = e.current.call() + dir
	if i < 0 or i >= int(e.unlocked.call()):
		return
	e.choose.call(i)
	_refresh()


func _refresh() -> void:
	for p in _panels:
		var e: Dictionary = p.entry
		var cur: int = e.current.call()
		var n: int = e.unlocked.call()
		p.value.text = "%s: %s" % [e.label, e.names[cur]]
		for d in [-1, 1]:
			var b: Button = p.left if d < 0 else p.right
			var ok: bool = cur + d >= 0 and cur + d < n
			b.disabled = not ok
			b.modulate.a = 1.0 if ok else 0.0     # keeps its place, so the panel doesn't jump
			b.mouse_filter = Control.MOUSE_FILTER_STOP if ok else Control.MOUSE_FILTER_IGNORE
		var sw: HBoxContainer = p.swatches
		for c in sw.get_children():
			c.queue_free()
		for i in e.names.size():
			var cell := PanelContainer.new()
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0, 0, 0, 0)
			style.border_color = UiKit.GOLD if i == cur else Color(0.08, 0.05, 0.04)
			style.set_border_width_all(3 if i == cur else 1)
			cell.add_theme_stylebox_override("panel", style)
			cell.tooltip_text = str(e.names[i]) if i < n else "Locked"
			var t := TextureRect.new()
			t.texture = e.swatch.call(i)
			t.custom_minimum_size = Vector2(28, 28)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_TILE
			t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(t)
			if i >= n:   # Locked Modifier rule: a padlock over what isn't unlocked yet
				t.modulate = Color(0.35, 0.35, 0.35)
				var lock := UiKit.lock_overlay(18)
				lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cell.add_child(lock)
			sw.add_child(cell)


## Esc closes it; while it's open, keys don't reach the game behind it.
func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("back"):
		closed.emit()
	if ev is InputEventKey:
		get_viewport().set_input_as_handled()
