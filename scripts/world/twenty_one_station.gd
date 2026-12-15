class_name TwentyOneStation
extends Station
## 21 (Blackjack). The man deals. Click the table -> top-down view of the felt; click the felt (or Space) to deal.
## Each hand costs the ante (Game Stats). Two-card 21 pays bj_payout (3:2), any other win pays win_payout (1:1)
## - winnings only; the bet comes back (on wins and pushes) only if returns_ante is 1 in Game Stats.
## Dealer peeks for 21, stands on all 17s (hits soft 17 if dealer_hits_soft_17 = 1).
## Four buttons: Stay, Hit, Double Down, Split (the last two locked - padlock and "?" - until unlocked).
## Double Down (Queen of Pentacles, double_mult x2..x5): on any hand's first two cards, raise its bet to
##   double_mult x the ante for exactly one more card.
## Split (Queen of Swords, split_hands 2..5): a pair of the same rank becomes split_hands hands. The 2nd costs an
##   ante; the rest are free copies of that rank (random suit) - they pay out if they win and cost nothing if they
##   lose. Any hand may split again, as often as you can pay. Split aces get one card each. 21 after a split is
##   not Blackjack. You may double after splitting.
## Hands waiting to be played sit off to the left ("Remaining Hands"), the one in play in the middle; a stayed hand
## flies off to the right ("Stayed Hands"), a bust one is thrown away. Once every hand is done the dealer plays,
## then the stayed hands come back in one at a time and are paid or lost.

const GAME := "twenty_one"
const TABLE_Y := 0.95
const FELT_POS := Vector3(0, TABLE_Y, 0.1)
const FELT_SIZE := Vector2(0.96, 0.6)
const SHOE_POS := Vector3(0.38, TABLE_Y + 0.03, -0.16)   # the man's side, top-right from above
const DEALER_Z := -0.16   # rows, relative to the felt centre (dealer = the man's side, top of the screen)
const PLAYER_Z := 0.04
const WORDS_Z := -0.062   # the felt's printing, between the two hands
# the ante: a white circle under your hand with the Ante Chip in it; arrows either side pick the chip
const ANTE_Z := 0.2
const CIRCLE_R := 0.064
const ARROW_X := 0.128
const CHIPS := [5, 25, 100, 500, 1000]      # art/models/ante_chips.glb: Chip5 ... Chip1000
const CHIP_SCALE := 1.6
const CHIP_FLY := 0.3
const CARD_SCALE := 1.1
const CARD_GAP := 0.12
const DEAL_TIME := 0.28
const SWEEP_TIME := 0.35
const OFF_X := 0.95       # off the edge of the close-up, left and right
const RANKS := ["a", "2", "3", "4", "5", "6", "7", "8", "9", "10", "j", "q", "k"]
const SUITS := ["hearts", "diamonds", "spades", "clubs"]
const MULT_NAMES := {2: "Double Down", 3: "Triple Down", 4: "Quadruple Down", 5: "Quintuple Down"}

enum Phase { IDLE, PLAYER, DEALER }

var phase := Phase.IDLE
var last_result := ""
var _last_net := 0.0
var _busy := false
var _shoe: Array = []
var _player: Array = []     # the hand in play's cards (card ids)
var _dealer: Array = []
var _player_nodes: Array[Node3D] = []
var _dealer_nodes: Array[Node3D] = []
var _hole_hidden := false
var _player_label: Label3D
var _dealer_label: Label3D
var _ui: Control
var _ui_parts: Dictionary = {}
var _tex_cache: Dictionary = {}
# the round's hands: the one in play is _hand; each is {cards, nodes, mult, free, aces, doubled}
var _hand: Dictionary = {}
var _remaining: Array = []   # waiting off to the left; the last one in comes back first
var _stayed: Array = []      # done and waiting off to the right, in the order they stayed
var _split_round := false    # a split happened this round: hands move off and on
var _round_net := 0.0
var _deal_hint: Label3D
var _words: Label3D
var _chip: Node3D
var _arrows: Dictionary = {}  # -1 / 1 -> {node, area}
var _round_ante := 0         # the ante locked in for the hand being played
var ledger: Array = []       # this round's hands as settled: {cards, mult, free, outcome, paid, back} (tests)
var dealer_final: Array = []


