class_name DiceStation
extends Station
## Dice, base version. Pick dice (menu) -> top-down view of the tray -> click the tray to roll.
## Dice fly in from the right, physics decides the result, payout = total x payout_mult in cash.
## Ante per die: basic suits cost cash, Minor suits cost their resource (see Game Stats: dice).

const GAME := "dice"
const TABLE_Y := 0.95
const TRAY_POS := Vector3(0, TABLE_Y, 0.1)
const TRAY_W := 0.84   # inner size - keep in step with build_props.py
const TRAY_D := 0.5
const TRAY_H := 0.05
const SETTLE_TIME := 0.4
const MAX_ROLL_TIME := 9.0
const MAX_NUDGES := 5

var selection: Dictionary = {}
var rolling := false
var last_total := -1
var last_values: Array = []
var _dice: Array[Die] = []
var _labels: Array[Label3D] = []
var _tray: Node3D
var _gate: CollisionShape3D
var _roll_t := 0.0
var _still_t := 0.0
var _nudges := 0


func _ready() -> void:
	game_id = GAME
	selection = GameState.flags.get("dice_selection", {}).duplicate()
	_tray = Props.spawn("res://art/models/dice_tray.glb")
	_tray.position = TRAY_POS
	add_child(_tray)
	_build_colliders()
	Props.add_click_box(_tray, Vector3(TRAY_W + 0.06, 0.1, TRAY_D + 0.06), Vector3(0, 0.05, 0))
	GameState.card_changed.connect(func(_id, _c): info_changed.emit())


## Floor and walls. The right wall is low while dice fly in over it, then a tall gate closes it.
func _build_colliders() -> void:
	var body := StaticBody3D.new()
	body.position = TRAY_POS
	body.collision_layer = Die.LAYER
	body.collision_mask = Die.LAYER
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.2
	body.physics_material_override = pm
	_tray.add_sibling(body)
	var tall := 0.5
	_add_box(body, Vector3(TRAY_W + 0.4, 0.04, TRAY_D + 0.4), Vector3(0, -0.01, 0))           # floor (top at y=0.01)
	_add_box(body, Vector3(0.05, tall, TRAY_D + 0.1), Vector3(-TRAY_W / 2 - 0.025, tall / 2, 0))  # left
	_add_box(body, Vector3(TRAY_W + 0.1, tall, 0.05), Vector3(0, tall / 2, -TRAY_D / 2 - 0.025))  # far
	_add_box(body, Vector3(TRAY_W + 0.1, tall, 0.05), Vector3(0, tall / 2, TRAY_D / 2 + 0.025))   # near
	_add_box(body, Vector3(0.05, TRAY_H, TRAY_D + 0.1), Vector3(TRAY_W / 2 + 0.025, TRAY_H / 2, 0))  # right, low
	_gate = _add_box(body, Vector3(0.05, tall, TRAY_D + 0.1), Vector3(TRAY_W / 2 + 0.025, tall / 2, 0))
	_gate.disabled = true
	# a ceiling, so a wild bounce can never leave the tray
	_add_box(body, Vector3(TRAY_W + 0.4, 0.04, TRAY_D + 0.4), Vector3(0, tall, 0))


func _add_box(body: StaticBody3D, size: Vector3, pos: Vector3) -> CollisionShape3D:
	var s := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	s.shape = b
	s.position = pos
	body.add_child(s)
	return s


# ------------------------------------------------------------------ interaction
func on_clicked(_collider: Node) -> void:
	on_action()


func on_action() -> void:
	if focused:
		roll()
	elif not rolling:
		open_menu()


func open_menu() -> void:
	var menu := DiceMenu.new(selection)
	menu.confirmed.connect(func(sel: Dictionary):
		selection = sel
		GameState.flags["dice_selection"] = sel
		menu.queue_free()
		info_changed.emit()
		enter_focus())
	menu.cancelled.connect(menu.queue_free)
	ui_opened.emit(menu)


func focus_view() -> Dictionary:
	# Straight down over the tray. Screen right = +X, so dice thrown from +X come in from the right.
	# Slightly toward the player so the HUD panel (bottom-left) doesn't cover the tray.
	return {"pos": Vector3(0, TABLE_Y + 0.84, TRAY_POS.z + 0.025), "rot": Vector3(-90, 0, 0), "fov": 52.0}


