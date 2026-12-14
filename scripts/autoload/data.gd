extends Node
## Read-only game data, exported from the design spreadsheet by tools/export_data.py.
## Press F5 in a debug build to reload it while the game runs.

signal reloaded

const PATH := "res://data/game_data.json"

const SUIT_COLORS := {
	"hearts": Color(0.86, 0.13, 0.18),
	"diamonds": Color(0.96, 0.45, 0.1),
	"spades": Color(0.12, 0.12, 0.15),
	"clubs": Color(0.12, 0.2, 0.55),
	"cups": Color(0.78, 0.22, 0.86),
	"swords": Color(0.5, 0.52, 0.58),
	"pentacles": Color(0.62, 0.1, 0.12),
	"wands": Color(0.36, 0.42, 0.96),
	"major": Color(0.98, 0.9, 0.62),
}
## Dice colours (body, pips) - keep in step with tools/make_textures.py DICE.
const DICE_COLORS := {
	"hearts": [Color8(240, 236, 228), Color8(230, 20, 20)],
	"diamonds": [Color8(240, 236, 228), Color8(255, 72, 8)],
	"spades": [Color8(240, 236, 228), Color8(16, 16, 18)],
	"clubs": [Color8(240, 236, 228), Color8(10, 16, 128)],
	"cups": [Color8(176, 24, 236), Color8(176, 8, 16)],
	"swords": [Color8(70, 70, 74), Color8(78, 80, 150)],
	"pentacles": [Color8(124, 10, 10), Color8(34, 32, 32)],
	"wands": [Color8(66, 66, 220), Color8(200, 196, 18)],
	"d20": [Color8(78, 26, 150), Color8(255, 214, 58)],
}
const SUIT_ORDER :=["hearts", "spades", "diamonds", "clubs", "cups", "swords", "pentacles", "wands"]

var config: Dictionary = {}
var currencies: Dictionary = {}
var cards: Dictionary = {}
var games: Dictionary = {}
var packs: Dictionary = {}
var card_modifiers: Array = []
## Extras each game shows as locked until earned (Locked Modifiers tab): {game, id, name, unlocked_by, ...}
var locked_modifiers: Array = []
var wheel_slivers: Array = []     # The Wheel's slivers in order going round (Wheel Slivers tab)
var game_stats: Dictionary = {}   # game_id -> {stat: float}
var dialogue: Dictionary = {}     # trigger -> Array[String], in order


func _ready() -> void:
	load_data()


func load_data() -> void:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_error("Missing %s - run tools/export_data.py" % PATH)
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		push_error("Could not parse %s" % PATH)
		return
	config = d.get("config", {})
	currencies = d.get("currencies", {})
	cards = d.get("cards", {})
	games = d.get("games", {})
	packs = d.get("packs", {})
	card_modifiers = d.get("card_modifiers", [])
	locked_modifiers = d.get("locked_modifiers", [])
	wheel_slivers = d.get("wheel_slivers", [])
	game_stats = {}
	for row in d.get("game_stats", []):
		var g: Dictionary = game_stats.get_or_add(str(row.game), {})
		g[str(row.stat)] = float(row.value)
	dialogue = {}
	var rows: Array = d.get("dialogue", []).duplicate()
	rows.sort_custom(func(a, b): return int(a.order) < int(b.order))
	for row in rows:
		var list: Array = dialogue.get_or_add(str(row.trigger), [])
		list.append(str(row.text))
	reloaded.emit()


func cfg(key: String, default: Variant = null) -> Variant:
	return config.get(key, default)


func cfg_f(key: String, default := 0.0) -> float:
	return float(config.get(key, default))


func card(id: String) -> Dictionary:
	return cards.get(id, {})


func max_copies(id: String) -> int:
	return int(card(id).get("max_copies", 1))


func lines(trigger: String) -> Array:
	return dialogue.get(trigger, ["[placeholder]"])


func game_name(id: String) -> String:
	return str(games.get(id, {}).get("name", id))


func suit_color(suit: String) -> Color:
	return SUIT_COLORS.get(suit, Color.WHITE)


## Icon texture for a card (suit icon, or the Major Arcana's own icon).
## The card's full face, in The Fool's style (art/textures/cards/<card id>.png, from tools/make_textures.py).
func card_texture(id: String) -> Texture2D:
	var path := "res://art/textures/cards/%s.png" % id
	return load(path) if ResourceLoader.exists(path) else null


func card_icon(id: String) -> Texture2D:
	var c := card(id)
	if c.get("type") == "major":
		return load("res://art/icons/major/%s.png" % id)
	return load("res://art/icons/suits/%s.png" % c.get("suit", "hearts"))


## The Locked Modifiers row for game/id, or {}.
func locked_modifier(game: String, id: String) -> Dictionary:
	for row in locked_modifiers:
		if str(row.game) == game and str(row.id) == id:
			return row
	return {}


func currency_icon(id: String) -> Texture2D:
	return load("res://art/icons/currency/%s.png" % id)


## Games sorted by their "order" column.
func games_in_order() -> Array:
	var ids := games.keys()
	ids.sort_custom(func(a, b): return int(games[a].order) < int(games[b].order))
	return ids


func packs_in_order() -> Array:
	var ids := packs.keys()
	ids.sort_custom(func(a, b): return int(packs[a].order) < int(packs[b].order))
	return ids


static func format_amount(v: float) -> String:
	if absf(v) >= 1000000.0:
		return "%.2fM" % (v / 1000000.0)
	if absf(v) >= 10000.0:
		return "%.1fK" % (v / 1000.0)
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return "%.2f" % v
