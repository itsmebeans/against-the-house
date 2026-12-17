class_name World
extends Node3D
## The endless table, the lamps, the man, the stations and the player's camera.

signal moved_to_station(index: int)
signal move_started
signal move_finished
signal station_added(station: Station)

enum View { TABLE, SHOP, COLLECTION, CUTSCENE, FOCUS }

const SEGMENTS_EACH_SIDE := 40
const EYE := Vector3(0, 1.42, 1.0)
const PITCH := {View.TABLE: -12.0, View.SHOP: -3.0, View.COLLECTION: -72.0, View.CUTSCENE: -6.0}
const FOV := {View.TABLE: 62.0, View.SHOP: 50.0, View.COLLECTION: 62.0, View.CUTSCENE: 54.0}

var rig: Node3D
var camera: Camera3D
var man: Man
var stations: Array[Station] = []
var current := 0
var view := View.TABLE
var moving := false
var spacing := 2.6
var _lamps: Dictionary = {}   # station x (int key) -> Node3D
var _cam_tween: Tween
var _bob_t := 0.0


func _ready() -> void:
	spacing = Data.cfg_f("station_spacing", 2.6)
	_build_environment()
	_build_table()
	rig = Node3D.new()
	rig.name = "PlayerRig"
	add_child(rig)
	camera = Camera3D.new()
	camera.position = EYE
	camera.rotation_degrees.x = PITCH[View.TABLE]
	camera.fov = FOV[View.TABLE]
	camera.near = 0.03
	camera.far = 60.0
	rig.add_child(camera)
	man = Man.new()
	man.name = "Man"
	add_child(man)
	rebuild_stations()
	GameState.game_unlocked.connect(func(_id): rebuild_stations(true))
	GameState.state_reset.connect(func(): rebuild_stations())


func _process(delta: float) -> void:
	man.target_x = rig.position.x
	# faint idle sway so the view never feels frozen
	_bob_t += delta
	if not moving and view != View.FOCUS and not (_cam_tween and _cam_tween.is_running()):
		camera.position.y = EYE.y + sin(_bob_t * 1.1) * 0.004
		camera.rotation_degrees.z = sin(_bob_t * 0.7) * 0.15


# ------------------------------------------------------------------ building
func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.007, 0.01)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.22, 0.17, 0.14)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.015, 0.015)
	env.fog_density = 0.09
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


var _table: Node3D
var _table_model := ""


## The endless table, in the chosen Table Wood's model (Rotwood has its own).
func _build_table() -> void:
	add_to_group(TableWood.GROUP)
	_table = Node3D.new()
	_table.name = "Table"
	add_child(_table)
	refresh_table_model()


## TableWood.refresh(): swap every segment's model when the wood calls for another (Rotwood <-> the rest).
func refresh_table_model() -> void:
	var model := TableWood.model_path()
	if model == _table_model:
		return
	_table_model = model
	for c in _table.get_children():
		c.free()
	for i in range(-SEGMENTS_EACH_SIDE, SEGMENTS_EACH_SIDE * 2):
		var seg := Props.spawn(model)
		seg.position.x = i * spacing
		_table.add_child(seg)


func _ensure_lamp(x: float) -> void:
	var key := roundi(x * 100)
	if _lamps.has(key):
		return
	var lamp := Props.spawn(Props.LAMP)
	lamp.position = Vector3(x, 2.15, 0.05)
	add_child(lamp)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.5)
	light.light_energy = 2.4
	light.omni_range = 4.2
	light.omni_attenuation = 1.4
	light.shadow_enabled = true
	light.position = Vector3(0, -0.06, 0)
	lamp.add_child(light)
	_lamps[key] = lamp


