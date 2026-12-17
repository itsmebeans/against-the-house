class_name CoinFlipStation
extends Station
## Coin Flip. Click the table to lean in; click the coin (or Space) to flip.
## A flip costs the coin's value. Heads pays value x payout_ratio plus the coin back (returns_ante is 1 for
## Coin Flip); tails pays nothing. Only on the table once you own The Fool.
## Card modifiers (Card Modifiers tab): 2 of Hearts = flip_time, 2 of Pentacles = coin_value (+ coin skin),
## 2 of Spades = payout_ratio, 2 of Clubs = heads_chance, 2 of Cups = auto_interval (automation, any screen).
## Each flip runs on a timer (_t). The coin is only animated while the station is watched; off screen the
## flip is simulated. Arriving mid-flip restarts that flip from the toss so nothing looks missed.

const GAME := "coin_flip"
const TABLE_Y := 0.95
const REST := Vector3(0, TABLE_Y + 0.004, 0.2)
## Coin skins by copies of 2 of Pentacles: [texture name, display name, size, rim colour]
const SKINS := [
	["penny", "Penny", 1.0, Color(0.62, 0.34, 0.16)],
	["nickel", "Nickel", 1.08, Color(0.48, 0.53, 0.56)],
	["dime", "Dime", 0.92, Color(0.68, 0.74, 0.82)],
	["quarter", "Quarter", 1.18, Color(0.58, 0.64, 0.72)],
	["dollar", "Golden Dollar", 1.26, Color(0.78, 0.58, 0.16)],
]

var coin: Node3D
var flipping := false
var last_result := ""
var flips := 0
var _auto_timer := 0.0
var _skin := -1
# the flip in progress
var _t := 0.0
var _total := 3.0      # flip_time: the whole flip including the landing beat
var _air := 2.4        # time in the air
var _height := 0.2
var _end_rot := 0.0
var _heads := false
var _landed := false


func _ready() -> void:
	game_id = GAME
	coin = Props.spawn(Props.COIN)
	coin.position = REST
	add_child(coin)
	Props.add_click_box(coin, Vector3(0.16, 0.08, 0.16))
	# a worn felt mat under the coin
	var mat := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.42, 0.32)
	mat.mesh = plane
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.09, 0.22, 0.14)
	m.roughness = 1.0
	mat.material_override = m
	mat.position = Vector3(0, TABLE_Y + 0.001, 0.2)
	add_child(mat)
	# the whole mat is clickable too (to lean in)
	Props.add_click_box(mat, Vector3(0.42, 0.05, 0.32), Vector3(0, 0.02, 0))
	_apply_skin()
	GameState.card_changed.connect(func(_id, _c):
		_apply_skin()
		info_changed.emit())


func _process(delta: float) -> void:
	_automation(delta)
	if not flipping:
		return
	_t += delta
	if watched:
		_pose()
	if not _landed and _t >= _air:
		_land()
	if _t >= _total:
		flipping = false
		if watched:
			coin.position = REST
		info_changed.emit()


## 2 of Cups: flips on its own every auto_interval seconds, on any screen (not the title screen).
## A tiny interval (4 copies) means "as soon as the last flip ends".
func _automation(delta: float) -> void:
	var interval := GameState.stat(GAME, "auto_interval")
	if interval <= 0.0 or not automation_on() or not GameState.playing or GameState.ended:
		_auto_timer = 0.0
		return
	_auto_timer += delta
	if _auto_timer >= interval and not flipping:
		_auto_timer = 0.0
		flip(true)


func _on_watched_changed(v: bool) -> void:
	if v and flipping and not _landed:
		_t = 0.0          # the player just arrived: replay this flip from the toss
	if v and flipping:
		_pose()
	else:
		_rest_pose()


# ------------------------------------------------------------------ skin
func skin_index() -> int:
	return clampi(GameState.get_copies("2_pentacles"), 0, SKINS.size() - 1)


