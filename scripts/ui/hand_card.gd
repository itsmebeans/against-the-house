class_name HandCard
extends Control
## The Ace of Hearts held in your left hand: bottom-left of the screen, tilted, mostly below the edge.
## Shown from the moment any aesthetic upgrade (an Ace) is owned, on every screen with the HUD; lower still
## in a game's close-up, so it stays out of the way. Hover: a yellow border and it rises a little.
## Click: opens the Aesthetics menu (pressed).

signal pressed

const CARD := "a_hearts"
const SIZE := Vector2(150, 210)
const X := 60.0           # bottom-left; or just right of the game's info panel when it's showing
const PANEL_GAP := 24.0
const SHOWN := 118.0       # how much of the card is above the bottom edge (at the table)
const SHOWN_LOW := 72.0    # ... in a game's close-up
const HOVER_LIFT := 22.0
const TILT := 0.2          # radians, top leaning right, as a left hand holds it

var _card: CardView
var _border: Panel
var _lowered := false
var _hover := false
var _tween: Tween
## The game's info panel (bottom-left, Hud): the card sits beside it while it's showing.
var avoid: Control
var _x := X


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card = CardView.new(CARD, SIZE)
	_card.setup(CARD, CardView.State.OWNED)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_card.pivot_offset = Vector2(SIZE.x * 0.5, SIZE.y)
	_card.rotation = TILT
	add_child(_card)
	_border = Panel.new()                  # the yellow hover border
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0, 0, 0, 0)
	s.border_color = UiKit.GOLD
	s.set_border_width_all(4)
	s.set_expand_margin_all(4)
	_border.add_theme_stylebox_override("panel", s)
	_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_border.visible = false
	_card.add_child(_border)
	_card.mouse_entered.connect(func(): _set_hover(true))
	_card.mouse_exited.connect(func(): _set_hover(false))
	_card.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			pressed.emit()
			accept_event())
	resized.connect(func(): _place(false))
	GameState.card_changed.connect(func(_id, _c): _update_shown())
	GameState.state_reset.connect(_update_shown)
	_update_shown()
	_place(false)


func _update_shown() -> void:
	visible = AestheticsMenu.any_unlocked()


## In a game's close-up the card sits lower.
func set_lowered(on: bool) -> void:
	if on != _lowered:
		_lowered = on
		_place(true)


func _set_hover(on: bool) -> void:
	_hover = on
	_border.visible = on
	_place(true)


func _process(_delta: float) -> void:
	var x := X
	if is_instance_valid(avoid) and avoid.is_visible_in_tree():
		x = avoid.get_global_rect().end.x - get_global_rect().position.x + PANEL_GAP
	if not is_equal_approx(x, _x):
		_x = x
		_place(true)


func _target_y() -> float:
	return size.y - (SHOWN_LOW if _lowered else SHOWN) - (HOVER_LIFT if _hover else 0.0)


func _place(animate: bool) -> void:
	if _tween:
		_tween.kill()
	var to := Vector2(_x, _target_y())
	if not animate or not is_inside_tree():
		_card.position = to
		return
	_tween = create_tween()
	_tween.tween_property(_card, "position", to, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func is_hovered() -> bool:
	return _hover
