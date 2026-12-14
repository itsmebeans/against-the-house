class_name WheelStation
extends Station
## The Wheel (Wheel of Fortune, major_10). A wheel lies flat on the table; 36 brass pegs stand on its rim,
## one every 10 degrees, and a leather flipper at the bottom (nearest you) catches them as they pass and
## points at the sliver you win. Click the wheel (or Space) to spin it.
## Slivers come from the Wheel Slivers tab: in order going round, each 1-3 widths of 10 degrees.
## The spin is planned when it starts, in three parts: smoothly speeding up (spin_accel), full speed
## (spin_speed turns a second) for spin_full seconds, then smoothly slowing (spin_decel) to a tick... tick...
## tick, coming to rest with the flipper hanging free between two pegs. Wheel Speed (10 of Hearts) shortens
## speeding up and full speed; slowing down never changes. catch_chance of spins end with a peg caught on the flipper instead: it
## hangs there, then ticks over to the next sliver (catch_over_chance) or swings back - extra time on top.
## Modifiers: Green pays green_prize (10 of Spades), Brown brown_prize (10 of Diamonds) - a sliver's
## amount_stat; empty_slivers (10 of Clubs) removes Empty slivers, each widening its quadrant's Green. The flipper is pushed by the pegs geometrically and springs back
## when one slips past it (a "tick"). The wheel is only animated while watched; the spin runs on its timer.
## Model: art/models/the_wheel.glb (tools/blender/build_props.py, WHL_* constants - keep in step).

const GAME := "the_wheel"
const TABLE_Y := 0.95
const POS := Vector3(0, TABLE_Y, -0.02)
const WIDTHS := 36
const WIDTH := TAU / WIDTHS
# geometry (build_props.py)
const FACE_R := 0.30
const FACE_Y := 0.0385
const PEG_R := 0.315
const PIVOT := Vector3(0, 0.059, 0.36)
# the flipper: a pinball flipper, a round end (FLIP_R0) at the pivot tapering to a round tip (FLIP_R1)
const FLIP_LEN := 0.05                 # pivot to the tip's centre
const FLIP_R0 := 0.013
const FLIP_R1 := 0.0045
const PEG_SIZE := 0.0045               # a peg's radius
# the spin
# Speeding up: speed = full x smoothstep(u), so it eases in and eases into full speed (covers half the
# distance full speed would). Slowing down: speed = full x (1 - u)^3 (1 + 3u), which leaves full speed with
# no jolt and ends in a long slow tail - tick... tick... tick (covers DECEL_SPAN of full speed's distance).
const DECEL_SPAN := 0.4
const HANG := 0.9                      # a caught peg hangs on the flipper this long...
const RESOLVE := 0.7                   # ...then ticks over or swings back in this long
const REST_W := Vector2(-3.3, -2.2)    # at rest, the next peg is this many degrees short of the flipper
const CATCH_W := Vector2(2.0, 3.0)     # a caught peg sits this far past the middle, bending the flipper
const OVER_W := Vector2(7.2, 7.6)      # ticked over: the peg ends up here (past the flipper)
# the flipper's spring (when no peg is pushing it)
const SPRING_K := 1900.0
const SPRING_C := 19.0

var wheel: Node3D
var face: MeshInstance3D
var flipper: Node3D
var slivers: Array = []                # [{kind, start, widths, currency, amount, color, label}]
var _of_width: Array[int] = []         # width index -> sliver index
var angle := 0.0                       # the wheel's rotation (rotation.y)
var spinning := false
var spins := 0
var last_sliver := -1
var last_result := ""
var last_caught := false
var last_over := false
var ticks := 0                         # pegs that have slipped past the flipper (watched only)
var _t := 0.0
var _plan := {}
var _flip := 0.0
var _flip_v := 0.0
var _contact_prev := 0.0
var _layout := ""                      # what the slivers were built from (rebuilt when it changes)


