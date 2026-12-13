class_name BonesGame
extends Node3D
## Bones - a Dice variant (unlocked by the King of Hearts), a simpler Craps. Lives inside DiceStation.
## No panels: everything is on the table, top to bottom as you look at it - the bank counter (a pewter
## tally counter with a pull lever, TallyCounter), the small tray, and a row of every die you own (copies of
## each suit's 6) in suit order, always centred. Click two dice in the row to choose them (the first two are
## chosen to start). Click the tray to roll - the only way to roll. Pull the lever to cash out.
## The first roll of a run pays the buy-in (the Dice game's ante for those two dice). Each roll adds the
## total x point_value to the bank; rolling bust_total (7) busts and the bank is lost. Payout banks it as
## cash any time and ends the run. With fewer than two dice, he says "bones_one_die" (every time).

signal changed
signal speak(trigger: String)
signal popup(text: String, color: Color, at: Vector3)

const GAME := "bones"
const TABLE_Y := 0.95
const TRAY_POS := Vector3(0, TABLE_Y, 0.06)
const COUNTER_POS := Vector3(0, TABLE_Y, -0.27)   # behind the tray (further from you)
const COUNTER_SCALE := 1.25
const TRAY_W := 0.44   # inner size - keep in step with build_props.py (BONES_W / BONES_D)
const TRAY_D := 0.28
const TRAY_H := 0.05
const ROW_Z := 0.31            # the row of dice, on the table in front of the tray (nearest you)
const ROW_MAX_W := 0.6
const ROW_STEP := 0.07
const SETTLE_TIME := 0.4
const MAX_ROLL_TIME := 9.0
const MAX_NUDGES := 5

var bank := 0.0
var in_run := false            # buy-in paid, bank open
var rolling := false
var last_values: Array = []
var last_result := ""          # "", "bank", "bust", "paid"
var chosen: Array = []         # row indexes of the two dice to roll
var _row: Array = []           # [{kind, die, plate}]
var _dice: Array[Die] = []
var _labels: Array[Label3D] = []
var _gate: CollisionShape3D
var _roll_t := 0.0
var _still_t := 0.0
var _nudges := 0
var counter: TallyCounter


func _ready() -> void:
	var tray := Props.spawn("res://art/models/bones_tray.glb")
	tray.position = TRAY_POS
	add_child(tray)
	Props.add_click_box(tray, Vector3(TRAY_W + 0.06, 0.1, TRAY_D + 0.06), Vector3(0, 0.05, 0)).set_meta("tray", true)
	counter = TallyCounter.new()
	counter.position = COUNTER_POS
	counter.scale = Vector3.ONE * COUNTER_SCALE
	add_child(counter)
	# the lever is the cash-out: a click box around the arm and bulb (it swings with the lever)
	Props.add_click_box(counter.lever, Vector3(0.07, 0.22, 0.07), Vector3(0.012, 0.1, 0)).set_meta("lever", true)
	_build_colliders()
	build_row()
	GameState.card_changed.connect(func(id, _c):
		if str(id).begins_with("6_") and not rolling and not in_run:
			build_row())


## The table is rebuilt (e.g. a new game unlocked) while a run is open: bank it rather than lose it.
func _exit_tree() -> void:
	if in_run and bank > 0.0 and GameState.playing and not rolling:
		payout(false)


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


# ------------------------------------------------------------------ the row of dice
## Every d6 you own, in suit order, centred under the tray.
## One die of each suit you have (copies of a suit's 6 add dice in the Dice game, not here).
static func owned_kinds() -> Array:
	var out: Array = []
	for k in DiceMenu.KINDS:
		if DiceMenu.available(k) > 0:
			out.append(k)
	return out


func build_row() -> void:
	for r in _row:
		r.die.queue_free()
		r.tag.queue_free()
	_row = []
	var kinds := owned_kinds()
	var step := minf(ROW_STEP, ROW_MAX_W / maxf(kinds.size() - 1, 1))
	var x0 := -step * (kinds.size() - 1) / 2.0
	for i in kinds.size():
		var d := Die.create(kinds[i])
		d.freeze = true
		d.position = Vector3(x0 + i * step, TABLE_Y + Die.D6_SIZE / 2 + 0.001, ROW_Z)
		d.rotation = Vector3(0, randf_range(-0.25, 0.25), 0)
		d.set_meta("row_index", i)
		add_child(d)
		Props.add_click_box(d, Vector3(0.06, 0.07, 0.06))
		# a gold plate under a chosen die
		var plate := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.062, 0.062)
		plate.mesh = pm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.8, 0.3)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.7, 0.2)
		m.emission_energy_multiplier = 0.6
		plate.material_override = m
		plate.position = Vector3(0, -Die.D6_SIZE / 2 + 0.0005, 0)
		plate.visible = false
		d.add_child(plate)
		var tag := _cost_tag(kinds[i])
		tag.position = Vector3(d.position.x, TABLE_Y + 0.105, ROW_Z)
		labels().add_child(tag)
		_row.append({"kind": kinds[i], "die": d, "plate": plate, "tag": tag})
	chosen = []
	for i in mini(2, _row.size()):
		chosen.append(i)
	_show_choice()


