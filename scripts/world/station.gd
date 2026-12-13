class_name Station
extends Node3D
## One game on the table. Subclasses implement the game; the HUD shows get_info().

signal info_changed
signal message(text: String, color: Color)   # floating text over the station
## Ask main.gd to show a menu; table input is blocked until the control leaves the tree.
signal ui_opened(control: Control)
## The station wants the camera on its own close-up view (true) or is done with it (false).
signal focus_changed(active: bool)
## The close-up camera should move to focus_view() again (e.g. a Game Variant with its own view).
signal refocus
## He says a Dialogue tab trigger (e.g. Bones with one die).
signal speak(trigger: String)


## False to hide the station's info panel (a game whose table says it all, e.g. Bones).
func show_panel() -> bool:
	return true


## Name shown on the station panel (a station with Game Variants shows the current one).
func display_name() -> String:
	return Data.game_name(game_id)

var game_id := ""
var focused := false
## True while the player can see this station (main.gd sets it). Games only animate when watched;
## otherwise they simulate costs and results. See set_watched().
var watched := false


func set_watched(v: bool) -> void:
	if v == watched:
		return
	watched = v
	_on_watched_changed(v)


## Override: e.g. restart an in-progress round with its animation when the player arrives.
func _on_watched_changed(_v: bool) -> void:
	pass


## Camera pose for the close-up, relative to the player rig: {pos, rot (degrees), fov}.
func focus_view() -> Dictionary:
	return {}


func enter_focus() -> void:
	focused = true
	_show_label_layers(true)
	focus_changed.emit(true)


func leave_focus() -> void:
	if focused:
		focused = false
		_show_label_layers(false)
		focus_changed.emit(false)


## Game-wide rule: floating labels (dice scores, hand totals, costs...) only show in the close-up. They go
## away when you step back and come back when you lean in again. Put such labels under a label layer.
var _label_layers: Array[Node3D] = []


func label_layer(parent: Node3D = null) -> Node3D:
	var host: Node3D = parent if parent else self
	for l in _label_layers:
		if is_instance_valid(l) and l.get_parent() == host:
			return l
	var layer := Node3D.new()
	layer.name = "Labels"
	layer.visible = focused
	host.add_child(layer)
	_label_layers.append(layer)
	return layer


func _show_label_layers(v: bool) -> void:
	for l in _label_layers:
		if is_instance_valid(l):
			l.visible = v


func focus_hint() -> String:
	return ""


## Optional on-screen controls while in the close-up (main.gd adds it, and frees it on leaving).
func make_focus_ui() -> Control:
	return null


## Keys while in the close-up. Return true if handled (main.gd then skips its own handling).
func focus_input(_ev: InputEvent) -> bool:
	return false


## False while something must finish first (e.g. a hand of 21 being dealt) - Esc waits.
func can_leave_focus() -> bool:
	return true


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
func float_text(text: String, color := Color.WHITE, at := Vector3(0, 1.15, 0.2), scale_ := 1.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.outline_size = 10
	l.font_size = 48
	l.pixel_size = 0.0016 * scale_
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = at
	# a pop made in the close-up follows the label rule (gone when you step back); one made from a distance
	# (results while you watch from the table) just shows
	(label_layer() if focused else self).add_child(l)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(l, "position:y", at.y + 0.22 * scale_, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(l, "modulate:a", 0.0, 1.1).set_delay(0.4)
	t.chain().tween_callback(l.queue_free)
