class_name UiKit
## Shared look for the 2D interface: dark wood panels, cream text.

const INK := Color(0.95, 0.9, 0.78)
const DIM := Color(0.62, 0.56, 0.48)
const GOLD := Color(1.0, 0.82, 0.32)
const BAD := Color(1.0, 0.42, 0.36)
const PANEL := Color(0.09, 0.06, 0.045, 0.92)
const EDGE := Color(0.35, 0.22, 0.12)


const TOOLTIP_TEX := preload("res://art/ui/tooltip_panel.png")
const TOOLTIP_MARGIN := 21   # frame + brass corner + its shadow, in the (3x) texture - see tools/blender/render_ui.py


## Tooltips sit in a little framed felt panel rendered in Blender (art/ui/tooltip_panel.png), as a 9-slice.
static func tooltip_style() -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = TOOLTIP_TEX
	s.texture_margin_left = TOOLTIP_MARGIN
	s.texture_margin_right = TOOLTIP_MARGIN
	s.texture_margin_top = TOOLTIP_MARGIN
	s.texture_margin_bottom = TOOLTIP_MARGIN
	s.content_margin_left = TOOLTIP_MARGIN
	s.content_margin_right = TOOLTIP_MARGIN
	s.content_margin_top = TOOLTIP_MARGIN - 2
	s.content_margin_bottom = TOOLTIP_MARGIN - 2
	return s


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	t.set_color("font_color", "Label", INK)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", GOLD)
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", DIM * Color(1, 1, 1, 0.6))
	t.set_stylebox("panel", "PanelContainer", panel_style())
	t.set_stylebox("panel", "Panel", panel_style())
	t.set_stylebox("normal", "Button", button_style(Color(0.2, 0.13, 0.08)))
	t.set_stylebox("hover", "Button", button_style(Color(0.3, 0.19, 0.1)))
	t.set_stylebox("pressed", "Button", button_style(Color(0.14, 0.09, 0.05)))
	t.set_stylebox("disabled", "Button", button_style(Color(0.12, 0.09, 0.07)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("panel", "TooltipPanel", tooltip_style())
	t.set_color("font_color", "TooltipLabel", INK)
	# drop-down lists (OptionButton) and toggles
	t.set_stylebox("panel", "PopupMenu", panel_style(Color(0.09, 0.06, 0.045, 0.98)))
	t.set_stylebox("hover", "PopupMenu", button_style(Color(0.3, 0.19, 0.1)))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", GOLD)
	t.set_font_size("font_size", "PopupMenu", 17)
	t.set_color("font_color", "CheckButton", INK)
	t.set_color("font_hover_color", "CheckButton", GOLD)
	t.set_color("font_pressed_color", "CheckButton", GOLD)
	return t


static func panel_style(bg := PANEL, edge := EDGE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(3)
	s.set_corner_radius_all(2)
	s.set_content_margin_all(10)
	return s


static func button_style(bg: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = EDGE
	s.set_border_width_all(2)
	s.set_content_margin_all(8)
	s.content_margin_left = 14
	s.content_margin_right = 14
	return s


## A card's rank and suit, e.g. "2" + the Pentacles icon, so a menu shows which card drives a value.
## Major Arcana use their numeral and their own icon ("XX" + Judgement).
## Currency icons: Cash is a bright green so it stands out; Blood is red; the rest keep their own look.
## Safe zones: strips along each edge of the screen (in the 1280 x 720 base layout) kept for the HUD's own
## controls - the side arrows (and the Dice game-switch arrows) left and right, the currencies bar and the
## up arrow at the top, the down arrow at the bottom. Menus, buttons, panels and game assets stay inside
## safe_rect(). (The Ace of Hearts in your hand lives in the bottom zone; it only rises out of it at the table.)
const SAFE_LEFT := 80.0
const SAFE_RIGHT := 80.0
const SAFE_TOP := 100.0
const SAFE_BOTTOM := 56.0


## The part of a screen of this size (UI units) that's free of the safe zones.
static func safe_rect(screen: Vector2) -> Rect2:
	return Rect2(SAFE_LEFT, SAFE_TOP, screen.x - SAFE_LEFT - SAFE_RIGHT, screen.y - SAFE_TOP - SAFE_BOTTOM)


const CASH_GREEN := Color(0.25, 1.0, 0.35)
const CARDBOARD_BROWN := Color(0.86, 0.68, 0.46)   # light brown, on every Cardboard icon


static func currency_tint(id: String) -> Color:
	match id:
		"cash":
			return CASH_GREEN
		"cardboard":
			return CARDBOARD_BROWN
	# the Minor Arcana currencies take their suit's colour (Glass = Cups, Steel = Swords, Blood = Pentacles,
	# Karma = Wands), a little lighter so they read on the dark HUD
	var suit := str(Data.currencies.get(id, {}).get("linked_suit", ""))
	if suit in ["cups", "swords", "pentacles", "wands"]:
		return Data.suit_color(suit).lightened(0.2)
	return Color.WHITE


## A suit's colour for text on the dark menus. Spades stays light: black would vanish on dark wood.
static func suit_ui_color(suit: String) -> Color:
	if suit == "spades" or not Data.SUIT_COLORS.has(suit) or suit == "major":
		return INK
	return Data.suit_color(suit).lightened(0.2)


const SUIT_WORDS := {"Heart": "hearts", "Spade": "spades", "Diamond": "diamonds", "Club": "clubs",
		"Cup": "cups", "Sword": "swords", "Pentacle": "pentacles", "Wand": "wands"}


## The suit a piece of text names ("Hearts Pack" -> hearts, "7 of Diamonds" -> diamonds), or "".
static func suit_in(text: String) -> String:
	for w in SUIT_WORDS:
		var re := RegEx.create_from_string("\\b%ss?\\b" % w)
		if re.search(text):
			return SUIT_WORDS[w]
	return ""


## For his speech bubble (rich text): every suit name in bold, in that suit's own colour
## (Spades in black - the bubble is light, so it reads).
## Suit names in bold and their suit's colour. on_dark: for outlined text over the scene (his dialogue) -
## colours are brightened, and Spades stays black with a light outline so it still stands out.
static func suit_bbcode(text: String, on_dark := false) -> String:
	for w in SUIT_WORDS:
		var suit: String = SUIT_WORDS[w]
		var col := Data.suit_color(suit).darkened(0.1)
		var re := RegEx.create_from_string("\\b(%ss?)\\b" % w)
		if on_dark and col.get_luminance() < 0.2:
			text = re.sub(text, "[b][outline_color=#e8dcc4][color=#%s]$1[/color][/outline_color][/b]" % col.to_html(false), true)
		elif on_dark:
			text = re.sub(text, "[b][color=#%s]$1[/color][/b]" % Data.suit_color(suit).lightened(0.15).to_html(false), true)
		else:
			text = re.sub(text, "[b][color=#%s]$1[/color][/b]" % col.to_html(false), true)
	return text


static func card_tag(card_id: String, px := 20, color := Color(-1, 0, 0)) -> HBoxContainer:
	var c := Data.card(card_id)
	var suit := str(c.get("suit", "major"))
	var tint := Data.suit_color(suit).lightened(0.3) if color.r < 0.0 else color
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 1)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rank := str(c.get("rank", "")).to_upper()
	if c.get("type") == "major":
		rank = CardView._roman(int(rank)) if int(rank) > 0 else "0"
	var r := label(rank, roundi(px * 0.8), tint)
	r.add_theme_constant_override("outline_size", 3)
	r.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02))
	h.add_child(r)
	var ic := icon(Data.card_icon(card_id), px, tint)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	return h


static func label(text: String, size := 18, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, cb: Callable, size := 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(cb)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


const LOCK_ICON := preload("res://art/icons/ui/lock.png")
const UNKNOWN_ICON := preload("res://art/icons/ui/unknown.png")


## The standard look for a game extra the player hasn't unlocked yet: a disabled button with a padlock.
## Every game shows its locked extras this way, so players can see there's more to earn.
static func locked_button(text: String, size := 18) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = LOCK_ICON
	b.disabled = true
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_constant_override("icon_max_width", int(size * 1.1))
	b.add_theme_color_override("icon_disabled_color", Color(GOLD, 0.8))
	b.tooltip_text = "Locked - not unlocked yet"
	return b


## A padlock to lay over a locked slot (centred, ignores the mouse).
static func lock_overlay(px := 20) -> TextureRect:
	var r := icon(LOCK_ICON, px, Color(GOLD, 0.85))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func icon(tex: Texture2D, px := 24, tint := Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.modulate = tint
	return r


## Pins a control to a point of its parent (ax, ay in 0..1) with a pixel offset.
## grow_h / grow_v say which way it expands from that point (Control.GROW_DIRECTION_*).
static func anchor(c: Control, ax: float, ay: float, off: Vector2,
		grow_h := Control.GROW_DIRECTION_END, grow_v := Control.GROW_DIRECTION_END) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = off.x
	c.offset_right = off.x
	c.offset_top = off.y
	c.offset_bottom = off.y
	c.grow_horizontal = grow_h
	c.grow_vertical = grow_v
