class_name DiceStation
extends Station
## Dice, base version. Click the station to lean in (top-down view of the tray).
## Every die you own sits in the tray, laid out in rows in suit order (Hearts, Spades, Diamonds, Clubs, then
## the Minor suits), the d20 last. Click a die to choose it or put it back - chosen dice are lifted onto a
## gold plate (as in Bones). The Roll button at the bottom shows what the roll costs; pressing it puts the
## dice you didn't choose back in your pocket (off the bottom of the screen) and tosses the chosen ones.
## Physics decides the result; payout = total x payout_mult in cash. Then the button reads Reset: rolled
## dice glide back to their places in one motion, the rest come back out of your pocket.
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

enum Phase { SETUP, ROLLING, RESULT, RESETTING }

const COLS := 8                # dice per row in the layout
const STEP := 0.085            # spacing between dice in the layout
const POCKET := Vector3(0, 0.25, 0.8)   # where unused dice go: off the bottom of the close-up view
const LIFT := 0.012            # a chosen die sits this much higher, on its plate
const POCKET_TIME := 0.35      # the unchosen dice leaving for your pocket
const TOSS_PAUSE := 0.5        # then a beat before the toss (none if every die is chosen)
const MERGE_DELAY := 0.5       # scores shown this long, then they fly together into the total

var phase := Phase.SETUP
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
var yacht: YachtGame
var _switching := false
## Physics bodies (dice) don't follow their parent when it moves, so while a variant flies on or off
## (or is parked) every frozen die is re-set to its own local place each frame: body -> local transform.
var _pinned: Dictionary = {}
var _ui: Control               # the close-up UI holder (arrows + the variant's own panel)
var _slots: Array = []         # [{kind, die, plate, home: Vector3, home_rot: Vector3, on: bool, rolled: bool}]
var _layout_dirty := false     # dice were added mid-roll: lay out again on Reset
var _roll_button: Button
const FLY := 1.4               # how far things fly to leave the close-up view


func _ready() -> void:
	game_id = GAME
	_base = Node3D.new()
	_base.name = "DiceGame"
	add_child(_base)
	_tray = Props.spawn("res://art/models/dice_tray.glb")
	_tray.position = TRAY_POS
	_base.add_child(_tray)
	_build_colliders()
	# low, so the dice's own click boxes (taller) are hit first in the close-up
	Props.add_click_box(_tray, Vector3(TRAY_W + 0.06, 0.04, TRAY_D + 0.06), Vector3(0, 0.02, 0))
	_layout()
	GameState.card_changed.connect(func(id, _c):
		if str(id).begins_with("6_") or id == "major_20":
			if phase == Phase.SETUP:
				_layout()
			else:
				_layout_dirty = true
		info_changed.emit())
	_ensure_bones()
	_ensure_yacht()
	GameState.game_unlocked.connect(func(g):
		if g == "bones":
			_ensure_bones()
			_park(bones, variant != "bones")
			_build_ui()
		elif g == "yacht":
			_ensure_yacht()
			_park(yacht, variant != "yacht")
			_build_ui())
	var v := str(GameState.flags.get("dice_variant", "dice"))
	variant = v if v in variants() else "dice"
	_park(_base, variant != "dice")
	if bones:
		_park(bones, variant != "bones")
	if yacht:
		_park(yacht, variant != "yacht")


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


func _ensure_yacht() -> void:
	if yacht or "yacht" not in GameState.unlocked_games:
		return
	yacht = YachtGame.new()
	yacht.name = "Yacht"
	add_child(yacht)
	yacht.changed.connect(func(): info_changed.emit())
	yacht.popup.connect(func(text, col, at): float_text(text, col, at, 0.45))


## The base game first, then its unlocked variants in the Games tab's order.
func variants() -> Array:
	var out := ["dice"]
	for g in Data.games_in_order():
		if str(Data.games[g].get("variant_of", "")) == GAME and g in GameState.unlocked_games and g in ["bones", "yacht"]:
			out.append(g)
	return out


func _root_of(v: String) -> Node3D:
	return bones if v == "bones" else (yacht if v == "yacht" else _base)


## A variant mid-roll can't be left.
func _variant_rolling() -> bool:
	return (bones and bones.rolling) or (yacht and yacht.rolling)


