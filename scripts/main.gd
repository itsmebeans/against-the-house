extends Control
## Ties the 3D world and the interface together: views, input, the intro, win/lose.
##
## Test mode (used for automated screenshots):  godot -- --shots=<folder>

enum Mode { TABLE, SHOP, COLLECTION, CUTSCENE, ENDED, MENU, FOCUS, TITLE }

const FOOL_TEX := preload("res://art/textures/card_fool.png")

@onready var view_container: SubViewportContainer = $ViewContainer
@onready var world: World = $ViewContainer/SubViewport/World
@onready var post: ShaderMaterial = $ViewContainer.material

var mode := Mode.TABLE
var hud: Hud
var hand_card: HandCard                 # the Ace of Hearts in your left hand (aesthetics)
var aesthetics: AestheticsMenu          # the Aesthetics menu, when open
var collection: CollectionScreen
var collection_tray: CollectionTray3D   # the 3D tray the collection is drawn on (held in front of you)
var _tip: PanelContainer                # the Collection's hover panel, on screen
var _tip_id := ""
var _tip_t := 0.0
var _tip_shown := ""                     # the card the hover panel is showing
var _tip_at := Vector2.ZERO              # where it was last placed (the mouse)
var _tip_dirty := false
var _tray_locked := false
var forced_hover_card := ""
var hover_pos_override := Vector2(-1, -1)   # tests: where the "mouse" is for hover checks               # a cutscene has the Collection tray: no hover panels, no input
var shop: PackShop
var bubble: SpeechBubble
var debug_panel: DebugPanel
var banner: Label
var end_panel: PanelContainer
var _ui_root: Control
var _refresh_t := 0.0
var _intro_card: Node3D
var _title: TitleScreen
var _menu: Control      # the Esc menu or the options panel, when open
var _focus_ui: Control  # a station's close-up controls (e.g. 21's Hit / Stay)
var _debug_tag: Label


