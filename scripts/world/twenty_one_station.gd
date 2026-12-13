class_name TwentyOneStation
extends Station
## 21 (Blackjack), base version. The man deals. Click the table -> top-down view of the felt.
## Wager $1..max_wager. Two-card 21 pays bj_payout (3:2), any other win pays win_payout (1:1) - winnings only;
## the wager comes back (on wins and pushes) only if returns_ante is 1 in Game Stats.
## Dealer peeks for 21, stands on all 17s (hits soft 17 if dealer_hits_soft_17 = 1).
## Split and Double Down show as locked (Locked Modifiers tab) until they're unlocked.

const GAME := "twenty_one"
const TABLE_Y := 0.95
const FELT_POS := Vector3(0, TABLE_Y, 0.1)
const FELT_SIZE := Vector2(0.96, 0.6)
const SHOE_POS := Vector3(0.38, TABLE_Y + 0.03, -0.16)   # the man's side, top-right from above
const DEALER_Z := -0.12   # rows, relative to the felt centre (dealer = the man's side, top of the screen)
const PLAYER_Z := 0.1
const CARD_SCALE := 1.1
const CARD_GAP := 0.12
const DEAL_TIME := 0.28
const RANKS := ["a", "2", "3", "4", "5", "6", "7", "8", "9", "10", "j", "q", "k"]
const SUITS := ["hearts", "diamonds", "spades", "clubs"]

enum Phase { IDLE, PLAYER, DEALER }

var wager := 5
var phase := Phase.IDLE
var last_result := ""
var _last_net := 0.0
var _busy := false
var _shoe: Array = []
var _player: Array = []     # card ids
var _dealer: Array = []
var _player_nodes: Array[Node3D] = []
var _dealer_nodes: Array[Node3D] = []
var _hole_hidden := false
var _player_label: Label3D
var _dealer_label: Label3D
var _ui: Control
var _ui_parts: Dictionary = {}
var _tex_cache: Dictionary = {}


func _ready() -> void:
	game_id = GAME
	wager = clampi(int(GameState.flags.get("twenty_one_wager", 5)), 1, _max_wager())
	_build_table()
	_player_label = _hand_label(Vector3(-0.42, 0.02, PLAYER_Z))
	_dealer_label = _hand_label(Vector3(-0.42, 0.02, DEALER_Z))
	_update_labels()


func _build_table() -> void:
	var felt := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = FELT_SIZE
	felt.mesh = plane
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://art/textures/felt.png")
	m.uv1_scale = Vector3(3, 2, 1)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = 1.0
	felt.material_override = m
	felt.position = FELT_POS + Vector3(0, 0.001, 0)
	add_child(felt)
	# printed on the felt, like a real table
	var words := Label3D.new()
	words.text = "BLACKJACK PAYS 3 TO 2\nDEALER STANDS ON 17"
	words.font_size = 22
	words.pixel_size = 0.0009
	words.modulate = Color(UiKit.GOLD, 0.55)
	words.outline_size = 0
	words.rotation_degrees = Vector3(-90, 0, 0)
	words.position = FELT_POS + Vector3(0, 0.002, -0.01)
	words.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	words.double_sided = false
	add_child(words)
	# the man's deck, face down
	for i in 4:
		var c := Props.spawn(Props.CARD)
		c.scale = Vector3.ONE * CARD_SCALE
		c.rotation = Vector3(PI, 0.25, 0)
		c.position = SHOE_POS + Vector3(0, -0.026 + i * 0.002, 0)
		add_child(c)
	Props.add_click_box(felt, Vector3(FELT_SIZE.x, 0.08, FELT_SIZE.y), Vector3(0, 0.04, 0))


