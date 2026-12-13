class_name TallyCounter
extends Node3D
## The Bones bank: an old pewter tally counter (art/models/bones_counter.glb) with 5 digit wheels and a
## pull lever with a red bulb on its right side.
##   show_value(n): every wheel turns once around, then keeps going to its digit - left to right, ~1 s.
##   pull(): the lever comes down, the wheels spin and cascade to 0-0-0-0-0, the lever slowly rises.
## Sizes are in step with build_bones_counter() in tools/blender/build_props.py.

const DIGITS := 5
const WIN_Y := 0.012 + 0.088        # wheel axis height (CTR_WIN_Y)
const FRONT_Z := 0.15 / 2           # body front (CTR_D / 2)
const RADIUS := 0.045
const WHEEL_W := 0.04
const GAP := 0.006
const PROUD := 0.004                # how far a wheel's face stands out of the front
const PULL_ANGLE := 1.9             # radians the lever swings toward you
const CASCADE := 0.07               # delay between wheels, left to right
const STEP := TAU / 10.0

static var _wheel_mesh: ArrayMesh

var value := 0
var lever: Node3D
var _wheels: Array[MeshInstance3D] = []
var _angle: Array[float] = []
var _spin: Tween
var _lever_t: Tween


func _ready() -> void:
	var model := Props.spawn("res://art/models/bones_counter.glb")
	add_child(model)
	lever = model.find_child("Lever", true, false)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://art/textures/counter_digits.png")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.roughness = 0.7
	var span := DIGITS * WHEEL_W + (DIGITS - 1) * GAP
	for i in DIGITS:
		var w := MeshInstance3D.new()
		w.mesh = _mesh()
		w.material_override = mat
		w.position = Vector3(-span / 2 + WHEEL_W / 2 + i * (WHEEL_W + GAP), WIN_Y, FRONT_Z + PROUD - RADIUS)
		add_child(w)
		_wheels.append(w)
		_angle.append(_digit_angle(0))
		w.rotation.x = _angle[i]


## A wheel around X: the strip's digit cells go round the rim, 0 to 9.
static func _mesh() -> ArrayMesh:
	if _wheel_mesh:
		return _wheel_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 40
	var hw := WHEEL_W / 2
	for k in seg:
		var a0 := float(k) / seg * TAU
		var a1 := float(k + 1) / seg * TAU
		# point at angle a: (y, z) = (sin a, cos a) * r; a = 0 faces +Z (out of the window)
		var p := func(a: float, x: float) -> Vector3: return Vector3(x, sin(a) * RADIUS, cos(a) * RADIUS)
		var v0 := 1.0 - float(k) / seg
		var v1 := 1.0 - float(k + 1) / seg
		var quad := [[a0, -hw, 0.0, v0], [a0, hw, 1.0, v0], [a1, hw, 1.0, v1], [a1, -hw, 0.0, v1]]
		for idx in [0, 2, 1, 0, 3, 2]:
			var q: Array = quad[idx]
			st.set_normal(Vector3(0, sin(q[0]), cos(q[0])))
			st.set_uv(Vector2(q[2], q[3]))
			st.add_vertex(p.call(q[0], q[1]))
	_wheel_mesh = st.commit()
	return _wheel_mesh


## Wheel rotation (about X) that shows digit d in the window.
static func _digit_angle(d: int) -> float:
	return (9.5 - d) * STEP


## Rotation that is `turns` full turns on from `from` (counting up), then on to digit d.
static func _spin_to(from: float, d: int, turns: int) -> float:
	var target := _digit_angle(d)
	var delta := fposmod(from - target, TAU)
	return from - turns * TAU - delta


func _digits(n: int) -> Array:
	var s := str(clampi(n, 0, 99999)).pad_zeros(DIGITS)
	var out := []
	for ch in s:
		out.append(int(ch))
	return out


## Every wheel goes round once, then on to its digit; left to right; about a second in all.
func show_value(n: int, animate := true) -> void:
	value = clampi(n, 0, 99999)
	var ds := _digits(value)
	if _spin:
		_spin.kill()
	if not animate:
		for i in DIGITS:
			_angle[i] = _digit_angle(ds[i])
			_wheels[i].rotation.x = _angle[i]
		return
	_spin = create_tween().set_parallel(true)
	var dur := 1.0 - CASCADE * (DIGITS - 1)
	for i in DIGITS:
		var to := _spin_to(_wheels[i].rotation.x, ds[i], 1)
		_angle[i] = to
		_spin.tween_property(_wheels[i], "rotation:x", to, dur).set_delay(i * CASCADE) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Cash out: the lever comes down, the wheels spin and cascade down to 0-0-0-0-0, the lever slowly rises.
func pull() -> void:
	value = 0
	if _lever_t:
		_lever_t.kill()
	_lever_t = create_tween()
	_lever_t.tween_property(lever, "rotation:x", PULL_ANGLE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_lever_t.tween_interval(0.08)
	_lever_t.tween_property(lever, "rotation:x", 0.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _spin:
		_spin.kill()
	_spin = create_tween().set_parallel(true)
	for i in DIGITS:
		var to := _spin_to(_wheels[i].rotation.x, 0, 2)
		_angle[i] = to
		_spin.tween_property(_wheels[i], "rotation:x", to, 1.1).set_delay(0.18 + i * CASCADE * 1.5) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func is_lever_moving() -> bool:
	return _lever_t != null and _lever_t.is_running()


## The digit each wheel is showing now (for the tests).
func shown() -> String:
	var s := ""
	for w in _wheels:
		s += str(posmod(roundi(9.5 - w.rotation.x / STEP), 10))
	return s