func _ready() -> void:
	_register_inputs()
	_build_ui()
	view_container.stretch_shrink = Settings.pixel_size
	Settings.changed.connect(func(): view_container.stretch_shrink = Settings.pixel_size)
	world.moved_to_station.connect(func(_i): hud.refresh_station())
	world.station_added.connect(_connect_station)
	for s in world.stations:
		_connect_station(s)
	GameState.game_won.connect(_on_won)
	GameState.game_lost.connect(_on_lost)
	GameState.card_changed.connect(_on_card_changed)
	# the hover panel follows the game live: a copy gained (its value, the next "?" revealed), cardboard spent
	GameState.card_changed.connect(func(_id, _n): _queue_tip_refresh())
	GameState.currency_changed.connect(func(_id, _v): _queue_tip_refresh())
	_debug_tag = UiKit.label("TEST RUN - not saving", 13, UiKit.BAD)
	UiKit.anchor(_debug_tag, 1.0, 1.0, Vector2(-10, -6), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	_debug_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_tag.visible = not GameState.saving_enabled
	_ui_root.add_child(_debug_tag)
	var shots := _cmd_arg("shots")
	if shots != "":
		_run_screenshot_test(shots)
	elif _cmd_arg("wheeltest") != "":
		_run_wheel_test(_cmd_arg("wheeltest"))
	elif _cmd_arg("21test") != "":
		_run_21_test(_cmd_arg("21test"))
	elif _cmd_arg("navtest") != "":
		_run_nav_test(_cmd_arg("navtest"))
	elif _cmd_arg("dicetest") != "":
		_run_dice_test(_cmd_arg("dicetest"))
	elif _cmd_arg("bonestest") != "":
		_run_bones_test(_cmd_arg("bonestest"))
	elif _cmd_arg("woodtest") != "":
		_run_wood_test(_cmd_arg("woodtest"))
	elif _cmd_arg("felttest") != "":
		_run_felt_test(_cmd_arg("felttest"))
	elif _cmd_arg("yachttest") != "":
		_run_yacht_test(_cmd_arg("yachttest"))
	elif _cmd_arg("uitest") != "":
		_run_ui_test(_cmd_arg("uitest"))
	elif "--debug" in OS.get_cmdline_user_args():
		_start_game(true)   # straight into Play (DEBUG)
	else:
		_show_title()


## New Game (debug_mode false): fresh save + the opening. Play (DEBUG): no dialogue or cutscenes.
func _start_game(debug_mode: bool) -> void:
	GameState.start_fresh(debug_mode)
	GameState.playing = true
	_debug_tag.visible = not GameState.saving_enabled
	_debug_tag.text = "DEBUG - not saving" if GameState.debug else "TEST RUN - not saving"
	if not GameState.flags.get("intro_done", false):
		_play_intro()
	else:
		_set_mode(Mode.TABLE, true)


func _process(delta: float) -> void:
	_update_watched()
	_intro_process(delta)
	_maybe_start_story()
	_refresh_t += delta
	if _refresh_t > 0.25:
		_refresh_t = 0.0
		if mode == Mode.TABLE or mode == Mode.FOCUS:
			hud.refresh_station()
	_update_hover()
	_update_collection_tip(delta)


# ------------------------------------------------------------------ setup
func _register_inputs() -> void:
	var binds := {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"look_up": [KEY_W, KEY_UP],
		"look_down": [KEY_S, KEY_DOWN],
		"action": [KEY_SPACE, KEY_E],
		"back": [KEY_ESCAPE],
	}
	for action in binds:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in binds[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = UiKit.make_theme()
	layer.add_child(_ui_root)

	hud = Hud.new()
	hud.world = world
	_ui_root.add_child(hud)
	hud.step_requested.connect(func(d): if mode == Mode.TABLE: world.step(d))
	hud.nav_requested.connect(nav)
	hud.nav_state_func = nav_state
	hud.jump_requested.connect(_jump_to)
	# the Ace of Hearts in your left hand (once any aesthetic is owned): opens the Aesthetics menu
	hand_card = HandCard.new()
	hud.add_child(hand_card)
	hand_card.pressed.connect(open_aesthetics)
	GameState.state_reset.connect(Felt.refresh)   # a loaded game brings its own felt colour
	GameState.state_reset.connect(TableWood.refresh)   # ... and table wood

	collection_tray = CollectionTray3D.new()
	world.rig.add_child(collection_tray)
	collection = collection_tray.screen
	collection.closed.connect(func(): _set_mode(Mode.TABLE))

	shop = PackShop.new()
	shop.visible = false
	_ui_root.add_child(shop)
	shop.closed.connect(func(): _set_mode(Mode.TABLE))
	shop.cannot_afford.connect(func(): _flash_banner("Not enough to pay for that.", UiKit.BAD))

	banner = UiKit.label("", 34, UiKit.GOLD)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_constant_override("outline_size", 8)
	banner.add_theme_color_override("font_outline_color", Color.BLACK)
	UiKit.anchor(banner, 0.5, 0.36, Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	banner.modulate.a = 0.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(banner)

	bubble = SpeechBubble.new()
	bubble.source_func = _speaker_source
	bubble.extra_busy_func = _scene_busy_rects
	_ui_root.add_child(bubble)
	shop.bubble = bubble

	if OS.is_debug_build():
		debug_panel = DebugPanel.new()
		_ui_root.add_child(debug_panel)
		debug_panel.reload_requested.connect(_reload_data)


# ------------------------------------------------------------------ modes
func _toggle(target: Mode) -> void:
	_set_mode(Mode.TABLE if mode == target else target)


func _set_mode(m: Mode, instant := false) -> void:
	if mode == Mode.CUTSCENE and m != Mode.TABLE and m != Mode.ENDED and m != Mode.COLLECTION:
		return
	if m != Mode.FOCUS and m != Mode.MENU:
		var cs := world.current_station()
		if cs and cs.focused:
			cs.focused = false   # leaving the close-up some other way (shop, collection...)
			cs._show_label_layers(false)
		if is_instance_valid(_focus_ui):
			_focus_ui.queue_free()
	mode = m
	hud.close_jump_menu()
	var dur := 0.0 if instant else 0.45
	match m:
		Mode.TABLE:
			world.set_view(World.View.TABLE, dur)
		Mode.SHOP:
			world.set_view(World.View.SHOP, dur)
		Mode.COLLECTION:
			world.set_view(World.View.COLLECTION, dur)
		Mode.CUTSCENE, Mode.TITLE:
			world.set_view(World.View.CUTSCENE, dur)
	hud.visible = m != Mode.CUTSCENE and m != Mode.TITLE
	hud.set_table_ui_visible(m == Mode.TABLE)
	if m == Mode.FOCUS:
		hud.set_focus_ui()
	hand_card.set_raised(m == Mode.TABLE)   # lowered into the bottom safe zone everywhere else
	collection_tray.set_shown(m == Mode.COLLECTION, dur)
	_fade_control(shop, m == Mode.SHOP, dur)
	if m == Mode.TABLE:
		_maybe_say_pending.call_deferred()
		if GameState.flags.get("fool_banner", false):
			GameState.flags.erase("fool_banner")
			_flash_banner("THE FOOL\nCoin Flip unlocked")
	if m == Mode.SHOP:
		shop.refresh()
		if not GameState.flags.get("seen_shop", false):
			GameState.flags["seen_shop"] = true
			bubble.say_trigger("shop_open")


func _fade_control(c: Control, show: bool, dur: float) -> void:
	if show == c.visible:
		return
	if show:
		c.visible = true
		c.modulate.a = 0.0
		c.create_tween().tween_property(c, "modulate:a", 1.0, maxf(dur * 0.8, 0.01)).set_delay(dur * 0.4)
	else:
		c.visible = false


## A station is on screen when it's the one you're standing at and you're looking at the table
## (a menu over the table still counts; the shop, the collection and the title don't).
func _update_watched() -> void:
	var cur := world.current_station()
	var looking := mode in [Mode.TABLE, Mode.FOCUS, Mode.MENU, Mode.ENDED] and not world.moving
	for s in world.stations:
		s.set_watched(looking and s == cur)


# ------------------------------------------------------------------ title, menus
func _show_title() -> void:
	GameState.playing = false
	_set_mode(Mode.TITLE, true)
	_title = TitleScreen.new()
	_ui_root.add_child(_title)
	var leave := func(debug_mode: bool):
		_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := _title.create_tween()
		t.tween_property(_title, "modulate:a", 0.0, 0.4)
		t.tween_callback(_title.queue_free)
		_start_game(debug_mode)
	_title.new_game_pressed.connect(leave.bind(false))
	_title.debug_pressed.connect(leave.bind(true))
	_title.options_pressed.connect(func():
		_title.set_menu_visible(false)
		_open_options(func(): _title.set_menu_visible(true)))
	_title.quit_pressed.connect(_quit)


## The Aesthetics menu, over whatever is on screen (the mode doesn't change; the game runs on behind it).
func open_aesthetics() -> void:
	if is_instance_valid(aesthetics):
		return
	aesthetics = AestheticsMenu.new()
	_ui_root.add_child(aesthetics)
	aesthetics.closed.connect(func():
		aesthetics.queue_free()
		aesthetics = null)


## Opens the options panel; after_close runs when it's dismissed.
func _open_options(after_close: Callable) -> void:
	var holder := CenterContainer.new()   # keeps the panel centred whatever the window does
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(holder)
	var o := OptionsMenu.new()
	holder.add_child(o)
	o.closed.connect(func():
		holder.queue_free()
		after_close.call())


## Esc at the table: Resume / Options / Main menu / Quit. The table keeps running behind it.
func _open_pause_menu() -> void:
	_set_mode(Mode.MENU)
	var p := PanelContainer.new()
	UiKit.anchor(p, 0.5, 0.5, Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	p.custom_minimum_size = Vector2(300, 0)
	_ui_root.add_child(p)
	_menu = p
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var title := UiKit.label("PAUSED", 26, UiKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var close := func():
		p.queue_free()
		_set_mode(Mode.TABLE)
	v.add_child(UiKit.button("Resume  [Esc]", close, 20))
	v.add_child(UiKit.button("Options", func():
		p.visible = false
		_open_options(func(): p.visible = true), 20))
	v.add_child(UiKit.button("Main menu", func():
		GameState.save_game()
		GameState.playing = false
		GameState.new_game()   # empty table behind the title (the save file is left as it was)
		get_tree().reload_current_scene(), 20))
	v.add_child(UiKit.button("Quit", _quit, 20))
	p.set_meta("close", close)


func _quit() -> void:
	GameState.save_game()
	get_tree().quit()


func _input(ev: InputEvent) -> void:
	# Esc closes the pause menu (only while the options panel isn't over it).
	if is_instance_valid(_menu) and _menu.visible and ev.is_action_pressed("back"):
		(_menu.get_meta("close") as Callable).call()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ input
func _unhandled_input(ev: InputEvent) -> void:
	# the Collection tray: the mouse goes through to the cards drawn on it
	if _tray_locked:
		return   # a cutscene is using the Collection tray
	if mode == Mode.COLLECTION and ev is InputEventMouse:
		if collection_tray.forward(ev, world.camera, _to_viewport(ev.position)):
			get_viewport().set_input_as_handled()
			return
	if mode == Mode.CUTSCENE:
		return   # the opening can't be skipped: only his lines and Embark take input
	if mode == Mode.ENDED or mode == Mode.MENU or mode == Mode.TITLE or bubble.is_blocking():
		return
	if mode == Mode.FOCUS:
		_focus_input(ev)
		return
	if shop.visible and shop.is_opening():
		return
	if ev.is_action_pressed("move_left"):
		nav("left")
	elif ev.is_action_pressed("move_right"):
		nav("right")
	elif ev.is_action_pressed("look_up"):
		nav("up")
	elif ev.is_action_pressed("look_down"):
		nav("down")
	elif ev.is_action_pressed("back") and mode != Mode.TABLE:
		_set_mode(Mode.TABLE)
	elif ev.is_action_pressed("back") and mode == Mode.TABLE and not world.moving:
		_open_pause_menu()
	elif ev.is_action_pressed("action") and mode == Mode.TABLE and not world.moving:
		var s := world.current_station()
		if s:
			s.on_action()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_click_world(ev.position)


## The one place directions are handled: W A S D, the arrow keys and the on-screen arrow buttons all
## come here, so the game plays the same on keyboard, mouse or both.
##   At the table:   left / right = next game, up = lean in to this game, down = look down at the Collection.
##   In a game:      down = step back (up does nothing; left / right are the game's, e.g. Dice's variants).
##   Collection:     up = back to the table.     Pack Shop (click the man to open it): down = back.
func nav(dir: String) -> void:
	if _tray_locked or bubble.is_blocking():
		return
	match mode:
		Mode.TABLE:
			if world.moving and dir != "left" and dir != "right":
				return
			match dir:
				"left":
					world.step(-1)
				"right":
					world.step(1)
				"up":
					var s := world.current_station()
					if can_lean_in(s):
						s.enter_focus()
				"down":
					_set_mode(Mode.COLLECTION)
		Mode.FOCUS:
			var s := world.current_station()
			if dir == "down" and s and s.can_leave_focus():
				s.leave_focus()
		Mode.COLLECTION:
			if dir == "up":
				_set_mode(Mode.TABLE)
		Mode.SHOP:
			if dir == "down" and not shop.is_opening():
				_set_mode(Mode.TABLE)


func can_lean_in(s: Station) -> bool:
	return s != null and not s.focus_view().is_empty()


## Which of the up / down arrow buttons apply right now (the HUD asks every frame).
func nav_state() -> Dictionary:
	var up := false
	var down := false
	if not _tray_locked:
		match mode:
			Mode.TABLE:
				up = can_lean_in(world.current_station()) and not world.moving
				down = not world.moving
			Mode.FOCUS:
				var s := world.current_station()
				down = s != null and s.can_leave_focus()
			Mode.COLLECTION:
				up = true
			Mode.SHOP:
				down = true
	return {"up": up, "down": down}


## Input while a station has the camera (e.g. looking down into the dice tray).
func _focus_input(ev: InputEvent) -> void:
	var s := world.current_station()
	if s == null:
		_set_mode(Mode.TABLE)
		return
	if s.focus_input(ev):
		return
	if ev.is_action_pressed("look_down") or ev.is_action_pressed("look_up"):
		nav("down" if ev.is_action_pressed("look_down") else "up")
	elif ev.is_action_pressed("back"):
		if s.can_leave_focus():
			s.leave_focus()
	elif ev.is_action_pressed("action"):
		s.on_action()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var hit := world.pick(_to_viewport(ev.position))
		if not hit.is_empty() and hit.owner == s:
			s.on_clicked(hit.collider)


func _connect_station(s: Station) -> void:
	s.ui_opened.connect(_on_station_ui.bind(s))
	s.focus_changed.connect(_on_station_focus.bind(s))
	s.refocus.connect(func(): if s.focused: world.focus(s, 0.45))
	s.speak.connect(func(trigger: String): bubble.say_trigger(trigger, true))   # a passing remark


func _on_station_ui(control: Control, s: Station) -> void:
	_ui_root.add_child(control)
	_set_mode(Mode.MENU)
	control.tree_exited.connect(func():
		if is_inside_tree() and mode == Mode.MENU:
			_set_mode(Mode.FOCUS if s.focused else Mode.TABLE))


func _on_station_focus(active: bool, s: Station) -> void:
	if active:
		_set_mode(Mode.FOCUS)
		world.focus(s)
		if is_instance_valid(_focus_ui):
			_focus_ui.queue_free()
		_focus_ui = s.make_focus_ui()
		if _focus_ui:
			_ui_root.add_child(_focus_ui)
	elif mode == Mode.FOCUS:
		_set_mode(Mode.TABLE)


func _click_world(screen_pos: Vector2) -> void:
	if mode != Mode.TABLE:
		return
	var hit := world.pick(_to_viewport(screen_pos))
	if hit.is_empty():
		return
	var owner_node: Node = hit.owner
	if owner_node is Man:
		if not world.moving:
			_set_mode(Mode.SHOP)   # the only way into the Pack Shop
	elif owner_node is Station and mode == Mode.TABLE and owner_node == world.current_station():
		(owner_node as Station).on_clicked(hit.collider)


func _update_hover() -> void:
	var shape := Input.CURSOR_ARROW
	var on_man := false
	if mode in [Mode.TABLE, Mode.FOCUS] and get_viewport().gui_get_hovered_control() == null and not bubble.is_blocking():
		var mp := hover_pos_override if hover_pos_override.x >= 0 else get_viewport().get_mouse_position()
		var hit := world.pick(_to_viewport(mp))
		if not hit.is_empty():
			# he can be clicked (the Pack Shop) only while you're standing at the table
			on_man = hit.owner is Man and mode == Mode.TABLE and not world.moving
			if on_man or hit.owner == world.current_station():
				shape = Input.CURSOR_POINTING_HAND
	world.man.set_highlight(on_man)
	Input.set_default_cursor_shape(shape)


## The Collection's hover panel: shown on screen next to the mouse after a moment over a card.
func _update_collection_tip(delta: float) -> void:
	if _tray_locked:
		return   # no hover panels while a cutscene has the tray (it may show one itself)
	var id := ""
	if mode == Mode.COLLECTION:
		id = collection_tray.hovered_card(world.camera, _to_viewport(get_viewport().get_mouse_position()))
	if id != _tip_id:
		_tip_id = id
		_tip_t = 0.0
		if is_instance_valid(_tip):
			_tip.queue_free()
	if id == "":
		return
	_tip_t += delta
	if _tip_t >= 0.35 and not is_instance_valid(_tip):
		show_collection_tip(id)
	if is_instance_valid(_tip):
		_place_tip(get_viewport().get_mouse_position())


func _queue_tip_refresh() -> void:
	if not _tip_dirty:
		_tip_dirty = true
		_refresh_tip.call_deferred()


## Rebuild the hover panel in place if one is up, so what it says is always current.
func _refresh_tip() -> void:
	_tip_dirty = false
	if not is_instance_valid(_tip) or _tip.is_queued_for_deletion() or _tip_shown == "":
		return
	var at := _tip_at
	show_collection_tip(_tip_shown)
	_place_tip(at)


func show_collection_tip(id: String) -> void:
	if is_instance_valid(_tip):
		_tip.queue_free()
	_tip_shown = id
	_tip = PanelContainer.new()
	_tip.add_theme_stylebox_override("panel", UiKit.tooltip_style())
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(collection._tooltip_panel(id))
	_ui_root.add_child(_tip)
	_tip.reset_size()


func _place_tip(at: Vector2) -> void:
	_tip_at = at
	var vp := get_viewport().get_visible_rect().size
	_tip.reset_size()
	var p := at + Vector2(18, -_tip.size.y - 12)    # above-right of the mouse
	if p.y < 8:
		p.y = at.y + 24
	p.x = clampf(p.x, 8, vp.x - _tip.size.x - 8)
	_tip.position = p


func _to_viewport(screen_pos: Vector2) -> Vector2:
	return (screen_pos - view_container.global_position) / float(view_container.stretch_shrink)


## 3D things in a scene his words should keep clear of: the card in play (placed, held up).
func _scene_busy_rects() -> Array:
	var out := []
	# the Collection tray is 3D now, so his words need telling to keep off it
	if collection_tray.shown:
		var r := Rect2()
		var corners := [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]
		for i in 4:
			var c: Vector2 = corners[i] * CollectionTray3D.INNER
			var p := _to_screen(collection_tray.global_transform * Vector3(c.x, 0, c.y))
			r = Rect2(p, Vector2.ZERO) if i == 0 else r.expand(p)
		out.append(r.grow(12))
	if not is_instance_valid(_intro_card) or not _intro_card.is_visible_in_tree():
		return out
	var mi := Props.first_mesh(_intro_card)
	if mi == null:
		return []
	var box := mi.get_aabb()
	var r := Rect2()
	for i in 8:
		var p := _to_screen(mi.global_transform * box.get_endpoint(i))
		r = Rect2(p, Vector2.ZERO) if i == 0 else r.expand(p)
	out.append(r.grow(16))
	return out


## Where his words come from: his head if it's on screen, else the screen edge in his direction.
func _speaker_source() -> Dictionary:
	var vp := get_viewport().get_visible_rect().size
	var cam := world.camera
	var head := world.man.head_position()
	var local := cam.global_transform.affine_inverse() * head
	if not cam.is_position_behind(head):
		var p := _to_screen(head)
		if Rect2(Vector2.ZERO, vp).grow(-8).has_point(p):
			return {"pos": p, "on_screen": true, "dir": Vector2.ZERO}
	var d := Vector2(local.x, -local.y)
	d = d.normalized() if d.length() > 0.001 else Vector2.UP
	var c := vp / 2
	var t := minf(absf(c.x / d.x) if absf(d.x) > 0.0001 else INF, absf(c.y / d.y) if absf(d.y) > 0.0001 else INF)
	return {"pos": c + d * t, "on_screen": false, "dir": d}


func _to_screen(world_pos: Vector3) -> Vector2:
	return world.camera.unproject_position(world_pos) * float(view_container.stretch_shrink) + view_container.global_position


func _jump_to(index: int) -> void:
	if mode != Mode.TABLE or world.moving:
		return
	if absi(index - world.current) <= 1:
		world.go_to(index)
		return
	# Far jump: smear the view so the games in between blur past.
	var t := create_tween()
	t.tween_property(post, "shader_parameter/blur_amount", 1.0, 0.15)
	t.tween_interval(Data.cfg_f("move_time", 0.55) * 0.6)
	t.tween_property(post, "shader_parameter/blur_amount", 0.0, 0.25)
	world.go_to(index, true)


# ------------------------------------------------------------------ events
func _on_card_changed(id: String, copies: int) -> void:
	if copies == 1 and Data.card(id).get("type") == "major" and id != "major_00" \
			and not GameState.flags.get("seen_first_major", false):
		GameState.flags["pending_first_major"] = true
	_maybe_say_pending()


## Lines that wait until the player is back at the table, looking at the man.
func _maybe_say_pending() -> void:
	if mode != Mode.TABLE or bubble.is_talking():
		return
	if GameState.flags.get("pending_first_major", false):
		GameState.flags.erase("pending_first_major")
		GameState.flags["seen_first_major"] = true
		bubble.say_trigger("first_major")


func _flash_banner(text: String, color := UiKit.GOLD) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", color)
	var t := create_tween()
	t.tween_property(banner, "modulate:a", 1.0, 0.25)
	t.tween_interval(1.6)
	t.tween_property(banner, "modulate:a", 0.0, 0.6)


func _reload_data() -> void:
	Data.load_data()
	world.rebuild_stations(true)
	collection.refresh_all()
	shop.refresh()
	_flash_banner("Spreadsheet data reloaded", UiKit.INK)


# ------------------------------------------------------------------ intro
## The opening (New Game only). The player can only advance his lines and press Embark.
##   2s of dark room -> he walks out of the darkness to his seat -> "intro" lines -> he places The Fool
##   -> "intro_card" lines -> you pick it up and look at it -> [Embark] -> the card goes away, the Collection
##   opens, scrolls to the bottom, and a second later The Fool is added. Then the game is yours.
signal _embarked


func _play_intro() -> void:
	if GameState.debug:   # Play (DEBUG): no cutscenes
		return
	_set_mode(Mode.CUTSCENE, true)
	world.man.position.z = Man.Z - 5.0          # out in the dark beyond the lamp
	post.set_shader_parameter("fade", 1.0)
	var t := create_tween()
	t.tween_property(post, "shader_parameter/fade", 0.0, 1.2)
	await get_tree().create_timer(2.0).timeout
	await world.man.walk_in(3.2)
	bubble.say_trigger("intro")
	await bubble.finished

	# He places The Fool on the table, face down, and turns it over.
	await _card_placed(FOOL_TEX)
	bubble.say_trigger("intro_card")
	await bubble.finished
	await _card_picked_up(0.9, 1.0)

	var embark := UiKit.button("Embark", func(): _embarked.emit(), 26)
	embark.custom_minimum_size = Vector2(220, 0)
	UiKit.anchor(embark, 0.5, 0.88, Vector2(-110, 0))
	embark.modulate.a = 0.0
	_ui_root.add_child(embark)
	embark.create_tween().tween_property(embark, "modulate:a", 1.0, 0.5).set_delay(0.4)
	_intro_embark = embark
	await _embarked
	embark.queue_free()

	# Put it away, open the Collection, scroll to the bottom, then a second later The Fool goes in.
	await _card_put_away()
	await _added_in_collection("major_00", true)
	GameState.flags["fool_banner"] = true      # "Coin Flip unlocked" shows when you look back at the table
	GameState.flags["intro_done"] = true
	GameState.save_game()
	mode = Mode.COLLECTION                      # control is yours


# ------------------------------------------------------------------ 2 of Spades (after 10 coin flips)
## Starts once the 10th flip has finished and you're at the table (see _process / CoinFlipStation._land).
## "If you're really going to do this..." at the coin -> you back out and face him -> "Here. More bang for
## your buck." -> he places the 2 of Spades -> you pick it up -> "The suit of strength..." -> you put it away
## -> the Collection opens and, a second later, the 2 of Spades goes in. Then control is yours again.
func _maybe_start_story() -> void:
	if GameState.debug or not GameState.flags.get("spades_gift_pending", false) or not GameState.playing:
		return
	if not (mode == Mode.TABLE or mode == Mode.FOCUS) or world.moving or bubble.is_talking():
		return
	var cs := world.current_station()
	if cs is CoinFlipStation and cs.flipping:
		return
	_spades_cutscene()


func _spades_cutscene() -> void:
	GameState.flags.erase("spades_gift_pending")
	GameState.flags["spades_gift_done"] = true
	GameState.playing = false                   # automation waits too
	var cs := world.current_station()
	mode = Mode.CUTSCENE                        # no control, but stay where you are for his first line
	hud.visible = false
	if is_instance_valid(_focus_ui):
		_focus_ui.visible = false
	bubble.say_trigger("spades_offer")
	await bubble.finished
	# back out of the coin game and face him
	if cs and cs.focused:
		cs.focused = false
		cs.focus_changed.emit(false)
	if is_instance_valid(_focus_ui):
		_focus_ui.queue_free()
	world.set_view(World.View.CUTSCENE, 0.7)
	hud.visible = false
	await get_tree().create_timer(0.8).timeout
	bubble.say_trigger("spades_give")
	await bubble.finished
	var spades: Texture2D = load("res://art/textures/cards/2_spades.png")
	await _card_placed(spades)
	await _card_picked_up(0.35, 0.6)
	await get_tree().create_timer(0.4).timeout
	bubble.say_trigger("spades_explain")
	await bubble.finished
	await _card_put_away()
	await _added_in_collection("2_spades", false)
	GameState.playing = true
	GameState.save_game()
	mode = Mode.COLLECTION                      # control is yours


# ------------------------------------------------------------------ cutscene card moments
## He places a card on the table in front of you, face down, and turns it over.
func _card_placed(tex: Texture2D) -> void:
	_intro_card = Props.spawn(Props.CARD)
	Props.set_card_face(_intro_card, tex)
	_intro_card.scale = Vector3.ONE * 1.8
	var x := world.rig.position.x
	_intro_card.position = Vector3(x + 0.12, 1.25, -0.75)
	_intro_card.rotation = Vector3(PI, 0.5, 0)
	world.add_child(_intro_card)
	var s := create_tween()
	s.tween_property(_intro_card, "position", Vector3(x, 0.952, 0.12), 1.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	s.parallel().tween_property(_intro_card, "rotation:y", 0.0, 1.0)
	s.tween_interval(0.35)
	s.tween_property(_intro_card, "position:y", 1.02, 0.2)
	s.parallel().tween_property(_intro_card, "rotation:x", 0.0, 0.4).set_trans(Tween.TRANS_BACK)
	s.tween_property(_intro_card, "position:y", 0.952, 0.15)
	await s.finished


const HELD := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(0, -0.005, -0.2))


## You pick the card up and hold it in front of you (lit by a small light, gently swaying).
## light: the small warm light from your side (the dark Fool needs it; a white pip card doesn't).
## face: how bright its face is drawn while held (below 1 keeps a white card from glaring in the bloom).
func _card_picked_up(light := 0.9, face := 1.0) -> void:
	var cam := world.camera
	var from := _intro_card.global_transform
	var pick := create_tween()
	pick.tween_method(func(k: float):
		var to := cam.global_transform * HELD
		_intro_card.global_transform = from.interpolate_with(to, k), 0.0, 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await pick.finished
	world.remove_child(_intro_card)
	cam.add_child(_intro_card)                  # now it moves with your view
	_intro_card.transform = HELD
	_intro_card.scale = Vector3.ONE
	var mi := Props.first_mesh(_intro_card)
	var mat := mi.get_surface_override_material(0) as StandardMaterial3D
	if mat and face < 1.0:
		mat.albedo_color = Color(face, face, face)
	# the lamp is behind the card now: a soft warm light from your side so you can see it
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.82, 0.6)
	glow.light_energy = light
	glow.omni_range = 0.6
	glow.position = Vector3(0.05, 0.12, 0.05)
	cam.add_child(glow)
	_intro_glow = glow
	_intro_sway = true


## You put the card away (down out of view).
func _card_put_away() -> void:
	_intro_sway = false
	var away := create_tween()
	away.tween_property(_intro_card, "position", HELD.origin + Vector3(0.02, -0.3, 0.05), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await away.finished
	_intro_card.queue_free()
	_intro_glow.queue_free()


## Opens the Collection on the card's row (or the very bottom), waits a second, then adds the card.
## The card goes into the Collection. Then, a second later, the cursor is put on it and its hover panel
## shows; a second after that you have control (the panel stays until you move the mouse off the card).
func _added_in_collection(id: String, to_bottom: bool) -> void:
	_tray_locked = true
	_set_mode(Mode.COLLECTION)
	hud.visible = true
	await get_tree().create_timer(0.5).timeout
	if to_bottom:
		collection.scroll_to_row(collection.max_row())
	else:
		collection.scroll_to_card(id)
	await get_tree().create_timer(1.0).timeout
	GameState.add_card(id)
	collection.celebrate(id)
	await get_tree().create_timer(1.0).timeout
	_force_card_hover(id)
	await get_tree().create_timer(1.0).timeout
	_tray_locked = false


## Puts the mouse on a card in the tray and shows its hover panel there.
func _force_card_hover(id: String) -> void:
	var vp_pos := collection_tray.card_screen_pos(world.camera, id)
	var screen_pos := vp_pos * float(view_container.stretch_shrink) + view_container.global_position
	get_viewport().warp_mouse(screen_pos)
	_tip_id = id
	_tip_t = 1.0
	show_collection_tip(id)
	_place_tip(screen_pos)
	forced_hover_card = id   # for the tests


var _intro_sway := false
var _intro_glow: OmniLight3D
var _intro_embark: Button


func _intro_process(delta: float) -> void:
	if _intro_sway and is_instance_valid(_intro_card):
		var t := Time.get_ticks_msec() / 1000.0
		_intro_card.rotation = Vector3(PI / 2.0 + sin(t * 0.9) * 0.05, sin(t * 0.6) * 0.08, sin(t * 0.7) * 0.02)
		_intro_card.position.y = -0.005 + sin(t * 1.3) * 0.003


# ------------------------------------------------------------------ win / lose
func _on_won() -> void:
	_show_end(true)


func _on_lost() -> void:
	_show_end(false)


func _show_end(won: bool) -> void:
	_set_mode(Mode.ENDED)
	world.set_view(World.View.SHOP, 1.0)
	hud.visible = false
	if is_instance_valid(end_panel):
		end_panel.queue_free()
	end_panel = PanelContainer.new()
	UiKit.anchor(end_panel, 0.5, 0.7, Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	_ui_root.add_child(end_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	end_panel.add_child(v)
	var title := UiKit.label("YOU ESCAPED" if won else "YOU BLED OUT", 36, UiKit.GOLD if won else UiKit.BAD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	v.add_child(UiKit.button("Main menu", func():
		GameState.playing = false
		GameState.new_game()
		get_tree().reload_current_scene()))
	bubble.say_trigger("win" if won else "lose")


# ------------------------------------------------------------------ screenshot test
func _cmd_arg(key: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.split("=", true, 1)[1]
	return ""


## Plays through the main views on a throwaway state and saves a PNG of each, then quits.
var _shots_dir := ""


func _run_screenshot_test(dir: String) -> void:
	_shots_dir = dir
	GameState._nosave_arg = true
	DirAccess.make_dir_recursive_absolute(dir)
	if _cmd_arg("intro") != "":
		await _intro_test(dir)          # New Game: the opening, start to finish
		GameState.debug = true          # then carry on with debug money for the rest of the checks
		GameState.new_game()
		GameState.flags["intro_done"] = true
		GameState.flags["seen_shop"] = true
		GameState.add_card("major_00")
	else:
		GameState.start_fresh(true)
	GameState.playing = true
	_set_mode(Mode.TABLE, true)
	GameState.add_currency("cash", 500)
	for id in ["2_hearts", "2_spades", "7_clubs", "q_cups", "a_wands", "major_09"]:
		GameState.add_card(id)
	GameState.add_card("2_hearts")
	GameState.discover("k_spades")
	_set_mode(Mode.TABLE, true)
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "1_table")
	GameState.add_currency("cash", 12.345)
	await get_tree().create_timer(0.22).timeout
	await _shot(dir, "1b_cash_gain")
	await get_tree().create_timer(1.2).timeout
	GameState.add_currency("cash", -3.2)
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "1c_cash_loss")
	print("CASH stored %s shown %s" % [GameState.currencies.cash, CashDisplay.format_cash(GameState.currencies.cash)])
	var coin_hit := world.pick(_to_viewport(_to_screen((world.current_station() as CoinFlipStation).coin.global_position)))
	var man_hit := world.pick(_to_viewport(_to_screen(world.man.global_position + Vector3(0, 1.3, 0))))
	print("PICK coin -> ", coin_hit.get("owner"), "   man -> ", man_hit.get("owner"))
	await _spades_test(dir)
	bubble.lines_shown = 0                # from here on it's Play (DEBUG): no lines should show
	await _coin_test(dir)
	_set_mode(Mode.COLLECTION)
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "4_collection")
	await _tooltip_test(dir)
	# buy-pop on the top row, then scroll to the bottom (Major Arcana pips must show)
	collection._on_card_input(_fake_click(), "3_hearts")
	await get_tree().create_timer(0.05).timeout
	await _shot(dir, "4b_collection_pop")
	collection._set_row(1)
	await get_tree().create_timer(0.3).timeout
	print("COLLECTION row ", collection._row_index, " strip y ", collection._strip.position.y)
	collection._set_row(99)
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "4c_collection_bottom")
	print("COLLECTION row ", collection._row_index, " of max ", collection.max_row())
	collection._set_row(0, true)
	_set_mode(Mode.SHOP)
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "5_shop")
	var scenes_before: int = shop.scenes_played
	shop._buy("basic")
	await get_tree().create_timer(0.3).timeout
	shop._reveal_all()
	await get_tree().create_timer(1.2).timeout
	await _shot(dir, "6_pack_open")
	print("DEBUG PACK: scenes played %d (expect 0), lines shown %d" % [shop.scenes_played - scenes_before, bubble.lines_shown])
	shop._done_btn.pressed.emit()
	_set_mode(Mode.TABLE)
	for g in ["dice", "slots", "the_wheel"]:
		GameState.unlock_game(g)
	await get_tree().create_timer(0.6).timeout
	world.step(1)
	await get_tree().create_timer(0.25).timeout
	await _shot(dir, "7_moving")
	await get_tree().create_timer(0.8).timeout
	_jump_to(3)
	await get_tree().create_timer(0.25).timeout
	await _shot(dir, "8_jump_blur")
	await get_tree().create_timer(1.2).timeout
	await _shot(dir, "9_far_station")
	await _dice_test(dir)
	await _twenty_one_test(dir)
	get_tree().quit()


func _twenty_one_test(dir: String) -> void:
	GameState.add_card("major_21")
	await get_tree().create_timer(0.3).timeout
	var idx := -1
	for i in world.stations.size():
		if world.stations[i] is TwentyOneStation:
			idx = i
	_jump_to(idx)
	await get_tree().create_timer(1.8).timeout
	await _shot(dir, "17_21_station")
	var st: TwentyOneStation = world.current_station()
	st.on_clicked(null)
	await get_tree().create_timer(0.9).timeout
	await _shot(dir, "18_21_focus")
	st.deal()
	while st._busy:
		await get_tree().process_frame
	await _shot(dir, "19_21_dealt")
	await _play_21_hand(st)
	await get_tree().create_timer(0.4).timeout
	await _shot(dir, "20_21_result")
	st.leave_focus()
	await get_tree().create_timer(0.6).timeout


## 21's buttons, Double Down and Split: rigged hands with screenshots, then bulk rounds with every payout checked.
func _run_21_test(dir: String) -> void:
	GameState._nosave_arg = true
	DirAccess.make_dir_recursive_absolute(dir)
	_start_game(true)
	GameState.saving_enabled = false
	GameState.add_card("major_21")
	await get_tree().create_timer(1.5).timeout
	var idx := world.stations.find(world.stations.filter(func(s): return s is TwentyOneStation)[0])
	_jump_to(idx)
	await get_tree().create_timer(1.8).timeout
	await _shot(dir, "t0_table")
	var st: TwentyOneStation = world.current_station()
	st.on_clicked(null)
	await get_tree().create_timer(0.9).timeout
	await _shot(dir, "t1_focus_locked")
	print("21 panel in the close-up: %s ; buttons: %s" % [hud._station_panel.visible,
			[st._ui_parts.stay.text, st._ui_parts.hit.text, st._ui_parts.double.text, st._ui_parts.split.text]])
	# Ante Chips: none unlocked -> $5, no arrows; then all four Queens of Diamonds, cycling through
	var arrows := func() -> String: return "%s%s" % ["<" if st._arrows[-1].node.visible else "-", ">" if st._arrows[1].node.visible else "-"]
	print("21 CHIPS at 0 copies: %s, arrows %s" % [st.chips_available(), arrows.call()])
	for i in 4:
		GameState.add_card("q_diamonds")
	await get_tree().process_frame
	print("21 CHIPS at 4 copies: %s, at $%d arrows %s" % [st.chips_available(), st.chip_value(), arrows.call()])
	await _shot(dir, "ta_chip_5")
	var walk := []
	for i in 4:
		st.on_clicked(st._arrows[1].area)
		await get_tree().create_timer(0.13).timeout
		await _shot(dir, "ta_fly_%d" % i)
		await get_tree().create_timer(0.35).timeout
		await _shot(dir, "ta_chip_%d" % st.chip_value())
		walk.append("$%d %s" % [st.chip_value(), arrows.call()])
	st.cycle_chip(1)     # past the end: refused
	await get_tree().create_timer(0.5).timeout
	walk.append("right at the end -> $%d" % st.chip_value())
	for i in 4:
		st.on_clicked(st._arrows[-1].area)
		await get_tree().create_timer(0.5).timeout
		walk.append("$%d %s" % [st.chip_value(), arrows.call()])
	st.cycle_chip(-1)
	await get_tree().create_timer(0.5).timeout
	walk.append("left at the start -> $%d" % st.chip_value())
	print("21 CHIPS walk: " + ", ".join(walk))
	# only two chips unlocked: from $25 the right arrow hides
	GameState.copies["q_diamonds"] = 1
	GameState.card_changed.emit("q_diamonds", 1)
	GameState.flags["twenty_one_chip"] = 25
	st._sync_table()
	await get_tree().create_timer(0.4).timeout
	print("21 CHIPS at 1 copy, on $25: arrows %s" % arrows.call())
	await _shot(dir, "ta_one_copy_25")
	GameState.copies["q_diamonds"] = 4
	GameState.card_changed.emit("q_diamonds", 4)
	# the ante is locked in for the hand: $25, then try to change it mid-hand
	GameState.flags["twenty_one_chip"] = 25
	st._sync_table()
	var c25: float = GameState.currencies.cash
	st.deal()
	await _21_wait(st)
	st.cycle_chip(1)
	print("21 LOCKED: dealt at $25 (cash %+.0f), arrows during the hand %s, chip after trying to change it $%d, ante $%d" % [
			GameState.currencies.cash - c25, st._arrows[1].node.visible, st.chip_value(), st.ante()])
	await _shot(dir, "tb_hand_at_25")
	await _play_21_hand(st)
	await _21_wait(st)
	print("21 LOCKED round checks %s" % _21_check(st))
	GameState.flags["twenty_one_chip"] = 5
	st._sync_table()
	# Queen of Pentacles while sitting here: Double Down unlocks on the spot
	GameState.add_card("q_pentacles")
	await _21_rig(st, ["5_hearts", "10_clubs", "6_spades", "7_diamonds"], ["10_hearts"])
	await _shot(dir, "t2_double_ready")
	var cash0: float = GameState.currencies.cash
	st.double_down()
	await _21_wait(st)
	await get_tree().create_timer(0.5).timeout
	await _shot(dir, "t3_doubled")
	print("21 DOUBLE: %s vs dealer %s -> %s, round net %+.0f (expect +10: $10 bet won 1:1), checks %s" % [st.ledger[0].cards,
			st.dealer_final, st.ledger[0].outcome, st.ledger[0].back - st.ledger[0].paid, _21_check(st)])
	# Queen of Swords x2 (3 hands a split) and a 2nd Queen of Pentacles (Triple Down)
	GameState.add_card("q_swords")
	GameState.add_card("q_swords")
	GameState.add_card("q_pentacles")
	await get_tree().create_timer(0.3).timeout
	# you 8 8, dealer 10 + 7; then: the free copy's 2nd card 3 (Triple Down -> 10), the 2nd 8's card 8 (split
	# again), ...
	await _21_rig(st, ["8_hearts", "10_clubs", "8_spades", "7_diamonds"],
			["3_clubs", "10_spades", "8_diamonds", "2_hearts", "9_clubs", "10_hearts", "5_spades", "9_hearts", "k_clubs", "q_hearts", "4_spades"])
	await _shot(dir, "t4_pair")
	cash0 = GameState.currencies.cash
	st.split()
	var k := 0
	while st._busy:
		await get_tree().create_timer(0.18).timeout
		if k < 8:
			await _shot(dir, "t5_split_%d" % k)
		k += 1
	await _shot(dir, "t6_free_hand_ready")
	print("21 SPLIT: remaining %d, in play %s (free %s), can double %s, can split %s" % [st._remaining.size(), st._player,
			st._hand.free, st.can_double(), st.can_split()])
	st.double_down()     # 8 3 -> Triple Down
	await _21_wait(st)
	await _shot(dir, "t7_after_triple")
	print("21 next hand %s, remaining %d, stayed %d, can split %s" % [st._player, st._remaining.size(), st._stayed.size(), st.can_split()])
	var shots := 0
	while st.phase == TwentyOneStation.Phase.PLAYER:
		if st.can_split():
			st.split()
		elif TwentyOneStation.hand_value(st._player)[0] < 17:
			st.hit()
		else:
			st.stay()
		await get_tree().process_frame
		while st._busy:
			await get_tree().create_timer(0.2).timeout
			if st.phase == TwentyOneStation.Phase.DEALER and shots < 6:
				await _shot(dir, "t8_payout_%d" % shots)
				shots += 1
		if shots == 0 and st.phase == TwentyOneStation.Phase.PLAYER:
			await _shot(dir, "t8_playing")
	await _21_wait(st)
	await get_tree().create_timer(0.5).timeout
	await _shot(dir, "t9_round_done")
	print("21 ROUND: dealer %s, hands %s, cash since the split %+.0f (+5 = the ante, paid before), ledger says %+.0f, checks %s" % [st.dealer_final,
			st.ledger.map(func(x): return "%s x%d%s %s" % [x.cards, x.mult, " free" if x.free else "", x.outcome]),
			GameState.currencies.cash - cash0, st.ledger.reduce(func(a, x): return a + x.back - x.paid, 0.0), _21_check(st)])
	# bulk: all four copies of the Queens, a $100 ante, a simple player that splits, doubles 10/11, hits under 17
	GameState.flags["twenty_one_chip"] = 100
	st._sync_table()
	for c in ["q_swords", "q_pentacles", "q_spades"]:
		while GameState.get_copies(c) < 4:
			GameState.add_card(c)
	var n := int(_cmd_arg("hands")) if _cmd_arg("hands") != "" else 60
	st._shoe.clear()     # a real shuffled shoe from here
	Engine.time_scale = 12.0
	var bad := 0
	var splits := 0
	var most := 0
	var doubles := 0
	for r in n:
		GameState.currencies.cash = 10000.0
		var before: float = GameState.currencies.cash
		st.deal()
		await _21_wait(st)
		var hands_seen := 1
		while st.phase == TwentyOneStation.Phase.PLAYER:
			var v: int = TwentyOneStation.hand_value(st._player)[0]
			if st.can_split():
				st.split()
				splits += 1
			elif st.can_double() and (v == 10 or v == 11):
				st.double_down()
				doubles += 1
			elif v < 17:
				st.hit()
			else:
				st.stay()
			await _21_wait(st)
		await _21_wait(st)
		most = maxi(most, st.ledger.size())
		var delta: float = GameState.currencies.cash - before
		var led: float = st.ledger.reduce(func(a, x): return a + x.back - x.paid, 0.0)
		var chk := _21_check(st)
		if not is_equal_approx(delta, led) or chk != "ok":
			bad += 1
			print("21 MISMATCH round %d: cash %+.1f ledger %+.1f %s dealer %s" % [r, delta, led, chk, st.dealer_final])
	Engine.time_scale = 1.0
	print("21 BULK %d rounds at $%d, Blackjack pays %s: splits %d, doubles %d, most hands in a round %d, mismatches %d" % [n,
			st.ante(), TwentyOneStation.odds_text(GameState.stat("twenty_one", "bj_payout")), splits, doubles, most, bad])
	await _shot(dir, "tz_after_bulk")
	get_tree().quit()


## Simple test player: hit below 17, then stay.
func _play_21_hand(st: TwentyOneStation) -> void:
	while st.phase == TwentyOneStation.Phase.PLAYER:
		if TwentyOneStation.hand_value(st._player)[0] < 17:
			st.hit()
		else:
			st.stay()
		await get_tree().process_frame
		while st._busy:
			await get_tree().process_frame


## Deal a rigged round: the first four cards (you, dealer, you, dealer's hole), then `next` in order.
func _21_rig(st: TwentyOneStation, first: Array, next: Array) -> void:
	await _21_wait(st)
	var order := first + next
	var filler := []
	for i in 30:
		filler.append("2_clubs")
	order.reverse()
	st._shoe = filler + order     # over 15 cards, so it isn't reshuffled
	st.deal()
	await _21_wait(st)


func _21_wait(st: TwentyOneStation) -> void:
	await get_tree().process_frame
	var t := 0
	while st._busy and t < 3000:
		await get_tree().process_frame
		t += 1


## Every settled hand checked against Blackjack rules on its own: outcome and money.
func _21_check(st: TwentyOneStation) -> String:
	var dv: int = TwentyOneStation.hand_value(st.dealer_final)[0]
	var d21: bool = st.dealer_final.size() == 2 and dv == 21
	var ante := float(st.ante())
	for x in st.ledger:
		var pv: int = TwentyOneStation.hand_value(x.cards)[0]
		var natural: bool = x.cards.size() == 2 and pv == 21 and st.ledger.size() == 1 and x.mult == 1 and not x.free
		var want := ""
		if pv > 21: want = "bust"
		elif d21 and natural: want = "push"
		elif d21: want = "lose"
		elif natural: want = "blackjack"
		elif dv > 21 or pv > dv: want = "win"
		elif pv == dv: want = "push"
		else: want = "lose"
		var paid: float = ante * x.mult - (ante if x.free else 0.0)
		var stake: float = ante * x.mult
		var back := 0.0
		match want:
			"blackjack": back = stake * GameState.stat("twenty_one", "bj_payout") + paid
			"win": back = stake + paid
			"push": back = paid
		if want != x.outcome or not is_equal_approx(paid, x.paid) or not is_equal_approx(back, x.back):
			return "BAD %s: want %s paid %s back %s, got %s %s %s" % [x.cards, want, paid, back, x.outcome, x.paid, x.back]
	return "ok"


## The 2 of Spades scene: a New Game player's 10th flip, start to finish.
func _spades_test(dir: String) -> void:
	GameState.debug = false
	GameState.flags["coin_flips_total"] = 9
	var before := GameState.get_copies("2_spades")
	var st: CoinFlipStation = world.current_station()
	st.on_action()                       # lean in
	await get_tree().create_timer(0.9).timeout
	st.on_action()                       # the 10th flip
	while not bubble.is_talking():
		await get_tree().process_frame
	print("SPADES starts after the flip finished: flipping %s, mode %s" % [st.flipping, Mode.keys()[mode]])
	await get_tree().create_timer(1.8).timeout
	await _shot(dir, "2s_a_offer_at_coin")
	bubble.advance()
	while not bubble.is_talking():
		await get_tree().process_frame
	await get_tree().create_timer(1.2).timeout
	await _shot(dir, "2s_b_bang_for_buck")
	bubble.advance()
	while not bubble.is_talking():
		await get_tree().process_frame
	await get_tree().create_timer(1.8).timeout
	await _shot(dir, "2s_c_holding_spades")
	bubble.advance()
	while GameState.get_copies("2_spades") == before:
		await get_tree().process_frame
	await get_tree().create_timer(0.7).timeout
	await _shot(dir, "2s_d_added")
	while forced_hover_card != "2_spades":
		await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout
	await _shot(dir, "2s_e_forced_hover")
	print("FORCED hover on %s, panel shown %s" % [forced_hover_card, is_instance_valid(_tip)])
	while _tray_locked:
		await get_tree().process_frame
	await get_tree().process_frame
	print("SPADES copies %d -> %d, mode %s, playing %s, row %d" % [before, GameState.get_copies("2_spades"),
			Mode.keys()[mode], GameState.playing, collection._row_index])
	_set_mode(Mode.TABLE)
	await get_tree().create_timer(0.6).timeout
	GameState.debug = true


## The Collection's hover panels: a few kinds side by side, then a real mouse hover.
func _tooltip_test(dir: String) -> void:
	GameState.add_card("6_cups")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.position = Vector2(30, 120)
	_ui_root.add_child(row)
	GameState.discover("2_clubs")          # seen but not owned: white base value, then four gold ?
	for id in ["2_spades", "2_cups", "2_clubs", "6_cups", "k_wands"]:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiKit.tooltip_style())
		p.add_child(collection._tooltip_panel(id))
		p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(p)
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "4d_tooltips")
	row.queue_free()
	# hover on the 3D tray: where the 2 of Spades is on screen -> the tray finds it -> the panel shows there
	collection.scroll_to_card("2_spades")
	await get_tree().create_timer(0.4).timeout
	var vp_pos := collection_tray.card_screen_pos(world.camera, "2_spades")
	var found := collection_tray.hovered_card(world.camera, vp_pos)
	var screen_pos := vp_pos * float(view_container.stretch_shrink) + view_container.global_position
	print("TOOLTIP tray hover at %s finds '%s'" % [screen_pos, found])
	if found != "":
		show_collection_tip(found)
		_place_tip(screen_pos)
	await get_tree().create_timer(0.2).timeout
	await _shot(dir, "4e_tooltip_hover")
	if is_instance_valid(_tip):
		_tip.queue_free()
	# a click through the tray buys a copy (cardboard), as a player's would
	var cb0 := GameState.get_currency("cardboard")
	var c0 := GameState.get_copies("2_spades")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = screen_pos
	collection_tray.forward(click, world.camera, _to_viewport(screen_pos))
	var up := click.duplicate()
	up.pressed = false
	collection_tray.forward(up, world.camera, _to_viewport(screen_pos))
	await get_tree().create_timer(0.2).timeout
	print("TOOLTIP click through the tray: 2 of Spades copies %d -> %d, cardboard %s -> %s" % [c0,
			GameState.get_copies("2_spades"), cb0, GameState.get_currency("cardboard")])
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	var r0 := collection._row_index
	collection_tray.forward(wheel, world.camera, _to_viewport(screen_pos))
	print("TOOLTIP wheel through the tray: row %d -> %d" % [r0, collection._row_index])


func _coin_test(dir: String) -> void:
	var st: CoinFlipStation = world.current_station()
	st.on_action()                       # lean in
	await get_tree().create_timer(0.9).timeout
	await _shot(dir, "2a_coin_focus")
	var coin_pick := world.pick(_to_viewport(_to_screen(st.coin.global_position)))
	print("PICK coin (close-up) -> ", coin_pick.get("owner"))
	st.on_action()                       # flip
	await get_tree().create_timer(0.9).timeout
	await _shot(dir, "2_flip_midair")
	while st.flipping:
		await get_tree().process_frame
	await _shot(dir, "3_after_flip")
	# every coin skin, heads and tails
	for lvl in 5:
		while GameState.get_copies("2_pentacles") < lvl:
			GameState.add_card("2_pentacles")
		for side in [0.0, PI]:
			st.coin.rotation.x = side
			await get_tree().create_timer(0.15).timeout
			await _shot(dir, "3_skin_%d_%s" % [lvl, "heads" if side == 0.0 else "tails"])
	# bulk flips at the current levels: heads rate and money per flip should match the stats
	var n := int(_cmd_arg("flips") if _cmd_arg("flips") != "" else "0")
	if n > 0:
		Engine.time_scale = 20.0
		var heads := 0
		var start: float = GameState.currencies.cash
		for i in n:
			st.flip()
			while st.flipping:
				await get_tree().process_frame
			if st.last_result == "Heads":
				heads += 1
		Engine.time_scale = 1.0
		var v := st.coin_value()
		var expect := heads * st.heads_win() - n * v   # every flip costs the coin; heads pays the winnings + the coin back
		print("COIN %d flips: heads %.1f%% (stat %.1f%%), cash %+.2f (expected %+.2f), value %.2f ratio %s time %.1fs" % [
				n, 100.0 * heads / n, 100.0 * GameState.stat("coin_flip", "heads_chance"),
				GameState.currencies.cash - start, expect, v, GameState.stat("coin_flip", "payout_ratio"),
				GameState.stat("coin_flip", "flip_time")])
	await _automation_test(st)
	print("DEBUG RUN: dialogue lines shown %d, 2 of Spades copies %d, story pending %s, mode %s" % [bubble.lines_shown,
			GameState.get_copies("2_spades"), GameState.flags.get("spades_gift_pending", false), Mode.keys()[mode]])
	st.leave_focus()
	await get_tree().create_timer(0.6).timeout


## 2 of Cups automation while the player is elsewhere (simulated), then arriving mid-flip (replayed).
func _automation_test(st: CoinFlipStation) -> void:
	Engine.time_scale = 10.0
	GameState.add_card("2_cups")                 # every 10s
	GameState.add_currency("glass", 50.0 - GameState.get_currency("glass"))
	_set_mode(Mode.COLLECTION)
	await get_tree().process_frame
	var f0 := st.flips
	var c0: float = GameState.currencies.cash
	var g0 := GameState.get_currency("glass")
	await get_tree().create_timer(30.0).timeout  # 30 game seconds
	var auto_flips := st.flips - f0
	print("AUTO 1 copy: %d flips landed in 30s while %s (expect 2-3), glass spent %.0f (1 a flip: %s)" % [auto_flips,
			"watched" if st.watched else "off screen", g0 - GameState.get_currency("glass"),
			is_equal_approx(g0 - GameState.get_currency("glass"), float(auto_flips + (1 if st.flipping else 0)))])   # one may be in the air
	# out of Glass: automation waits; a manual flip still works
	GameState.add_currency("glass", -GameState.get_currency("glass"))
	await get_tree().create_timer(2.5).timeout
	f0 = st.flips
	await get_tree().create_timer(25.0).timeout
	print("AUTO with 0 glass: %d flips in 25s (expect 0)" % (st.flips - f0))
	Engine.time_scale = 1.0
	_set_mode(Mode.TABLE)
	await get_tree().create_timer(0.8).timeout
	st.enter_focus()
	await get_tree().create_timer(1.2).timeout
	await _shot(_shots_dir, "3c_auto_cost_no_glass")
	GameState.add_currency("glass", 50.0)
	await get_tree().create_timer(0.3).timeout
	await _shot(_shots_dir, "3c_auto_cost")
	st.leave_focus()
	_set_mode(Mode.COLLECTION)
	await get_tree().create_timer(0.8).timeout
	Engine.time_scale = 10.0
	for i in 3:
		GameState.add_card("2_cups")             # no delay
	f0 = st.flips
	await get_tree().create_timer(20.0).timeout  # flip_time 2s -> about 10 flips
	print("AUTO 4 copies: %d flips in 20s off screen (flip time %.1fs)" % [st.flips - f0, GameState.stat("coin_flip", "flip_time")])
	st.set_automation(false)
	await get_tree().create_timer(2.5).timeout   # let a flip already in the air land
	f0 = st.flips
	await get_tree().create_timer(15.0).timeout
	print("AUTO switched off: %d flips in 15s (expect 0)" % (st.flips - f0))
	st.set_automation(true)
	# arrive mid-flip: the flip restarts from the toss
	while not (st.flipping and not st._landed and st._t > 0.3):
		await get_tree().process_frame
	var t_before := st._t
	_set_mode(Mode.TABLE)     # back from the collection, as a player would
	await get_tree().process_frame
	print("AUTO arrive mid-flip: t %.2f -> %.2f (restarted from the toss), watched %s" % [t_before, st._t, st.watched])
	Engine.time_scale = 1.0
	await get_tree().create_timer(0.6).timeout
	await _shot(_shots_dir, "3d_auto_replay")
	GameState.playing = false                    # stop automation so later money checks stay exact
	while st.flipping:
		await get_tree().process_frame


func _dice_test(dir: String) -> void:
	# some suits left out on purpose, so the menu shows locked slots and "?" rows
	for suit in ["hearts", "spades", "clubs", "cups", "wands"]:
		for i in (4 if suit in ["hearts", "cups", "wands"] else 2):
			GameState.add_card("6_" + suit)
	for p in Data.packs:
		GameState.unlock_pack(p)
	_set_mode(Mode.SHOP)
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "10_shop_all_packs")
	_set_mode(Mode.TABLE)
	_jump_to(world.stations.find(world.stations.filter(func(s): return s is DiceStation)[0]))
	await get_tree().create_timer(1.6).timeout
	await _shot(dir, "11_dice_station")
	var st: DiceStation = world.current_station()
	var man_hit := world.pick(_to_viewport(_to_screen(world.man.global_position + Vector3(0, 1.3, 0))))
	print("PICK man (dice station) -> ", man_hit.get("owner"))
	await _dice_flow(dir, st)
	st.leave_focus()
	await get_tree().create_timer(0.8).timeout
	await _shot(dir, "16_back_to_table")


## The Dice game in the close-up: the layout, clicking dice, Roll (cost on the button), Reset.
func _dice_flow(dir: String, st: DiceStation) -> void:
	st.on_action()                       # lean in
	await get_tree().create_timer(0.9).timeout
	print("DICE lean in: focused %s, phase %s, dice laid out %d %s" % [st.focused, st.phase, st._slots.size(),
			st._slots.map(func(sl): return sl.kind)])
	st.set_all_chosen(false)
	# a real click on the first die
	var hit := world.pick(_to_viewport(_to_screen(st._slots[0].die.global_position)))
	st.on_clicked(hit.collider)
	print("DICE click on die 0 -> chosen %s" % st._slots[0].on)
	st.set_all_chosen(true)
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "12_dice_layout")
	var before := GameState.currencies.duplicate()
	var cost := DiceMenu.ante_for(st.selection_counts())
	var all_on := st._slots.all(func(sl): return sl.on)
	st.press_button()                    # Roll
	await get_tree().create_timer(0.1).timeout
	print("DICE every die chosen %s -> tossed at once: %s" % [all_on, st._slots.all(func(sl): return not sl.die.freeze)])
	await get_tree().create_timer(0.2).timeout
	await _shot(dir, "14_rolling")
	var cash_after_ante: float = GameState.currencies.cash
	while st.rolling:
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(0.2).timeout
	await _shot(dir, "15_rolled_scores")
	await get_tree().create_timer(1.2).timeout
	await _shot(dir, "15_rolled_reset_button")
	var totals: Array = st._labels.map(func(l): return l.text)
	print("DICE scores merged into %s (total %d)" % [totals, st.last_total])
	var layer: Node3D = st.label_layer(st._base)
	st.leave_focus()
	var hid := not layer.visible
	await get_tree().create_timer(0.1).timeout
	await _shot(dir, "15_backed_away_no_labels")
	st.enter_focus()
	print("DICE labels: hidden when backed away %s, back on re-engage %s" % [hid, layer.visible])
	var tilts: Array = st._dice.map(func(d): return snappedf(d.read_top()[1], 0.01))
	print("DICE values ", st.last_values, " total ", st.last_total, " flatness ", tilts)
	print("DICE cost on the button %s ; spent: cash %s glass %s karma %s ; paid %s (total %d)" % [cost,
			before.cash - cash_after_ante, before.glass - GameState.currencies.glass,
			before.karma - GameState.currencies.karma, GameState.currencies.cash - cash_after_ante, st.last_total])
	var escaped := st._dice.filter(func(d): return absf(d.position.x - DiceStation.TRAY_POS.x) > DiceStation.TRAY_W / 2 + 0.01 or absf(d.position.z - DiceStation.TRAY_POS.z) > DiceStation.TRAY_D / 2 + 0.01)
	print("DICE outside tray: ", escaped.size())
	st.press_button()                    # Reset
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "15b_resetting")
	await get_tree().create_timer(0.6).timeout
	var off := 0.0
	for sl in st._slots:
		off = maxf(off, sl.die.position.distance_to(sl.home + Vector3(0, DiceStation.LIFT if sl.on else 0.0, 0)))
	print("DICE after reset: phase %s, furthest die from its place %.4f" % [st.phase, off])
	# roll with only some chosen: the rest go to the pocket and come back out of it
	st.set_all_chosen(false)
	for k in [0, 2, 5]:
		if k < st._slots.size():
			st.toggle(k)
	st.press_button()
	await get_tree().create_timer(0.2).timeout
	await _shot(dir, "15c_others_pocketed")
	await get_tree().create_timer(0.5).timeout
	var waiting := st._slots.filter(func(sl): return sl.on).all(func(sl): return sl.die.freeze)
	await get_tree().create_timer(0.3).timeout
	var tossed := st._slots.filter(func(sl): return sl.on).all(func(sl): return not sl.die.freeze)
	print("DICE some chosen: still waiting at 0.7s %s, tossed by 1.0s %s" % [waiting, tossed])
	while st.rolling:
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(0.3).timeout
	st.press_button()
	await get_tree().create_timer(0.25).timeout
	await _shot(dir, "15d_out_of_pocket")
	await get_tree().create_timer(0.7).timeout
	await _shot(dir, "15e_set_again")
	# more rolls to check the face reading holds up
	var all_vals: Array = []
	var worst := 1.0
	var bad_pay := 0
	st.set_all_chosen(true)
	for r in int(_cmd_arg("rolls") if _cmd_arg("rolls") != "" else "0"):
		var c0: float = GameState.currencies.cash
		var ante_cash := 0.0
		for c in DiceMenu.ante_for(st.selection_counts()):
			if c[0] == "cash":
				ante_cash += c[1]
		st.press_button()
		while st.rolling:
			await get_tree().create_timer(0.1).timeout
		if not is_equal_approx(GameState.currencies.cash, c0 - ante_cash + st.last_total * GameState.stat("dice", "payout_mult")):
			bad_pay += 1
		all_vals.append_array(st.last_values)
		for d in st._dice:
			worst = minf(worst, d.read_top()[1])
		st.press_button()
		while st.phase != DiceStation.Phase.SETUP:
			await get_tree().process_frame
	if not all_vals.is_empty():
		print("DICE extra rolls: %d values, worst flatness %.2f, mean %.2f, payout mismatches %d" % [all_vals.size(), worst,
				all_vals.reduce(func(a, b): return a + b, 0) / float(all_vals.size()), bad_pay])