func _ready() -> void:
	game_id = GAME
	var model := Props.spawn("res://art/models/the_wheel.glb")
	model.position = POS
	add_child(model)
	wheel = model.find_child("Wheel", true, false)
	face = model.find_child("WheelFace", true, false)
	flipper = model.find_child("Flipper", true, false)
	Props.add_click_box(model, Vector3(0.72, 0.12, 0.8), Vector3(0, 0.05, 0.03))
	_build_slivers()
	# start at rest with the flipper hanging free
	angle = WIDTH * randi_range(0, WIDTHS - 1) + fposmod(deg_to_rad(randf_range(REST_W.x, REST_W.y)), WIDTH)
	_pose()
	Data.reloaded.connect(_build_slivers)
	GameState.card_changed.connect(func(_id, _n): _refresh_slivers())
	GameState.state_reset.connect(_refresh_slivers)


## Rebuild the slivers if a modifier changed them (after the spin, if one is going).
func _refresh_slivers() -> void:
	if not spinning and _layout_key() != _layout:
		_build_slivers()


# ------------------------------------------------------------------ the slivers
func _layout_key() -> String:
	return "%s/%s/%s" % [GameState.stat(GAME, "green_prize"), GameState.stat(GAME, "brown_prize"),
			GameState.stat(GAME, "empty_slivers")]


func _build_slivers() -> void:
	_layout = _layout_key()
	var rows: Array = []
	for row in Data.wheel_slivers:
		var amount := float(row.get("amount", 0))
		var from := str(row.get("amount_stat", ""))
		if from != "":
			amount = GameState.stat(GAME, from)
		rows.append({"kind": str(row.get("kind", "")), "widths": int(row.get("widths", 1)),
				"currency": str(row.get("currency", "")), "amount": amount,
				"color": Color.html(str(row.get("color", "1C1714"))), "label": str(row.get("label", ""))})
	# Empty Slivers (10 of Clubs): remove Empties from the first quadrant on, each one's width going to the
	# Green before it (Green3 -> Green4)
	var empties := rows.filter(func(r): return r.kind == "empty").size()
	var remove := maxi(empties - int(GameState.stat(GAME, "empty_slivers")), 0)
	var k := 0
	while remove > 0 and k < rows.size():
		if rows[k].kind == "empty":
			var g := k - 1
			while g >= 0 and rows[g].kind != "green":
				g -= 1
			if g >= 0:
				rows[g].widths += rows[k].widths
				rows.remove_at(k)
				remove -= 1
				continue
		k += 1
	slivers.clear()
	_of_width.clear()
	var at := 0
	for row in rows:
		var w := clampi(row.widths, 1, WIDTHS - at)
		if at >= WIDTHS:
			break
		row["start"] = at
		row["widths"] = w
		slivers.append(row)
		for i in w:
			_of_width.append(slivers.size() - 1)
		at += w
	# anything left over is empty
	if at < WIDTHS:
		slivers.append({"kind": "empty", "start": at, "widths": WIDTHS - at, "currency": "", "amount": 0.0,
				"color": Color.html("1C1714"), "label": ""})
		for i in WIDTHS - at:
			_of_width.append(slivers.size() - 1)
	_paint_face()
	_build_labels()


## The face is painted by a shader from each point's angle round the centre, so every sliver is an exact
## wedge (10 degrees x its widths) from the middle to the edge, with a line of even width between slivers.
## Two 36 x 1 lookups: the colour of each width, and whether a sliver starts at it.
const FACE_SHADER := """
shader_type spatial;
uniform sampler2D colors : source_color, filter_nearest;
uniform sampler2D starts : filter_nearest;
uniform float line_w = 0.0022;
uniform vec3 line_color : source_color = vec3(0.05, 0.035, 0.025);
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float step_a = TAU / 36.0;
	float a = atan(p.x, p.z);
	if (a < 0.0) { a += TAU; }
	float w = a / step_a;
	int i = int(floor(w)) % 36;
	float f = fract(w);
	float r = length(p.xz);
	vec3 col = texelFetch(colors, ivec2(i, 0), 0).rgb;
	float d = 1e3;
	if (texelFetch(starts, ivec2(i, 0), 0).r > 0.5) { d = min(d, f * step_a * r); }
	if (texelFetch(starts, ivec2((i + 1) % 36, 0), 0).r > 0.5) { d = min(d, (1.0 - f) * step_a * r); }
	ALBEDO = d < line_w ? line_color : col;
	ROUGHNESS = 0.9;
}
"""


