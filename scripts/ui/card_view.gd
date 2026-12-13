class_name CardView
extends Control
## A playing / tarot card drawn in 2D. Used by the Collection and pack opening.
## state: HIDDEN (empty slot), DIM (discovered, not owned), OWNED, BACK (face down).

enum State { HIDDEN, DIM, OWNED, BACK }

const FACE := Color(0.93, 0.89, 0.8)
const MAJOR_FACE := Color(0.26, 0.1, 0.5)
const BACK_COLOR := Color(0.47, 0.09, 0.12)

var card_id := ""
var state := State.OWNED
var show_pips := false
var copies := 0

var _icon: TextureRect
var _rank_tl: Label
var _rank_br: Label
var _pips: HBoxContainer
## Builds this card's hover panel (the Collection sets it); null = the plain text tooltip.
var tooltip_builder: Callable


func _init(id := "", card_size := Vector2(56, 78)) -> void:
	card_id = id
	custom_minimum_size = card_size
	size = card_size
	mouse_filter = Control.MOUSE_FILTER_PASS
	_icon = UiKit.icon(null)
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_rank_tl = _rank_label()
	_rank_br = _rank_label()
	add_child(_rank_tl)
	add_child(_rank_br)
	_pips = HBoxContainer.new()
	_pips.add_theme_constant_override("separation", 3)
	_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pips)
	resized.connect(_layout)


func _rank_label() -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_constant_override("outline_size", 0)
	return l


func setup(id: String, new_state: State, n_copies := 0, pips := false) -> void:
	card_id = id
	state = new_state
	copies = n_copies
	show_pips = pips
	_refresh()


func _ready() -> void:
	_refresh()


func _layout() -> void:
	var s := size
	var fs := int(s.y * 0.2)
	for l in [_rank_tl, _rank_br]:
		l.add_theme_font_size_override("font_size", fs)
	_rank_tl.position = Vector2(s.x * 0.08, s.y * 0.02)
	_rank_br.size = Vector2.ZERO
	_rank_br.position = Vector2(s.x * 0.92 - _rank_br.get_minimum_size().x, s.y * 0.98 - fs * 1.35)
	var isz := s.x * 0.62
	_icon.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_icon.position = Vector2((s.x - isz) * 0.5, (s.y - isz) * 0.5 + (0.0 if not show_pips else -s.y * 0.04))
	_icon.size = Vector2(isz, isz)
	var n := _pips.get_child_count()
	var ps := _pip_size()
	_pips.position = Vector2(s.x * 0.5 - (n * ps + maxi(n - 1, 0) * 3) * 0.5, s.y + 3)


## Copy pips grow with the card (6px on small cards).
func _pip_size() -> float:
	return maxf(6.0, roundf(size.x * 0.09))


func _refresh() -> void:
	if _icon == null:
		return
	var c := Data.card(card_id)
	var is_major: bool = c.get("type", "") == "major"
	var rank := str(c.get("rank", ""))
	if is_major:
		rank = _roman(int(rank))
	var col := Data.suit_color(str(c.get("suit", "")))
	var face_visible := state in [State.DIM, State.OWNED]
	_icon.visible = face_visible
	_rank_tl.visible = face_visible
	_rank_br.visible = face_visible and not is_major
	if face_visible:
		_icon.texture = Data.card_icon(card_id)
		_icon.modulate = (Color.WHITE if is_major else col)
		_rank_tl.text = rank
		_rank_br.text = rank
		var ink := Data.suit_color("major") if is_major else col
		_rank_tl.add_theme_color_override("font_color", ink)
		_rank_br.add_theme_color_override("font_color", ink)
	modulate = Color(1, 1, 1, 0.38) if state == State.DIM else Color.WHITE
	for ch in _pips.get_children():
		_pips.remove_child(ch)
		ch.queue_free()
	if show_pips and state != State.BACK:
		var max_c := Data.max_copies(card_id)
		for i in max_c:
			var p := ColorRect.new()
			p.custom_minimum_size = Vector2.ONE * _pip_size()
			p.color = UiKit.GOLD if i < copies else Color(0.05, 0.05, 0.05, 0.85)
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_pips.add_child(p)
	_layout()
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var c := Data.card(card_id)
	match state:
		State.HIDDEN:
			draw_rect(r, Color(0, 0, 0, 0.25))
			draw_rect(r, Color(0.02, 0.1, 0.05, 0.9), false, 2.0)
		State.BACK:
			draw_rect(r, BACK_COLOR)
			draw_rect(r.grow(-3), Color(0.82, 0.68, 0.4), false, 2.0)
			draw_circle(size * 0.5, size.x * 0.18, Color(0.82, 0.68, 0.4), false, 2.0)
			draw_rect(r, Color(0.05, 0.02, 0.02), false, 2.0)
		_:
			var face := MAJOR_FACE if c.get("type", "") == "major" else FACE
			draw_rect(r, face)
			draw_rect(r.grow(-3), Color(0, 0, 0, 0.12), false, 1.0)
			draw_rect(r, Color(0.08, 0.05, 0.04), false, 2.0)


func _make_custom_tooltip(_for_text: String) -> Object:
	return tooltip_builder.call(card_id) if tooltip_builder.is_valid() else null


static func _roman(n: int) -> String:
	if n == 0:
		return "0"
	var vals := [10, 9, 5, 4, 1]
	var syms := ["X", "IX", "V", "IV", "I"]
	var out := ""
	for i in vals.size():
		while n >= vals[i]:
			out += syms[i]
			n -= vals[i]
	return out