func focus_hint() -> String:
	return "Click the tray (or Space) to roll  -  Esc to step back"


func action_hint() -> String:
	return "Click the tray or press Space to choose dice"


# ------------------------------------------------------------------ rolling
func roll() -> void:
	if rolling or GameState.ended:
		return
	var sel := _usable_selection()
	if DiceMenu.count(sel) == 0:
		float_text("No dice chosen", UiKit.BAD, _tray_top(0.25), 0.45)
		return
	if not GameState.spend_all(DiceMenu.ante_for(sel)):
		float_text("Can't cover the ante", UiKit.BAD, _tray_top(0.25), 0.45)
		return
	_clear_dice()
	rolling = true
	_roll_t = 0.0
	_still_t = 0.0
	_nudges = 0
	_gate.disabled = true
	var kinds: Array = []
	for k in sel:
		for i in int(sel[k]):
			kinds.append(k)
	kinds.shuffle()
	for i in kinds.size():
		get_tree().create_timer(i * 0.05).timeout.connect(_throw.bind(kinds[i]))
	get_tree().create_timer(kinds.size() * 0.05 + 0.45).timeout.connect(func(): _gate.disabled = false)
	info_changed.emit()


## Selection limited to what's currently owned (copies can't drop, but data can change).
func _usable_selection() -> Dictionary:
	var out := {}
	for k in selection:
		out[k] = mini(int(selection[k]), DiceMenu.available(k))
	return out


func _throw(kind: String) -> void:
	var d := Die.create(kind)
	d.position = TRAY_POS + Vector3(TRAY_W / 2 + randf_range(0.06, 0.16), randf_range(0.09, 0.16), randf_range(-0.15, 0.15))
	d.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	d.linear_velocity = Vector3(randf_range(-2.4, -1.5), randf_range(0.1, 0.5), randf_range(-0.5, 0.5))
	d.angular_velocity = Vector3(randf_range(-30, 30), randf_range(-30, 30), randf_range(-30, 30))
	add_child(d)
	_dice.append(d)


func _physics_process(delta: float) -> void:
	if not rolling or _dice.is_empty():
		return
	_roll_t += delta
	if _roll_t < 0.8:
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
	# A die resting on its edge gets a small knock, up to twice.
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
	last_total = total
	var payout := total * GameState.stat(GAME, "payout_mult")
	GameState.add_currency("cash", payout)
	float_text("%d  ->  +$%s" % [total, Data.format_amount(payout)], UiKit.GOLD, TRAY_POS + Vector3(0, 0.2, -TRAY_D / 2 - 0.02), 0.5)
	info_changed.emit()


func _label_die(d: Die, v: int) -> void:
	var l := Label3D.new()
	l.text = str(v)
	l.font_size = 32
	l.pixel_size = 0.0009
	l.outline_size = 10
	l.modulate = UiKit.GOLD if d.kind == "d20" else Color.WHITE
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = d.position + Vector3(0.035, 0.05, -0.03)
	add_child(l)
	_labels.append(l)


func _clear_dice() -> void:
	for d in _dice:
		d.queue_free()
	for l in _labels:
		l.queue_free()
	_dice.clear()
	_labels.clear()


func _tray_top(h: float) -> Vector3:
	return TRAY_POS + Vector3(0, h, 0)


# ------------------------------------------------------------------ panel
func get_info() -> Array:
	var sel := _usable_selection()
	var owned := 0
	for k in DiceMenu.KINDS:
		owned += DiceMenu.available(k)
	var rows := [["Your dice", "%d%s" % [owned, " + d20" if DiceMenu.available("d20") > 0 else ""]],
			["Chosen", str(DiceMenu.count(sel))]]
	var ante := DiceMenu.ante_for(sel)
	if not ante.is_empty():
		var parts: Array = []
		for c in ante:
			parts.append(("$" if c[0] == "cash" else "") + Data.format_amount(c[1]) + ("" if c[0] == "cash" else " " + str(c[0])))
		rows.append(["Ante", " + ".join(parts)])
	rows.append(["Pays", "dice total in $"])
	if rolling:
		rows.append(["Rolling", "..."])
	elif last_total >= 0:
		rows.append(["Last roll", "%d  (%s)" % [last_total, ", ".join(last_values.map(func(v): return str(v)))]])
	return rows
