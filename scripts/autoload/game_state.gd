extends Node
## Everything that changes while playing: currencies, cards, unlocks. Saved to user://save.json.

signal currency_changed(id: String, value: float)
signal card_changed(card_id: String, copies: int)
signal game_unlocked(game_id: String)
signal pack_unlocked(pack_id: String)
signal game_won
signal game_lost
signal state_reset

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1

var currencies: Dictionary = {}
var copies: Dictionary = {}        # card_id -> int
var discovered: Dictionary = {}    # card_id -> true
var unlocked_games: Array = []
var unlocked_packs: Array = []
var flags: Dictionary = {}
var ended := false
var saving_enabled := true
## True once the player has started a game (automation and autosave don't run on the title screen).
var playing := false
## Play (DEBUG): no dialogue or cutscenes, debug_start_* currencies, never saves.
var debug := false
var _nosave_arg := false

var _autosave_timer := 0.0


func _ready() -> void:
	# Every launch starts on the title with an empty table; New Game / Play (DEBUG) set up the state.
	# --nosave: never touch the save file, even from New Game.
	_nosave_arg = "--nosave" in OS.get_cmdline_user_args()
	saving_enabled = not _nosave_arg
	new_game()


## New Game: a fresh save, the opening cutscene, start_* currencies (Config tab).
## Play (DEBUG): no dialogue or cutscenes, debug_start_* currencies, and it never saves.
func start_fresh(debug_mode: bool) -> void:
	debug = debug_mode
	saving_enabled = not _nosave_arg and not debug_mode
	if saving_enabled and FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	new_game()
	if debug_mode:
		flags["intro_done"] = true
		flags["seen_shop"] = true
		add_card("major_00")   # what the opening would have given you
	save_game()


func _process(delta: float) -> void:
	if not playing:
		return
	_autosave_timer += delta
	if _autosave_timer >= Data.cfg_f("autosave_seconds", 15.0):
		_autosave_timer = 0.0
		save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


# ------------------------------------------------------------------ new / save / load
func new_game() -> void:
	currencies = {}
	for id in Data.currencies:
		# Config tab: start_cash, start_glass, ... (New Game) / debug_start_cash, ... (Play (DEBUG))
		currencies[id] = Data.cfg_f(("debug_start_" if debug else "start_") + id, 0.0)
	copies = {}
	discovered = {}
	unlocked_games = []
	unlocked_packs = []
	for pid in Data.packs:
		if str(Data.packs[pid].get("unlocked_by", "")) == "":
			unlocked_packs.append(pid)
	flags = {}
	ended = false
	state_reset.emit()


func save_game() -> void:
	if not saving_enabled:
		return
	var d := {
		"version": SAVE_VERSION,
		"currencies": currencies,
		"copies": copies,
		"discovered": discovered.keys(),
		"unlocked_games": unlocked_games,
		"unlocked_packs": unlocked_packs,
		"flags": flags,
		"ended": ended,
		"saved_at": Time.get_unix_time_from_system(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "\t"))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	new_game()  # defaults for anything the save doesn't have
	for k in d.get("currencies", {}):
		currencies[k] = float(d.currencies[k])
	for k in d.get("copies", {}):
		copies[k] = int(d.copies[k])
	for k in d.get("discovered", []):
		discovered[k] = true
	unlocked_games = d.get("unlocked_games", [])
	for p in d.get("unlocked_packs", []):
		if p not in unlocked_packs:
			unlocked_packs.append(p)
	flags = d.get("flags", {})
	ended = bool(d.get("ended", false))
	recheck_unlocks()
	state_reset.emit()
	return true


## Re-applies unlocks for every owned card (after loading, or after the spreadsheet changes).
func recheck_unlocks() -> void:
	for id in copies:
		if int(copies[id]) > 0 and Data.cards.has(id):
			_apply_unlocks(id)


func delete_save_and_restart() -> void:
	if saving_enabled and FileAccess.file_exists(SAVE_PATH):   # a test run leaves the real save alone
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	new_game()