## Dice:  godot -- --dicetest=<folder> [--rolls=N]   (Play (DEBUG) start with every die, never saves)
## The Wheel: shots through a spin and both kinds of catch, then fast spins checking the rules.
func _run_wheel_test(dir: String) -> void:
	GameState._nosave_arg = true
	DirAccess.make_dir_recursive_absolute(dir)
	_start_game(true)
	GameState.saving_enabled = false
	GameState.add_card("major_10")
	await get_tree().create_timer(1.5).timeout
	var idx := world.stations.find(world.stations.filter(func(s): return s is WheelStation)[0])
	_jump_to(idx)
	await get_tree().create_timer(1.8).timeout
	var st: WheelStation = world.current_station()
	await _shot(dir, "w1_table")
	print("WHEEL slivers %d, widths %d: %s" % [st.slivers.size(), st.slivers.reduce(func(a, x): return a + x.widths, 0),
			", ".join(st.slivers.map(func(x): return "%s%d" % [x.kind, x.widths]))])
	nav("up")
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "w2_close_up")
	# straight down over the face, to check the slivers' shapes
	var cam_t := world.camera.global_transform
	world.camera.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, 0, 0)), st.global_position + WheelStation.POS + Vector3(0, 0.62, 0))
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "w0_top_down")
	world.camera.global_transform = cam_t
	var stats: Dictionary = Data.game_stats["the_wheel"]
	stats["catch_chance"] = 0.0
	var cash0: float = GameState.currencies.cash
	st.spin()
	for at in [[4.0, "w3_fast"], [7.5, "w4_slowing"], [9.8, "w5_ticking"]]:
		while st._t < at[0]:
			await get_tree().process_frame
		await _shot(dir, at[1])
	while st.spinning:
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "w6_landed")
	print("WHEEL spin 1: landed on %s (%s) after %.1fs, %d ticks, flipper free %s" % [st.slivers[st.last_sliver].kind,
			st.last_result, st._t, st.ticks, st.contact_angle(st.angle) == 0.0])
	# a catch, each way
	stats["catch_chance"] = 1.0
	for over in [1.0, 0.0]:
		stats["catch_over_chance"] = over
		st.spin()
		while st._t < st._plan.main + 0.4:
			await get_tree().process_frame
		var bent: float = st._flip
		var before := st.sliver_at(st.angle - deg_to_rad(10.0))    # what it's pointing at while caught
		await _shot(dir, "w7_caught_" + ("over" if over > 0 else "back"))
		while st.spinning:
			await get_tree().process_frame
		await get_tree().create_timer(0.4).timeout
		await _shot(dir, "w8_after_" + ("over" if over > 0 else "back"))
		print("WHEEL catch (%s): flipper bent %.0f deg while caught, landed %s, flipper free %s" % [
				"over" if over > 0 else "back", rad_to_deg(bent), st.slivers[st.last_sliver].kind,
				st.contact_angle(st.angle) == 0.0])
	# many spins, fast
	stats["catch_chance"] = 0.25
	stats["catch_over_chance"] = 0.5
	var n := int(_cmd_arg("spins")) if _cmd_arg("spins") != "" else 40
	Engine.time_scale = 10.0
	var counts := {}
	var caught := 0
	var overs := 0
	var bad_pay := 0
	var not_free := 0
	var edge_ok := 0
	for i in n:
		var before_cur := GameState.currencies.duplicate()
		st.spin()
		var plan: Dictionary = st._plan
		while st.spinning:
			await get_tree().process_frame
		var sl: Dictionary = st.slivers[st.last_sliver]
		counts[sl.kind] = int(counts.get(sl.kind, 0)) + 1
		if st.contact_angle(st.angle) != 0.0:
			not_free += 1
			print("WHEEL not free at rest: peg at %.2f deg (caught %s)" % [rad_to_deg(fposmod(st.angle, st.WIDTH)) - 10.0, plan.caught])
		if plan.caught:
			caught += 1
			if plan.over:
				overs += 1
			# ticking over / swinging back must change / keep the prize: the two sides of the caught peg differ
			var side_a := st.sliver_at(float(plan.stop) - deg_to_rad(5.0))
			var side_b := st.sliver_at(float(plan.stop) + deg_to_rad(5.0))
			if side_a != side_b:
				edge_ok += 1
		var cur: String = sl.currency
		var want: float = sl.amount
		var got: float = GameState.get_currency(cur) - float(before_cur.get(cur, 0.0)) if cur != "" else 0.0
		if cur != "" and want < 0.0:
			want = -minf(-want, float(before_cur.get(cur, 0.0)))
		if cur != "" and not is_equal_approx(got, want):
			bad_pay += 1
	Engine.time_scale = 1.0
	print("WHEEL %d spins: %s ; caught %d (over %d), catches on a sliver edge %d/%d, flipper not free %d, payout mismatches %d" % [
			n, counts, caught, overs, edge_ok, caught, not_free, bad_pay])
	print("WHEEL cash %s -> %s" % [cash0, GameState.currencies.cash])
	# the modifiers, a copy of each 10 at a time: the wheel's layout, prizes and timing at every level
	stats["catch_chance"] = 0.0
	Engine.time_scale = 1.0
	var before := []
	for lvl in 5:
		if lvl == 1:
			# the Collection's hover panel updates live: hover the 10 of Hearts, gain the copies, read it again
			nav("down")
			await get_tree().create_timer(0.8).timeout
			nav("down")
			await get_tree().create_timer(1.2).timeout
			GameState.add_card("10_hearts")       # known first, so this shows a value changing and a "?" revealed
			await get_tree().process_frame
			show_collection_tip("10_hearts")
			_place_tip(Vector2(900, 600))
			await get_tree().process_frame
			before = _label_texts(_tip)
			await _shot(dir, "wt1_tip_before")
		if lvl > 0:
			for c in ["10_hearts", "10_spades", "10_diamonds", "10_clubs"]:
				if not (lvl == 1 and c == "10_hearts"):
					GameState.add_card(c)
		if lvl == 1:
			GameState.add_card("10_hearts")       # its 2nd copy, while hovered
			await get_tree().process_frame
			await get_tree().process_frame
			print("WHEEL tooltip live: before [%s] -> after [%s]" % [" | ".join(before), " | ".join(_label_texts(_tip))])
			await _shot(dir, "wt2_tip_after")
			_tip.queue_free()
			GameState.copies["10_hearts"] = 1      # back in step with the other 10s for the level checks
			GameState.card_changed.emit("10_hearts", 1)
			nav("up")
			await get_tree().create_timer(0.8).timeout
			nav("up")
			await get_tree().create_timer(1.2).timeout
		await get_tree().process_frame
		var widths: int = st.slivers.reduce(func(a, x): return a + x.widths, 0)
		var empties: int = st.slivers.filter(func(x): return x.kind == "empty").size()
		var greens: Array = st.slivers.filter(func(x): return x.kind == "green").map(func(x): return x.widths)
		var green_pay: float = st.slivers.filter(func(x): return x.kind == "green")[0].amount
		var brown_pay: float = st.slivers.filter(func(x): return x.kind == "brown")[0].amount
		var camt := world.camera.global_transform
		world.camera.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, 0, 0)), st.global_position + WheelStation.POS + Vector3(0, 0.62, 0))
		await get_tree().create_timer(0.3).timeout
		await _shot(dir, "wl%d_top_down" % lvl)
		world.camera.global_transform = camt
		# time a plain spin (real time) and check the parts
		var t0 := Time.get_ticks_msec()
		st.spin()
		var plan: Dictionary = st._plan
		var top := 0.0
		var prev := st.angle
		var at_full := 0.0
		while st.spinning:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			var v := (st.angle - prev) / maxf(dt, 0.001)
			prev = st.angle
			top = maxf(top, v)
		var took := (Time.get_ticks_msec() - t0) / 1000.0
		# smooth joins (speed just before / after each change of part) and the last ticks' spacing
		var sp := func(tt: float) -> float: return (st.angle_at(tt + 0.002) - st.angle_at(tt - 0.002)) / 0.004 / TAU
		var a_: float = plan.accel
		var f_: float = plan.full
		var joins := "start %.2f, into full %.2f/%.2f, into slowing %.2f/%.2f turns/s" % [sp.call(0.003),
				sp.call(a_ - 0.01), sp.call(a_ + 0.01), sp.call(a_ + f_ - 0.01), sp.call(a_ + f_ + 0.01)]
		var tick_t := []
		var tt := float(plan.main) - 4.0
		var last_peg := floori((st.angle_at(tt) - deg_to_rad(6.5)) / st.WIDTH)
		while tt < float(plan.main):
			var pg := floori((st.angle_at(tt) - deg_to_rad(6.5)) / st.WIDTH)
			if pg != last_peg:
				tick_t.append(snappedf(float(plan.main) - tt, 0.01))
				last_peg = pg
			tt += 0.005
		print("WHEEL L%d joins: %s ; last ticks (seconds before rest): %s" % [lvl, joins, tick_t.slice(-6)])
		print("WHEEL L%d: widths %d, empties %d, greens %s, green $%s, brown %s cardboard ; spin %.2fs (accel %.1f + full %.2f + decel %.1f = %.2f), full speed %.2f turns/s, landed %s free %s" % [
				lvl, widths, empties, greens, green_pay, brown_pay, took, plan.accel, plan.full, plan.decel, plan.main,
				plan.speed / TAU, st.slivers[st.last_sliver].kind, st.contact_angle(st.angle) == 0.0])
	# a caught spin at the fastest speed: the catch is extra time
	stats["catch_chance"] = 1.0
	var t1 := Time.get_ticks_msec()
	st.spin()
	var cplan: Dictionary = st._plan
	while st.spinning:
		await get_tree().process_frame
	print("WHEEL L4 caught: %.2fs (main %.2f + catch %.2f)" % [(Time.get_ticks_msec() - t1) / 1000.0, cplan.main, cplan.total - cplan.main])
	stats["catch_chance"] = 0.25
	nav("down")
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "w9_table_after")
	get_tree().quit()