func _ready() -> void:
	game_id = GAME
	_build_table()
	# hand totals left of the cards, clear of the hand-stack windows at the screen's edges
	_player_label = _hand_label(Vector3(-0.3, 0.02, PLAYER_Z))
	_dealer_label = _hand_label(Vector3(-0.3, 0.02, DEALER_Z))
	_deal_hint = _hand_label(SHOE_POS - FELT_POS + Vector3(-0.02, -0.02, 0.13))     # under the man's deck
	_deal_hint.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_deal_hint.rotation_degrees = Vector3(-90, 0, 0)
	_deal_hint.modulate = Color(UiKit.GOLD, 0.8)
	_deal_hint.text = "Click to deal"
	_build_ante()
	_update_labels()
	_sync_table()
	GameState.card_changed.connect(func(_id, _n): _refresh_ui())
	GameState.currency_changed.connect(func(_id, _v): _refresh_ui())


## The ante: the chip in the circle, locked in for the hand once dealt.
func ante() -> int:
	if phase != Phase.IDLE and _round_ante > 0:
		return _round_ante
	return chip_value()


## The Ante Chips you may pick: every chip up to top_ante (Queen of Diamonds).
func chips_available() -> Array:
	var top := GameState.stat(GAME, "top_ante")
	var out := CHIPS.filter(func(v): return float(v) <= top + 0.001)
	return out if not out.is_empty() else [CHIPS[0]]


func chip_value() -> int:
	var avail := chips_available()
	var v := int(GameState.flags.get("twenty_one_chip", CHIPS[0]))
	return v if v in avail else int(avail[-1] if v > int(avail[-1]) else avail[0])


func double_mult() -> int:
	return int(GameState.stat(GAME, "double_mult")) if GameState.is_unlocked(GAME, "double_down") else 0


func split_hands() -> int:
	return int(GameState.stat(GAME, "split_hands")) if GameState.is_unlocked(GAME, "split") else 0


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
	words.font_size = 30
	words.pixel_size = 0.00092
	words.modulate = Color(UiKit.GOLD, 0.55)
	words.outline_size = 0
	words.rotation_degrees = Vector3(-90, 0, 0)
	words.position = FELT_POS + Vector3(0, 0.002, WORDS_Z)
	words.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	words.double_sided = false
	add_child(words)
	_words = words
	_update_words()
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


# ------------------------------------------------------------------ interaction
func on_clicked(collider: Node) -> void:
	if not focused:
		enter_focus()
	elif collider and collider.has_meta("ante_arrow"):
		cycle_chip(int(collider.get_meta("ante_arrow")))
	elif phase == Phase.IDLE:
		deal()


func on_action() -> void:
	if not focused:
		enter_focus()
	elif phase == Phase.IDLE:
		deal()


## The station's panel stays at the table; the close-up has only the buttons.
func show_panel() -> bool:
	return not focused


func can_leave_focus() -> bool:
	return not _busy


func focus_view() -> Dictionary:
	return {"pos": Vector3(0, TABLE_Y + 0.84, FELT_POS.z + 0.06), "rot": Vector3(-90, 0, 0), "fov": 52.0}


func action_hint() -> String:
	return "Click the table, W or Space to sit down"


# ------------------------------------------------------------------ the round
func _new_hand(cards: Array, nodes: Array[Node3D], free := false) -> Dictionary:
	return {"cards": cards, "nodes": nodes, "mult": 1, "free": free, "aces": false, "doubled": false}


## What a hand has cost you: its bet, less the ante if it was a free split copy.
func _paid(h: Dictionary) -> float:
	return float(ante() * h.mult - (ante() if h.free else 0))


