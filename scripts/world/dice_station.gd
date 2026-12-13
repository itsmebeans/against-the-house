class_name DiceStation
extends Station
## Dice, base version. Click the station to lean in (top-down view of the tray). In the close-up, click the
## tray to choose dice (menu), Space / Roll to roll. The menu only ever opens from inside the close-up, so
## leaning in to get to a variant (Bones) never brings it up.
## Dice fly in from the right, physics decides the result, payout = total x payout_mult in cash.
## Ante per die: basic suits cost cash, Minor suits cost their resource (see Game Stats: dice).
##
## Game Variants (Games tab: variant_of = "dice", e.g. Bones) live in this station too. In the close-up,
## left / right arrows (or A / D, arrow keys) switch between the unlocked ones: the current game's things
## fly off opposite the arrow and the next one's fly in from that side. The table shows the last one used
## (saved as the dice_variant flag).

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
var variant := "dice"          # "dice" or a variant id ("bones")
var _base: Node3D              # the Dice game's tray, colliders and dice (flies off when switching)
var bones: BonesGame
var _switching := false
var _ui: Control               # the close-up UI holder (arrows + the variant's own panel)
const FLY := 1.4               # how far things fly to leave the close-up view


func _ready() -> void:
	game_id = GAME
	selection = GameState.flags.get("dice_selection", {}).duplicate()
	_base = Node3D.new()
	_base.name = "DiceGame"
	add_child(_base)
	_tray = Props.spawn("res://art/models/dice_tray.glb")
	_tray.position = TRAY_POS
	_base.add_child(_tray)
	_build_colliders()
	Props.add_click_box(_tray, Vector3(TRAY_W + 0.06, 0.1, TRAY_D + 0.06), Vector3(0, 0.05, 0))
	GameState.card_changed.connect(func(_id, _c): info_changed.emit())
	_ensure_bones()
	GameState.game_unlocked.connect(func(g):
		if g == "bones":
			_ensure_bones()
			_park(bones, variant != "bones")
			_build_ui())
	var v := str(GameState.flags.get("dice_variant", "dice"))
	variant = v if v in variants() else "dice"
	_park(_base, variant != "dice")
	if bones:
		_park(bones, variant != "bones")


# ------------------------------------------------------------------ Game Variants
func _ensure_bones() -> void:
	if bones or "bones" not in GameState.unlocked_games:
		return
	bones = BonesGame.new()
	bones.name = "Bones"
	add_child(bones)
	bones.changed.connect(func(): info_changed.emit())
	bones.speak.connect(func(t):
		speak.emit(t)
		if GameState.debug:   # no dialogue in Play (DEBUG), so say it on the table instead
			float_text(Data.lines(t)[0] if not Data.lines(t).is_empty() else "Need two dice", UiKit.DIM,
					BonesGame.TRAY_POS + Vector3(0, 0.15, 0), 0.45))
	bones.popup.connect(func(text, col, at): float_text(text, col, at, 0.45))


## The base game first, then its unlocked variants in the Games tab's order.
func variants() -> Array:
	var out := ["dice"]
	for g in Data.games_in_order():
		if str(Data.games[g].get("variant_of", "")) == GAME and g in GameState.unlocked_games and g == "bones":
			out.append(g)
	return out


func _root_of(v: String) -> Node3D:
	return bones if v == "bones" else _base


## Puts a variant's things in place (shown) or out of the way (hidden, far below the table so its
## colliders and click boxes can't be hit).
func _park(n: Node3D, away: bool) -> void:
	if n == null:
		return
	n.visible = not away
	n.position = Vector3(0, -30, 0) if away else Vector3.ZERO


