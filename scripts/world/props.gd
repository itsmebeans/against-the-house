class_name Props
## Loads the Blender-made models and gives them the crunchy pixel look.

const TABLE := "res://art/models/table_segment.glb"
const COIN := "res://art/models/coin.glb"
const CARD := "res://art/models/card.glb"
const LAMP := "res://art/models/lamp.glb"
const MAN := "res://art/models/man.glb"


static func spawn(path: String) -> Node3D:
	var scene: PackedScene = load(path)
	var node := scene.instantiate() as Node3D
	pixelate_materials(node)
	return node


## Nearest-neighbour texture filtering on every material, so textures stay blocky.
static func pixelate_materials(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i) as BaseMaterial3D
			if mat and "Felt" in mat.resource_name:   # TrayFelt, TrayFelt.001 ...
				# trays' felt (TrayFelt): the game-wide felt, so the Felt Color setting reaches it
				(mi as MeshInstance3D).set_surface_override_material(i, Felt.material())
				continue
			if mat and mat.resource_name.get_slice(".", 0) in ["Wood", "WoodDark"]:
				# the table's planks and trim: the game-wide Table Wood (Ace of Spades)
				var tw := TableWood.plank_material() if mat.resource_name.get_slice(".", 0) == "Wood" else TableWood.trim_material()
				(mi as MeshInstance3D).set_surface_override_material(i, tw)
				continue
			if mat:
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
				if mat.resource_name == "FaceShadow":
					# the man's face is a void under the hat brim - never lit
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					mat.albedo_color = Color(0.01, 0.008, 0.008)


static func first_mesh(root: Node) -> MeshInstance3D:
	var found := root.find_children("*", "MeshInstance3D", true, false)
	return found[0] if found.size() > 0 else null


## Gives a card model its own face texture (front surface is material 0).
static func set_card_face(card_root: Node3D, tex: Texture2D) -> void:
	var mi := first_mesh(card_root)
	var base := mi.mesh.surface_get_material(0) as StandardMaterial3D
	var mat := base.duplicate() as StandardMaterial3D
	mat.albedo_texture = tex
	mi.set_surface_override_material(0, mat)


## A small click target around a node.
static func add_click_box(parent: Node3D, size: Vector3, offset := Vector3.ZERO) -> Area3D:
	var area := Area3D.new()
	area.name = "ClickArea"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = offset
	area.add_child(shape)
	parent.add_child(area)
	return area