## What rolling this die costs, floating over it while it's chosen: "$3" for a basic die, or 1 of its
## Minor currency (icon in the suit's colour + amount) - the Dice game's ante_basic / ante_minor.
func _cost_tag(kind: String) -> Node3D:
	var tag := Node3D.new()
	var cur := Die.ante_currency(kind)
	var amount := GameState.stat("dice", "ante_basic" if cur == "cash" else "ante_minor")
	var l := Label3D.new()
	l.font_size = 48
	l.pixel_size = 0.0007
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	tag.add_child(l)
	if cur == "cash":
		l.text = "$" + Data.format_amount(amount)
		l.modulate = UiKit.CASH_GREEN
	else:
		l.text = Data.format_amount(amount)
		l.modulate = Color.WHITE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.position.x = 0.002
		var icon := Sprite3D.new()
		icon.texture = Data.currency_icon(cur)
		icon.modulate = UiKit.currency_tint(cur)
		icon.pixel_size = 0.0006
		icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		icon.no_depth_test = true
		icon.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		icon.position.x = -0.016
		tag.add_child(icon)
	return tag


func _show_choice() -> void:
	for i in _row.size():
		var on := i in chosen
		_row[i].plate.visible = on
		_row[i].die.position.y = TABLE_Y + Die.D6_SIZE / 2 + (0.012 if on else 0.001)
		_row[i].die.visible = not (on and not _dice.is_empty())   # it's in the tray
		_row[i].tag.visible = on and _row[i].die.visible
	changed.emit()


## Click a die in the row: it becomes one of the two you roll (replacing the one chosen longest ago).
func choose(index: int) -> void:
	if in_run or rolling or index < 0 or index >= _row.size():
		if in_run:
			popup.emit("Pay out first to change dice", UiKit.DIM, TRAY_POS + Vector3(0, 0.15, 0))
		return
	if index in chosen:
		return
	chosen.append(index)
	if chosen.size() > 2:
		chosen.pop_front()
	_show_choice()


func clicked(collider: Node) -> void:
	var n: Node = collider
	while n and n != self:
		if n.has_meta("row_index"):
			choose(int(n.get_meta("row_index")))
			return
		if n.has_meta("lever"):
			pull_lever()
			return
		if n.has_meta("tray"):
			roll()
			return
		n = n.get_parent()


func chosen_kinds() -> Array:
	return chosen.map(func(i): return _row[i].kind)


func buy_in() -> Array:
	var sel := {}
	for k in chosen_kinds():
		sel[k] = int(sel.get(k, 0)) + 1
	return DiceMenu.ante_for(sel)


# ------------------------------------------------------------------ playing
func roll() -> void:
	if rolling or GameState.ended or counter.resetting:
		return   # not while the counter runs back to 0 (bust or cash-out)
	if _row.size() < 2 or chosen.size() < 2:
		speak.emit("bones_one_die")       # repeatable
		return
	if not in_run:
		if not GameState.spend_all(buy_in()):
			popup.emit("Can't cover the buy-in", UiKit.BAD, TRAY_POS + Vector3(0, 0.15, 0))
			return
		in_run = true
		bank = 0.0
	_clear_dice()
	rolling = true
	last_result = ""
	_roll_t = 0.0
	_still_t = 0.0
	_nudges = 0
	_gate.disabled = true
	var kinds := chosen_kinds()
	for i in kinds.size():
		_throw(kinds[i], i)
	_show_choice()
	get_tree().create_timer(0.4).timeout.connect(func(): _gate.disabled = false)
	changed.emit()


func _throw(kind: String, i: int) -> void:
	var d := Die.create(kind)
	d.position = TRAY_POS + Vector3(TRAY_W / 2 + 0.07, 0.1 + i * 0.03, -0.05 + i * 0.1)
	d.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	d.linear_velocity = Vector3(randf_range(-1.7, -1.1), randf_range(0.1, 0.4), randf_range(-0.3, 0.3))
	d.angular_velocity = Vector3(randf_range(-30, 30), randf_range(-30, 30), randf_range(-30, 30))
	add_child(d)
	_dice.append(d)


