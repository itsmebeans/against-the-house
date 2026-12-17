class_name YachtGame
extends Node3D
## Yacht - a Dice variant (unlocked by the King of Diamonds), after Yacht Dice. Lives inside DiceStation.
## Top to bottom as you look at it: the tray (a little bigger than Bones'), then every d6 you own in rows
## (suit order, copies included). Click dice in the rows to choose exactly 5 (the first 5 are chosen to start;
## a 6th replaces the one chosen longest ago). Roll (the button, or Space) pays the buy-in - the Dice game's
## ante for those 5 dice - and tosses them. The scoring hands on the right light up for what you rolled:
## click one to take its Cardboard (Game Stats hand_*). That ends the round and the dice come back to you.
## Nothing lit and no Re-Rolls left: the round is lost.
## 9 of Clubs: free Re-Rolls (the button by Roll; "?" until unlocked) re-toss every die that isn't locked.
## 9 of Swords: click dice in the tray to lock them (a gold disc and a padlock); they stay put on a Re-Roll.

signal changed
signal popup(text: String, color: Color, at: Vector3)

const GAME := "yacht"
const TABLE_Y := 0.95
const TRAY_POS := Vector3(0, TABLE_Y, -0.02)
const TRAY_W := 0.54   # inner size - keep in step with build_props.py (YACHT_W / YACHT_D)
const TRAY_D := 0.34
const TRAY_H := 0.05
const ROW_Z := 0.27            # the first row of your dice, in front of the tray (nearest you)
const ROW_GAP := 0.075         # between rows
const ROW_COLS := 10
const ROW_STEP := 0.068
const DICE := 5                # dice rolled
const SETTLE_TIME := 0.4
const MAX_ROLL_TIME := 9.0
const MAX_NUDGES := 5
## The scoring hands, easiest first: [id (Game Stats hand_<id> = the Cardboard it pays), name].
const HANDS := [["pair", "Pair"], ["two_pair", "Two Pair"], ["three", "Three of a Kind"],
		["small_straight", "Small Straight"], ["full_house", "Full House"], ["large_straight", "Large Straight"],
		["four", "Four of a Kind"], ["yacht", "Yacht"]]

var in_round := false          # buy-in paid, the hands are open
var rolling := false
var rerolls_left := 0
var last_values: Array = []
var claimable: Array = []      # hand ids lit for the dice in the tray
var last_result := ""          # "", a hand id (taken), "none" (nothing scored)
var chosen: Array = []         # row indexes of the 5 dice to roll, in the order chosen
var locked: Array = []         # tray indexes (into _dice) locked in place
var _row: Array = []           # [{kind, die, plate}]
var _dice: Array[Die] = []     # the dice in the tray, same order as chosen
var _labels: Array = []        # value label per tray die (or null)
var _lock_marks: Array = []    # [disc, padlock] per tray die (or null)
var _gate: CollisionShape3D
var _roll_t := 0.0
var _still_t := 0.0
var _nudges := 0
var _ui: Control
var _roll_button: Button
var _reroll_button: Button
var _hand_buttons := {}
var _lock_pips: HBoxContainer


func _ready() -> void:
	var tray := Props.spawn("res://art/models/yacht_tray.glb")
	tray.position = TRAY_POS
	add_child(tray)
	_build_colliders()
	build_row()
	GameState.card_changed.connect(func(id, _c):
		if str(id).begins_with("6_") and not rolling and not in_round:
			build_row()
		if id in ["9_clubs", "9_swords", "9_spades"]:
			_fill_ui()
		changed.emit())
	changed.connect(_refresh_ui)


## The table is rebuilt (e.g. a new game unlocked) mid-round: take the best hand rather than lose it.
func _exit_tree() -> void:
	if in_round and not rolling and GameState.playing and not claimable.is_empty():
		claim(claimable[-1], false)