func _label_texts(n: Node) -> Array:
	var out := []
	if n is Label and n.text != "":
		out.append(n.text)
	for c in n.get_children():
		out.append_array(_label_texts(c))
	return out


## Controls: real key presses (W A S D and arrows) and the on-screen arrow buttons through every view,
## the man's glow and the Pack Shop only from the table.
func _run_nav_test(dir: String) -> void:
	GameState._nosave_arg = true
	DirAccess.make_dir_recursive_absolute(dir)
	_start_game(true)
	GameState.saving_enabled = false
	GameState.add_card("6_hearts")
	await get_tree().create_timer(1.5).timeout
	var where := func() -> String: return Mode.keys()[mode] + ("@%d" % world.current)
	var log: Array = []
	var press := func(key: Key) -> void:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.pressed = true
		Input.parse_input_event(e)
		await get_tree().process_frame
		var u := e.duplicate()
		u.pressed = false
		Input.parse_input_event(u)
		await get_tree().create_timer(1.0).timeout
	var steps := [[KEY_S, "S"], [KEY_W, "W"], [KEY_DOWN, "Down"], [KEY_UP, "Up"], [KEY_D, "D"], [KEY_A, "A"],
			[KEY_W, "W"], [KEY_W, "W again"], [KEY_S, "S"], [KEY_UP, "Up"], [KEY_DOWN, "Down"]]
	for st in steps:
		await press.call(st[0])
		log.append("%s -> %s" % [st[1], where.call()])
		if st[1] == "W" and mode == Mode.FOCUS:
			await _shot(dir, "n2_leaned_in_down_arrow")
		if st[1] == "S" and mode == Mode.COLLECTION:
			await _shot(dir, "n1_collection_up_arrow")
	print("NAV keys: ", "  |  ".join(log))
	# the buttons do the same
	log.clear()
	for d in ["down", "up", "up", "down"]:
		var b: Button = hud._nav_up if d == "up" else hud._nav_down
		var shown := b.visible
		if shown:
			b.pressed.emit()
		await get_tree().create_timer(1.0).timeout
		log.append("%s button (shown %s) -> %s" % [d, shown, where.call()])
	print("NAV buttons: ", "  |  ".join(log))
	await _shot(dir, "n3_table_arrows")
	# W never opens the shop; clicking the man does, only from the table
	var man_pos := world.camera.unproject_position(world.man.head_position() + Vector3(0, -0.2, 0))
	var screen_man := man_pos * float(view_container.stretch_shrink) + view_container.global_position
	var hit := world.pick(man_pos)
	print("NAV man under the cursor at the table: %s" % [not hit.is_empty() and hit.owner is Man])
	hover_pos_override = screen_man
	await get_tree().create_timer(0.4).timeout
	var glow_table := world.man.is_highlighted()
	await _shot(dir, "n4_man_glow")
	hover_pos_override = Vector2(-1, -1)
	await get_tree().create_timer(0.4).timeout
	print("NAV man glows when hovered at the table %s, off when not %s" % [glow_table, not world.man.is_highlighted()])
	_click_world(screen_man)
	await get_tree().create_timer(1.2).timeout
	var shop_from_table := mode == Mode.SHOP
	await _shot(dir, "n5_shop")
	await press.call(KEY_S)
	var back_from_shop := mode == Mode.TABLE
	await press.call(KEY_W)   # lean in, then try the man from the close-up
	hover_pos_override = screen_man
	await get_tree().create_timer(0.3).timeout
	print("NAV man glows when hovered from a game: %s" % world.man.is_highlighted())
	hover_pos_override = Vector2(-1, -1)
	_click_world(screen_man)
	await get_tree().create_timer(0.8).timeout
	print("NAV shop by clicking him at the table %s, S back %s, click him in a game -> %s" % [shop_from_table,
			back_from_shop, Mode.keys()[mode]])
	get_tree().quit()


