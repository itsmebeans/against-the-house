class_name CoinFlipStation
extends Station
## Coin Flip, base version: pay the ante, flip, heads pays ante x win_return x payout_mult.
## Stats come from GameState.stat("coin_flip", ...), so card modifiers plug in through the spreadsheet.

const GAME := "coin_flip"
const TABLE_Y := 0.95
const REST := Vector3(0, TABLE_Y + 0.004, 0.2)

var coin: Node3D
var flipping := false
var last_result := ""
var flips := 0
var _auto_timer := 0.0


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
	GameState.card_changed.connect(func(_id, _c): info_changed.emit())


func _process(delta: float) -> void:
	var interval := GameState.stat(GAME, "auto_interval")
	if interval > 0.0:
		_auto_timer += delta
		if _auto_timer >= interval and not flipping:
			_auto_timer = 0.0
			flip()


func on_clicked(_collider: Node) -> void:
	flip()


func on_action() -> void:
	flip()


func action_hint() -> String:
	return "Click the coin or press Space to flip"


func ante() -> float:
	return GameState.stat(GAME, "ante")


func payout() -> float:
	return ante() * GameState.stat(GAME, "win_return") * GameState.stat(GAME, "payout_mult")


func flip() -> void:
	if flipping or GameState.ended:
		return
	if not GameState.spend("cash", ante()):
		float_text("Not enough cash", Color(1, 0.4, 0.35))
		return
	flipping = true
	var heads := randf() < GameState.stat(GAME, "heads_chance")
	var t_total := maxf(0.4, GameState.stat(GAME, "flip_time"))
	var air := minf(0.9, t_total * 0.6)
	var height := 0.18 + air * 0.12
	var turns := 3 + int(air * 4)
	var end_rot := (turns * TAU) + (0.0 if heads else PI)
	coin.rotation = Vector3.ZERO
	var spin := create_tween()
	spin.tween_property(coin, "rotation:x", end_rot, air)
	var t := create_tween()
	t.tween_property(coin, "position:y", REST.y + height, air * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(coin, "position:y", REST.y, air * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(_land.bind(heads))
	t.tween_interval(maxf(0.01, t_total - air))
	t.tween_callback(func(): flipping = false)


func _land(heads: bool) -> void:
	flips += 1
	coin.rotation.x = 0.0 if heads else PI
	# a little bounce on landing
	var b := create_tween()
	b.tween_property(coin, "position:y", REST.y + 0.012, 0.06)
	b.tween_property(coin, "position:y", REST.y, 0.08)
	if heads:
		last_result = "Heads"
		var win := payout()
		GameState.add_currency("cash", win)
		float_text("HEADS  +$" + Data.format_amount(win), Color(1.0, 0.85, 0.3))
		if randf() < GameState.stat(GAME, "cardboard_chance"):
			GameState.add_currency("cardboard", 1)
			float_text("+1 cardboard", Color(0.8, 0.6, 0.4), Vector3(0, 1.05, 0.2))
	else:
		last_result = "Tails"
		var refund := ante() * GameState.stat(GAME, "pity_refund")
		if refund > 0.0:
			GameState.add_currency("cash", refund)
			float_text("TAILS  +$" + Data.format_amount(refund), Color(0.7, 0.7, 0.75))
		else:
			float_text("TAILS", Color(0.7, 0.7, 0.75))
	info_changed.emit()


func get_info() -> Array:
	var rows := [
		["Ante", "$" + Data.format_amount(ante())],
		["Heads pays", "$" + Data.format_amount(payout())],
		["Heads chance", "%d%%" % roundi(GameState.stat(GAME, "heads_chance") * 100.0)],
		["Flip time", "%ss" % Data.format_amount(GameState.stat(GAME, "flip_time"))],
	]
	if GameState.stat(GAME, "auto_interval") > 0.0:
		rows.append(["Auto flip", "every %ss" % Data.format_amount(GameState.stat(GAME, "auto_interval"))])
	if last_result != "":
		rows.append(["Last", last_result])
	return rows