## Lays out one station per unlocked game, in the Games tab's order.
func rebuild_stations(keep_position := false) -> void:
	var at_game := stations[current].game_id if keep_position and current < stations.size() else ""
	for s in stations:
		s.queue_free()
	stations.clear()
	# Variants (Bones, Yacht...) live inside their parent game, so they get no station of their own.
	var order: Array = Data.games_in_order().filter(func(g):
		return g in GameState.unlocked_games and str(Data.games[g].get("variant_of", "")) == "")
	for i in order.size():
		var gid: String = order[i]
		var s: Station
		match gid:
			"coin_flip":
				s = CoinFlipStation.new()
			"dice":
				s = DiceStation.new()
			"twenty_one":
				s = TwentyOneStation.new()
			"the_wheel":
				s = WheelStation.new()
			_:
				s = PlaceholderStation.new()
		s.game_id = gid
		s.name = "Station_" + gid
		s.position.x = i * spacing
		add_child(s)
		stations.append(s)
		station_added.emit(s)
		_ensure_lamp(i * spacing)
	_ensure_lamp(0.0)
	current = 0
	if at_game != "":
		for i in stations.size():
			if stations[i].game_id == at_game:
				current = i
	rig.position.x = current * spacing
	man.position.x = rig.position.x
	moved_to_station.emit(current)


func current_station() -> Station:
	return stations[current] if current < stations.size() else null


# ------------------------------------------------------------------ movement
func step(dir: int) -> void:
	go_to(current + dir)


## Slides to a station. `fast` is the blurred jump used when skipping several games.
func go_to(index: int, fast := false) -> void:
	if moving or index < 0 or index >= stations.size() or index == current:
		if not moving and (index < 0 or index >= stations.size()):
			_bump(signi(index - current))
		return
	moving = true
	move_started.emit()
	var dist := absi(index - current)
	var dur := Data.cfg_f("move_time", 0.55) * (1.0 if not fast else 0.9)
	if not fast:
		dur *= 1.0 + 0.25 * (dist - 1)
	current = index
	# a small step-like dip and lean while moving
	var lean := -2.0 * signf(index * spacing - rig.position.x)
	var c := create_tween().set_parallel(true)
	c.tween_property(camera, "rotation_degrees:z", lean, dur * 0.5).set_trans(Tween.TRANS_SINE)
	c.tween_property(camera, "position:y", EYE.y - 0.03, dur * 0.5).set_trans(Tween.TRANS_SINE)
	c.chain().tween_property(camera, "rotation_degrees:z", 0.0, dur * 0.5).set_trans(Tween.TRANS_SINE)
	c.tween_property(camera, "position:y", EYE.y, dur * 0.5).set_trans(Tween.TRANS_SINE)
	var t := create_tween()
	t.tween_property(rig, "position:x", index * spacing, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func():
		moving = false
		moved_to_station.emit(current)
		move_finished.emit())


func _bump(dir: int) -> void:
	# end of the row: a small nudge so the key press still feels answered
	var t := create_tween()
	t.tween_property(rig, "position:x", current * spacing + dir * 0.08, 0.09).set_trans(Tween.TRANS_SINE)
	t.tween_property(rig, "position:x", current * spacing, 0.14).set_trans(Tween.TRANS_SINE)


# ------------------------------------------------------------------ views
func set_view(v: View, dur := 0.45) -> void:
	view = v
	if _cam_tween:
		_cam_tween.kill()
	_cam_tween = create_tween()
	_cam_tween.set_parallel(true)
	_cam_tween.tween_property(camera, "rotation_degrees", Vector3(PITCH[v], 0, 0), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(camera, "fov", FOV[v], dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var pos := EYE + Vector3(0, 0, 0.12 if v == View.COLLECTION else 0.0)
	_cam_tween.tween_property(camera, "position", pos, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Moves the camera to a station's close-up (see Station.focus_view()).
func focus(station: Station, dur := 0.6) -> void:
	var fv := station.focus_view()
	if fv.is_empty():
		return
	view = View.FOCUS
	if _cam_tween:
		_cam_tween.kill()
	_cam_tween = create_tween().set_parallel(true)
	_cam_tween.tween_property(camera, "position", fv.pos, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(camera, "rotation_degrees", fv.rot, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(camera, "fov", fv.fov, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ------------------------------------------------------------------ picking
## Returns the node the mouse is over (a Station, the Man) and the collider hit, or null.
func pick(viewport_pos: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(viewport_pos)
	var to := from + camera.project_ray_normal(viewport_pos) * 30.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	q.collision_mask = 1   # click targets only, not dice physics
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	var n: Node = hit.collider
	while n and not (n is Station or n is Man):
		n = n.get_parent()
	return {"owner": n, "collider": hit.collider} if n else {}
