extends Node
## Player options (screen for now). Kept in user://settings.cfg, separate from the game save,
## so test runs (--nosave) still remember them.

signal changed

const PATH := "user://settings.cfg"
const MODES := ["borderless", "fullscreen", "windowed"]
const MODE_NAMES := {"borderless": "Borderless window", "fullscreen": "Fullscreen", "windowed": "Windowed"}
const WINDOW_SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const FPS_LIMITS := [0, 30, 60, 120, 144, 165, 240]
## How many screen pixels make one game pixel (the SubViewportContainer's stretch_shrink).
const PIXEL_SIZES := {2: "Fine", 3: "Classic", 4: "Chunky"}

var display_mode := "borderless"
var window_size := Vector2i(1280, 720)
var screen := -1          # -1 = the screen the game opened on
var vsync := true
var max_fps := 0
var pixel_size := 3

## Screenshot tests keep a fixed 1280x720 window and never write settings.
var _locked := false


func _ready() -> void:
	_locked = Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--shots="))
	if _locked:
		display_mode = "windowed"
	else:
		_load()
	apply()


func _load() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	display_mode = str(c.get_value("screen", "display_mode", display_mode))
	if display_mode not in MODES:
		display_mode = "borderless"
	window_size = c.get_value("screen", "window_size", window_size)
	screen = int(c.get_value("screen", "screen", screen))
	vsync = bool(c.get_value("screen", "vsync", vsync))
	max_fps = int(c.get_value("screen", "max_fps", max_fps))
	pixel_size = clampi(int(c.get_value("screen", "pixel_size", pixel_size)), 2, 4)


func save() -> void:
	if _locked:
		return
	var c := ConfigFile.new()
	c.set_value("screen", "display_mode", display_mode)
	c.set_value("screen", "window_size", window_size)
	c.set_value("screen", "screen", screen)
	c.set_value("screen", "vsync", vsync)
	c.set_value("screen", "max_fps", max_fps)
	c.set_value("screen", "pixel_size", pixel_size)
	c.save(PATH)


## Change one option by name, apply it and save.
func set_option(key: String, value: Variant) -> void:
	set(key, value)
	apply()
	save()
	changed.emit()


func apply() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var scr := screen if screen >= 0 and screen < DisplayServer.get_screen_count() else DisplayServer.window_get_current_screen()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = max_fps
	match display_mode:
		"borderless":
			# Godot's FULLSCREEN is a borderless window covering the screen (alt-tab friendly).
			_leave_fullscreen_if_on_other_screen(scr)
			DisplayServer.window_set_current_screen(scr)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"fullscreen":
			_leave_fullscreen_if_on_other_screen(scr)
			DisplayServer.window_set_current_screen(scr)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var usable := DisplayServer.screen_get_usable_rect(scr)
			var sz := Vector2i(mini(window_size.x, usable.size.x), mini(window_size.y, usable.size.y))
			DisplayServer.window_set_size(sz)
			DisplayServer.window_set_position(usable.position + (usable.size - sz) / 2)


func _leave_fullscreen_if_on_other_screen(scr: int) -> void:
	# A fullscreen window can't change screens; drop to windowed first.
	if DisplayServer.window_get_current_screen() != scr and DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


## Window sizes that fit the screen the game is on.
func fitting_sizes() -> Array:
	var usable := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var out := WINDOW_SIZES.filter(func(s): return s.x <= usable.x and s.y <= usable.y)
	return out if not out.is_empty() else [WINDOW_SIZES[0]]