func _run_dice_test(dir: String) -> void:
	GameState._nosave_arg = true
	DirAccess.make_dir_recursive_absolute(dir)
	_start_game(true)
	GameState.saving_enabled = false
	for k in DiceMenu.KINDS:
		for i in 4:
			GameState.add_card("6_" + k)
	GameState.add_card("major_20")
	await get_tree().create_timer(1.2).timeout
	_jump_to(world.stations.find(world.stations.filter(func(s): return s is DiceStation)[0]))
	await get_tree().create_timer(1.6).timeout
	await _dice_flow(dir, world.current_station())
	get_tree().quit()


## Title, options, every display mode and the pause menu; prints the window state for each.
## Aesthetics (Ace of Spades: Table Wood):  godot -- --woodtest=<folder>   (Play (DEBUG) start, never saves)
## Steps through every wood with the menu's right arrow, shooting the table at each; checks Rotwood swaps the
## table's model and that leaving it swaps it back.
func _run_wood_test(dir: String) -> void:
	GameState._nosave_arg = true
	DirAccess.make_dir_recursive_absolute(dir)
	_start_game(true)
	GameState.saving_enabled = false
	GameState.add_currency("cash", 1000)
	for c in ["major_00", "6_hearts", "6_spades", "6_clubs", "k_diamonds"]:
		GameState.add_card(c)
	await get_tree().create_timer(1.5).timeout
	var at := func(g: String) -> Station: return world.stations.filter(func(s): return s.game_id == g)[0]
	world.go_to(world.stations.find(at.call("coin_flip")))
	await get_tree().create_timer(1.2).timeout
	GameState.add_card("a_spades")
	await get_tree().process_frame
	print("WOOD 1 Ace of Spades: card shown %s, woods unlocked %d, now %s" % [hand_card.visible, TableWood.unlocked(), TableWood.NAMES[TableWood.current()]])
	for i in 3:
		GameState.add_card("a_spades")
	await get_tree().process_frame
	print("WOOD 4 Aces of Spades: woods unlocked %d" % TableWood.unlocked())
	open_aesthetics()
	await get_tree().create_timer(0.3).timeout
	var p: Dictionary = aesthetics._panels.filter(func(q): return q.entry.card == "a_spades")[0]
	print("WOOD menu: '%s'" % p.value.text)
	await _shot(dir, "w0_menu")
	for i in TableWood.IDS.size():
		if i > 0:
			p.right.pressed.emit()
		await get_tree().process_frame
		var id: String = TableWood.IDS[i]
		var shown := aesthetics.visible
		aesthetics.visible = false
		await get_tree().create_timer(0.3).timeout
		print("WOOD %s: '%s', model %s, segments %d" % [id, p.value.text, world._table_model.get_file(), world._table.get_child_count()])
		await _shot(dir, "w%d_%s_table" % [i + 1, id])
		aesthetics.visible = shown
	p.right.pressed.emit()
	print("WOOD past the end: '%s'" % p.value.text)
	p.left.pressed.emit()
	await get_tree().process_frame
	print("WOOD back to %s: model %s" % [p.value.text, world._table_model.get_file()])
	p.right.pressed.emit()
	aesthetics.closed.emit()
	await get_tree().create_timer(0.3).timeout
	# Rotwood up close: a game's close-up, and the view along the table
	var cf: Station = at.call("coin_flip")
	cf.enter_focus()
	await get_tree().create_timer(1.3).timeout
	await _shot(dir, "w6_rot_coin_flip")
	_set_mode(Mode.TABLE)
	await get_tree().create_timer(1.0).timeout
	world.go_to(world.stations.find(at.call("dice")))
	await get_tree().create_timer(1.4).timeout
	await _shot(dir, "w7_rot_dice")
	get_tree().quit()


