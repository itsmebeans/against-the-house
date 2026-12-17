class_name PackShop
extends Control
## The man's wares. Only unlocked packs are shown (Packs tab: unlocked_by).
## Buying one shows its 3 cards as full card faces, face down: click one to flip it, or Reveal All.
## Your first card of a suit plays a New Suit scene: you lose control, the card comes to the front of the
## screen, he says his new_suit_<suit> line(s) (Dialogue tab), then Continue. One per new suit, several per
## pack if needed. Play (DEBUG) skips them.

signal closed
signal bought(pack_id: String, cards: Array)
signal cannot_afford

const CARD_PX := Vector2(64, 88) * 3   # card faces drawn at 3x, like the rest of the pixel art
const BACK_TEX := preload("res://art/textures/card_back.png")

## The man's speech bubble (main.gd sets it) - for the New Suit scenes.
var bubble: SpeechBubble
var _list: HBoxContainer
var _opening: Control
var _reveal_row: HBoxContainer
var _done_btn: Button
var _slots: Array = []        # one per card: {id, face (TextureRect), name (Label), revealed}
var _new_suits: Array = []    # suits you had no card of before this pack (each gets its scene once)
var _owned_before: Dictionary = {}   # copies of each card before this pack, so flips count up in order
var _busy := false            # a flip, Reveal All or a New Suit scene is running: other clicks wait
var _hint: Label
var _reveal_btn: Button
var _shop_panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_panel = PanelContainer.new()
	# above the bottom safe zone (the Ace of Hearts in your hand shows below it)
	UiKit.anchor(_shop_panel, 0.5, 1.0, Vector2(0, -UiKit.SAFE_BOTTOM), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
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
		_list.add_child(_pack_tile(pid) if pid in GameState.unlocked_packs else _locked_tile())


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
	var name_l := UiKit.label(str(p.name), 15, UiKit.suit_ui_color(UiKit.suit_in(str(p.name))))
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.add_child(name_l)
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
		var ic := UiKit.icon(Data.currency_icon(c[0]), 18, UiKit.currency_tint(c[0]))
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		var l := UiKit.label(Data.format_amount(c[1]), 15)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(l)
	b.custom_minimum_size = Vector2(0, 34)
	b.add_child(row)
	tile.add_child(b)
	return tile


## A pack you haven't discovered: same size as the others, "?" for its art, name and price, and a padlock.
func _locked_tile() -> Control:
	var tile := VBoxContainer.new()
	tile.add_theme_constant_override("separation", 4)
	tile.custom_minimum_size = Vector2(108, 0)
	var art := PanelContainer.new()
	art.custom_minimum_size = Vector2(108, 120)
	art.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.16, 0.12, 0.09), Color(0.08, 0.05, 0.04)))
	art.tooltip_text = "Locked"
	tile.add_child(art)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(center)
	center.add_child(UiKit.icon(UiKit.UNKNOWN_ICON, 56, UiKit.DIM))
	var layer := Control.new()            # free-placed padlock in the corner
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(layer)
	var lock := UiKit.lock_overlay(22)
	lock.position = Vector2(74, 2)
	layer.add_child(lock)
	var name_l := UiKit.label("???", 15, UiKit.DIM)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.add_child(name_l)
	var cost := Button.new()
	cost.disabled = true
	cost.text = "?"
	cost.custom_minimum_size = Vector2(0, 34)
	tile.add_child(cost)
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
	var had := {}
	for suit in Data.SUIT_ORDER:
		had[suit] = GameState.has_suit(suit)
	_owned_before = {}
	for id in Data.cards:
		_owned_before[id] = GameState.get_copies(id)
	var cards := GameState.buy_pack(pid)
	if bubble:
		bubble.stop()                 # his shop greeting shouldn't sit over the cards
	bought.emit(pid, cards)
	_new_suits = []
	for id in cards:
		var suit := str(Data.card(id).get("suit", ""))
		if had.has(suit) and not had[suit] and suit not in _new_suits:
			_new_suits.append(suit)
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
	UiKit.anchor(v, 0.5, 0.55, Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	v.add_theme_constant_override("separation", 22)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_opening.add_child(v)
	_hint = UiKit.label("Click a card to turn it over", 18, UiKit.DIM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_hint)
	_reveal_row = HBoxContainer.new()
	_reveal_row.add_theme_constant_override("separation", 40)
	_reveal_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_reveal_row)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	v.add_child(btns)
	_reveal_btn = UiKit.button("Reveal All", _reveal_all, 20)
	btns.add_child(_reveal_btn)
	_done_btn = UiKit.button("Done", func():
		_opening.visible = false
		_shop_panel.visible = true
		refresh(), 20)
	btns.add_child(_done_btn)


func _show_opening(cards: Array) -> void:
	for ch in _reveal_row.get_children():
		ch.queue_free()
	_slots = []
	_busy = false
	for id in cards:
		var slot := VBoxContainer.new()
		slot.add_theme_constant_override("separation", 10)
		var face := TextureRect.new()
		face.texture = BACK_TEX
		face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_SCALE
		face.custom_minimum_size = CARD_PX
		face.pivot_offset = CARD_PX * 0.5
		face.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot.add_child(face)
		var name_l := UiKit.label(" ", 16)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.custom_minimum_size = Vector2(CARD_PX.x, 0)
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD
		slot.add_child(name_l)
		var status_l := UiKit.label(" ", 15)
		status_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.add_child(status_l)
		_reveal_row.add_child(slot)
		var st := {"id": id, "face": face, "name": name_l, "status": status_l, "revealed": false}
		_slots.append(st)
		face.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not _busy:
				_flip(st))
	_opening.visible = true
	_shop_panel.visible = false       # just the cards while you open a pack
	_update_buttons()


