class_name Man
extends Node3D
## The man across the table. He drifts along to stay opposite the player and breathes slowly.
## Click him to open the Pack Shop.

const Z := -1.08

var target_x := 0.0
var model: Node3D
var _t := 0.0


func _ready() -> void:
	model = Props.spawn(Props.MAN)
	add_child(model)
	Props.add_click_box(self, Vector3(0.7, 1.1, 0.5), Vector3(0, 1.45, 0))
	position = Vector3(0, 0, Z)


func _process(delta: float) -> void:
	_t += delta
	# He follows a beat behind the player - never quite walking, just... there.
	position.x = lerpf(position.x, target_x, 1.0 - exp(-delta * 2.2))
	model.scale.y = 1.0 + sin(_t * 1.3) * 0.006
	model.rotation.y = sin(_t * 0.35) * 0.04


func on_clicked(_collider: Node) -> void:
	pass  # main.gd checks for the Man and opens the shop


## The opening: he walks out of the darkness to his seat (from wherever z he was put).
func walk_in(dur: float) -> void:
	var t := create_tween()
	t.tween_property(self, "position:z", Z, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# a slow, heavy sway as he walks
	var steps := maxi(2, roundi(dur / 0.7))
	var b := create_tween()
	for i in steps:
		b.tween_property(model, "position:y", 0.025, dur / steps * 0.5).set_trans(Tween.TRANS_SINE)
		b.tween_property(model, "position:y", 0.0, dur / steps * 0.5).set_trans(Tween.TRANS_SINE)
	await t.finished


## His head, where his words fly out from.
func head_position() -> Vector3:
	return global_position + Vector3(0, 1.45, 0)


## Screen-space anchor for his speech bubble (above the hat).
func bubble_anchor() -> Vector3:
	return global_position + Vector3(0.3, 1.6, 0)
