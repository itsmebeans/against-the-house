class_name Felt
extends RefCounted
## Every felt in the game - the dice, Bones, Yacht and Collection trays, 21's table, the Coin Flip mat - uses
## a material made here, so changing the felt colour (Ace of Hearts, the Aesthetics menu) changes them all at
## once. The colours are textures made in Blender (tools/blender/build_felts.py); green is the original felt.
## Unlocked: GameState.stat("aesthetics", "felt_colors") = how many of COLORS, in order. Chosen: the
## felt_color flag (an index, saved with the game).

const COLORS := ["green", "red", "blue", "grey", "purple"]
const NAMES := ["Green", "Red", "Blue", "Dark Grey", "Purple"]
const FLAG := "felt_color"

static var _mats: Array[StandardMaterial3D] = []


static func texture_path(i: int) -> String:
	return "res://art/textures/felt.png" if i <= 0 else "res://art/textures/felt_%s.png" % COLORS[i]


static func unlocked() -> int:
	return clampi(int(GameState.stat("aesthetics", "felt_colors")), 1, COLORS.size())


## The felt in use: the chosen one, if it's (still) unlocked.
static func current() -> int:
	return clampi(int(GameState.flags.get(FLAG, 0)), 0, unlocked() - 1)


static func choose(i: int) -> void:
	GameState.flags[FLAG] = clampi(i, 0, unlocked() - 1)
	refresh()


## A felt material (uv_scale tiles the texture on a plain plane; tray models carry their own UVs).
static func material(uv_scale := Vector3.ONE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "Felt"
	m.roughness = 1.0
	m.uv1_scale = uv_scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.albedo_texture = load(texture_path(current()))
	_mats.append(m)
	return m


## Puts the chosen felt on every felt material made so far.
static func refresh() -> void:
	var tex: Texture2D = load(texture_path(current()))
	for m in _mats:
		if m:
			m.albedo_texture = tex