func _paint_face() -> void:
	var colors := Image.create(WIDTHS, 1, false, Image.FORMAT_RGB8)
	var starts := Image.create(WIDTHS, 1, false, Image.FORMAT_RGB8)
	for i in WIDTHS:
		colors.set_pixel(i, 0, slivers[_of_width[i]].color)
		var new_sliver := _of_width[i] != _of_width[(i + WIDTHS - 1) % WIDTHS]
		starts.set_pixel(i, 0, Color.WHITE if new_sliver else Color.BLACK)
	var sh := Shader.new()
	sh.code = FACE_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("colors", ImageTexture.create_from_image(colors))
	m.set_shader_parameter("starts", ImageTexture.create_from_image(starts))
	face.material_override = m


## Each sliver's prize, printed flat on it, reading the right way up when it's at the flipper.
func _build_labels() -> void:
	for ch in face.get_children():
		ch.queue_free()
	for s in slivers:
		if s.kind == "empty" or (s.label == "" and (s.currency == "" or s.amount == 0.0)):
			continue
		var phi: float = (s.start + s.widths / 2.0) * WIDTH
		var wide: bool = s.widths >= 2
		var r := 0.215 if wide else 0.25
		var slot := Node3D.new()
		slot.basis = Basis(Vector3.UP, phi) * Basis(Vector3.RIGHT, -PI / 2)
		slot.position = Vector3(sin(phi) * r, FACE_Y + 0.0012, cos(phi) * r)
		face.add_child(slot)
		var size := 1.0 if wide else 0.72
		if s.label != "" or s.currency == "cash":
			var text: String = s.label if s.label != "" else ("-" if s.amount < 0.0 else "") + "$" + Data.format_amount(absf(s.amount))
			slot.add_child(_flat_label(text, size))
		else:
			var n := _flat_label(Data.format_amount(absf(s.amount)), size)
			var icon := _flat_icon(s.currency, 0.034 * size / 0.6 if not wide else 0.042)
			if wide:
				n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				n.position.x = -0.004
				icon.position.x = 0.024
			else:
				n.position.y = 0.026    # above the icon (toward the middle): reads "1", then the icon
			slot.add_child(n)
			slot.add_child(icon)


