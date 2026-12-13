class_name Station
extends Node3D
## One game on the table. Subclasses implement the game; the HUD shows get_info().

signal info_changed
signal message(text: String, color: Color)   # floating text over the station

var game_id := ""


## Rows shown in the station panel: [[label, value], ...]
func get_info() -> Array:
	return []


## Called by the click raycast. `collider` is the Area3D that was hit.
func on_clicked(_collider: Node) -> void:
	pass


## Space / E while standing at this station.
func on_action() -> void:
	pass


func action_hint() -> String:
	return ""


## Shows a short line of text floating above the station.
func float_text(text: String, color := Color.WHITE, at := Vector3(0, 1.15, 0.2)) -> void:
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.outline_size = 10
	l.font_size = 48
	l.pixel_size = 0.0016
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = at
	add_child(l)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(l, "position:y", at.y + 0.22, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(l, "modulate:a", 0.0, 1.1).set_delay(0.4)
	t.chain().tween_callback(l.queue_free)