# ------------------------------------------------------------------ currencies
func get_currency(id: String) -> float:
	return float(currencies.get(id, 0.0))


func add_currency(id: String, amount: float) -> void:
	# Cash is kept to a thousandth (shown to the cent) so float drift never shows up in the total.
	currencies[id] = snappedf(get_currency(id) + amount, 0.001) if id == "cash" else get_currency(id) + amount
	currency_changed.emit(id, currencies[id])
	_check_end()


func can_afford(id: String, amount: float) -> bool:
	return get_currency(id) + 0.00001 >= amount


func spend(id: String, amount: float) -> bool:
	if not can_afford(id, amount):
		return false
	add_currency(id, -amount)
	return true


func _check_end() -> void:
	if ended:
		return
	if get_currency("cash") >= Data.cfg_f("win_cash", 1000000.0):
		ended = true
		game_won.emit()
	elif get_currency("blood") <= 0.0:
		ended = true
		game_lost.emit()


# ------------------------------------------------------------------ cards
func get_copies(id: String) -> int:
	return int(copies.get(id, 0))


func is_maxed(id: String) -> bool:
	return get_copies(id) >= Data.max_copies(id)


func is_discovered(id: String) -> bool:
	return discovered.has(id) or get_copies(id) > 0


func discover(id: String) -> void:
	if not discovered.has(id):
		discovered[id] = true
		card_changed.emit(id, get_copies(id))


func add_card(id: String) -> void:
	if not Data.cards.has(id) or is_maxed(id):
		return
	var first := get_copies(id) == 0
	copies[id] = get_copies(id) + 1
	discovered[id] = true
	card_changed.emit(id, copies[id])
	if first:
		_apply_unlocks(id)


func _apply_unlocks(card_id: String) -> void:
	for part in str(Data.card(card_id).get("unlocks", "")).split(";", false):
		var bits := part.strip_edges().split(":")
		if bits.size() != 2:
			continue
		if bits[0] == "game":
			unlock_game(bits[1])
		elif bits[0] == "pack":
			unlock_pack(bits[1])
	var rank := str(Data.card(card_id).get("rank", ""))
	for gid in Data.games:
		var by := str(Data.games[gid].get("unlocked_by", ""))
		if by == card_id or (by.begins_with("rank:") and by.substr(5) == rank):
			unlock_game(gid)
	# packs: by a card, or "suit:<suit>" = your first card of that suit
	var suit := str(Data.card(card_id).get("suit", ""))
	for pid in Data.packs:
		var by := str(Data.packs[pid].get("unlocked_by", ""))
		if by == card_id or (by.begins_with("suit:") and by.substr(5) == suit):
			unlock_pack(pid)


## Have you collected any card of this suit?
func has_suit(suit: String) -> bool:
	for id in copies:
		if int(copies[id]) > 0 and str(Data.card(id).get("suit", "")) == suit:
			return true
	return false


func unlock_game(id: String) -> void:
	if Data.games.has(id) and id not in unlocked_games:
		unlocked_games.append(id)
		game_unlocked.emit(id)


func unlock_pack(id: String) -> void:
	if Data.packs.has(id) and id not in unlocked_packs:
		unlocked_packs.append(id)
		pack_unlocked.emit(id)


## A game's stat after card modifiers. With 0 copies the base value from "Game Stats" is used.
# ------------------------------------------------------------------ locked modifiers
## Is this game extra unlocked? (Locked Modifiers tab, unlocked_by column)
##   ""/TBD          -> locked (not decided yet)
##   <card id>       -> own at least one copy
##   <card id>:<n>   -> own at least n copies
## The debug panel can force everything open (flag "unlock_all_modifiers").
func is_unlocked(game: String, id: String) -> bool:
	if flags.get("unlock_all_modifiers", false):
		return true
	var row := Data.locked_modifier(game, id)
	if row.is_empty():
		return true    # not a lockable thing
	var by := str(row.get("unlocked_by", "")).strip_edges()
	if by == "" or by.to_upper() == "TBD":
		return false
	var parts := by.split(":")
	var need := int(parts[1]) if parts.size() > 1 else 1
	return get_copies(parts[0]) >= need