func _build_colliders() -> void:
	var body := StaticBody3D.new()
	body.position = TRAY_POS
	body.collision_layer = Die.LAYER
	body.collision_mask = Die.LAYER
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.2
	body.physics_material_override = pm
	add_child(body)
	var tall := 0.4
	_box(body, Vector3(TRAY_W + 0.4, 0.04, TRAY_D + 0.4), Vector3(0, -0.01, 0))
	_box(body, Vector3(0.05, tall, TRAY_D + 0.1), Vector3(-TRAY_W / 2 - 0.025, tall / 2, 0))
	_box(body, Vector3(TRAY_W + 0.1, tall, 0.05), Vector3(0, tall / 2, -TRAY_D / 2 - 0.025))
	_box(body, Vector3(TRAY_W + 0.1, tall, 0.05), Vector3(0, tall / 2, TRAY_D / 2 + 0.025))
	_box(body, Vector3(0.05, TRAY_H, TRAY_D + 0.1), Vector3(TRAY_W / 2 + 0.025, TRAY_H / 2, 0))
	_gate = _box(body, Vector3(0.05, tall, TRAY_D + 0.1), Vector3(TRAY_W / 2 + 0.025, tall / 2, 0))
	_gate.disabled = true
	_box(body, Vector3(TRAY_W + 0.4, 0.04, TRAY_D + 0.4), Vector3(0, tall, 0))


func _box(body: StaticBody3D, size: Vector3, pos: Vector3) -> CollisionShape3D:
	var s := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	s.shape = b
	s.position = pos
	body.add_child(s)
	return s


# ------------------------------------------------------------------ your dice
## Every d6 you own (copies too), in suit order.
static func owned_kinds() -> Array:
	return DiceStation.owned_kinds().filter(func(k): return k != "d20")


## Rows of up to ROW_COLS dice, each row centred, in front of the tray.
func build_row() -> void:
	for r in _row:
		r.die.queue_free()
	_row = []
	var kinds := owned_kinds()
	for i in kinds.size():
		var row := i / ROW_COLS
		var in_row := mini(ROW_COLS, kinds.size() - row * ROW_COLS)
		var col := i % ROW_COLS
		var d := Die.create(kinds[i])
		d.freeze = true
		d.position = Vector3((col - (in_row - 1) / 2.0) * ROW_STEP, TABLE_Y + Die.D6_SIZE / 2 + 0.001, ROW_Z + row * ROW_GAP)
		d.rotation = Vector3(0, randf_range(-0.25, 0.25), 0)
		d.set_meta("row_index", i)
		add_child(d)
		Props.add_click_box(d, Vector3(0.06, 0.07, 0.06))
		var plate := MeshInstance3D.new()   # a gold plate under a chosen die (as in Bones and Dice)
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.062, 0.062)
		plate.mesh = pm
		plate.material_override = _gold()
		plate.position = Vector3(0, -Die.D6_SIZE / 2 + 0.0005, 0)
		plate.visible = false
		d.add_child(plate)
		_row.append({"kind": kinds[i], "die": d, "plate": plate})
	chosen = []
	for i in mini(DICE, _row.size()):
		chosen.append(i)
	_show_choice()


static func _gold() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.8, 0.3)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.7, 0.2)
	m.emission_energy_multiplier = 0.6
	return m


func _show_choice() -> void:
	for i in _row.size():
		var on := i in chosen
		_row[i].plate.visible = on
		_row[i].die.position.y = TABLE_Y + Die.D6_SIZE / 2 + (0.012 if on else 0.001)
		_row[i].die.visible = not (on and not _dice.is_empty())   # it's in the tray
	changed.emit()


## Click a die in your rows: chosen dice go back; a new one is chosen (replacing the one chosen longest ago
## when 5 already are).
func choose(index: int) -> void:
	if rolling or index < 0 or index >= _row.size():
		return
	if in_round:
		popup.emit("Score first to change dice", UiKit.DIM, TRAY_POS + Vector3(0, 0.12, 0))
		return
	if not _dice.is_empty():
		_clear_dice()   # the last round's dice come back
	if index in chosen:
		chosen.erase(index)
	else:
		chosen.append(index)
		if chosen.size() > DICE:
			chosen.pop_front()
	_show_choice()


func chosen_kinds() -> Array:
	return chosen.map(func(i): return _row[i].kind)


func buy_in() -> Array:
	var sel := {}
	for k in chosen_kinds():
		sel[k] = int(sel.get(k, 0)) + 1
	return DiceMenu.ante_for(sel)