func _update_buttons() -> void:
	var left := _slots.filter(func(st): return not st.revealed).size()
	_done_btn.disabled = left > 0 or _busy
	_reveal_btn.disabled = left == 0 or _busy
	_hint.text = "Click a card to turn it over" if left > 0 else " "


## Turns one card over (and plays its New Suit scene if it's your first of that suit).
func _flip(st: Dictionary) -> void:
	if st.revealed:
		return
	_busy = true
	st.revealed = true
	_update_buttons()
	var face: TextureRect = st.face
	var t := face.create_tween()
	t.tween_property(face, "scale:x", 0.0, 0.13).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func():
		var tex := Data.card_texture(st.id)
		face.texture = tex if tex else Data.card_icon(st.id)
		face.mouse_default_cursor_shape = Control.CURSOR_ARROW
		_owned_before[st.id] = int(_owned_before.get(st.id, 0)) + 1
		var n: int = _owned_before[st.id]
		var name_l: Label = st.name
		var card_name := str(Data.card(st.id).name)
		name_l.text = card_name
		name_l.add_theme_color_override("font_color", UiKit.suit_ui_color(UiKit.suit_in(card_name)))
		var status_l: Label = st.status
		status_l.text = "NEW!" if n == 1 else "copy %d/%d" % [n, Data.max_copies(st.id)]
		status_l.add_theme_color_override("font_color", UiKit.GOLD if n == 1 else UiKit.DIM))
	t.tween_property(face, "scale:x", 1.0, 0.13).set_trans(Tween.TRANS_SINE)
	await t.finished
	var suit := str(Data.card(st.id).get("suit", ""))
	if suit in _new_suits:
		_new_suits.erase(suit)
		if not GameState.debug and Data.dialogue.has("new_suit_" + suit):
			await _new_suit_scene(st, suit)
	_busy = false
	_update_buttons()


func _reveal_all() -> void:
	if _busy:
		return
	for st in _slots:
		if not st.revealed:
			await _flip(st)
			_busy = true                  # hold clicks between flips
			await get_tree().create_timer(0.12).timeout
	_busy = false
	_update_buttons()


# ------------------------------------------------------------------ New Suit scene
signal _scene_continue

var scene_active := false   # for tests
var scenes_played := 0


## The new suit's card comes to the front of the screen; he says his line(s); then Continue.
func _new_suit_scene(st: Dictionary, suit: String) -> void:
	scene_active = true
	scenes_played += 1
	_busy = true
	_update_buttons()
	var face: TextureRect = st.face
	# a copy of the card lifts out of its slot to the middle of the screen; the rest dims
	var big := TextureRect.new()
	big.texture = face.texture
	big.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_SCALE
	big.size = CARD_PX
	big.pivot_offset = CARD_PX * 0.5
	big.global_position = face.global_position
	big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP     # nothing else can be clicked
	_opening.add_child(shade)
	_opening.add_child(big)
	face.modulate.a = 0.0
	var vp := get_viewport_rect().size
	# left of centre, so his speech bubble (by his hat, upper right) never covers it
	var centre := Vector2(vp.x * 0.36 - CARD_PX.x * 0.5, vp.y * 0.5 - CARD_PX.y * 0.5 + 40)
	var t := create_tween().set_parallel(true)
	t.tween_property(shade, "color:a", 0.6, 0.4)
	t.tween_property(big, "position", centre, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(big, "scale", Vector2(1.55, 1.55), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await t.finished
	# a slow sway while you look at it
	var sway := big.create_tween().set_loops()
	sway.tween_property(big, "rotation", 0.025, 1.4).set_trans(Tween.TRANS_SINE)
	sway.tween_property(big, "rotation", -0.025, 1.4).set_trans(Tween.TRANS_SINE)
	await get_tree().create_timer(0.4).timeout
	if bubble:
		bubble.say_trigger("new_suit_" + suit)
		await bubble.finished
	var cont := UiKit.button("Continue", func(): _scene_continue.emit(), 24)
	cont.custom_minimum_size = Vector2(200, 0)
	UiKit.anchor(cont, 0.5, 0.92, Vector2(-100, 0))
	cont.modulate.a = 0.0
	_opening.add_child(cont)
	cont.create_tween().tween_property(cont, "modulate:a", 1.0, 0.3)
	await _scene_continue
	cont.queue_free()
	sway.kill()
	# back into its slot
	var back := create_tween().set_parallel(true)
	back.tween_property(big, "global_position", face.global_position, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	back.tween_property(big, "scale", Vector2.ONE, 0.4)
	back.tween_property(big, "rotation", 0.0, 0.4)
	back.tween_property(shade, "color:a", 0.0, 0.4)
	await back.finished
	face.modulate.a = 1.0
	big.queue_free()
	shade.queue_free()
	scene_active = false


## Test hook: presses Continue.
func press_continue() -> void:
	_scene_continue.emit()


func is_opening() -> bool:
	return _opening.visible
