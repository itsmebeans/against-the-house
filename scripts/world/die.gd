class_name Die
extends RigidBody3D
## One physical die. kind = a suit ("hearts", "cups", ...) for a six-sided die, or "d20".

const D6_SIZE := 0.045
## Dice and the tray live on their own physics layer so they never block clicks (layer 1).
const LAYER := 2
const D20_FACES_PATH := "res://art/models/d20_faces.json"
## Godot-space face directions of the d6 model (see tools/blender/build_props.py).
const D6_FACES := [
	[Vector3.UP, 1], [Vector3.DOWN, 6], [Vector3.RIGHT, 2],
	[Vector3.LEFT, 5], [Vector3.BACK, 3], [Vector3.FORWARD, 4],
]

static var _d20_faces: Array = []
static var _d6_materials: Dictionary = {}

var kind := "hearts"
var visual: Node3D


static func create(die_kind: String) -> Die:
	var d := Die.new()
	d.kind = die_kind
	return d


func _ready() -> void:
	collision_layer = LAYER
	collision_mask = LAYER
	mass = 0.03
	continuous_cd = true
	can_sleep = true
	linear_damp = 0.15
	angular_damp = 0.6
	var pm := PhysicsMaterial.new()
	pm.friction = 0.55
	pm.bounce = 0.28
	physics_material_override = pm
	var shape := CollisionShape3D.new()
	if kind == "d20":
		visual = Props.spawn("res://art/models/d20.glb")
		shape.shape = Props.first_mesh(visual).mesh.create_convex_shape()
	else:
		visual = Props.spawn("res://art/models/d6.glb")
		var box := BoxShape3D.new()
		box.size = Vector3.ONE * D6_SIZE
		shape.shape = box
		Props.first_mesh(visual).material_override = _d6_material(kind)
	add_child(visual)
	add_child(shape)


static func _d6_material(suit: String) -> StandardMaterial3D:
	if not _d6_materials.has(suit):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://art/textures/dice/d6_%s.png" % suit)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.roughness = 0.5
		_d6_materials[suit] = m
	return _d6_materials[suit]


static func _faces_d20() -> Array:
	if _d20_faces.is_empty():
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(D20_FACES_PATH))
		for f in d.faces:
			_d20_faces.append([Vector3(f.normal[0], f.normal[1], f.normal[2]).normalized(), int(f.value)])
	return _d20_faces


## A d20 rotation (euler) that rests it with `value` on top.
static func face_up_rotation(value: int) -> Vector3:
	for f in _faces_d20():
		if int(f[1]) == value:
			return Basis(Quaternion((f[0] as Vector3).normalized(), Vector3.UP)).get_euler()
	return Vector3.ZERO


## [value, how squarely it is facing up (1 = flat)].
func read_top() -> Array:
	var faces: Array = _faces_d20() if kind == "d20" else D6_FACES
	var b := global_transform.basis.orthonormalized()
	var best := -2.0
	var value := 0
	for f in faces:
		var up_dot: float = (b * (f[0] as Vector3)).dot(Vector3.UP)
		if up_dot > best:
			best = up_dot
			value = f[1]
	return [value, best]


func is_settled() -> bool:
	return sleeping or (linear_velocity.length() < 0.02 and angular_velocity.length() < 0.25)


## Minor Arcana currency this die costs, or "" for cash dice.
static func ante_currency(die_kind: String) -> String:
	match die_kind:
		"cups": return "glass"
		"swords": return "steel"
		"pentacles": return "blood"
		"wands": return "karma"
	return "cash"