## Puts a variant's things in place (shown) or out of the way (hidden, far below the table so its
## colliders and click boxes can't be hit).
func _park(n: Node3D, away: bool) -> void:
	if n == null:
		return
	n.visible = not away
	var keep := {}
	for b in n.find_children("*", "RigidBody3D", true, false):
		if (b as RigidBody3D).freeze:
			keep[b] = (b as RigidBody3D).transform
	n.position = Vector3(0, -30, 0) if away else Vector3.ZERO
	for b in keep:
		b.global_transform = n.global_transform * (keep[b] as Transform3D)


## dir +1 = the right arrow (next), -1 = left (previous).
func switch_variant(dir: int) -> void:
	var list := variants()
	if list.size() < 2 or _switching or phase == Phase.ROLLING or phase == Phase.RESETTING or _variant_rolling():
		return
	var next: String = list[(list.find(variant) + dir + list.size()) % list.size()]
	var old_root := _root_of(variant)
	var new_root := _root_of(next)
	_switching = true
	if variant == "dice":
		if phase == Phase.RESULT:
			_reset(false)   # leave the tray laid out again
	elif variant == "bones" and bones:
		bones.tidy()
	elif variant == "yacht" and yacht:
		yacht.tidy()
	variant = next
	GameState.flags["dice_variant"] = next
	# the old one flies off opposite the arrow; the new one flies in from the arrow's side
	_pin(old_root)
	_pin(new_root)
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
	_sync_pinned()
	_pinned.clear()
	_switching = false


func _pin(root: Node3D) -> void:
	if root == null:
		return
	for n in root.find_children("*", "RigidBody3D", true, false):
		var b := n as RigidBody3D
		if b.freeze:
			_pinned[b] = b.transform


func _sync_pinned() -> void:
	for b in _pinned.keys():
		if is_instance_valid(b) and b.is_inside_tree():
			b.global_transform = (b.get_parent() as Node3D).global_transform * (_pinned[b] as Transform3D)


func _process(_delta: float) -> void:
	if _switching:
		_sync_pinned()


func show_panel() -> bool:
	return variant == "dice"   # Bones: the counter, tray and dice say it all; Yacht has its own panel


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
	if variant == "yacht" and yacht:
		_ui.add_child(yacht.make_ui())
	elif variant != "bones":
		_ui.add_child(_dice_panel())