func clicked(collider: Node) -> void:
	var n: Node = collider
	while n and n != self:
		if n.has_meta("row_index"):
			choose(int(n.get_meta("row_index")))
			return
		if n.has_meta("tray_die"):
			toggle_lock(int(n.get_meta("tray_die")))
			return
		n = n.get_parent()


# ------------------------------------------------------------------ playing
func max_rerolls() -> int:
	return int(GameState.stat(GAME, "rerolls")) if GameState.is_unlocked(GAME, "reroll") else 0


func max_locks() -> int:
	return int(GameState.stat(GAME, "locks")) if GameState.is_unlocked(GAME, "lock") else 0


func can_roll() -> bool:
	return not rolling and not in_round and chosen.size() == DICE and not GameState.ended


func can_reroll() -> bool:
	return in_round and not rolling and rerolls_left > 0 and locked.size() < _dice.size()


## Roll: pay the buy-in and toss the 5 chosen dice.
func roll() -> void:
	if rolling or in_round or GameState.ended:
		return
	if chosen.size() != DICE:
		popup.emit("Choose %d dice" % DICE if _row.size() >= DICE else "Need %d dice" % DICE, UiKit.DIM,
				TRAY_POS + Vector3(0, 0.12, 0))
		return
	if not GameState.spend_all(buy_in()):
		popup.emit("Can't cover the buy-in", UiKit.BAD, TRAY_POS + Vector3(0, 0.12, 0))
		return
	_clear_dice()
	in_round = true
	rerolls_left = max_rerolls()
	locked = []
	last_result = ""
	var kinds := chosen_kinds()
	for i in kinds.size():
		_dice.append(null)
		_labels.append(null)
		_lock_marks.append(null)
	_toss(range(kinds.size()))
	_show_choice()


## Re-Roll (free): every die that isn't locked is tossed again.
func reroll() -> void:
	if not can_reroll():
		return
	rerolls_left -= 1
	var again: Array = []
	for i in _dice.size():
		if i not in locked:
			again.append(i)
	_toss(again)


func _toss(which: Array) -> void:
	rolling = true
	claimable = []
	_roll_t = 0.0
	_still_t = 0.0
	_nudges = 0
	_gate.disabled = true
	var kinds := chosen_kinds()
	for n in which.size():
		var i: int = which[n]
		if _dice[i]:
			_dice[i].queue_free()
		if _labels[i]:
			_labels[i].queue_free()
			_labels[i] = null
		var d := Die.create(kinds[i])
		d.position = TRAY_POS + Vector3(TRAY_W / 2 + 0.07, 0.1 + n * 0.025, -0.12 + n * 0.06)
		d.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		d.linear_velocity = Vector3(randf_range(-1.9, -1.2), randf_range(0.1, 0.4), randf_range(-0.3, 0.3))
		d.angular_velocity = Vector3(randf_range(-30, 30), randf_range(-30, 30), randf_range(-30, 30))
		d.set_meta("tray_die", i)
		add_child(d)
		Props.add_click_box(d, Vector3(0.065, 0.065, 0.065))
		_dice[i] = d
	for i in _dice.size():
		_label_die(i, -1)   # hide the old values while the dice are in the air
	get_tree().create_timer(0.4).timeout.connect(func(): _gate.disabled = false)
	changed.emit()


func _physics_process(delta: float) -> void:
	if not rolling:
		return
	_roll_t += delta
	if _roll_t < 0.7:
		return
	var all_still := true
	for d in _dice:
		if not d.freeze and not d.is_settled():
			all_still = false
			break
	_still_t = _still_t + delta if all_still else 0.0
	if _still_t >= SETTLE_TIME or _roll_t >= MAX_ROLL_TIME:
		_finish()