func _hand_label(pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font_size = 30
	l.pixel_size = 0.001
	l.outline_size = 8
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = FELT_POS + pos
	label_layer().add_child(l)   # only shown in the close-up
	return l


func _max_wager() -> int:
	return maxi(1, int(GameState.stat(GAME, "max_wager")))


# ------------------------------------------------------------------ interaction
func on_clicked(_collider: Node) -> void:
	if not focused:
		enter_focus()


func on_action() -> void:
	if not focused:
		enter_focus()
	elif phase == Phase.IDLE:
		deal()
	elif phase == Phase.PLAYER:
		hit()


func focus_input(ev: InputEvent) -> bool:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return false
	match ev.physical_keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if phase == Phase.PLAYER:
				stay()
			return true
		KEY_UP, KEY_RIGHT:
			_change_wager(1)
			return true
		KEY_DOWN, KEY_LEFT:
			_change_wager(-1)
			return true
	return false


func can_leave_focus() -> bool:
	return not _busy


func focus_view() -> Dictionary:
	return {"pos": Vector3(0, TABLE_Y + 0.84, FELT_POS.z + 0.06), "rot": Vector3(-90, 0, 0), "fov": 52.0}


func focus_hint() -> String:
	return "Space: deal / hit   Enter: stay   arrows: wager   Esc: step back"


func action_hint() -> String:
	return "Click the table or press Space to sit down"


# ------------------------------------------------------------------ the hand
func deal() -> void:
	if _busy or phase != Phase.IDLE or GameState.ended:
		return
	if not GameState.spend("cash", wager):
		float_text("Not enough cash", UiKit.BAD, FELT_POS + Vector3(0, 0.15, 0), 0.5)
		return
	_busy = true
	last_result = ""
	await _clear_table()
	if _shoe.size() < 15:
		_shuffle_shoe()
	_player.clear()
	_dealer.clear()
	_hole_hidden = true
	_refresh_ui()
	await _deal_to(true, true)
	await _deal_to(false, true)
	await _deal_to(true, true)
	await _deal_to(false, false)   # hole card, face down
	# naturals: the dealer peeks, so a dealer 21 ends the hand straight away
	var p21: bool = hand_value(_player)[0] == 21
	var d21: bool = hand_value(_dealer)[0] == 21
	if p21 or d21:
		await _reveal_hole()
		if p21 and d21:
			_settle("push", "Both 21 - push")
		elif p21:
			_settle("blackjack", "Twenty-one!")
		else:
			_settle("lose", "Dealer has 21")
		return
	phase = Phase.PLAYER
	_busy = false
	_refresh_ui()


func hit() -> void:
	if _busy or phase != Phase.PLAYER:
		return
	_busy = true
	_refresh_ui()
	await _deal_to(true, true)
	var v: int = hand_value(_player)[0]
	if v > 21:
		await _reveal_hole()
		_settle("lose", "Bust")
		return
	_busy = false
	if v == 21:
		stay()
		return
	_refresh_ui()


func stay() -> void:
	if _busy or phase != Phase.PLAYER:
		return
	_busy = true
	phase = Phase.DEALER
	_refresh_ui()
	await _reveal_hole()
	while _dealer_should_hit():
		await get_tree().create_timer(0.25).timeout
		await _deal_to(false, true)
	var pv: int = hand_value(_player)[0]
	var dv: int = hand_value(_dealer)[0]
	if dv > 21:
		_settle("win", "Dealer busts")
	elif pv > dv:
		_settle("win", "%d beats %d" % [pv, dv])
	elif pv == dv:
		_settle("push", "Push")
	else:
		_settle("lose", "%d beats %d" % [dv, pv])


func _dealer_should_hit() -> bool:
	var hv := hand_value(_dealer)
	if hv[0] < 17:
		return true
	return hv[0] == 17 and hv[1] and GameState.stat(GAME, "dealer_hits_soft_17") > 0.0


## outcome: win / blackjack / push / lose
## Winnings only: the wager comes back (on wins and pushes) only if returns_ante is set for 21.
func _settle(outcome: String, text: String) -> void:
	var stake := float(wager) if GameState.returns_ante(GAME) else 0.0
	var back := 0.0
	match outcome:
		"blackjack":
			back = wager * GameState.stat(GAME, "bj_payout") + stake
		"win":
			back = wager * GameState.stat(GAME, "win_payout") + stake
		"push":
			back = stake
	if back > 0.0:
		GameState.add_currency("cash", back)
	var net := back - wager
	_last_net = net
	var col := UiKit.GOLD if net > 0 else (UiKit.INK if net == 0 else UiKit.BAD)
	last_result = "%s  (%s$%s)" % [text, "+" if net >= 0 else "-", Data.format_amount(absf(net))]
	float_text(last_result, col, FELT_POS + Vector3(0.3, 0.2, -0.01), 0.4)
	phase = Phase.IDLE
	_busy = false
	_update_labels()
	_refresh_ui()
	info_changed.emit()


# ------------------------------------------------------------------ cards
## [best total, is soft]
static func hand_value(hand: Array) -> Array:
	var total := 0
	var aces := 0
	for id in hand:
		var r: String = str(id).split("_")[0]
		if r == "a":
			aces += 1
			total += 11
		elif r in ["j", "q", "k"]:
			total += 10
		else:
			total += int(r)
	while total > 21 and aces > 0:
		total -= 10
		aces -= 1
	return [total, aces > 0]


func _shuffle_shoe() -> void:
	_shoe.clear()
	for d in maxi(1, int(GameState.stat(GAME, "decks"))):
		for s in SUITS:
			for r in RANKS:
				_shoe.append("%s_%s" % [r, s])
	_shoe.shuffle()


func _face(id: String) -> Texture2D:
	if not _tex_cache.has(id):
		_tex_cache[id] = load("res://art/textures/cards/%s.png" % id)
	return _tex_cache[id]


func _deal_to(to_player: bool, face_up: bool) -> void:
	var id: String = _shoe.pop_back()
	var hand: Array = _player if to_player else _dealer
	var nodes: Array[Node3D] = _player_nodes if to_player else _dealer_nodes
	hand.append(id)
	var c := Props.spawn(Props.CARD)
	Props.set_card_face(c, _face(id))
	c.scale = Vector3.ONE * CARD_SCALE
	c.position = SHOE_POS
	c.rotation = Vector3(PI, 0.25, 0)
	add_child(c)
	nodes.append(c)
	_layout(nodes, PLAYER_Z if to_player else DEALER_Z, c)
	var t := create_tween().set_parallel(true)
	t.tween_property(c, "rotation", Vector3(0.0 if face_up else PI, randf_range(-0.04, 0.04), 0), DEAL_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await t.finished
	_update_labels()


## Spreads a hand around the centre line; `incoming` flies to its spot with an arc.
func _layout(nodes: Array[Node3D], z: float, incoming: Node3D = null) -> void:
	var n := nodes.size()
	for i in n:
		var target := FELT_POS + Vector3((i - (n - 1) / 2.0) * CARD_GAP, 0.004 + i * 0.001, z)
		var c := nodes[i]
		var t := create_tween()
		if c == incoming:
			var mid := (c.position + target) / 2.0 + Vector3(0, 0.08, 0)
			t.tween_property(c, "position", mid, DEAL_TIME / 2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			t.tween_property(c, "position", target, DEAL_TIME / 2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		else:
			t.tween_property(c, "position", target, DEAL_TIME).set_trans(Tween.TRANS_SINE)


func _reveal_hole() -> void:
	if not _hole_hidden or _dealer_nodes.size() < 2:
		_hole_hidden = false
		return
	_hole_hidden = false
	var c := _dealer_nodes[1]
	var t := create_tween()
	t.tween_property(c, "position:y", c.position.y + 0.05, 0.12)
	t.parallel().tween_property(c, "rotation:x", 0.0, 0.24).set_trans(Tween.TRANS_SINE)
	t.tween_property(c, "position:y", c.position.y, 0.12)
	await t.finished
	_update_labels()


## Sweeps the last hand back toward the man.
func _clear_table() -> void:
	var all: Array[Node3D] = []
	all.append_array(_player_nodes)
	all.append_array(_dealer_nodes)
	_player_nodes.clear()
	_dealer_nodes.clear()
	_update_labels()
	if all.is_empty():
		return
	var t := create_tween().set_parallel(true)
	for c in all:
		t.tween_property(c, "position", Vector3(SHOE_POS.x - 0.2, c.position.y, SHOE_POS.z - 0.25), 0.3) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		t.tween_property(c, "scale", Vector3.ONE * 0.01, 0.3).set_delay(0.12)
	await t.finished
	for c in all:
		c.queue_free()


func _update_labels() -> void:
	_player_label.text = "" if _player_nodes.is_empty() else _value_text(_player)
	if _dealer_nodes.is_empty():
		_dealer_label.text = ""
	elif _hole_hidden:
		_dealer_label.text = _value_text([_dealer[0]])
	else:
		_dealer_label.text = _value_text(_dealer)
	_player_label.modulate = UiKit.BAD if hand_value(_player)[0] > 21 else Color.WHITE
	_dealer_label.modulate = UiKit.BAD if not _hole_hidden and hand_value(_dealer)[0] > 21 else Color.WHITE


func _value_text(hand: Array) -> String:
	var hv := hand_value(hand)
	if hv[1] and hv[0] < 21:
		return "%d / %d" % [hv[0] - 10, hv[0]]   # soft hand: show both counts
	return str(hv[0])


# ------------------------------------------------------------------ close-up controls
func make_focus_ui() -> Control:
	var p := PanelContainer.new()
	UiKit.anchor(p, 1.0, 1.0, Vector2(-16, -16), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var title := UiKit.label("21", 24, UiKit.GOLD)
	v.add_child(title)
	var status := UiKit.label("", 16)
	v.add_child(status)

	# wager row
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 6)
	v.add_child(wrow)
	wrow.add_child(UiKit.label("Wager", 17, UiKit.DIM))
	var minus := UiKit.button("-", _change_wager.bind(-1), 18)
	wrow.add_child(minus)
	var amount := UiKit.label("", 20, UiKit.GOLD)
	amount.custom_minimum_size = Vector2(48, 0)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrow.add_child(amount)
	var plus := UiKit.button("+", _change_wager.bind(1), 18)
	wrow.add_child(plus)
	var deal_b := UiKit.button("Deal  [Space]", deal, 18)
	deal_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrow.add_child(deal_b)

	# play row: Hit / Stay, then the locked extras (Locked Modifier rule)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 6)
	v.add_child(prow)
	var hit_b := UiKit.button("Hit  [Space]", hit, 18)
	var stay_b := UiKit.button("Stay  [Enter]", stay, 18)
	prow.add_child(hit_b)
	prow.add_child(stay_b)
	for id in ["split", "double_down"]:
		var row := Data.locked_modifier(GAME, id)
		var label := str(row.get("name", id.capitalize()))
		var b: Button
		if GameState.is_unlocked(GAME, id):
			b = UiKit.button(label, func(): pass, 18)
			b.disabled = true
			b.tooltip_text = "Unlocked - not built yet"
		else:
			b = UiKit.locked_button(label, 18)
		prow.add_child(b)

	_ui = p
	_ui_parts = {"status": status, "amount": amount, "minus": minus, "plus": plus, "deal": deal_b,
			"hit": hit_b, "stay": stay_b}
	_refresh_ui()
	return p


func _change_wager(d: int) -> void:
	if phase != Phase.IDLE or _busy:
		return
	wager = clampi(wager + d, 1, _max_wager())
	GameState.flags["twenty_one_wager"] = wager
	_refresh_ui()
	info_changed.emit()


func _refresh_ui() -> void:
	if not is_instance_valid(_ui):
		return
	var idle := phase == Phase.IDLE and not _busy
	var playing := phase == Phase.PLAYER and not _busy
	_ui_parts.amount.text = "$%d" % wager
	_ui_parts.minus.disabled = not idle or wager <= 1
	_ui_parts.plus.disabled = not idle or wager >= _max_wager()
	_ui_parts.deal.disabled = not idle or not GameState.can_afford("cash", wager)
	_ui_parts.hit.disabled = not playing
	_ui_parts.stay.disabled = not playing
	var st: Label = _ui_parts.status
	if last_result != "" and phase == Phase.IDLE:
		st.text = last_result
		st.add_theme_color_override("font_color", UiKit.GOLD if _last_net > 0 else (UiKit.BAD if _last_net < 0 else UiKit.INK))
	elif phase == Phase.IDLE:
		st.text = "Place your wager (max $%d)" % _max_wager()
		st.add_theme_color_override("font_color", UiKit.DIM)
	elif phase == Phase.PLAYER:
		st.text = "Hit or stay?"
		st.add_theme_color_override("font_color", UiKit.INK)
	else:
		st.text = "Dealer's turn..."
		st.add_theme_color_override("font_color", UiKit.DIM)


# ------------------------------------------------------------------ panel
func get_info() -> Array:
	var rows := [["Wager", "$%d  (max $%d)" % [wager, _max_wager()]],
			["21 in two cards", "pays 3:2"],
			["Other wins", "pay 1:1"]]
	if last_result != "":
		rows.append(["Last hand", last_result])
	return rows
