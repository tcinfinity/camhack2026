extends Node
## Registers the input actions in code, so project.godot never needs merging.
## Actions: move_up, move_down, move_left, move_right, primary, use_powerup.
## Also owns the Esc settings menu (SettingsMenu), so it is there in every scene.

const ACTIONS := {
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"primary": [KEY_SPACE],
	"use_powerup": [KEY_E],
}


func _enter_tree() -> void:
	for action: String in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


## The Esc pause menu with graphics and frame-rate settings.
var settings_menu: SettingsMenu


func _ready() -> void:
	settings_menu = SettingsMenu.new()
	add_child(settings_menu)