## Aesthetics (Ace of Hearts: Felt Color):  godot -- --felttest=<folder>   (Play (DEBUG) start, never saves)
func _run_felt_test(dir: String) -> void:
	GameState._nosave_arg = true
	DirAccess.make_dir_recursive_absolute(dir)
	_start_game(true)
	GameState.saving_enabled = false
	GameState.add_currency("cash", 1000)
	for c in ["major_00", "6_hearts", "6_spades", "6_clubs", "6_cups", "6_diamonds", "k_diamonds", "major_21"]:
		GameState.add_card(c)
	await get_tree().create_timer(1.5).timeout
	var at := func(g: String) -> Station: return world.stations.filter(func(s): return s.game_id == g)[0]
	world.go_to(world.stations.find(at.call("dice")))
	await get_tree().create_timer(1.2).timeout
	print("FELT no Ace: card shown %s" % hand_card.visible)
	await _shot(dir, "f0_no_ace")
	GameState.add_card("a_hearts")
	await get_tree().process_frame
	print("FELT 1 Ace of Hearts: card shown %s, colours unlocked %d, now %s" % [hand_card.visible, Felt.unlocked(), Felt.NAMES[Felt.current()]])
	await get_tree().create_timer(0.4).timeout
	await _shot(dir, "f1_ace_in_hand")
	# hover and click it, as the mouse would
	var c := hand_card._holder
	var centre := c.get_global_transform() * (c.size * 0.5)
	var mv := InputEventMouseMotion.new()
	mv.position = centre
	get_viewport().push_input(mv, true)
	await get_tree().create_timer(0.3).timeout
	print("FELT hover: border %s" % hand_card._border.visible)
	await _shot(dir, "f2_hover")
	for down in [true, false]:
		var b := InputEventMouseButton.new()
		b.position = centre
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		get_viewport().push_input(b, true)
		await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout
	print("FELT clicked: menu open %s" % is_instance_valid(aesthetics))
	var p: Dictionary = aesthetics._panels[0]
	var arrows := func(q: Dictionary) -> String: return "%s%s" % ["<" if not q.left.disabled else "-", ">" if not q.right.disabled else "-"]
	print("FELT menu: '%s' arrows %s" % [p.value.text, arrows.call(p)])
	await _shot(dir, "f3_menu_green")
	p.right.pressed.emit()
	await get_tree().create_timer(0.2).timeout
	print("FELT right arrow: '%s' arrows %s, flag %s" % [p.value.text, arrows.call(p), GameState.flags.get("felt_color")])
	await _shot(dir, "f4_menu_red")
	aesthetics.step(p.entry, 1)          # Blue isn't unlocked: refused
	print("FELT right again (only 2 unlocked): '%s'" % p.value.text)
	aesthetics.closed.emit()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "f5_table_red")
	# all four Aces: step through every colour, a shot of each game's felt
	for i in 3:
		GameState.add_card("a_hearts")
	open_aesthetics()
	await get_tree().process_frame
	p = aesthetics._panels[0]
	var names := []
	for i in 4:
		aesthetics.step(p.entry, 1)
		names.append(p.value.text + " " + arrows.call(p))
	print("FELT 4 Aces: " + ", ".join(names))
	await _shot(dir, "f6_menu_purple")
	aesthetics.step(p.entry, 1)
	print("FELT past the end: '%s'" % p.value.text)
	aesthetics.closed.emit()
	for g in ["dice", "twenty_one", "coin_flip"]:
		var st: Station = at.call(g)
		world.go_to(world.stations.find(st))
		await get_tree().create_timer(1.2).timeout
		for col in [4, 2, 3]:
			Felt.choose(col)
			await get_tree().process_frame
			if g != "dice" or col == 4:
				await _shot(dir, "g_%s_%s" % [g, Felt.COLORS[col]])
		Felt.choose(4)
		st.enter_focus()
		await get_tree().create_timer(1.3).timeout
		print("FELT %s close-up: card raised %s, y %.0f" % [g, hand_card.is_raised(), hand_card._holder.position.y])
		await _shot(dir, "h_%s_focus" % g)
		if g == "dice":
			var ds := st as DiceStation
			ds.switch_variant(1)
			await get_tree().create_timer(1.4).timeout
			await _shot(dir, "h_yacht_focus")
		st.leave_focus()
		await get_tree().create_timer(0.8).timeout
	_set_mode(Mode.COLLECTION)
	await get_tree().create_timer(1.0).timeout
	print("FELT collection: card raised %s" % hand_card.is_raised())
	await _shot(dir, "h_collection")
	_set_mode(Mode.SHOP)
	await get_tree().create_timer(1.0).timeout
	print("FELT shop: card raised %s" % hand_card.is_raised())
	await _shot(dir, "h_shop")
	_set_mode(Mode.TABLE)
	await get_tree().create_timer(1.0).timeout
	print("FELT table: card raised %s" % hand_card.is_raised())
	# the safe zones, drawn over the table and a close-up
	var zones := _safe_zone_overlay()
	await _shot(dir, "z_safe_zones_table")
	var cf: Station = at.call("coin_flip")
	cf.enter_focus()
	await get_tree().create_timer(1.3).timeout
	await _shot(dir, "z_safe_zones_coin_flip")
	open_aesthetics()
	await get_tree().create_timer(0.3).timeout
	var box := (aesthetics.get_child(1) as Control).get_child(0) as Control
	print("FELT menu inside the safe area: %s (menu %s, safe %s)" % [UiKit.safe_rect(get_viewport().get_visible_rect().size).encloses(box.get_global_rect()),
			box.get_global_rect(), UiKit.safe_rect(get_viewport().get_visible_rect().size)])
	await _shot(dir, "z_menu_all_aces_zones")
	zones.queue_free()
	await _shot(dir, "z_menu_all_aces")
	# scroll to the bottom with the mouse wheel, over the list
	var sc := aesthetics.scroll
	var at_wheel := sc.get_global_rect().get_center()
	for i in 12:
		var w := InputEventMouseButton.new()
		w.position = at_wheel
		w.button_index = MOUSE_BUTTON_WHEEL_DOWN
		w.pressed = true
		get_viewport().push_input(w, true)
		await get_tree().process_frame
	await get_tree().create_timer(0.4).timeout
	print("FELT menu scroll: wheel down -> %d of %d (bar shown %s)" % [sc.scroll_vertical,
			int(sc.get_v_scroll_bar().max_value - sc.get_v_scroll_bar().page), sc.get_v_scroll_bar().visible])
	await _shot(dir, "z_menu_scrolled")
	get_tree().quit()