## The Roll button, bottom middle: "Roll" and what it costs; "Reset" once the dice have paid out.
func _dice_panel() -> Control:
	_roll_button = Button.new()
	_roll_button.custom_minimum_size = Vector2(240, 64)
	UiKit.anchor(_roll_button, 0.5, 1.0, Vector2(0, -70), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	_roll_button.pressed.connect(press_button)
	_roll_button.focus_mode = Control.FOCUS_NONE
	var h := HBoxContainer.new()
	h.name = "Content"
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll_button.add_child(h)
	_refresh_button()
	return _roll_button


func _refresh_button() -> void:
	if not is_instance_valid(_roll_button):
		return
	var h: HBoxContainer = _roll_button.get_node("Content")
	for c in h.get_children():
		c.queue_free()
	match phase:
		Phase.SETUP:
			var cost := DiceMenu.ante_for(selection_counts())
			h.add_child(UiKit.label("Roll", 26, UiKit.GOLD))
			for c in cost:
				h.add_child(UiKit.icon(Data.currency_icon(c[0]), 22, UiKit.currency_tint(c[0])))
				h.add_child(UiKit.label(Data.format_amount(c[1]), 22))
			_roll_button.disabled = cost.is_empty() or GameState.ended
		Phase.ROLLING:
			h.add_child(UiKit.label("Rolling...", 24, UiKit.DIM))
			_roll_button.disabled = true
		Phase.RESULT:
			h.add_child(UiKit.label("Reset", 26, UiKit.GOLD))
			_roll_button.disabled = false
		Phase.RESETTING:
			h.add_child(UiKit.label("Reset", 26, UiKit.DIM))
			_roll_button.disabled = true


## Roll in the layout, Reset after a roll (Space does the same).
func press_button() -> void:
	match phase:
		Phase.SETUP:
			roll()
		Phase.RESULT:
			_reset(true)


## Floor and walls (all tall) and a ceiling: tossed dice never leave the tray.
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
	_gate = _add_box(body, Vector3(0.05, tall, TRAY_D + 0.1), Vector3(TRAY_W / 2 + 0.025, tall / 2, 0))   # right, tall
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
	if variant == "yacht" and yacht:
		if focused:
			yacht.clicked(collider)
		else:
			enter_focus()
		return
	if variant == "bones" and bones:
		if focused:
			bones.clicked(collider)
		else:
			enter_focus()
		return
	if not focused:
		enter_focus()
		return
	var n: Node = collider
	while n and n != self:
		if n.has_meta("slot"):
			toggle(int(n.get_meta("slot")))
			return
		n = n.get_parent()


func on_action() -> void:
	if variant == "yacht" and yacht:
		if focused:
			yacht.roll()
		else:
			enter_focus()
		return
	if variant == "bones" and bones:
		if not focused:
			enter_focus()   # in the close-up, only clicking the tray rolls
		return
	if focused:
		press_button()
	else:
		enter_focus()


func focus_input(ev: InputEvent) -> bool:
	if ev.is_action_pressed("move_left") or ev.is_action_pressed("move_right"):
		switch_variant(-1 if ev.is_action_pressed("move_left") else 1)
		return true
	return false


func can_leave_focus() -> bool:
	return not _switching and phase != Phase.ROLLING and phase != Phase.RESETTING and not _variant_rolling()


func focus_view() -> Dictionary:
	if variant == "yacht" and yacht:
		return yacht.focus_view()
	if variant == "bones" and bones:
		return bones.focus_view()
	# Straight down over the tray. Screen right = +X, so dice thrown from +X come in from the right.
	# Slightly toward the player so the HUD panel (bottom-left) doesn't cover the tray.
	return {"pos": Vector3(0, TABLE_Y + 0.84, TRAY_POS.z + 0.025), "rot": Vector3(-90, 0, 0), "fov": 52.0}


func focus_hint() -> String:
	if variant == "bones":
		return ""   # Bones has no panel
	if variant == "yacht":
		return "Click dice to choose 5  -  Roll (Space)  -  click a lit hand to score  -  A / D: switch game  -  S: step back"
	if variants().size() > 1:
		return "Click dice to choose them  -  Roll / Reset (Space)  -  A / D: switch game  -  S: step back"
	return "Click dice to choose them  -  Roll / Reset (Space)  -  S: step back"


func action_hint() -> String:
	if variant == "bones":
		return "Click the table, W or Space to play Bones"
	if variant == "yacht":
		return "Click the table, W or Space to play Yacht"
	return "Click the tray, W or Space to lean in"


# ------------------------------------------------------------------ the layout
## Every die you own, in the order they're laid out: suits in DiceMenu.KINDS order, then the d20.
static func owned_kinds() -> Array:
	var out: Array = []
	for k in DiceMenu.KINDS:
		for i in DiceMenu.available(k):
			out.append(k)
	if DiceMenu.available("d20") > 0:
		out.append("d20")
	return out


## Resting height of a die's centre above the tray floor.
static func _rest_half(kind: String) -> float:
	return 0.0255 if kind == "d20" else Die.D6_SIZE / 2


## Builds the layout: rows of up to COLS dice, centred in the tray. Keeps who was chosen (saved as counts
## per kind in the dice_selection flag).
func _layout() -> void:
	for sl in _slots:
		sl.die.queue_free()
		sl.plate.queue_free()
	_slots = []
	_dice.clear()
	_clear_labels()
	var kinds := owned_kinds()
	var saved: Dictionary = GameState.flags.get("dice_selection", {})
	var used := {}
	var rows := ceili(kinds.size() / float(COLS))
	for i in kinds.size():
		var r := i / COLS
		var in_row := mini(COLS, kinds.size() - r * COLS)
		var c := i % COLS
		var x := (c - (in_row - 1) / 2.0) * STEP
		var z := (r - (rows - 1) / 2.0) * STEP
		var k: String = kinds[i]
		var home := TRAY_POS + Vector3(x, 0.01 + _rest_half(k), z)
		var d := Die.create(k)
		d.freeze = true
		d.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		d.set_meta("slot", i)
		_base.add_child(d)
		var home_rot := Vector3(0, randf_range(-0.2, 0.2), 0)
		if k == "d20":
			home_rot = Die.face_up_rotation(20)
		Props.add_click_box(d, Vector3(0.065, 0.075, 0.065))
		var plate := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.068, 0.068)
		plate.mesh = pm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.8, 0.3)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.7, 0.2)
		m.emission_energy_multiplier = 0.6
		plate.material_override = m
		plate.position = Vector3(home.x, TRAY_POS.y + 0.0115, home.z)
		_base.add_child(plate)
		used[k] = int(used.get(k, 0)) + 1
		var on: bool = used[k] <= int(saved.get(k, 0))
		_slots.append({"kind": k, "die": d, "plate": plate, "home": home, "home_rot": home_rot, "on": on, "rolled": false})
		_place_home(i)
	_layout_dirty = false
	_refresh_button()


