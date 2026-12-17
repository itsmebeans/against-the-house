class_name AestheticsMenu
extends Control
## The Aesthetics menu: opened by clicking the Ace of Hearts in your left hand (HandCard), over whatever is on
## screen (the game keeps running behind it). One panel per Ace (each Ace is an aesthetic upgrade): the card,
## its name in white, "Felt Color: Green" in gold, the options as swatches (locked ones under a padlock) and
## arrows either side to step through the unlocked options. The arrows don't wrap round: one shows only
## when there's an unlocked option that way. Changes apply game-wide at once. Esc, Close or a click outside
## closes it.

signal closed

var _panels: Array = []        # [{entry, value: Label, swatches: HBoxContainer, left: Button, right: Button}]


## Every aesthetic upgrade: the Ace that unlocks it, what it changes, and how to read / set it.
static func entries() -> Array:
	return [{"card": "a_hearts", "label": "Felt Color", "names": Felt.NAMES, "unlocked": Felt.unlocked,
			"current": Felt.current, "choose": Felt.choose,
			"swatch": func(i: int) -> Texture2D: return load(Felt.texture_path(i))}]


## Once any Ace is owned, the Ace of Hearts stays in your hand from then on.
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
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(620, 0)
	center.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	box.add_child(v)
	var title := UiKit.label("AESTHETICS", 28, UiKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	for e in entries():
		v.add_child(_panel(e))
	var close := UiKit.button("Close  [Esc]", func(): closed.emit(), 20)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(close)
	GameState.card_changed.connect(func(_id, _c): _refresh())
	_refresh()


func _panel(e: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.tooltip_style())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	var left := _arrow("<", e, -1)
	h.add_child(left)
	var card := CardView.new(str(e.card), Vector2(84, 118))
	card.setup(str(e.card), CardView.State.OWNED)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(card)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 8)
	h.add_child(mid)
	mid.add_child(UiKit.label(str(Data.card(str(e.card)).get("name", e.card)), 26, Color.WHITE))
	var value := UiKit.label("", 22, UiKit.GOLD)
	mid.add_child(value)
	var swatches := HBoxContainer.new()
	swatches.add_theme_constant_override("separation", 8)
	mid.add_child(swatches)
	var right := _arrow(">", e, 1)
	h.add_child(right)
	_panels.append({"entry": e, "value": value, "swatches": swatches, "left": left, "right": right})
	return p


func _arrow(text: String, e: Dictionary, dir: int) -> Button:
	var b := UiKit.button(text, func(): step(e, dir), 34)
	b.custom_minimum_size = Vector2(56, 118)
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
			t.custom_minimum_size = Vector2(40, 40)
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_TILE
			t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(t)
			if i >= n:   # Locked Modifier rule: a padlock over what isn't unlocked yet
				t.modulate = Color(0.35, 0.35, 0.35)
				var lock := UiKit.lock_overlay(22)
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
