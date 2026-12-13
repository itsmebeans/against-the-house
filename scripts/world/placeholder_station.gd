class_name PlaceholderStation
extends Station
## Stands in for a game that is unlocked but not built yet: a covered shape with its name.


func _ready() -> void:
	var cover := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.7, 0.28, 0.45)
	cover.mesh = box
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.05, 0.06)
	m.roughness = 1.0
	cover.material_override = m
	cover.position = Vector3(0, 0.95 + 0.14, 0.15)
	add_child(cover)
	var label := Label3D.new()
	label.text = Data.game_name(game_id).to_upper() + "\n(not built yet)"
	label.font_size = 40
	label.pixel_size = 0.0018
	label.outline_size = 8
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.position = Vector3(0, 1.35, 0.15)
	add_child(label)


func get_info() -> Array:
	return [["Status", "Coming later"]]