func _place_home(i: int) -> void:
	var sl: Dictionary = _slots[i]
	var d: Die = sl.die
	d.freeze = true
	d.position = sl.home + Vector3(0, LIFT if sl.on else 0.0, 0)
	d.rotation = sl.home_rot
	sl.plate.visible = sl.on
	d.visible = true


## Click a die in the layout: choose it, or put it back.
func toggle(i: int) -> void:
	if phase != Phase.SETUP or _switching or i < 0 or i >= _slots.size():
		return
	_slots[i].on = not _slots[i].on
	var d: Die = _slots[i].die
	var t := create_tween()
	t.tween_property(d, "position:y", _slots[i].home.y + (LIFT if _slots[i].on else 0.0), 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_slots[i].plate.visible = _slots[i].on
	GameState.flags["dice_selection"] = selection_counts()
	_refresh_button()
	info_changed.emit()


## {kind: number chosen} - what the roll costs is DiceMenu.ante_for(this).
func selection_counts() -> Dictionary:
	var out := {}
	for sl in _slots:
		if sl.on:
			out[sl.kind] = int(out.get(sl.kind, 0)) + 1
	return out


func set_all_chosen(on: bool) -> void:
	for i in _slots.size():
		if _slots[i].on != on:
			toggle(i)


# ------------------------------------------------------------------ rolling
## The chosen dice are tossed; the others go back in your pocket.
func roll() -> void:
	if phase != Phase.SETUP or GameState.ended or _switching or variant != "dice":
		return
	var sel := selection_counts()
	if sel.is_empty():
		return
	if not GameState.spend_all(DiceMenu.ante_for(sel)):
		float_text("Can't cover the ante", UiKit.BAD, _tray_top(0.25), 0.45)
		return
	phase = Phase.ROLLING
	rolling = true
	_dice.clear()
	_refresh_button()
	info_changed.emit()
	# first the dice you didn't choose go back in your pocket; then (after a beat) the chosen ones are tossed
	var pocketed := 0
	for sl in _slots:
		sl.plate.visible = false
		sl.rolled = sl.on
		if not sl.on:
			pocketed += 1
			var d: Die = sl.die
			var t := create_tween()
			t.tween_property(d, "position", Vector3(sl.home.x, 0, 0) + _pocket(), POCKET_TIME) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.tween_callback(func(): d.visible = false)
	if pocketed > 0:
		await get_tree().create_timer(POCKET_TIME + TOSS_PAUSE).timeout
	_roll_t = 0.0
	_still_t = 0.0
	_nudges = 0
	for sl in _slots:
		if sl.on:
			var d: Die = sl.die
			d.freeze = false
			d.sleeping = false
			d.linear_velocity = Vector3(randf_range(-1.6, 1.6), randf_range(1.2, 1.9), randf_range(-1.0, 1.0))
			d.angular_velocity = Vector3(randf_range(-30, 30), randf_range(-30, 30), randf_range(-30, 30))
			_dice.append(d)


## Your pocket: below the bottom edge of the close-up view.
func _pocket() -> Vector3:
	return Vector3(TRAY_POS.x, TABLE_Y, 0) + POCKET


## Reset: rolled dice glide back to their places in one motion; the rest come out of your pocket.
func _reset(animate: bool) -> void:
	if phase != Phase.RESULT:
		return
	_clear_labels()
	if _layout_dirty or not animate:
		phase = Phase.SETUP
		_layout()
		return
	phase = Phase.RESETTING
	_refresh_button()
	var longest := 0.0
	for i in _slots.size():
		var sl: Dictionary = _slots[i]
		var d: Die = sl.die
		var to: Vector3 = sl.home + Vector3(0, LIFT if sl.on else 0.0, 0)
		var to_basis := Basis.from_euler(sl.home_rot)
		if sl.rolled:
			# from where it landed, in one smooth hop
			d.freeze = true
			var from := d.global_transform
			var to_t := Transform3D(to_basis, _base.global_transform * to)
			var dur := 0.55
			var t := create_tween()
			t.tween_method(func(k: float):
				var tr := from.interpolate_with(to_t, k)
				tr.origin.y += sin(k * PI) * 0.06
				d.global_transform = tr, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			longest = maxf(longest, dur)
		else:
			# out of your pocket, up from the bottom of the screen, and settles
			d.visible = true
			d.position = Vector3(sl.home.x, 0, 0) + _pocket()
			d.rotation = sl.home_rot + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
			var delay := 0.04 * (i % COLS)
			var t := create_tween().set_parallel(true)
			t.tween_property(d, "position", to, 0.5).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t.tween_property(d, "rotation", sl.home_rot, 0.5).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			longest = maxf(longest, 0.5 + delay)
		sl.rolled = false
	await get_tree().create_timer(longest + 0.02).timeout
	for i in _slots.size():
		_place_home(i)
	phase = Phase.SETUP
	_refresh_button()
	info_changed.emit()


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
	phase = Phase.RESULT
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
	_refresh_button()
	info_changed.emit()
	_merge_scores(total)


## The dice's score labels fly into the middle of the tray and become one big number: the roll's total.
## It stays until Reset.
func _merge_scores(total: int) -> void:
	await get_tree().create_timer(MERGE_DELAY).timeout
	if phase != Phase.RESULT:
		return
	var centre := TRAY_POS + Vector3(0, 0.09, 0)
	var dur := 0.45
	for i in _labels.size():
		var l := _labels[i]
		var t := l.create_tween().set_parallel(true)
		var delay := randf_range(0.0, 0.12)
		t.tween_property(l, "position", centre, dur).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.tween_property(l, "modulate:a", 0.0, 0.12).set_delay(delay + dur - 0.1)
	await get_tree().create_timer(dur + 0.12).timeout
	if phase != Phase.RESULT:
		return
	_clear_labels()
	var big := Label3D.new()
	big.text = str(total)
	big.font_size = 96
	big.pixel_size = 0.0016
	big.outline_size = 22
	big.outline_modulate = Color(0, 0, 0, 0.9)
	big.modulate = UiKit.GOLD
	big.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	big.no_depth_test = true
	big.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	big.position = centre
	big.scale = Vector3.ONE * 0.4
	label_layer(_base).add_child(big)
	_labels.append(big)
	var t := big.create_tween()
	t.tween_property(big, "scale", Vector3.ONE * 1.15, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(big, "scale", Vector3.ONE, 0.12)
	float_text("+$%s" % Data.format_amount(total * GameState.stat(GAME, "payout_mult")), UiKit.CASH_GREEN,
			centre + Vector3(0, 0.05, -0.12), 0.5)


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
	label_layer(_base).add_child(l)
	_labels.append(l)


func _clear_labels() -> void:
	for l in _labels:
		l.queue_free()
	_labels.clear()


func _tray_top(h: float) -> Vector3:
	return TRAY_POS + Vector3(0, h, 0)


# ------------------------------------------------------------------ panel
func get_info() -> Array:
	if variant == "bones" and bones:
		return bones.get_info()
	if variant == "yacht" and yacht:
		return yacht.get_info()
	var sel := selection_counts()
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
		var vals := ", ".join(last_values.map(func(v): return str(v))) if last_values.size() <= 6 else "%d dice" % last_values.size()
		rows.append(["Last roll", "%d  (%s)" % [last_total, vals]])
	return rows