func _flat_label(text: String, size: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = 0.00058 * size
	l.outline_size = 14
	l.outline_modulate = Color(0.03, 0.02, 0.015)
	l.modulate = Color(1.0, 0.96, 0.86)
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return l


func _flat_icon(cur: String, size: float) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.texture = Data.currency_icon(cur)
	sp.modulate = UiKit.currency_tint(cur) if cur != "cardboard" else Color(1.0, 0.9, 0.75)
	sp.pixel_size = size / maxf(sp.texture.get_width(), 1)
	sp.double_sided = false
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return sp


## The sliver the flipper points at, for a wheel angle (the flipper is at the wheel's +Z side).
func sliver_at(a: float) -> int:
	var phi := fposmod(-a, TAU)
	return _of_width[mini(int(phi / WIDTH), WIDTHS - 1)]


# ------------------------------------------------------------------ spinning
func spin() -> void:
	if spinning or GameState.ended:
		return
	var cost := GameState.stat(GAME, "spin_cost")
	if cost > 0.0 and not GameState.spend("cash", cost):
		float_text("Can't cover the spin", UiKit.BAD, POS + Vector3(0, 0.15, 0.3), 0.45)
		return
	# the three parts: Wheel Speed sets speeding up and full speed; slowing down never changes
	var accel := maxf(GameState.stat(GAME, "spin_accel"), 0.1)
	var decel := maxf(GameState.stat(GAME, "spin_decel"), 0.5)
	var full := maxf(GameState.stat(GAME, "spin_full"), 0.0)
	var caught := randf() < GameState.stat(GAME, "catch_chance")
	var over := randf() < GameState.stat(GAME, "catch_over_chance")
	var main := accel + full + decel
	var total := main + (HANG + RESOLVE if caught else 0.0)
	var w := deg_to_rad(randf_range(CATCH_W.x, CATCH_W.y) if caught else randf_range(REST_W.x, REST_W.y))
	# how far it would go at full speed, then nudged so a peg ends exactly where it should by the flipper;
	# the speed is adjusted to match (by under 10 degrees over the whole spin)
	var span := accel / 2.0 + full + decel * DECEL_SPAN     # distance per unit of full speed
	var raw := angle + GameState.stat(GAME, "spin_speed") * TAU * span
	var stop := raw - fposmod(raw, WIDTH) + fposmod(w, WIDTH)
	if caught:
		# A catch is always on the peg between two slivers, so ticking over changes the prize. The result is
		# picked first, as fairly as a free stop (by width), then the catch is set on the right edge of it:
		# ticking over lands in it from the sliver before; swinging back stays in it.
		var target: Dictionary = slivers[_of_width[randi_range(0, WIDTHS - 1)]]
		var edge: float = (target.start + target.widths if over else target.start) * WIDTH
		stop = raw + fposmod((w - edge) - raw, TAU)
	var final := stop
	if caught:
		if over:
			final = stop + deg_to_rad(randf_range(OVER_W.x, OVER_W.y)) - w
		else:
			final = stop + deg_to_rad(randf_range(REST_W.x, REST_W.y)) - w
	_plan = {"from": angle, "stop": stop, "final": final, "main": main, "total": total, "caught": caught, "over": over,
			"accel": accel, "full": full, "decel": decel, "speed": (stop - angle) / span}
	_t = 0.0
	spinning = true
	info_changed.emit()


## The wheel's angle t seconds into the spin.
func angle_at(t: float) -> float:
	var p := _plan
	var v: float = p.speed
	var a: float = p.accel
	var f: float = p.full
	var d: float = p.decel
	if t <= a:
		var u: float = t / a                                    # speeding up (integral of smoothstep)
		return p.from + v * a * (u * u * u - u * u * u * u / 2.0)
	if t <= a + f:
		return p.from + v * (a / 2.0 + t - a)                   # full speed
	if t <= p.main:
		var k: float = 1.0 - (t - a - f) / d                    # slowing down: tick... tick... tick
		return p.from + v * (a / 2.0 + f + d * (DECEL_SPAN - k * k * k * k + 0.6 * k * k * k * k * k))
	if not p.caught:
		return p.stop
	var h: float = t - float(p.main)
	if h <= HANG:
		# the peg leans on the flipper, the flipper leans back
		return p.stop + deg_to_rad(0.35) * sin(h * 17.0) * (1.0 - h / HANG)
	var r: float = clampf((h - HANG) / RESOLVE, 0.0, 1.0)
	return lerpf(p.stop, p.final, r * r * (3.0 - 2.0 * r))


func _process(delta: float) -> void:
	if spinning:
		_t += delta
		angle = angle_at(minf(_t, _plan.total))
		if _t >= _plan.total:
			angle = _plan.final
			_finish()
	if watched:
		_pose()
		_flipper_step(delta)


func _finish() -> void:
	spinning = false
	spins += 1
	last_caught = _plan.caught
	last_over = _plan.over
	last_sliver = sliver_at(angle)
	var s: Dictionary = slivers[last_sliver]
	var cur: String = s.currency
	var amt: float = s.amount
	var at := POS + Vector3(0, 0.22, 0.12)    # over the wheel, clear of the arrow and its sliver
	if cur == "" or amt == 0.0:
		last_result = "Nothing"
		float_text("Nothing", UiKit.DIM, at, 0.5)
	elif amt > 0.0:
		GameState.add_currency(cur, amt)
		last_result = _prize_text(cur, amt)
		float_text("+" + last_result, UiKit.currency_tint(cur) if cur != "cardboard" else UiKit.GOLD, at, 0.5)
	else:
		var lose := minf(-amt, maxf(GameState.get_currency(cur), 0.0))
		GameState.add_currency(cur, -lose)
		last_result = "-" + _prize_text(cur, -amt)
		float_text(last_result, UiKit.BAD, at, 0.5)
	_refresh_slivers()     # a modifier bought mid-spin shows now (this spin paid on the wheel you saw)
	info_changed.emit()


func _prize_text(cur: String, amt: float) -> String:
	if cur == "cash":
		return "$" + Data.format_amount(amt)
	return "%s %s" % [Data.format_amount(amt), str(Data.currencies.get(cur, {}).get("name", cur))]


## Left mid-spin (the table is rebuilt): the spin lands where it was going.
func _exit_tree() -> void:
	if spinning and GameState.playing:
		angle = _plan.final
		_finish()


# ------------------------------------------------------------------ the flipper
## How far the pegs near it are pushing the flipper (radians, toward +X), from the wheel's angle.
## A peg comes round from -X, meets the flipper's side and swings it aside; the flipper rests where it just
## clears the peg with the peg still behind it. Once the peg is past the flipper's tip it slips off (a tick).
func contact_angle(a: float) -> float:
	var best := 0.0
	var m := fposmod(a, WIDTH)
	for k in [-2, -1, 0, 1]:
		var w: float = m + k * WIDTH
		var peg := Vector2(PEG_R * sin(w), PEG_R * cos(w) - PIVOT.z)    # (x, z) from the pivot
		if peg.length() > FLIP_LEN + FLIP_R1 + PEG_SIZE or _flipper_clear(0.0, peg):
			continue
		var lo := 0.0
		var hi := 1.4
		for i in 16:
			var mid := (lo + hi) * 0.5
			if _flipper_clear(mid, peg):
				hi = mid
			else:
				lo = mid
		best = maxf(best, hi)
	return best


## Whether the flipper, swung t radians toward +X, misses a peg that is still behind it (on its -X side).
func _flipper_clear(t: float, peg: Vector2) -> bool:
	var axis := Vector2(sin(t), -cos(t))
	if axis.x * peg.y - axis.y * peg.x > 0.0:
		return false                                   # the peg would be through it
	var d := 1e9
	for i in 21:
		var u := FLIP_LEN * i / 20.0
		d = minf(d, (peg - axis * u).length() - lerpf(FLIP_R0, FLIP_R1, u / FLIP_LEN))
	return d >= PEG_SIZE


func _flipper_step(delta: float) -> void:
	var c := contact_angle(angle)
	if _contact_prev > 0.05 and c <= 0.0:
		ticks += 1                        # a peg slipped past: tick
	_contact_prev = c
	if c >= _flip:
		_flip = c
		_flip_v = 0.0
	else:
		var steps := 4
		var dt := delta / steps
		for i in steps:
			_flip_v += (-SPRING_K * _flip - SPRING_C * _flip_v) * dt
			_flip += _flip_v * dt
		_flip = maxf(_flip, c)
	flipper.rotation.y = -_flip


func _pose() -> void:
	wheel.rotation.y = angle
	face.rotation.y = angle


func _on_watched_changed(v: bool) -> void:
	if v:
		_contact_prev = contact_angle(angle)
		_pose()


# ------------------------------------------------------------------ interaction
func on_clicked(_collider: Node) -> void:
	if focused:
		spin()
	else:
		enter_focus()


func on_action() -> void:
	on_clicked(null)


func action_hint() -> String:
	return "Click the wheel, W or Space to lean in"


func focus_hint() -> String:
	return "Click the wheel or press Space to spin  -  S to step back"


func focus_view() -> Dictionary:
	# over your side of the wheel, looking down at it, the flipper nearest you
	return {"pos": Vector3(0, TABLE_Y + 0.78, POS.z + 0.6), "rot": Vector3(-54, 0, 0), "fov": 52.0}


func get_info() -> Array:
	var cost := GameState.stat(GAME, "spin_cost")
	var rows := [["Spin", "Free" if cost <= 0.0 else "$" + Data.format_amount(cost)],
			["Last", "Spinning..." if spinning else (last_result if last_result != "" else "-")]]
	return rows