func _set_active(h: Dictionary) -> void:
	_hand = h
	_player = h.cards
	_player_nodes = h.nodes


func deal() -> void:
	if _busy or phase != Phase.IDLE or GameState.ended:
		return
	if not GameState.spend("cash", ante()):
		float_text("Not enough cash", UiKit.BAD, FELT_POS + Vector3(0, 0.15, 0), 0.5)
		return
	_round_ante = chip_value()
	_busy = true
	last_result = ""
	_round_net = 0.0
	ledger.clear()
	_split_round = false
	_remaining.clear()
	_stayed.clear()
	await _clear_table()
	if _shoe.size() < 15:
		_shuffle_shoe()
	var nodes: Array[Node3D] = []
	_set_active(_new_hand([], nodes))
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
			_settle_hand(_hand, "push", "Both 21 - push")
		elif p21:
			_settle_hand(_hand, "blackjack", "Twenty-one!")
		else:
			_settle_hand(_hand, "lose", "Dealer has 21")
		_end_round()
		return
	phase = Phase.PLAYER
	_busy = false
	_refresh_ui()


func hit() -> void:
	if not _can_play() or _hand.aces:
		return
	_busy = true
	_refresh_ui()
	await _deal_to(true, true)
	var v: int = hand_value(_player)[0]
	if v > 21:
		await _bust()
		return
	if v == 21:
		await _stay_hand()
		return
	_busy = false
	_refresh_ui()


func stay() -> void:
	if not _can_play():
		return
	_busy = true
	_refresh_ui()
	await _stay_hand()


## Double (Triple, ...) Down: on the hand's first two cards, raise its bet for exactly one more card.
func double_down() -> void:
	if not can_double():
		return
	_busy = true
	var extra := float(ante() * (double_mult() - _hand.mult))
	GameState.spend("cash", extra)
	_hand.mult = double_mult()
	_hand.doubled = true
	float_text(MULT_NAMES.get(_hand.mult, "x%d" % _hand.mult) + "!", UiKit.GOLD, FELT_POS + Vector3(0, 0.2, PLAYER_Z), 0.4)
	_refresh_ui()
	await _deal_to(true, true, true)
	if hand_value(_player)[0] > 21:
		await _bust()
	else:
		await _stay_hand()


func can_double() -> bool:
	return _can_play() and double_mult() > 1 and _player.size() == 2 and not _hand.aces \
			and GameState.can_afford("cash", float(ante() * (double_mult() - _hand.mult)))


## A pair of the same rank.
func can_split() -> bool:
	return _can_play() and split_hands() >= 2 and _player.size() == 2 and not _hand.aces \
			and _rank(_player[0]) == _rank(_player[1]) and GameState.can_afford("cash", float(ante()))


func _can_play() -> bool:
	return not _busy and phase == Phase.PLAYER and not _hand.is_empty()


