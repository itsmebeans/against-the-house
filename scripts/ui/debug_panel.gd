class_name DebugPanel
extends PanelContainer
## F1 in debug builds. Testing shortcuts - not part of the game.

signal reload_requested


func _ready() -> void:
	visible = false
	UiKit.anchor(self, 1.0, 0.0, Vector2(-UiKit.SAFE_RIGHT, UiKit.SAFE_TOP), Control.GROW_DIRECTION_BEGIN)
	var v := VBoxContainer.new()
	add_child(v)
	v.add_child(UiKit.label("DEBUG  (F1)", 16, UiKit.BAD))
	var rows := [
		["+$100", func(): GameState.add_currency("cash", 100)],
		["+$10,000", func(): GameState.add_currency("cash", 10000)],
		["+10 cardboard", func(): GameState.add_currency("cardboard", 10)],
		["+1 of each meta currency", func():
			for c in ["glass", "steel", "blood", "karma"]:
				GameState.add_currency(c, 1)],
		["Give 1 of every card", func():
			for id in Data.cards:
				if GameState.get_copies(id) == 0:
					GameState.add_card(id)],
		["+1 copy of every 6 (dice)", func():
			for s in Data.SUIT_ORDER:
				GameState.add_card("6_" + s)],
		["Give Judgement (d20)", func(): GameState.add_card("major_20")],
		["Give The World (21)", func(): GameState.add_card("major_21")],
		["Toggle: unlock all locked modifiers", func():
			GameState.flags["unlock_all_modifiers"] = not GameState.flags.get("unlock_all_modifiers", false)],
		["Unlock every pack", func():
			for p in Data.packs:
				GameState.unlock_pack(p)],
		["Unlock every game", func():
			for g in Data.games:
				GameState.unlock_game(g)],
		["Reload spreadsheet data (F5)", func(): reload_requested.emit()],
		["Wipe save + restart", func():
			GameState.delete_save_and_restart()
			get_tree().reload_current_scene()],
	]
	for r in rows:
		v.add_child(UiKit.button(r[0], r[1], 14))


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_F1:
			visible = not visible
		elif ev.keycode == KEY_F5:
			reload_requested.emit()