## Tests: the four safe zones as translucent red strips over the screen.
func _safe_zone_overlay() -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(c)
	for z in [[0.0, 0.0, 0.0, 1.0, 0, 0, UiKit.SAFE_LEFT, 0], [1.0, 0.0, 1.0, 1.0, -UiKit.SAFE_RIGHT, 0, 0, 0],
			[0.0, 0.0, 1.0, 0.0, 0, 0, 0, UiKit.SAFE_TOP], [0.0, 1.0, 1.0, 1.0, 0, -UiKit.SAFE_BOTTOM, 0, 0]]:
		var r := ColorRect.new()
		r.color = Color(1.0, 0.15, 0.1, 0.22)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.anchor_left = z[0]
		r.anchor_top = z[1]
		r.anchor_right = z[2]
		r.anchor_bottom = z[3]
		r.offset_left = z[4]
		r.offset_top = z[5]
		r.offset_right = z[6]
		r.offset_bottom = z[7]
		c.add_child(r)
	return c


## Yacht:  godot -- --yachttest=<folder> [--rounds=N]   (Play (DEBUG) start, never saves)
func _run_yacht_test(dir: String) -> void:
	GameState._nosave_arg = true
	DirAccess.make_dir_recursive_absolute(dir)
	_start_game(true)
	GameState.saving_enabled = false
	GameState.add_currency("cash", 1000)
	for c in ["6_hearts", "6_hearts", "6_spades", "6_spades", "6_diamonds", "6_clubs", "6_cups"]:
		GameState.add_card(c)
	GameState.add_card("k_diamonds")     # Yacht
	await get_tree().create_timer(1.2).timeout
	var idx := world.stations.find(world.stations.filter(func(s): return s.game_id == "dice")[0])
	world.go_to(idx)
	await get_tree().create_timer(1.2).timeout
	var st: DiceStation = world.current_station()
	print("YACHT variants ", st.variants())
	# the scoring rules, by hand
	var cases := {[1, 2, 3, 5, 6]: [], [2, 2, 3, 5, 6]: ["pair"], [2, 2, 5, 5, 6]: ["pair", "two_pair"],
			[4, 4, 4, 1, 2]: ["pair", "three"], [3, 3, 3, 6, 6]: ["pair", "two_pair", "three", "full_house"],
			[1, 2, 3, 4, 4]: ["pair", "small_straight"], [6, 2, 4, 5, 3]: ["small_straight", "large_straight"],
			[5, 5, 5, 5, 1]: ["pair", "three", "four"], [6, 6, 6, 6, 6]: ["pair", "three", "four", "yacht"]}
	var rule_bad := 0
	for v in cases:
		if YachtGame.hands_for(v) != cases[v]:
			rule_bad += 1
			print("YACHT RULE MISMATCH %s -> %s (want %s)" % [v, YachtGame.hands_for(v), cases[v]])
	print("YACHT rules: %d cases, %d mismatches" % [cases.size(), rule_bad])
	st.on_action()
	await get_tree().create_timer(1.0).timeout
	st.switch_variant(1)
	await get_tree().create_timer(0.25).timeout
	await _shot(dir, "y0_switching")
	await get_tree().create_timer(1.0).timeout
	var y := st.yacht
	print("YACHT now %s, row %s, chosen %s, buy-in %s, show_panel %s" % [st.variant, y.owned_kinds(), y.chosen_kinds(), y.buy_in(), st.show_panel()])
	await _shot(dir, "y1_yacht_start")
	# click a 6th die in the row (through the real pick): it replaces the one chosen first
	var hit := world.pick(_to_viewport(_to_screen(y.to_global(y._row[5].die.position))))
	st.on_clicked(hit.collider)
	print("YACHT clicked die 6 -> chosen %s" % [y.chosen])
	st.on_clicked(hit.collider)          # and again: back to 4 chosen, Roll refused
	print("YACHT clicked it again -> %d chosen, can roll %s" % [y.chosen.size(), y.can_roll()])
	await _shot(dir, "y2_four_chosen")
	y.choose(0)
	# a plain round: no Re-Rolls, no locks
	var c0: float = GameState.currencies.cash
	var cb0 := GameState.get_currency("cardboard")
	y.roll()
	await get_tree().create_timer(0.35).timeout
	await _shot(dir, "y3_rolling")
	await _yacht_wait(y)
	print("YACHT rolled %s -> lit %s, cash %+.0f, in round %s" % [y.last_values, y.claimable, GameState.currencies.cash - c0, y.in_round])
	await _shot(dir, "y4_result")
	if not y.claimable.is_empty():
		var best: String = y.claimable[-1]
		y.toggle_lock(0)                 # no 9 of Swords: nothing happens
		print("YACHT lock with none: locked %s" % [y.locked])
		y._hand_buttons[best].pressed.emit()
		print("YACHT took %s: cardboard %+.0f (want %+.0f), in round %s, dice back %s" % [best,
				GameState.get_currency("cardboard") - cb0, YachtGame.hand_pay(best), y.in_round, y._dice.is_empty()])
		await get_tree().create_timer(0.3).timeout
		await _shot(dir, "y5_scored")
	# 9 of Hearts and 9 of Swords, two copies each
	for c in ["9_clubs", "9_clubs", "9_swords", "9_swords", "9_spades", "9_spades"]:
		GameState.add_card(c)
	await get_tree().create_timer(0.3).timeout
	print("YACHT with the 9s: rerolls %d, locks %d, payout x%s, Yacht pays %s" % [y.max_rerolls(), y.max_locks(),
			GameState.stat("yacht", "payout_mult"), YachtGame.hand_pay("yacht")])
	await _shot(dir, "y6_nines")
	y.roll()
	await _yacht_wait(y)
	# lock two dice by clicking them in the tray; a third is refused
	for i in 3:
		var h := world.pick(_to_viewport(_to_screen(y.to_global(y._dice[i].position))))
		if h.get("collider"):
			st.on_clicked(h.collider)
	var kept := {}
	for i in y.locked:
		kept[i] = [y._dice[i].position, y.last_values[i]]
	print("YACHT rolled %s, clicked 3 tray dice -> locked %s, rerolls left %d" % [y.last_values, y.locked, y.rerolls_left])
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "y7_locked")
	y._reroll_button.pressed.emit()
	await get_tree().create_timer(0.35).timeout
	await _shot(dir, "y8_rerolling")
	await _yacht_wait(y)
	var still := true
	for i in kept:
		if y._dice[i].position.distance_to(kept[i][0]) > 0.0005 or y.last_values[i] != kept[i][1]:
			still = false
	print("YACHT re-rolled -> %s, locked dice stayed put %s, rerolls left %d, lit %s" % [y.last_values, still, y.rerolls_left, y.claimable])
	await _shot(dir, "y9_rerolled")
	y.toggle_lock(y.locked[0])           # unlock one
	print("YACHT unlocked one -> locked %s" % [y.locked])
	y.reroll()
	await _yacht_wait(y)
	print("YACHT second re-roll -> %s, rerolls left %d, lit %s, can reroll %s" % [y.last_values, y.rerolls_left, y.claimable, y.can_reroll()])
	await _shot(dir, "ya_last_reroll")
	if not y.claimable.is_empty():
		y.claim(y.claimable[-1])
	# bulk: lock the most common value, re-roll the rest, take the best hand
	var n := int(_cmd_arg("rounds")) if _cmd_arg("rounds") != "" else 30
	var bad := 0
	var tally := {}
	for r in n:
		var cash0: float = GameState.currencies.cash
		var card0 := GameState.get_currency("cardboard")
		var cost := 0.0
		for c in y.buy_in():
			if c[0] == "cash":
				cost += float(c[1])
		y.roll()
		await _yacht_wait(y)
		while y.can_reroll() and not ("full_house" in y.claimable or "four" in y.claimable or "large_straight" in y.claimable):
			var counts := {}
			for v in y.last_values:
				counts[v] = int(counts.get(v, 0)) + 1
			var top := 0
			for v in counts:
				if counts[v] > int(counts.get(top, 0)):
					top = v
			for i in y.locked.duplicate():
				y.toggle_lock(i)
			for i in y.last_values.size():
				if y.last_values[i] == top and counts[top] >= 2:
					y.toggle_lock(i)
			y.reroll()
			await _yacht_wait(y)
		var got := "none"
		if not y.claimable.is_empty():
			got = y.claimable[-1]
			y.claim(got)
		tally[got] = int(tally.get(got, 0)) + 1
		var want_card := 0.0 if got == "none" else GameState.stat("yacht", "hand_" + got) * 3.0   # 2 Nines of Spades
		if absf(GameState.currencies.cash - cash0 + cost) > 0.001 or absf(GameState.get_currency("cardboard") - card0 - want_card) > 0.001 \
				or y.in_round or YachtGame.hands_for(y.last_values) != ([] if got == "none" else YachtGame.hands_for(y.last_values)):
			bad += 1
			print("YACHT MISMATCH round %d: %s got %s" % [r, y.last_values, got])
	print("YACHT BULK %d rounds (2 Re-Rolls, 2 Locks, Payout x3): best hands %s, mismatches %d" % [n, tally, bad])
	await _shot(dir, "yz_after_bulk")
	get_tree().quit()


func _yacht_wait(y: YachtGame) -> void:
	var t := 0
	while (y.rolling or t < 3) and t < 900:
		await get_tree().process_frame
		t += 1