## dir +1 = the right arrow (next), -1 = left (previous).
func switch_variant(dir: int) -> void:
	var list := variants()
	if list.size() < 2 or _switching or rolling or (bones and bones.rolling):
		return
	var next: String = list[(list.find(variant) + dir + list.size()) % list.size()]
	var old_root := _root_of(variant)
	var new_root := _root_of(next)
	_switching = true
	if variant == "dice":
		_clear_dice()
	elif bones:
		bones.tidy()
	variant = next
	GameState.flags["dice_variant"] = next
	# the old one flies off opposite the arrow; the new one flies in from the arrow's side
	new_root.visible = true
	new_root.position = Vector3(FLY * dir, 0, 0)
	var t := create_tween().set_parallel(true)
	t.tween_property(old_root, "position:x", -FLY * dir, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_property(new_root, "position:x", 0.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.12)
	refocus.emit()
	_build_ui()
	info_changed.emit()
	await t.finished
	_park(old_root, true)
	_switching = false


func display_name() -> String:
	return Data.game_name(variant)


func make_focus_ui() -> Control:
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	return _ui


## Arrows and variant names (when there's more than one), plus the variant's own panel.
func _build_ui() -> void:
	if not is_instance_valid(_ui):
		return
	for c in _ui.get_children():
		c.queue_free()
	var list := variants()
	if list.size() > 1:
		for dir in [-1, 1]:
			var b := UiKit.button("<" if dir < 0 else ">", switch_variant.bind(dir), 40)
			b.custom_minimum_size = Vector2(56, 96)
			UiKit.anchor(b, 0.0 if dir < 0 else 1.0, 0.45, Vector2(20 if dir < 0 else -76, -48))
			b.tooltip_text = "Switch game"
			_ui.add_child(b)
		var names := HBoxContainer.new()
		names.add_theme_constant_override("separation", 18)
		UiKit.anchor(names, 0.5, 0.0, Vector2(0, 70), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
		names.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for g in list:
			names.add_child(UiKit.label(Data.game_name(g).to_upper(), 22 if g == variant else 16,
					UiKit.GOLD if g == variant else UiKit.DIM))
		_ui.add_child(names)
	if variant == "bones" and bones:
		_ui.add_child(bones.make_panel())
	else:
		_ui.add_child(_dice_panel())


## The Dice close-up panel: Choose Dice and Roll.
func _dice_panel() -> Control:
	var p := PanelContainer.new()
	UiKit.anchor(p, 1.0, 1.0, Vector2(-16, -16), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(UiKit.label("DICE", 24, UiKit.GOLD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	row.add_child(UiKit.button("Choose Dice", open_menu, 18))
	row.add_child(UiKit.button("Roll  [Space]", roll, 18))
	return p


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
	_base.add_child(body)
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
func on_clicked(collider: Node) -> void:
	if variant == "bones" and bones:
		if focused:
			bones.clicked(collider)
		else:
			enter_focus()
		return
	if focused:
		open_menu()        # the Choose Dice menu: only from the tray, in the close-up
	else:
		enter_focus()


func on_action() -> void:
	if variant == "bones" and bones:
		if focused:
			bones.roll()
		else:
			enter_focus()
		return
	if focused:
		if DiceMenu.count(_usable_selection()) == 0 and not rolling:
			open_menu()    # nothing chosen yet: choose first
		else:
			roll()
	else:
		enter_focus()


func open_menu() -> void:
	var menu := DiceMenu.new(selection)
	menu.confirmed.connect(func(sel: Dictionary):
		selection = sel
		GameState.flags["dice_selection"] = sel
		menu.queue_free()
		info_changed.emit()
		if not focused:
			enter_focus())
	menu.cancelled.connect(menu.queue_free)
	ui_opened.emit(menu)


func focus_input(ev: InputEvent) -> bool:
	if ev.is_action_pressed("move_left") or ev.is_action_pressed("move_right"):
		switch_variant(-1 if ev.is_action_pressed("move_left") else 1)
		return true
	if variant == "bones" and bones and ev is InputEventKey and ev.pressed and not ev.echo \
			and ev.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		bones.payout()
		return true
	return false


func can_leave_focus() -> bool:
	return not _switching and not rolling and not (bones and bones.rolling)


func focus_view() -> Dictionary:
	if variant == "bones" and bones:
		return bones.focus_view()
	# Straight down over the tray. Screen right = +X, so dice thrown from +X come in from the right.
	# Slightly toward the player so the HUD panel (bottom-left) doesn't cover the tray.
	return {"pos": Vector3(0, TABLE_Y + 0.84, TRAY_POS.z + 0.025), "rot": Vector3(-90, 0, 0), "fov": 52.0}


func focus_hint() -> String:
	if variant == "bones":
		return "Click two dice to choose them  -  Space: roll  -  Enter: pay out  -  < >: switch game  -  Esc: step back"
	if variants().size() > 1:
		return "Click the tray to choose dice  -  Space: roll  -  < >: switch game  -  Esc: step back"
	return "Click the tray to choose dice  -  Space: roll  -  Esc: step back"


func action_hint() -> String:
	if variant == "bones":
		return "Click the table or press Space to play Bones"
	return "Click the tray or press Space to lean in"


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
	_base.add_child(d)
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
	_base.add_child(l)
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
	if variant == "bones" and bones:
		return bones.get_info()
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