func _finish() -> void:
	if _nudges < MAX_NUDGES and _roll_t < MAX_ROLL_TIME:
		var cocked := false
		for d in _dice:
			if not d.freeze and d.read_top()[1] < 0.95:
				cocked = true
				d.sleeping = false
				d.apply_central_impulse(Vector3(randf_range(-0.01, 0.01), 0.035, randf_range(-0.01, 0.01)))
				d.apply_torque_impulse(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.0006)
		if cocked:
			_nudges += 1
			_still_t = 0.0
			return
	rolling = false
	last_values = []
	for i in _dice.size():
		_dice[i].freeze = true   # settled: locked dice must not be knocked about by a Re-Roll
		var v: int = _dice[i].read_top()[0]
		last_values.append(v)
		_label_die(i, v)
	claimable = hands_for(last_values)
	if claimable.is_empty() and rerolls_left <= 0:
		_end_round("none")
		popup.emit("No score", UiKit.BAD, TRAY_POS + Vector3(0, 0.12, -TRAY_D / 2))
	changed.emit()


## Take a lit hand's Cardboard. Ends the round; the dice come back to you.
func claim(hand: String, animate := true) -> void:
	if rolling or not in_round or hand not in claimable:
		return
	var win := hand_pay(hand)
	GameState.add_currency("cardboard", win)
	if GameState.returns_ante(GAME):
		for c in buy_in():
			GameState.add_currency(c[0], float(c[1]))
	if animate:
		popup.emit("%s  +%s Cardboard" % [hand_name(hand), Data.format_amount(win)], UiKit.GOLD,
				TRAY_POS + Vector3(0, 0.12, -TRAY_D / 2))
	_end_round(hand)
	_clear_dice()
	_show_choice()


func _end_round(result: String) -> void:
	in_round = false
	rerolls_left = 0
	claimable = []
	last_result = result
	for i in locked.duplicate():
		_set_locked(i, false)
	locked = []


## Click a die in the tray after a roll: lock it (if you've a lock to spare), click again to unlock.
func toggle_lock(i: int) -> void:
	if not in_round or rolling or i < 0 or i >= _dice.size():
		return
	if i in locked:
		locked.erase(i)
		_set_locked(i, false)
	elif locked.size() < max_locks():
		locked.append(i)
		_set_locked(i, true)
	elif max_locks() > 0:
		popup.emit("No locks left", UiKit.DIM, _dice[i].position + Vector3(0, 0.08, 0))
	changed.emit()


func _set_locked(i: int, on: bool) -> void:
	if _lock_marks[i]:
		for n in _lock_marks[i]:
			n.queue_free()
		_lock_marks[i] = null
	if not on or not _dice[i]:
		return
	var disc := MeshInstance3D.new()   # a gold disc under it, on the felt
	var cm := CylinderMesh.new()
	cm.top_radius = 0.042
	cm.bottom_radius = 0.042
	cm.height = 0.002
	cm.radial_segments = 32
	disc.mesh = cm
	disc.material_override = _gold()
	disc.position = Vector3(_dice[i].position.x, TRAY_POS.y + 0.0105, _dice[i].position.z)
	add_child(disc)
	var pad := Sprite3D.new()          # and a padlock over it
	pad.texture = UiKit.LOCK_ICON
	pad.modulate = UiKit.GOLD
	pad.pixel_size = 0.0011
	pad.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pad.no_depth_test = true
	pad.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	pad.position = _dice[i].position + Vector3(-0.03, 0.045, -0.025)
	labels().add_child(pad)
	_lock_marks[i] = [disc, pad]


## The hands these five values make (ids, easiest first). A hand counts when the dice contain it: a Full
## House is also a Pair, Two Pair and Three of a Kind.
static func hands_for(values: Array) -> Array:
	var counts := {}
	for v in values:
		counts[v] = int(counts.get(v, 0)) + 1
	var c: Array = counts.values()
	c.sort()
	var top: int = c.back() if not c.is_empty() else 0
	var pairs := c.filter(func(n): return n >= 2).size()
	var run := 0
	var best_run := 0
	for v in range(1, 7):
		run = run + 1 if counts.has(v) else 0
		best_run = maxi(best_run, run)
	var out: Array = []
	for h in HANDS:
		var ok := false
		match h[0]:
			"pair": ok = top >= 2
			"two_pair": ok = pairs >= 2
			"three": ok = top >= 3
			"small_straight": ok = best_run >= 4
			"full_house": ok = c == [2, 3]
			"large_straight": ok = best_run >= 5
			"four": ok = top >= 4
			"yacht": ok = top >= 5
		if ok:
			out.append(h[0])
	return out