## Bones and Game Variants:  godot -- --bonestest=<folder>   (Play (DEBUG) start, never saves)
func _run_bones_test(dir: String) -> void:
	GameState._nosave_arg = true
	DirAccess.make_dir_recursive_absolute(dir)
	_start_game(true)
	GameState.saving_enabled = false
	GameState.add_currency("cash", 1000)
	GameState.add_card("6_hearts")       # Dice, with one die
	GameState.add_card("k_hearts")       # Bones
	await get_tree().create_timer(1.2).timeout
	var idx := world.stations.find(world.stations.filter(func(s): return s.game_id == "dice")[0])
	world.go_to(idx)
	await get_tree().create_timer(1.2).timeout
	var st: DiceStation = world.current_station()
	print("BONES variants ", st.variants(), " current ", st.variant)
	# dialogue at the table: out of his head
	GameState.debug = false
	bubble.say(["The suit of strength. Power. If you're looking for bigger payouts, grab some Spades."])
	await get_tree().create_timer(0.18).timeout
	await _shot(dir, "d1_head_flying")
	await get_tree().create_timer(0.8).timeout
	await _shot(dir, "d2_head_settled")
	bubble.advance()
	_toggle(Mode.SHOP)
	await get_tree().create_timer(0.6).timeout
	bubble.say(["Short one."])
	await get_tree().create_timer(0.9).timeout
	await _shot(dir, "d3_shop_line")
	bubble.stop()
	_toggle(Mode.SHOP)
	await get_tree().create_timer(0.5).timeout
	GameState.debug = true
	st.on_action()                       # lean in - no Choose Dice menu any more
	await get_tree().create_timer(1.0).timeout
	print("BONES lean in: focused %s" % st.focused)
	await _shot(dir, "b1_dice_focus_arrows")
	st.switch_variant(1)
	await get_tree().create_timer(0.22).timeout
	await _shot(dir, "b2_switching")
	await get_tree().create_timer(0.9).timeout
	await _shot(dir, "b3_bones_one_die")
	GameState.debug = false              # so his line can show
	var shown := bubble.lines_shown
	st.bones.roll()                      # click the tray with one die
	await get_tree().create_timer(0.2).timeout
	await _shot(dir, "b4a_line_from_top")
	await get_tree().create_timer(1.0).timeout
	print("BONES one die: talking %s, lines %d" % [bubble.is_talking(), bubble.lines_shown - shown])
	await _shot(dir, "b4_one_die_line")
	bubble.stop()
	st.bones.roll()
	await get_tree().create_timer(0.5).timeout
	print("BONES one die again: talking %s, lines %d" % [bubble.is_talking(), bubble.lines_shown - shown])
	bubble.stop()
	GameState.debug = true
	for id in ["6_spades", "6_hearts", "6_cups", "6_cups", "6_diamonds", "6_clubs", "6_wands"]:
		GameState.add_card(id)
	await get_tree().create_timer(0.5).timeout
	var b := st.bones
	var row_kinds: Array = b._row.map(func(r): return r.kind)
	var uniq := {}
	for k in row_kinds:
		uniq[k] = true
	print("BONES row ", row_kinds, " chosen ", b.chosen_kinds(), " - one per suit: %s (hearts dice %d, cups dice %d)" % [
			uniq.size() == row_kinds.size(), DiceMenu.available("hearts"), DiceMenu.available("cups")])
	b.choose(3)                          # swap one for the diamonds die
	print("BONES after choosing #3: ", b.chosen_kinds(), " buy-in ", b.buy_in())
	b.choose(5)                          # the Cups die: 1 Glass
	await get_tree().create_timer(0.2).timeout
	await _shot(dir, "b5b_minor_tag")
	b.choose(3)
	b.choose(1)
	print("BONES back to ", b.chosen_kinds())
	await _shot(dir, "b5_row")
	# real clicks: the tray rolls, the lever cashes out
	var tray_hit := world.pick(_to_viewport(_to_screen(st.to_global(BonesGame.TRAY_POS + Vector3(0.1, 0.02, 0)))))
	print("BONES click tray -> ", tray_hit.get("owner"), " tray meta ", tray_hit.get("collider") and tray_hit.collider.has_meta("tray"))
	st.on_clicked(tray_hit.collider)
	await get_tree().create_timer(0.1).timeout
	print("BONES tray click rolled: ", b.rolling)
	while b.rolling:
		await get_tree().process_frame
	await get_tree().create_timer(0.35).timeout
	await _shot(dir, "c1_counter_spinning")
	await get_tree().create_timer(0.9).timeout
	await _shot(dir, "c2_counter_settled")
	print("BONES counter shows %s for bank %d (last %s)" % [b.counter.shown(), int(b.bank), b.last_values])
	if b.in_run:
		var lever_hit := world.pick(_to_viewport(_to_screen(b.counter.lever.to_global(Vector3(0.012, 0.16, 0)))))
		print("BONES click lever -> lever meta ", lever_hit.get("collider") and lever_hit.collider.has_meta("lever"))
		var c0: float = GameState.currencies.cash
		var bk := b.bank
		st.on_clicked(lever_hit.collider)
		await get_tree().create_timer(0.25).timeout
		await _shot(dir, "c3_lever_down")
		await get_tree().create_timer(0.6).timeout
		await _shot(dir, "c4_wheels_cascading")
		await get_tree().create_timer(1.3).timeout
		await _shot(dir, "c5_lever_back")
		print("BONES lever paid %.0f (bank %.0f), counter %s, lever angle %.2f" % [GameState.currencies.cash - c0, bk, b.counter.shown(), b.counter.lever.rotation.x])
	# locks: no rolling while the counter resets; no lever during a roll; the bulb follows the bank
	GameState.add_currency("cash", 0)
	var bulb_log := []
	b.roll()
	b.pull_lever()                        # mid-roll: must do nothing
	bulb_log.append("lever mid-roll moved %s" % b.counter.is_lever_moving())
	while b.rolling:
		await get_tree().process_frame
	await get_tree().create_timer(1.1).timeout
	bulb_log.append("after roll bank %d bulb %s" % [int(b.bank), b.counter.is_bulb_lit()])
	if b.in_run:
		b.pull_lever()
		await get_tree().create_timer(0.3).timeout
		b.roll()                          # during the cash-out: must not roll
		bulb_log.append("roll during cash-out rolled %s, bulb %s" % [b.rolling, b.counter.is_bulb_lit()])
		await get_tree().create_timer(1.2).timeout
		bulb_log.append("at 1.5 s bulb %s lever %.2f" % [b.counter.is_bulb_lit(), b.counter.lever.rotation.x])
		await get_tree().create_timer(0.5).timeout
		bulb_log.append("at 2.0 s bulb %s lever %.2f shows %s resetting %s" % [b.counter.is_bulb_lit(),
				b.counter.lever.rotation.x, b.counter.shown(), b.counter.resetting])
	# force a bust to watch the flash
	b.in_run = true
	b.bank = 25
	b.counter.show_value(25, false)
	b.counter.bust()
	var flashes := 0
	var was: bool = b.counter.is_bulb_lit()
	var t0 := Time.get_ticks_msec()
	var shot_done := false
	while b.counter.resetting:
		if b.counter.is_bulb_lit() != was:
			flashes += 1
			was = not was
		if not shot_done and Time.get_ticks_msec() - t0 > 300:
			b.roll()
			bulb_log.append("roll during bust rolled %s" % b.rolling)
			await _shot(dir, "c6_bust_flash")
			shot_done = true
		await get_tree().process_frame
	bulb_log.append("bust: %d bulb changes in %d ms, bulb now %s, shows %s" % [flashes, Time.get_ticks_msec() - t0,
			b.counter.is_bulb_lit(), b.counter.shown()])
	b.in_run = false
	b.bank = 0
	for line in bulb_log:
		print("BONES ", line)
	# play: roll until bust or 5 banked rolls, check the bank; then pay out
	var bad := 0
	var runs := 0
	var busts := 0
	var paid_total := 0.0
	for r in 30:
		var cash0: float = GameState.currencies.cash
		var bank0 := b.bank
		while b.counter.resetting:        # rolls wait for a cash-out / bust to finish
			await get_tree().process_frame
		var cash0b: float = GameState.currencies.cash
		var was_run := b.in_run
		b.roll()
		while b.rolling:
			await get_tree().process_frame
		var tot: int = b.last_values.reduce(func(a, v): return a + v, 0)
		var buy := 0.0 if was_run else float(b.buy_in().filter(func(c): return c[0] == "cash").map(func(c): return c[1]).reduce(func(a, v): return a + v, 0.0))
		var want_bank := 0.0 if tot == 7 else bank0 + tot
		if not is_equal_approx(b.bank, want_bank) or not is_equal_approx(GameState.currencies.cash, cash0b - buy):
			bad += 1
		if r == 1:
			await _shot(dir, "b6_rolled")
		if tot == 7:
			busts += 1
			if busts == 1:
				await _shot(dir, "b7_bust")
		elif b.in_run and (r % 4 == 3):
			var c1: float = GameState.currencies.cash
			var bk := b.bank
			b.payout()
			paid_total += bk
			runs += 1
			if not is_equal_approx(GameState.currencies.cash, c1 + bk):
				bad += 1
			if runs == 1:
				await get_tree().create_timer(0.3).timeout
				await _shot(dir, "b8_paid")
	await get_tree().create_timer(2.0).timeout
	print("BONES 30 rolls: %d mismatches, %d busts, %d payouts ($%.0f); counter %s for bank %d" % [bad, busts, runs,
			paid_total, b.counter.shown(), int(b.bank)])
	# leave with Bones active -> the table shows Bones; then back to Dice, with a run still open
	var tries := 0
	while not (b.in_run and b.bank > 0.0) and tries < 20:
		while b.counter.resetting or b.rolling:
			await get_tree().process_frame
		b.roll()
		while b.rolling:
			await get_tree().process_frame
		tries += 1
	var open_bank := b.bank
	var cash_open: float = GameState.currencies.cash
	st.leave_focus()
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "b9_table_bones")
	print("BONES on the table after leaving: ", st.variant, "  saved flag ", GameState.flags.get("dice_variant"),
			"  panel title ", st.display_name())
	st.enter_focus()
	await get_tree().create_timer(0.8).timeout
	st.switch_variant(-1)
	print("BONES switched away mid-run: bank $%.0f paid %s, in run %s, bank now %.0f, counter %s, bulb %s, dice in tray %d" % [
			open_bank, is_equal_approx(GameState.currencies.cash, cash_open + open_bank), b.in_run, b.bank,
			b.counter.shown(), b.counter.is_bulb_lit(), b._dice.size()])
	await get_tree().create_timer(1.0).timeout
	print("BONES back to: ", st.variant, "  bones parked y ", st.bones.position.y)
	await _shot(dir, "b10_back_to_dice")
	# the Dice tray after coming back from Bones: dice in their places, choosable, and a roll finishes
	var worst_home := 0.0
	for sl in st._slots:
		worst_home = maxf(worst_home, sl.die.global_position.distance_to(st._base.global_transform * (sl.home + Vector3(0, DiceStation.LIFT if sl.on else 0.0, 0))))
	st.set_all_chosen(false)
	st.toggle(0)
	var chose: bool = st._slots[0].on
	st.press_button()
	var waited := 0.0
	while (st.rolling or st.phase != DiceStation.Phase.RESULT) and waited < 15.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	var in_tray := st._dice.all(func(d): return absf(d.position.x - DiceStation.TRAY_POS.x) < DiceStation.TRAY_W / 2 + 0.01)
	print("BONES->DICE: furthest die from its place %.4f, toggle works %s, roll finished %s in %.1fs, in tray %s" % [
			worst_home, chose, st.phase == DiceStation.Phase.RESULT, waited, in_tray])
	st.press_button()
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()


func _run_ui_test(dir: String) -> void:
	GameState._nosave_arg = true
	GameState.saving_enabled = false
	Settings._locked = true   # don't touch the real settings file
	DirAccess.make_dir_recursive_absolute(dir)
	_show_title()
	await get_tree().create_timer(1.2).timeout
	await _shot(dir, "ui_1_title")
	_title.options_pressed.emit()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "ui_2_options")
	for m in ["windowed", "fullscreen", "borderless"]:
		Settings.set_option("display_mode", m)
		await get_tree().create_timer(1.0).timeout
		print("MODE %s -> window mode %d, size %s, borderless flag %s, screen %s" % [m, DisplayServer.window_get_mode(),
				DisplayServer.window_get_size(), DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS),
				DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())])
	await _shot(dir, "ui_3_options_borderless")
	Settings.set_option("pixel_size", 2)
	await get_tree().create_timer(0.3).timeout
	print("PIXEL shrink ", view_container.stretch_shrink, " subviewport ", $ViewContainer/SubViewport.size)
	Settings.set_option("pixel_size", 3)
	(_ui_root.find_children("*", "OptionsMenu", true, false)[0] as OptionsMenu).closed.emit()
	_title.debug_pressed.emit()
	await get_tree().create_timer(1.5).timeout
	await get_tree().create_timer(1.0).timeout
	_open_pause_menu()
	await get_tree().create_timer(0.4).timeout
	await _shot(dir, "ui_4_pause")
	get_tree().quit()


## New Game's opening, start to finish, with a shot at each beat.
func _intro_test(dir: String) -> void:
	GameState.start_fresh(false)
	GameState.playing = true
	print("NEW GAME cash %s blood %s cardboard %s, stations %d" % [GameState.get_currency("cash"),
			GameState.get_currency("blood"), GameState.get_currency("cardboard"), world.stations.size()])
	_play_intro()
	await get_tree().create_timer(1.6).timeout
	await _shot(dir, "0a_dark_empty_table")
	while not bubble.is_talking():
		await get_tree().process_frame
	await get_tree().create_timer(1.8).timeout
	await _shot(dir, "0b_he_arrives")
	for i in 3:
		bubble.advance()
		await get_tree().create_timer(1.8).timeout
	bubble.advance()                       # "So be it" -> he places The Fool
	while not bubble.is_talking():
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "0c_for_the_querent")
	bubble.advance()
	await get_tree().create_timer(1.2).timeout
	await _shot(dir, "0d_the_fool_italic")
	bubble.advance()
	while not is_instance_valid(_intro_embark):
		await get_tree().process_frame
	await get_tree().create_timer(1.2).timeout
	await _shot(dir, "0e_held_embark")
	print("BEFORE EMBARK: owns Fool %s, stations %d" % [GameState.get_copies("major_00"), world.stations.size()])
	_embarked.emit()
	await get_tree().create_timer(1.3).timeout
	await _shot(dir, "0f_collection_bottom")
	await get_tree().create_timer(0.8).timeout
	await _shot(dir, "0g_fool_added")
	while forced_hover_card != "major_00":
		await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout
	await _shot(dir, "0g2_forced_hover")
	print("FORCED hover on %s, panel shown %s, tray locked %s" % [forced_hover_card, is_instance_valid(_tip), _tray_locked])
	while _tray_locked:
		await get_tree().process_frame
	print("AFTER: owns Fool %s, row %d of %d, stations %d, mode %s" % [GameState.get_copies("major_00"),
			collection._row_index, collection.max_row(), world.stations.size(), Mode.keys()[mode]])
	_set_mode(Mode.TABLE)
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "0h_coin_on_table")
	await _new_game_pack_test(dir)


## New Game shop: only Basic and Major Arcana; a Basic Pack with no suits collected yet plays a New Suit
## scene for each new suit, and unlocks those suits' packs.
func _new_game_pack_test(dir: String) -> void:
	_set_mode(Mode.SHOP)
	await get_tree().create_timer(1.0).timeout
	await _shot(dir, "0i_shop_start")
	print("SHOP at start: ", GameState.unlocked_packs, " cash ", GameState.get_currency("cash"))
	shop._buy("basic")
	var cards: Array = shop._slots.map(func(st): return st.id)
	var suits := {}
	for id in cards:
		suits[Data.card(id).suit] = true
	await get_tree().create_timer(0.5).timeout
	await _shot(dir, "0j_pack_face_down")
	# flip the first by hand, the rest with Reveal All
	shop._flip(shop._slots[0])
	var shots := 0
	var revealing_all := false
	while true:
		if shop.scene_active and bubble.is_talking():
			await get_tree().create_timer(1.8).timeout
			if shots == 0:
				await _shot(dir, "0k_new_suit_scene")
			shots += 1
			bubble.advance()
			await get_tree().create_timer(0.6).timeout
			if shots == 1:
				await _shot(dir, "0l_continue")
			shop.press_continue()
		elif not shop._busy:
			if shop._slots.all(func(st): return st.revealed):
				break
			if not revealing_all:
				revealing_all = true
				shop._reveal_all()
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	await _shot(dir, "0m_pack_revealed")
	print("PACK %s -> new suits %s, scenes played %d, packs now %s" % [cards, suits.keys(), shop.scenes_played,
			GameState.unlocked_packs])
	shop._done_btn.pressed.emit()
	await get_tree().create_timer(0.3).timeout
	await _shot(dir, "0n_shop_after")
	_set_mode(Mode.TABLE)


func _fake_click() -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	return e


func _shot(dir: String, name_: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(name_ + ".png"))
	print("shot ", name_)
