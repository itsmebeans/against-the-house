class_name SpeechBubble
extends Control
## The man's dialogue: words with no box, outlined, that fly in from wherever he is.
##   - he's on screen: each line flies out of his head, growing as it goes, to where it settles;
##   - he's off screen (e.g. the top-down Bones view, he's above the top edge): it flies in from that edge.
## Where it settles is picked fresh for every line: the spot that covers the least UI and the least of the
## middle of the screen, close to him, at the largest font size that fits there.
## say(lines): one at a time, click / Space / E to continue. say(lines, true): a passing remark (e.g. Bones
## with one die) that fades by itself and doesn't hold up play.
## Text comes from the spreadsheet's Dialogue tab ([placeholder] until written).

signal finished

const TEXT_COLOR := Color(0.97, 0.92, 0.82)
const OUTLINE := 12
const MIN_SIZE := 18
const MAX_SIZE := 40
const FLY_TIME := 0.5

## Returns {"pos": Vector2 (screen), "on_screen": bool, "dir": Vector2 (screen direction to him)} - set by main.gd.
var source_func: Callable
## Returns more screen rects to keep clear of (e.g. a card he's holding up) - set by main.gd.
var extra_busy_func: Callable
var _lines: Array = []
var _label: RichTextLabel
var _more: Label
var _fly: Tween
var _fade: Tween
var _ambient := false
var _talking := false
var _target := Vector2.ZERO
var lines_shown := 0    # for the tests: Play (DEBUG) must never show one


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("default_color", TEXT_COLOR)
	_label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.95))
	_label.add_theme_constant_override("outline_size", OUTLINE)
	add_child(_label)
	_more = UiKit.label("click to continue", 13, Color(0.85, 0.8, 0.7, 0.8))
	_more.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_more.add_theme_constant_override("outline_size", 6)
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_more)


func _unhandled_input(ev: InputEvent) -> void:
	if not _talking or _ambient:
		return
	if ev.is_action_pressed("action") or ev.is_action_pressed("ui_accept") \
			or (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		advance()
		get_viewport().set_input_as_handled()


func say(lines: Array, ambient := false) -> void:
	if GameState.debug:   # Play (DEBUG): no dialogue
		finished.emit.call_deferred()
		return
	if _talking and not _ambient and ambient:
		return   # a passing remark never cuts into a real conversation
	_lines = lines.duplicate()
	_ambient = ambient
	_talking = true
	visible = true
	_next()


func say_trigger(trigger: String, ambient := false) -> void:
	say(Data.lines(trigger), ambient)


## Drops whatever he was saying (e.g. his shop greeting when you open a pack).
func stop() -> void:
	if _talking:
		_lines.clear()
		_end()


## Any line on screen, including a passing remark.
func is_talking() -> bool:
	return _talking


## A line that waits for a click (a passing remark doesn't hold up play).
func is_blocking() -> bool:
	return _talking and not _ambient


func advance() -> void:
	if _fly and _fly.is_running():
		_fly.custom_step(10.0)   # finish the flight now
		return
	_next()


func _end() -> void:
	_talking = false
	_ambient = false
	if _fly:
		_fly.kill()
	if _fade:
		_fade.kill()
	visible = false
	finished.emit()


func _next() -> void:
	if _lines.is_empty():
		_end()
		return
	_ensure_fonts()
	lines_shown += 1
	# <i>italics</i> from the Dialogue tab; suit names bold and in their colour
	var text := UiKit.suit_bbcode(str(_lines.pop_front()).replace("<i>", "[i]").replace("</i>", "[/i]"), true)
	_label.text = "[center]" + text + "[/center]"
	_place(_label.get_parsed_text())
	_animate_in()


func _ensure_fonts() -> void:
	if _label.has_theme_font_override("italics_font"):
		return
	# slanted and bold copies of the font actually in use (only known once in the tree)
	var base := _label.get_theme_font("normal_font")
	var italic := FontVariation.new()
	italic.base_font = base
	italic.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.24, 1), Vector2.ZERO)
	_label.add_theme_font_override("italics_font", italic)
	var bold := FontVariation.new()
	bold.base_font = base
	bold.variation_embolden = 0.9
	_label.add_theme_font_override("bold_font", bold)


func _set_font_size(px: int) -> void:
	for k in ["normal_font_size", "italics_font_size", "bold_font_size", "bold_italics_font_size"]:
		_label.add_theme_font_size_override(k, px)


# ------------------------------------------------------------------ where it goes
func _source() -> Dictionary:
	var vp := get_viewport_rect().size
	if source_func.is_valid():
		return source_func.call()
	return {"pos": Vector2(vp.x * 0.5, 0), "on_screen": false, "dir": Vector2.UP}


## Largest font size whose wrapped text fits in w x h. Returns [size, Vector2 text size].
func _fit(text: String, w: float, h: float) -> Array:
	var font := _label.get_theme_font("normal_font")
	for px in range(MAX_SIZE, MIN_SIZE - 1, -2):
		var s := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, w, px)
		s = Vector2(s.x * 1.08 + OUTLINE, s.y + OUTLINE)   # bold suit names are a little wider
		if s.y <= h and s.x <= w + OUTLINE:
			return [px, s]
	var s := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, w, MIN_SIZE)
	return [MIN_SIZE, Vector2(minf(s.x * 1.08, w) + OUTLINE, s.y + OUTLINE)]