## Split: the hand's first card goes off to the left; its second card is a new hand (one more ante); each free
## copy (more Queens of Swords) shows up in the middle and goes off to the left in turn; the last one made stays
## to be played.
func split() -> void:
	if not can_split():
		return
	_busy = true
	_split_round = true
	GameState.spend("cash", float(ante()))
	var rank := _rank(_player[0])
	var aces := rank == "a"
	var first_nodes: Array[Node3D] = [_player_nodes[0]]
	var first := _new_hand([_player[0]], first_nodes, _hand.free)    # a free hand's first card stays free
	first.aces = aces
	var second_nodes: Array[Node3D] = [_player_nodes[1]]
	var made := _new_hand([_player[1]], second_nodes)
	made.aces = aces
	_hand.cards = []
	_refresh_ui()
	await _sweep_left(first)
	_set_active(made)
	await _slide_to_middle(made)
	for i in split_hands() - 2:
		await _sweep_left(made)
		var id := "%s_%s" % [rank, SUITS.pick_random()]
		var c := _spawn_card(id, FELT_POS + Vector3(0, 0.004, PLAYER_Z))
		c.rotation = Vector3.ZERO
		c.scale = Vector3.ONE * 0.01
		var nodes: Array[Node3D] = [c]
		made = _new_hand([id], nodes, true)
		made.aces = aces
		_set_active(made)
		var t := create_tween()
		t.tween_property(c, "scale", Vector3.ONE * CARD_SCALE * 1.15, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(c, "scale", Vector3.ONE * CARD_SCALE, 0.1)
		await t.finished
		await get_tree().create_timer(0.15).timeout
	await _start_hand()


## A hand comes into play: a split hand gets its second card; split aces stop there; 21 stays.
func _start_hand() -> void:
	_update_labels()
	if _player.size() < 2:
		await get_tree().create_timer(0.1).timeout
		await _deal_to(true, true)
	if _hand.aces or hand_value(_player)[0] == 21:
		await get_tree().create_timer(0.3).timeout
		await _stay_hand()
		return
	_busy = false
	_refresh_ui()


func _stay_hand() -> void:
	if _split_round:
		_stayed.append(_hand)
		await _sweep_right(_hand)
		await _next_hand()
	else:
		_stayed.append(_hand)
		await _dealer_turn()


func _bust() -> void:
	var lost := _paid(_hand)
	_round_net -= lost
	ledger.append({"cards": _hand.cards.duplicate(), "mult": _hand.mult, "free": _hand.free, "outcome": "bust",
			"paid": lost, "back": 0.0})
	last_result = "Bust  (-$%s)" % Data.format_amount(lost)
	float_text(last_result, UiKit.BAD, FELT_POS + Vector3(0, 0.2, PLAYER_Z), 0.4)
	await get_tree().create_timer(0.35).timeout
	await _throw_away(_hand.nodes)
	_hand.nodes.clear()
	_update_labels()
	await _next_hand()


## The next hand from the left, or the dealer's turn once none are left.
func _next_hand() -> void:
	if not _remaining.is_empty():
		var h: Dictionary = _remaining.pop_back()
		_set_active(h)
		_refresh_ui()
		await _slide_to_middle(h)
		await _start_hand()
		return
	var empty: Array[Node3D] = []
	_set_active(_new_hand([], empty))
	_hand = {}
	_update_labels()
	await _dealer_turn()


func _dealer_turn() -> void:
	phase = Phase.DEALER
	_busy = true
	_refresh_ui()
	await _reveal_hole()
	if not _stayed.is_empty():
		while _dealer_should_hit():
			await get_tree().create_timer(0.25).timeout
			await _deal_to(false, true)
	# the stayed hands, one at a time, in the order they stayed
	while not _stayed.is_empty():
		var h: Dictionary = _stayed.pop_front()
		if _split_round:
			await get_tree().create_timer(0.2).timeout
			_set_active(h)
			await _slide_in_from_right(h)
		var pv: int = hand_value(h.cards)[0]
		var dv: int = hand_value(_dealer)[0]
		if dv > 21:
			_settle_hand(h, "win", "Dealer busts")
		elif pv > dv:
			_settle_hand(h, "win", "%d beats %d" % [pv, dv])
		elif pv == dv:
			_settle_hand(h, "push", "Push")
		else:
			_settle_hand(h, "lose", "%d beats %d" % [dv, pv])
		if _split_round:
			await get_tree().create_timer(0.7).timeout
			await _throw_away(h.nodes)
			h.nodes.clear()
	_end_round()


func _dealer_should_hit() -> bool:
	var hv := hand_value(_dealer)
	if hv[0] < 17:
		return true
	return hv[0] == 17 and hv[1] and GameState.stat(GAME, "dealer_hits_soft_17") > 0.0


## outcome: win / blackjack / push / lose. Winnings only: the bet comes back (on wins and pushes) only if
## returns_ante is set for 21. A free split copy's ante was never paid, so it never comes back.
func _settle_hand(h: Dictionary, outcome: String, text: String) -> void:
	var stake := float(ante() * h.mult)
	var paid := _paid(h)
	var back_stake := paid if GameState.returns_ante(GAME) else 0.0
	var back := 0.0
	match outcome:
		"blackjack":
			back = stake * GameState.stat(GAME, "bj_payout") + back_stake
		"win":
			back = stake * GameState.stat(GAME, "win_payout") + back_stake
		"push":
			back = back_stake
	if back > 0.0:
		GameState.add_currency("cash", back)
	var net := back - paid
	_round_net += net
	ledger.append({"cards": h.cards.duplicate(), "mult": h.mult, "free": h.free, "outcome": outcome, "paid": paid,
			"back": back})
	var col := UiKit.GOLD if net > 0 else (UiKit.INK if net == 0 else UiKit.BAD)
	var line := "%s  (%s$%s)" % [text, "+" if net >= 0 else "-", Data.format_amount(absf(net))]
	float_text(line, col, FELT_POS + Vector3(0.3, 0.2, -0.01), 0.4)
	last_result = line


func _end_round() -> void:
	dealer_final = _dealer.duplicate()
	_last_net = _round_net
	if _split_round:
		last_result = "Round  (%s$%s)" % ["+" if _round_net >= 0 else "-", Data.format_amount(absf(_round_net))]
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


static func _rank(id: String) -> String:
	return str(id).split("_")[0]


func _face(id: String) -> Texture2D:
	if not _tex_cache.has(id):
		_tex_cache[id] = load("res://art/textures/cards/%s.png" % id)
	return _tex_cache[id]


func _spawn_card(id: String, at: Vector3) -> Node3D:
	var c := Props.spawn(Props.CARD)
	Props.set_card_face(c, _face(id))
	c.scale = Vector3.ONE * CARD_SCALE
	c.position = at
	c.rotation = Vector3(PI, 0.25, 0)
	add_child(c)
	return c


## sideways: a doubled hand's last card lies across, like at a real table.
func _deal_to(to_player: bool, face_up: bool, sideways := false) -> void:
	if _shoe.is_empty():
		_shuffle_shoe()      # a long split round can run the shoe dry: a fresh one
	var id: String = _shoe.pop_back()
	var hand: Array = _player if to_player else _dealer
	var nodes: Array[Node3D] = _player_nodes if to_player else _dealer_nodes
	hand.append(id)
	var c := _spawn_card(id, SHOE_POS)
	nodes.append(c)
	_layout(nodes, PLAYER_Z if to_player else DEALER_Z, c)
	var t := create_tween().set_parallel(true)
	t.tween_property(c, "rotation", Vector3(0.0 if face_up else PI, PI / 2 if sideways else randf_range(-0.04, 0.04), 0), DEAL_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await t.finished
	_update_labels()


## Spreads a hand around the centre line (x0 = where its middle is); `incoming` flies to its spot with an arc.
func _layout(nodes: Array[Node3D], z: float, incoming: Node3D = null, x0 := 0.0, time := DEAL_TIME) -> void:
	var n := nodes.size()
	for i in n:
		var target := FELT_POS + Vector3(x0 + (i - (n - 1) / 2.0) * CARD_GAP, 0.004 + i * 0.001, z)
		var c := nodes[i]
		var t := create_tween()
		if c == incoming:
			var mid := (c.position + target) / 2.0 + Vector3(0, 0.08, 0)
			t.tween_property(c, "position", mid, time / 2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			t.tween_property(c, "position", target, time / 2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		else:
			t.tween_property(c, "position", target, time).set_trans(Tween.TRANS_SINE)


## Moving whole hands: off to the left (Remaining), off to the right (Stayed), back to the middle.
func _sweep_left(h: Dictionary) -> void:
	_remaining.append(h)
	await _move_hand(h, -OFF_X)
	_refresh_ui()


func _sweep_right(h: Dictionary) -> void:
	await _move_hand(h, OFF_X)
	_refresh_ui()


func _slide_to_middle(h: Dictionary) -> void:
	await _move_hand(h, 0.0)


func _slide_in_from_right(h: Dictionary) -> void:
	_refresh_ui()
	await _move_hand(h, 0.0)


func _move_hand(h: Dictionary, x: float) -> void:
	var nodes: Array[Node3D] = h.nodes
	if nodes.is_empty():
		return
	for c in nodes:
		c.visible = true
	_layout(nodes, PLAYER_Z, null, x, SWEEP_TIME)
	await get_tree().create_timer(SWEEP_TIME).timeout
	for c in nodes:
		c.visible = absf(x) < OFF_X * 0.9
	_update_labels()


## A bust hand, or a settled one: back toward the man and gone.
func _throw_away(nodes: Array[Node3D]) -> void:
	if nodes.is_empty():
		return
	var t := create_tween().set_parallel(true)
	for c in nodes:
		t.tween_property(c, "position", Vector3(SHOE_POS.x - 0.2, c.position.y, SHOE_POS.z - 0.25), 0.3) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		t.tween_property(c, "scale", Vector3.ONE * 0.01, 0.3).set_delay(0.12)
	await t.finished
	for c in nodes:
		c.queue_free()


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
	for c in _player_nodes:
		if is_instance_valid(c):
			all.append(c)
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
	var showing := not _player_nodes.is_empty() and is_instance_valid(_player_nodes[0]) and _player_nodes[0].visible \
			and absf(_player_nodes[0].position.x - FELT_POS.x) < 0.5
	_player_label.text = _value_text(_player) if showing else ""
	if _dealer_nodes.is_empty():
		_dealer_label.text = ""
	elif _hole_hidden:
		_dealer_label.text = _value_text([_dealer[0]])
	else:
		_dealer_label.text = _value_text(_dealer)
	_player_label.modulate = UiKit.BAD if hand_value(_player)[0] > 21 else Color.WHITE
	_dealer_label.modulate = UiKit.BAD if not _hole_hidden and hand_value(_dealer)[0] > 21 else Color.WHITE
	if _deal_hint:
		_deal_hint.visible = phase == Phase.IDLE and not _busy


func _value_text(hand: Array) -> String:
	var hv := hand_value(hand)
	if hv[1] and hv[0] < 21:
		return "%d / %d" % [hv[0] - 10, hv[0]]   # soft hand: show both counts
	return str(hv[0])


# ------------------------------------------------------------------ the ante
func _build_ante() -> void:
	# a white circle printed on the felt
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = CIRCLE_R - 0.0035
	tm.outer_radius = CIRCLE_R
	tm.rings = 48
	ring.mesh = tm
	ring.scale = Vector3(1, 0.08, 1)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.9, 0.84)
	m.roughness = 1.0
	ring.material_override = m
	ring.position = FELT_POS + Vector3(0, 0.0015, ANTE_Z)
	add_child(ring)
	# arrows either side, flat on the felt, gold
	for d in [-1, 1]:
		var a := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.034, 0.03, 0.004)
		a.mesh = pm
		var am := StandardMaterial3D.new()
		am.albedo_color = UiKit.GOLD
		am.roughness = 0.5
		a.material_override = am
		# the prism points +Y; lay it flat (pointing -Z), then turn it to point left / right
		a.rotation = Vector3(-PI / 2, 0, 0)
		a.rotation.y = -PI / 2 * d
		a.position = FELT_POS + Vector3(ARROW_X * d, 0.004, ANTE_Z)
		add_child(a)
		var area := Props.add_click_box(a, Vector3(0.06, 0.06, 0.4), Vector3(0, 0, 0))
		area.set_meta("ante_arrow", d)
		_arrows[d] = {"node": a, "area": area}
	_chip = _spawn_chip(chip_value())
	_chip.position = _chip_home()


func _chip_home() -> Vector3:
	return FELT_POS + Vector3(0, 0.0065, ANTE_Z)


func _spawn_chip(value: int) -> Node3D:
	var root := Props.spawn("res://art/models/ante_chips.glb")
	for c in root.get_children():
		c.visible = str(c.name) == "Chip%d" % value
	root.scale = Vector3.ONE * CHIP_SCALE
	root.set_meta("value", value)
	add_child(root)
	return root


## An arrow: the chip flies off the other way and the next one flies in from the arrow's side. Left = smaller,
## right = bigger; it stops at the ends (no wrapping round).
func cycle_chip(dir: int) -> void:
	if phase != Phase.IDLE or _busy or not can_cycle(dir):
		return
	var avail := chips_available()
	var v: int = avail[avail.find(chip_value()) + dir]
	GameState.flags["twenty_one_chip"] = v
	var old := _chip
	var t := create_tween().set_parallel(true)
	t.tween_property(old, "position:x", FELT_POS.x - OFF_X * dir, CHIP_FLY).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(old.queue_free)
	_chip = _spawn_chip(v)
	_chip.position = _chip_home() + Vector3(OFF_X * dir, 0, 0)
	create_tween().tween_property(_chip, "position", _chip_home(), CHIP_FLY).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_refresh_ui()
	info_changed.emit()


## The felt's things that follow the game: arrows, the printing, the chip in the circle.
func _sync_table() -> void:
	_update_arrows()
	_update_words()
	if is_instance_valid(_chip) and phase == Phase.IDLE and not _busy and int(_chip.get_meta("value", 0)) != chip_value():
		_chip.queue_free()        # the chosen chip isn't unlocked (a fresh game): show the one in use
		_chip = _spawn_chip(chip_value())
		_chip.position = _chip_home()


## Whether there's an unlocked chip that way (-1 smaller, 1 bigger).
func can_cycle(dir: int) -> bool:
	var avail := chips_available()
	var i := avail.find(chip_value()) + dir
	return i >= 0 and i < avail.size()


## Each arrow only when there's a chip to switch to its way, and only between hands (the ante is locked in for one).
func _update_arrows() -> void:
	for d in _arrows:
		var show := can_cycle(d) and phase == Phase.IDLE and not _busy
		_arrows[d].node.visible = show
		_arrows[d].area.input_ray_pickable = show
		(_arrows[d].area.get_child(0) as CollisionShape3D).disabled = not show


## "BLACKJACK PAYS 3 TO 2 - DEALER STAYS ON SOFT 17", following the payout (Queen of Spades) and the rule.
func _update_words() -> void:
	if not _words:
		return
	var soft := "DEALER HITS SOFT 17" if GameState.stat(GAME, "dealer_hits_soft_17") > 0.0 else "DEALER STAYS ON SOFT 17"
	_words.text = "BLACKJACK PAYS %s  \u2022  %s" % [odds_text(GameState.stat(GAME, "bj_payout")).to_upper(), soft]


## 1.5 -> "3 to 2", 2 -> "2 to 1".
static func odds_text(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return "%d to 1" % roundi(v)
	return "%d to 2" % roundi(v * 2.0)


# ------------------------------------------------------------------ close-up controls
## Four buttons along the bottom: Stay, Hit, Double Down, Split. Locked ones show a padlock and "?"; once
## unlocked they show their Queen, so you know which card upgrades them. The hand stacks' counts sit at the
## sides while a split round is on.
func make_focus_ui() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	UiKit.anchor(row, 0.5, 1.0, Vector2(0, -70), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	root.add_child(row)
	var stay_b := UiKit.button("Stay", stay, 22)
	var hit_b := UiKit.button("Hit", hit, 22)
	var dbl := _extra_button("double_down", "q_pentacles", double_down)
	var spl := _extra_button("split", "q_swords", split)
	for b in [stay_b, hit_b, dbl, spl]:
		b.custom_minimum_size = Vector2(130, 52)
		row.add_child(b)
	dbl.custom_minimum_size.x = 230     # room for "Quintuple Down" beside its Queen
	spl.custom_minimum_size.x = 150

	var left := _stack_box("Remaining Hands")
	UiKit.anchor(left[0], 0.0, 0.5, Vector2(20, 0), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH)
	root.add_child(left[0])
	var right := _stack_box("Stayed Hands")
	UiKit.anchor(right[0], 1.0, 0.5, Vector2(-20, 0), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BOTH)
	root.add_child(right[0])

	_ui = root
	_ui_parts = {"stay": stay_b, "hit": hit_b, "double": dbl, "split": spl, "row": row,
			"remaining": left[0], "remaining_n": left[1], "stayed": right[0], "stayed_n": right[1]}
	_refresh_ui()
	return root


## Double Down / Split: padlock and "?" while locked; the Queen's tag and the name once unlocked.
func _extra_button(id: String, queen: String, cb: Callable) -> Button:
	if not GameState.is_unlocked(GAME, id):
		var lb := UiKit.locked_button("?", 22)
		lb.set_meta("locked", true)
		return lb
	var b := UiKit.button("", cb, 22)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.add_child(UiKit.card_tag(queen, 20))
	var l := UiKit.label("", 20)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	b.add_child(h)
	b.set_meta("name_label", l)
	b.set_meta("unlocked_id", id)
	return b


func _stack_box(title: String) -> Array:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UiKit.tooltip_style())
	var l := UiKit.label(title + ": 0", 20, UiKit.INK)
	p.add_child(l)
	p.set_meta("title", title)
	return [p, l]


func _refresh_ui() -> void:
	_sync_table()
	if not is_instance_valid(_ui):
		return
	# a Queen gained while sitting here: rebuild the buttons so the lock comes off
	for key in ["double", "split"]:
		var b: Button = _ui_parts[key]
		var id := "double_down" if key == "double" else "split"
		if b.has_meta("locked") and GameState.is_unlocked(GAME, id):
			var nb := _extra_button(id, "q_pentacles" if key == "double" else "q_swords", double_down if key == "double" else split)
			nb.custom_minimum_size = b.custom_minimum_size
			var row: HBoxContainer = _ui_parts.row
			row.add_child(nb)
			row.move_child(nb, b.get_index())
			b.queue_free()
			_ui_parts[key] = nb
	var playing := _can_play()
	_ui_parts.stay.disabled = not playing
	_ui_parts.hit.disabled = not playing or _hand.get("aces", false)
	var dbl: Button = _ui_parts.double
	if dbl.has_meta("name_label"):
		dbl.get_meta("name_label").text = MULT_NAMES.get(double_mult(), "Double Down")
		dbl.disabled = not can_double()
	var spl: Button = _ui_parts.split
	if spl.has_meta("name_label"):
		spl.get_meta("name_label").text = "Split"
		spl.disabled = not can_split()
	for b in [_ui_parts.double, _ui_parts.split]:
		if b.has_meta("name_label"):
			b.get_meta("name_label").modulate = Color(1, 1, 1, 0.4) if b.disabled else Color.WHITE
	var show := _split_round
	_ui_parts.remaining.visible = show
	_ui_parts.stayed.visible = show
	_ui_parts.remaining_n.text = "Remaining Hands: %d" % _remaining.size()
	_ui_parts.stayed_n.text = "Stayed Hands: %d" % _stayed.size()
	_update_labels()


# ------------------------------------------------------------------ panel
func get_info() -> Array:
	var rows := [["Ante", "$%d" % ante()],
			["21 in two cards", "pays " + odds_text(GameState.stat(GAME, "bj_payout"))],
			["Other wins", "pay 1:1"]]
	if last_result != "":
		rows.append(["Last hand", last_result])
	return rows