func _apply_skin() -> void:
	var i := skin_index()
	if i == _skin:
		return
	_skin = i
	var mi := Props.first_mesh(coin)
	var face := (mi.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	face.albedo_texture = load("res://art/textures/coins/%s.png" % SKINS[i][0])
	face.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	face.metallic = 0.15   # less lamp-orange reflection, so silver reads as silver
	mi.set_surface_override_material(0, face)
	if mi.mesh.get_surface_count() > 1:
		var rim := (mi.mesh.surface_get_material(1) as StandardMaterial3D).duplicate() as StandardMaterial3D
		rim.albedo_color = SKINS[i][3]
		mi.set_surface_override_material(1, rim)
	coin.scale = Vector3.ONE * float(SKINS[i][2])


# ------------------------------------------------------------------ interaction
func on_clicked(_collider: Node) -> void:
	if focused:
		flip()
	else:
		enter_focus()


func on_action() -> void:
	on_clicked(null)


func action_hint() -> String:
	return "Click the table, W or Space to lean in"


func focus_hint() -> String:
	return "Click the coin or press Space to flip  -  S to step back"


func focus_view() -> Dictionary:
	# leaning over the mat, looking down at the coin at an angle so you can watch it rise
	return {"pos": Vector3(0, TABLE_Y + 0.40, REST.z + 0.36), "rot": Vector3(-46, 0, 0), "fov": 50.0}


func make_focus_ui() -> Control:
	var p := ModifierPanel.new(GAME)
	p.toggles["auto_interval"] = [automation_on, set_automation]
	return p


## The player can switch 2 of Cups automation off and on (saved with the game).
func automation_on() -> bool:
	return not GameState.flags.get("coin_auto_off", false)


func set_automation(on: bool) -> void:
	GameState.flags["coin_auto_off"] = not on
	_auto_timer = 0.0
	info_changed.emit()


func coin_value() -> float:
	return GameState.stat(GAME, "coin_value")


## Winnings on heads (value x payout).
func heads_profit() -> float:
	return coin_value() * GameState.stat(GAME, "payout_ratio") * maxf(GameState.stat(GAME, "payout_mult"), 0.0)


## Everything heads pays out: the winnings, plus the coin back (Coin Flip's returns_ante is 1).
func heads_win() -> float:
	return heads_profit() + (coin_value() if GameState.returns_ante(GAME) else 0.0)


# ------------------------------------------------------------------ the flip
func flip(auto := false) -> void:
	if flipping or GameState.ended:
		return
	# an automated flip also pays the game-wide automation cost (1 Glass); short of it, automation waits
	if not GameState.spend_all([["cash", coin_value()]] + (GameState.automation_cost() if auto else [])):
		if not auto and watched:
			float_text("Not enough cash", UiKit.BAD, _text_pos(), 0.5)
		return
	flipping = true
	_heads = randf() < GameState.stat(GAME, "heads_chance")
	_t = 0.0
	_landed = false
	_total = maxf(0.5, GameState.stat(GAME, "flip_time"))
	_air = _total * 0.8                    # the rest is the landing beat before the next flip
	_height = 0.1 + _air * 0.045
	_end_rot = (3 + int(_air * 3.0)) * TAU + (0.0 if _heads else PI)
	info_changed.emit()


## The coin's pose at time _t: a parabola up and down while spinning, then a small bounce.
func _pose() -> void:
	if _t < _air:
		var k := _t / _air
		coin.position = REST + Vector3(0, _height * 4.0 * k * (1.0 - k), 0)
		coin.rotation = Vector3(_end_rot * sin(k * PI / 2.0), 0, 0)   # spin slows as it falls
	else:
		var b := _t - _air
		coin.rotation = Vector3(0.0 if _heads else PI, 0, 0)
		coin.position = REST + Vector3(0, 0.012 * sin(clampf(b / 0.14, 0.0, 1.0) * PI), 0)


## Every flip counts (yours or automation's). After the 10th, he gives you the 2 of Spades
## (main.gd plays it once the flip has finished). Play (DEBUG) has no scenes at all: nothing happens.
func _count_story_flip() -> void:
	if GameState.debug:
		return
	var total := int(GameState.flags.get("coin_flips_total", 0)) + 1
	GameState.flags["coin_flips_total"] = total
	if total >= 10 and not GameState.flags.get("spades_gift_done", false):
		GameState.flags["spades_gift_pending"] = true


func _rest_pose() -> void:
	coin.position = REST
	coin.rotation = Vector3(0.0 if last_result != "Tails" else PI, 0, 0)


func _land() -> void:
	_landed = true
	flips += 1
	_count_story_flip()
	if watched:
		coin.rotation.x = 0.0 if _heads else PI
	if _heads:
		last_result = "Heads"
		var win := heads_win()
		GameState.add_currency("cash", win)
		if watched:
			float_text("HEADS  +$" + _money(win), UiKit.GOLD, _text_pos(), 0.4)
		if randf() < GameState.stat(GAME, "cardboard_chance"):
			GameState.add_currency("cardboard", 1)
			if watched:
				float_text("+1 cardboard", Color(0.8, 0.6, 0.4), _text_pos() + Vector3(0, -0.04, 0), 0.45)
	else:
		last_result = "Tails"
		var refund := coin_value() * GameState.stat(GAME, "pity_refund")
		if refund > 0.0:
			GameState.add_currency("cash", refund)
		if watched:
			float_text("TAILS  -$" + _money(coin_value() - refund), Color(0.7, 0.7, 0.75), _text_pos(), 0.4)
	info_changed.emit()


func _text_pos() -> Vector3:
	return REST + Vector3(0, 0.05, -0.09)


static func _money(v: float) -> String:
	return "%.2f" % v if absf(v) < 10.0 and not is_equal_approx(v, roundf(v)) else Data.format_amount(v)


# ------------------------------------------------------------------ panel
func get_info() -> Array:
	# the third item is the card behind that value: the panel shows its rank and suit once it's owned
	var rows := [
		["Coin", "%s  ($%s)" % [SKINS[skin_index()][1], _money(coin_value())], "2_pentacles"],
		["Heads pays", "%s:1  (+$%s)" % [Data.format_amount(GameState.stat(GAME, "payout_ratio")), _money(heads_win())], "2_spades"],
		["Heads chance", ModifierPanel.format_value(GameState.stat(GAME, "heads_chance"), "percent"), "2_clubs"],
		["Flip time", ModifierPanel.format_value(GameState.stat(GAME, "flip_time"), "seconds"), "2_hearts"],
	]
	if GameState.stat(GAME, "auto_interval") > 0.0:
		rows.append(["Automation", ModifierPanel.format_value(GameState.stat(GAME, "auto_interval"), "auto")
				if automation_on() else "Off (switched off)", "2_cups"])
	if last_result != "":
		rows.append(["Last", last_result])
	return rows