## On-screen UI to keep clear of (panels, buttons, cards...), in screen space.
func _busy_rects() -> Array:
	var out: Array = []
	var vp := get_viewport_rect().size
	var stack: Array = [get_parent()] if get_parent() else []
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == self:
			continue
		if n is Control and not (n as Control).is_visible_in_tree():
			continue
		if n is PanelContainer or n is Button or n is TextureRect or n is Label or n is RichTextLabel:
			var r: Rect2 = (n as Control).get_global_rect()
			if r.get_area() > 64.0 and r.get_area() < vp.x * vp.y * 0.5:
				out.append(r)
				if n is Button:
					continue
		for c in n.get_children():
			stack.append(c)
	return out


static func _overlap(a: Rect2, b: Rect2) -> float:
	var i := a.intersection(b)
	return i.get_area() if i.has_area() else 0.0


## Picks where the line settles and its font size.
func _place(text: String) -> void:
	var vp := get_viewport_rect().size
	var src := _source()
	var head: Vector2 = src.pos
	var top := 84.0                       # below the currency bar / escape meter
	var w_max := minf(620.0, vp.x * 0.44)
	var h_max := vp.y * 0.24
	# candidate areas [centre-x, y, anchored at its top (true) or bottom (false), width, height]
	var cands: Array = [
		[vp.x * 0.5, top, true, w_max, h_max],                        # top middle
		[30 + w_max * 0.4, top, true, w_max * 0.8, h_max * 1.3],      # top left
		[vp.x - 30 - w_max * 0.4, top, true, w_max * 0.8, h_max * 1.3],  # top right
		[vp.x * 0.5, vp.y - 170, false, w_max, h_max * 0.8],          # low middle
	]
	if src.on_screen:
		var room := head.y - top - 24
		if room > 60:
			cands.append([head.x, head.y - 24, false, w_max, minf(room, h_max * 1.2)])   # over his head
		cands.append([head.x + w_max * 0.5 + 70, head.y - 30, true, w_max * 0.8, h_max])  # beside him, right
		cands.append([head.x - w_max * 0.5 - 70, head.y - 30, true, w_max * 0.8, h_max])  # beside him, left
	var busy := _busy_rects()
	if extra_busy_func.is_valid():
		busy.append_array(extra_busy_func.call())
	if src.on_screen:   # don't cover his face
		busy.append(Rect2(head - Vector2(120, 210), Vector2(240, 400)))   # hat to chest
	var middle := Rect2(vp * 0.3, vp * 0.4)
	var best := INF
	var pick: Array = []
	for c in cands:
		var fit := _fit(text, c[3], c[4])
		var sz: Vector2 = fit[1]
		var x: float = clampf(c[0] - sz.x / 2, 12, vp.x - sz.x - 12)
		var y: float = c[1] if c[2] else c[1] - sz.y
		y = clampf(y, top - 10, vp.y - sz.y - 30)
		var r := Rect2(Vector2(x, y), sz)
		var area := maxf(r.get_area(), 1.0)
		var covered := 0.0
		for b in busy:
			covered += _overlap(r, b)
		var score := 10.0 * covered / area + 4.0 * _overlap(r, middle) / area \
				+ 1.5 * r.get_center().distance_to(head) / vp.x - float(fit[0]) / MAX_SIZE
		if score < best:
			best = score
			pick = [fit[0], r]
	_set_font_size(pick[0])
	var rect: Rect2 = pick[1]
	_label.size = Vector2(rect.size.x, 0)
	_label.custom_minimum_size = Vector2(rect.size.x, 0)
	_label.reset_size()
	_target = rect.position
	_label.pivot_offset = rect.size / 2
	_more.visible = false
	_more.reset_size()
	_more.position = Vector2(rect.get_center().x - _more.size.x / 2, rect.end.y + 2)


# ------------------------------------------------------------------ motion
func _animate_in() -> void:
	if _fly:
		_fly.kill()
	if _fade:
		_fade.kill()
	var src := _source()
	var sz := _label.pivot_offset * 2
	_label.modulate.a = 1.0
	if src.on_screen:
		# out of his head, growing as it flies
		_label.position = (src.pos as Vector2) - sz / 2
		_label.scale = Vector2.ONE * 0.12
		_label.modulate.a = 0.0
	else:
		# in from the edge he's past
		var d: Vector2 = (src.dir as Vector2).normalized()
		_label.position = (src.pos as Vector2) + d * (sz.length() * 0.5 + 40) - sz / 2
		_label.scale = Vector2.ONE * 0.85
	_fly = create_tween().set_parallel(true)
	_fly.tween_property(_label, "position", _target, FLY_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fly.tween_property(_label, "scale", Vector2.ONE, FLY_TIME * 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fly.tween_property(_label, "modulate:a", 1.0, FLY_TIME * 0.4)
	_fly.chain().tween_callback(func():
		if _ambient:
			_fade_out_later()
		else:
			_more.visible = true)


## A passing remark: hold, then drift up and fade.
func _fade_out_later() -> void:
	var hold := 1.6 + _label.get_parsed_text().length() * 0.035
	_fade = create_tween()
	_fade.tween_interval(hold)
	_fade.tween_property(_label, "modulate:a", 0.0, 0.5)
	_fade.parallel().tween_property(_label, "position:y", _target.y - 16, 0.5)
	_fade.tween_callback(func(): _lines.clear(); _end())
