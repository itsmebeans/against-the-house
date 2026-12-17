class_name TableWood
extends RefCounted
## The endless table's wood (Ace of Spades, the Aesthetics menu). The table's planks (material "Wood") and its
## apron and legs ("WoodDark") use materials made here, so changing the wood repaints every segment at once.
## The woods are textures made in Blender (tools/blender/build_woods.py); Hardwood is the original planks.
## Rotwood is also a different model, with chunks rotted away (build_props.py table_segment_rot): picking it,
## or leaving it, rebuilds the table (World, in the TableWood.GROUP group).
## Unlocked: GameState.stat("aesthetics", "table_woods") = how many of IDS, in order. Chosen: the table_wood flag.

const IDS := ["hard", "white", "dark", "red", "rot"]
const NAMES := ["Hardwood", "Whitewood", "Darkwood", "Redwood", "Rotwood"]
const TRIM := [Color(0.16, 0.08, 0.04), Color(0.5, 0.42, 0.32), Color(0.07, 0.04, 0.025),
		Color(0.2, 0.055, 0.035), Color(0.12, 0.1, 0.07)]    # apron and legs, per wood
const FLAG := "table_wood"
const GROUP := "table_wood"
const MODEL := "res://art/models/table_segment.glb"
const MODEL_ROT := "res://art/models/table_segment_rot.glb"

static var _plank: StandardMaterial3D     # one of each, shared by every segment
static var _trim: StandardMaterial3D


static func texture_path(i: int) -> String:
	return "res://art/textures/wood_planks.png" if i <= 0 else "res://art/textures/wood_%s.png" % IDS[i]


static func unlocked() -> int:
	return clampi(int(GameState.stat("aesthetics", "table_woods")), 1, IDS.size())


## The wood in use: the chosen one, if it's (still) unlocked.
static func current() -> int:
	return clampi(int(GameState.flags.get(FLAG, 0)), 0, unlocked() - 1)


static func model_path() -> String:
	return MODEL_ROT if IDS[current()] == "rot" else MODEL


static func choose(i: int) -> void:
	GameState.flags[FLAG] = clampi(i, 0, unlocked() - 1)
	refresh()


static func plank_material() -> StandardMaterial3D:
	if _plank == null:
		_plank = StandardMaterial3D.new()
		_plank.resource_name = "Wood"
		_plank.roughness = 0.9
		_plank.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		_plank.albedo_texture = load(texture_path(current()))
	return _plank


static func trim_material() -> StandardMaterial3D:
	if _trim == null:
		_trim = StandardMaterial3D.new()
		_trim.resource_name = "WoodDark"
		_trim.roughness = 0.9
		_trim.albedo_color = TRIM[current()]
	return _trim


## Puts the chosen wood on every table material made so far, and has the table swap models if it must.
static func refresh() -> void:
	plank_material().albedo_texture = load(texture_path(current()))
	trim_material().albedo_color = TRIM[current()]
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.call_group(GROUP, "refresh_table_model")