## The Cardboard a hand pays: its Game Stats hand_<id> x the Payout Multiplier (9 of Spades).
static func hand_pay(id: String) -> float:
	return GameState.stat(GAME, "hand_" + id) * GameState.stat(GAME, "payout_mult")


static func hand_name(id: String) -> String:
	for h in HANDS:
		if h[0] == id:
			return h[1]
	return id


func _label_die(i: int, v: int) -> void:
	if _labels[i]:
		_labels[i].queue_free()
		_labels[i] = null
	if v < 0:
		return
	var l := Label3D.new()
	l.text = str(v)
	l.font_size = 32
	l.pixel_size = 0.0008
	l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = _dice[i].position + Vector3(0.03, 0.045, -0.025)
	labels().add_child(l)
	_labels[i] = l


## Where floating labels go: the station's label layer (shown only in the close-up).
func labels() -> Node3D:
	var st := get_parent() as Station
	return st.label_layer(self) if st else self


func _clear_dice() -> void:
	for i in _dice.size():
		if _lock_marks[i]:
			for n in _lock_marks[i]:
				n.queue_free()
		if _labels[i]:
			_labels[i].queue_free()
		if _dice[i]:
			_dice[i].queue_free()
	_dice.clear()
	_labels.clear()
	_lock_marks.clear()
	locked = []


## Leaving Yacht (switching variant): take the best lit hand, then the game starts fresh.
func tidy() -> void:
	if rolling:
		return
	if in_round and not claimable.is_empty():
		claim(claimable[-1], false)
	if in_round:
		_end_round("none")
	last_values = []
	last_result = ""
	_clear_dice()
	_show_choice()


# ------------------------------------------------------------------ the close-up UI
func focus_view() -> Dictionary:
	# leaning over the table: the tray at the top of the view, your dice below it
	# (a touch right of centre, so the scoring hands on the right of the screen don't cover the tray)
	return {"pos": Vector3(0.1, TABLE_Y + 0.86, 0.47), "rot": Vector3(-64, 0, 0), "fov": 50.0}


## Roll and Re-Roll (bottom middle), the lock pips above them, the scoring hands on the right.
func make_ui() -> Control:
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_ui()
	return _ui


