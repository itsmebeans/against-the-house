class_name CoinFlipStation
extends Station
## Coin Flip. Click the table to lean in; click the coin (or Space) to flip.
## A flip costs the coin's value. Heads returns the coin plus value x payout_ratio; tails loses it.
## Card modifiers (Card Modifiers tab): 2 of Hearts = flip_time, 2 of Pentacles = coin_value (+ coin skin),
## 2 of Spades = payout_ratio, 2 of Clubs = heads_chance.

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
	var interval := GameState.stat(GAME, "auto_interval")
	if interval > 0.0:
		_auto_timer += delta
		if _auto_timer >= interval and not flipping:
			_auto_timer = 0.0
			flip()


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
	return "Click the table or press Space to lean in"


func focus_hint() -> String:
	return "Click the coin or press Space to flip  -  Esc to step back"


func focus_view() -> Dictionary:
	# leaning over the mat, looking down at the coin at an angle so you can watch it rise
	return {"pos": Vector3(0, TABLE_Y + 0.40, REST.z + 0.36), "rot": Vector3(-46, 0, 0), "fov": 50.0}


func make_focus_ui() -> Control:
	return ModifierPanel.new(GAME)


func coin_value() -> float:
	return GameState.stat(GAME, "coin_value")


## Profit on heads (the coin itself comes back on top of this).
func heads_profit() -> float:
	return coin_value() * GameState.stat(GAME, "payout_ratio") * maxf(GameState.stat(GAME, "payout_mult"), 0.0)


# ------------------------------------------------------------------ the flip
func flip() -> void:
	if flipping or GameState.ended:
		return
	if not GameState.spend("cash", coin_value()):
		float_text("Not enough cash", UiKit.BAD, _text_pos(), 0.5)
		return
	flipping = true
	info_changed.emit()
	var heads := randf() < GameState.stat(GAME, "heads_chance")
	var t_total := maxf(0.5, GameState.stat(GAME, "flip_time"))
	var air := t_total * 0.8                   # the rest is the landing beat before you can flip again
	var height := 0.1 + air * 0.045
	var turns := 3 + int(air * 3.0)
	var end_rot := (turns * TAU) + (0.0 if heads else PI)
	coin.rotation = Vector3.ZERO
	var spin := create_tween()
	spin.tween_property(coin, "rotation:x", end_rot, air).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var t := create_tween()
	t.tween_property(coin, "position:y", REST.y + height, air * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(coin, "position:y", REST.y, air * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(_land.bind(heads))
	t.tween_interval(maxf(0.01, t_total - air))
	t.tween_callback(func():
		flipping = false
		info_changed.emit())


func _land(heads: bool) -> void:
	flips += 1
	coin.rotation.x = 0.0 if heads else PI
	var b := create_tween()
	b.tween_property(coin, "position:y", REST.y + 0.012, 0.06)
	b.tween_property(coin, "position:y", REST.y, 0.08)
	if heads:
		last_result = "Heads"
		var back := coin_value() + heads_profit()
		GameState.add_currency("cash", back)
		float_text("HEADS  +$" + _money(heads_profit()), UiKit.GOLD, _text_pos(), 0.4)
		if randf() < GameState.stat(GAME, "cardboard_chance"):
			GameState.add_currency("cardboard", 1)
			float_text("+1 cardboard", Color(0.8, 0.6, 0.4), _text_pos() + Vector3(0, -0.04, 0), 0.45)
	else:
		last_result = "Tails"
		var refund := coin_value() * GameState.stat(GAME, "pity_refund")
		if refund > 0.0:
			GameState.add_currency("cash", refund)
		float_text("TAILS  -$" + _money(coin_value() - refund), Color(0.7, 0.7, 0.75), _text_pos(), 0.4)
	info_changed.emit()


func _text_pos() -> Vector3:
	return REST + Vector3(0, 0.05, -0.09)


static func _money(v: float) -> String:
	return "%.2f" % v if absf(v) < 10.0 and not is_equal_approx(v, roundf(v)) else Data.format_amount(v)


# ------------------------------------------------------------------ panel
func get_info() -> Array:
	var rows := [
		["Coin", "%s  ($%s)" % [SKINS[skin_index()][1], _money(coin_value())]],
		["Heads pays", "%s:1  (+$%s)" % [Data.format_amount(GameState.stat(GAME, "payout_ratio")), _money(heads_profit())]],
		["Heads chance", ModifierPanel.format_value(GameState.stat(GAME, "heads_chance"), "percent")],
		["Flip time", ModifierPanel.format_value(GameState.stat(GAME, "flip_time"), "seconds")],
	]
	if GameState.stat(GAME, "auto_interval") > 0.0:
		rows.append(["Auto flip", "every %ss" % Data.format_amount(GameState.stat(GAME, "auto_interval"))])
	if last_result != "":
		rows.append(["Last", last_result])
	return rows