func _physics_process(delta: float) -> void:
	if not rolling or _dice.is_empty():
		return
	_roll_t += delta
	if _roll_t < 0.7:
		return
	var all_still := true
	for d in _dice:
		if not d.is_settled():
			all_still = false
			break
	_still_t = _still_t + delta if all_still else 0.0
	if _still_t >= SETTLE_TIME or _roll_t >= MAX_ROLL_TIME:
		_finish()


func _finish() -> void:
	if _nudges < MAX_NUDGES and _roll_t < MAX_ROLL_TIME:
		var cocked := false
		for d in _dice:
			if d.read_top()[1] < 0.95:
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
	var total := 0
	for d in _dice:
		var v: int = d.read_top()[0]
		last_values.append(v)
		total += v
		_label_die(d, v)
	var at := TRAY_POS + Vector3(0, 0.16, -TRAY_D / 2)
	if total == int(GameState.stat(GAME, "bust_total")):
		last_result = "bust"
		popup.emit("BUST", UiKit.BAD, at)
		bank = 0.0
		in_run = false
		counter.bust()
	else:
		var add := total * GameState.stat(GAME, "point_value")
		bank += add
		last_result = "bank"
		counter.show_value(int(bank))
	_show_choice()
	changed.emit()


## The lever: pulled any time you're not mid-roll. With a bank, it pays out.
func pull_lever() -> void:
	if rolling or counter.resetting or counter.is_lever_moving():
		return   # not during a roll
	if in_run:
		payout()
	else:
		counter.pull()


## Banks the run as cash and ends it (the lever comes down and the counter runs back to 0).
func payout(animate := true) -> void:
	if rolling or not in_run:
		return
	if animate:
		counter.pull()
	var win := bank
	if GameState.returns_ante(GAME):
		for c in buy_in():
			if c[0] == "cash":
				win += float(c[1])
	if win > 0.0:
		GameState.add_currency("cash", win)
	if animate:
		popup.emit("+$%s" % _money(win), UiKit.GOLD, COUNTER_POS + Vector3(0.36, 0.12, 0.1))   # by the lever
	bank = 0.0
	in_run = false
	last_result = "paid"
	_clear_dice()
	_show_choice()
	changed.emit()


func _label_die(d: Die, v: int) -> void:
	var l := Label3D.new()
	l.text = str(v)
	l.font_size = 32
	l.pixel_size = 0.0008
	l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = d.position + Vector3(0.03, 0.045, -0.025)
	labels().add_child(l)
	_labels.append(l)


## Where floating labels go: the station's label layer (shown only in the close-up).
func labels() -> Node3D:
	var st := get_parent() as Station
	return st.label_layer(self) if st else self


func _clear_dice() -> void:
	for d in _dice:
		d.queue_free()
	for l in _labels:
		l.queue_free()
	_dice.clear()
	_labels.clear()


## Leaving Bones (switching variant): the game starts fresh. A bank still open is paid out (it's yours),
## the dice come out of the tray and the counter goes straight to 0, no animation.
func tidy() -> void:
	if rolling:
		return
	if in_run:
		payout(false)
	in_run = false
	bank = 0.0
	last_values = []
	last_result = ""
	_clear_dice()
	counter.snap_to_zero()
	_show_choice()
	changed.emit()


static func _money(v: float) -> String:
	return ("%.2f" % v) if v < 1000.0 else Data.format_amount(v)


# ------------------------------------------------------------------ views and panels
func focus_view() -> Dictionary:
	# leaning over the table, looking down at an angle so the counter's window faces you:
	# the row at the bottom of the view, the tray above it, the counter above that
	return {"pos": Vector3(0, TABLE_Y + 0.62, 0.68), "rot": Vector3(-38, 0, 0), "fov": 56.0}


func get_info() -> Array:
	var rows := [["Your dice", str(_row.size())],
			["Rolling", " + ".join(chosen_kinds().map(func(k): return str(k).capitalize())) if chosen.size() == 2 else "-"]]
	var parts: Array = []
	for c in buy_in():
		parts.append(("$" if c[0] == "cash" else "") + Data.format_amount(c[1]) + ("" if c[0] == "cash" else " " + str(c[0])))
	rows.append(["Buy-in", " + ".join(parts) if not parts.is_empty() else "-"])
	rows.append(["Bank", "$" + _money(bank)])
	if not last_values.is_empty():
		rows.append(["Last roll", "%d  (%s)%s" % [last_values.reduce(func(a, b): return a + b, 0),
				", ".join(last_values.map(func(v): return str(v))), "  BUST" if last_result == "bust" else ""]])
	return rows
