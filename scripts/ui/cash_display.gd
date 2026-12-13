class_name CashDisplay
extends Control
## The big Cash total, top-left. Shows cents; GameState keeps cash to a hidden thousandth so rounding stays honest.
## Gains: "+$x" rises in green, the total flashes green and jiggles.
## Losses: "-$x" sinks in red, the total flashes red (no jiggle).

const GAIN := Color(0.42, 0.95, 0.45)
const LOSS := Color(1.0, 0.36, 0.32)
const FONT_SIZE := 38

var _total: Label
var _box: HBoxContainer
var _shown := 0.0
var _flash: Tween
var _jiggle: Tween


func _ready() -> void:
	UiKit.anchor(self, 0.0, 0.15, Vector2(18, 0), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = HBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	var ic := UiKit.icon(Data.currency_icon("cash"), 40, UiKit.CASH_GREEN)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(ic)
	_total = UiKit.label("", FONT_SIZE, UiKit.INK)
	_total.add_theme_constant_override("outline_size", 8)
	_total.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01))
	_total.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_total)
	_box.resized.connect(func(): custom_minimum_size = _box.size)
	_shown = GameState.get_currency("cash")
	_total.text = format_cash(_shown)
	GameState.currency_changed.connect(_on_currency)
	GameState.state_reset.connect(func():
		_shown = GameState.get_currency("cash")
		_total.text = format_cash(_shown))


## "$12,345.67" - always two decimals, thousands separated.
static func format_cash(v: float) -> String:
	var neg := v < 0.0
	var cents := roundi(absf(v) * 100.0)
	var whole := str(cents / 100)
	var grouped := ""
	while whole.length() > 3:
		grouped = "," + whole.right(3) + grouped
		whole = whole.left(whole.length() - 3)
	return "%s$%s%s.%02d" % ["-" if neg else "", whole, grouped, cents % 100]


func _on_currency(id: String, value: float) -> void:
	if id != "cash":
		return
	var diff := value - _shown
	_shown = value
	_total.text = format_cash(value)
	if absf(diff) < 0.005:   # below a cent: nothing to show
		return
	_pop_amount(diff)
	_flash_total(GAIN if diff > 0 else LOSS)
	if diff > 0:
		_jiggle_total()


## "+$0.04" rising above the total, or "-$0.01" sinking below it.
func _pop_amount(diff: float) -> void:
	var l := UiKit.label(("+" if diff > 0 else "-") + format_cash(absf(diff)), 24, GAIN if diff > 0 else LOSS)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	var start_x := _total.position.x + 4.0
	# gains start just above the total and rise a little (stopping short of the currency bar);
	# losses start just below and sink
	var start_y := -16.0 if diff > 0 else _box.size.y - 6.0
	l.position = Vector2(start_x, start_y)
	var t := l.create_tween().set_parallel(true)
	t.tween_property(l, "position:y", start_y + (-24.0 if diff > 0 else 40.0), 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.45)
	t.chain().tween_callback(l.queue_free)


func _flash_total(c: Color) -> void:
	if _flash:
		_flash.kill()
	_total.add_theme_color_override("font_color", c)
	_flash = create_tween()
	_flash.tween_method(func(k: float): _total.add_theme_color_override("font_color", c.lerp(UiKit.INK, k)), 0.0, 1.0, 0.55) \
			.set_delay(0.12)


func _jiggle_total() -> void:
	if _jiggle:
		_jiggle.kill()
	_total.pivot_offset = _total.size * 0.5
	_total.rotation = 0.0
	_total.scale = Vector2.ONE
	_jiggle = create_tween()
	_jiggle.tween_property(_total, "scale", Vector2(1.12, 1.12), 0.06)
	_jiggle.parallel().tween_property(_total, "rotation", 0.07, 0.06)
	for a in [-0.06, 0.04, -0.02]:
		_jiggle.tween_property(_total, "rotation", a, 0.06)
	_jiggle.tween_property(_total, "rotation", 0.0, 0.06)
	_jiggle.parallel().tween_property(_total, "scale", Vector2.ONE, 0.12)