## Game-wide rule: a win pays only the winnings. The ante comes back too only if the game's
## returns_ante (Game Stats) is 1.
func returns_ante(game: String) -> bool:
	return stat(game, "returns_ante") > 0.0


func stat(game: String, stat_name: String) -> float:
	var value := float(Data.game_stats.get(game, {}).get(stat_name, 0.0))
	for row in Data.card_modifiers:
		if not row.get("active", false) or row.game != game or row.stat != stat_name:
			continue
		var level := get_copies(str(row.card_id))
		if level > 0:
			value = float(row.get("L%d" % level, value))
	return value


# ------------------------------------------------------------------ packs
## [[currency, amount], ...] - a pack can cost up to two currencies.
func pack_cost(pack_id: String) -> Array:
	var p: Dictionary = Data.packs[pack_id]
	var out := [[str(p.cost_currency), float(p.cost)]]
	if str(p.get("cost2_currency", "")) != "" and float(p.get("cost2", 0)) > 0:
		out.append([str(p.cost2_currency), float(p.cost2)])
	return out


func can_afford_all(costs: Array) -> bool:
	var need := {}
	for c in costs:
		need[c[0]] = need.get(c[0], 0.0) + float(c[1])
	for id in need:
		if not can_afford(id, need[id]):
			return false
	return true


## Game-wide: what one automated play (roll / deal / spin / flip) costs on top of the game's own cost
## (Config automation_cost of automation_currency: 1 Glass). [[currency, amount]], or [] if free.
func automation_cost() -> Array:
	var n := Data.cfg_f("automation_cost", 1.0)
	return [[str(Data.cfg("automation_currency", "glass")), n]] if n > 0.0 else []


func spend_all(costs: Array) -> bool:
	if not can_afford_all(costs):
		return false
	for c in costs:
		add_currency(c[0], -float(c[1]))
	return true


func can_buy_pack(pack_id: String) -> bool:
	return pack_id in unlocked_packs and can_afford_all(pack_cost(pack_id))


## Pays for a pack, rolls its cards and adds them to the collection. Returns the card ids.
func buy_pack(pack_id: String) -> Array:
	if not can_buy_pack(pack_id):
		return []
	spend_all(pack_cost(pack_id))
	var pulled := roll_pack(pack_id)
	for id in pulled:
		add_card(id)
	return pulled


func roll_pack(pack_id: String) -> Array:
	var result: Array = []
	for slot in str(Data.packs[pack_id].slots).split(";", false):
		var pool: Array = []
		for option in slot.split("|", false):
			pool.append_array(_pool(option.strip_edges(), result))
		if pool.is_empty():   # everything in that pool is maxed: fall back to anything left
			pool = _pool("basic", result) + _pool("minor", result) + _pool("major", result)
		if not pool.is_empty():
			result.append(pool.pick_random())
	return result


func _pool(spec: String, already: Array) -> Array:
	var bits := spec.split(":")
	var ctype := bits[0]
	var suit := bits[1] if bits.size() > 1 else ""
	var out: Array = []
	for id in Data.cards:
		var c: Dictionary = Data.cards[id]
		if c.type != ctype or (suit != "" and c.suit != suit):
			continue
		if get_copies(id) + already.count(id) >= Data.max_copies(id):
			continue
		out.append(id)
	return out


## Buy one copy of a specific card with cardboard (from the Collection).
func card_cardboard_cost(_id: String) -> float:
	return Data.cfg_f("cardboard_card_cost", 5.0)


func buy_card_with_cardboard(id: String) -> bool:
	if is_maxed(id) or not spend("cardboard", card_cardboard_cost(id)):
		return false
	add_card(id)
	return true