func _fill_ui() -> void:
	if not is_instance_valid(_ui):
		return
	for c in _ui.get_children():
		c.queue_free()
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	UiKit.anchor(buttons, 0.5, 1.0, Vector2(0, -70), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	_ui.add_child(buttons)
	# the locks you have, left of Roll: gold padlock = free, dim = in use (only once unlocked)
	_lock_pips = HBoxContainer.new()
	_lock_pips.add_theme_constant_override("separation", 6)
	_lock_pips.alignment = BoxContainer.ALIGNMENT_CENTER
	_lock_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if GameState.is_unlocked(GAME, "lock"):
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UiKit.tooltip_style())
		box.custom_minimum_size = Vector2(0, 64)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(_lock_pips)
		buttons.add_child(box)
	_roll_button = Button.new()
	_roll_button.custom_minimum_size = Vector2(240, 64)
	_roll_button.focus_mode = Control.FOCUS_NONE
	_roll_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_roll_button.pressed.connect(roll)
	_roll_button.add_child(_content())
	buttons.add_child(_roll_button)
	if GameState.is_unlocked(GAME, "reroll"):
		_reroll_button = Button.new()
		_reroll_button.pressed.connect(reroll)
		_reroll_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_reroll_button.add_child(_content())
	else:
		_reroll_button = UiKit.locked_button("?", 22)
	_reroll_button.custom_minimum_size = Vector2(220, 64)
	_reroll_button.focus_mode = Control.FOCUS_NONE
	buttons.add_child(_reroll_button)
	# the scoring hands
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.tooltip_style())
	panel.custom_minimum_size = Vector2(300, 0)
	UiKit.anchor(panel, 1.0, 0.42, Vector2(-UiKit.SAFE_RIGHT - 16, 0), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BOTH)
	_ui.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	panel.add_child(list)
	var title := UiKit.label("[placeholder] Scoring Hands", 20, UiKit.DIM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(title)
	var mult := GameState.stat(GAME, "payout_mult")
	if mult > 1.0:   # 9 of Spades: the amounts below already include it
		var m := HBoxContainer.new()
		m.alignment = BoxContainer.ALIGNMENT_CENTER
		m.add_theme_constant_override("separation", 8)
		m.add_child(UiKit.card_tag("9_spades", 20))
		m.add_child(UiKit.label("Payout x" + Data.format_amount(mult), 20, UiKit.GOLD))
		list.add_child(m)
	_hand_buttons = {}
	for h in HANDS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(280, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(claim.bind(h[0]))
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12
		row.offset_right = -12
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_l := UiKit.label(h[1], 20)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_l)
		var ic := UiKit.icon(Data.currency_icon("cardboard"), 20, UiKit.currency_tint("cardboard"))
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		var amt := UiKit.label(Data.format_amount(hand_pay(h[0])), 20)
		amt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(amt)
		b.add_child(row)
		b.set_meta("labels", [name_l, amt])
		list.add_child(b)
		_hand_buttons[h[0]] = b
	_refresh_ui()


static func _content() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "Content"
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _refresh_ui() -> void:
	if not is_instance_valid(_roll_button):
		return
	var h: HBoxContainer = _roll_button.get_node("Content")
	for c in h.get_children():
		c.queue_free()
	if rolling:
		h.add_child(UiKit.label("Rolling...", 24, UiKit.DIM))
	else:
		h.add_child(UiKit.label("Roll", 26, UiKit.GOLD if can_roll() else UiKit.DIM))
		for c in buy_in():
			h.add_child(UiKit.icon(Data.currency_icon(c[0]), 22, UiKit.currency_tint(c[0])))
			h.add_child(UiKit.label(Data.format_amount(c[1]), 22))
	_roll_button.disabled = not can_roll()
	if is_instance_valid(_reroll_button) and _reroll_button.has_node("Content"):
		var r: HBoxContainer = _reroll_button.get_node("Content")
		for c in r.get_children():
			c.queue_free()
		var on := can_reroll()
		r.add_child(UiKit.card_tag("9_clubs", 20))
		r.add_child(UiKit.label("Re-Roll", 24, UiKit.GOLD if on else UiKit.DIM))
		# how many are left this round (all of them between rounds)
		r.add_child(UiKit.label("x%d" % (rerolls_left if in_round else max_rerolls()), 20, UiKit.INK if on else UiKit.DIM))
		_reroll_button.disabled = not on
	if is_instance_valid(_lock_pips):
		for c in _lock_pips.get_children():
			c.queue_free()
		if GameState.is_unlocked(GAME, "lock"):
			_lock_pips.add_child(UiKit.card_tag("9_swords", 20))
			for i in max_locks():
				var spare := i < max_locks() - locked.size()
				_lock_pips.add_child(UiKit.icon(UiKit.LOCK_ICON, 30, UiKit.GOLD if spare else Color(UiKit.DIM, 0.5)))
	for id in _hand_buttons:
		var b: Button = _hand_buttons[id]
		var lit: bool = id in claimable and in_round and not rolling
		b.disabled = not lit
		for l in b.get_meta("labels"):
			(l as Label).add_theme_color_override("font_color", UiKit.GOLD if lit else UiKit.DIM)
		b.modulate = Color.WHITE if lit else Color(1, 1, 1, 0.75)


func get_info() -> Array:
	var rows := [["Your dice", str(_row.size())], ["Chosen", "%d / %d" % [chosen.size(), DICE]]]
	var parts: Array = []
	for c in buy_in():
		parts.append(("$" if c[0] == "cash" else "") + Data.format_amount(c[1]) + ("" if c[0] == "cash" else " " + str(c[0])))
	rows.append(["Buy-in", " + ".join(parts) if not parts.is_empty() else "-"])
	if not last_values.is_empty():
		rows.append(["Last roll", ", ".join(last_values.map(func(v): return str(v)))])
	return rows
