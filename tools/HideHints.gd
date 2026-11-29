extends Node
## For recordings: takes the key hints ("PRESS ESC", "TAB SKIP", "SKIP") off the
## picture and mutes the game's music, so the video lays one soundtrack across
## its cuts. Owner: release-media.


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000   # after whatever shows them


func _process(_delta: float) -> void:
	var music := AudioServer.get_bus_index("Music")
	if music >= 0:
		AudioServer.set_bus_mute(music, true)
	var menu: Node = Controls.settings_menu
	if menu != null and menu.hint != null:
		menu.hint.visible = false
	for node: Node in get_tree().root.find_children("*", "", true, false):
		if node is SkipHint or (node is Label and node.text == "TAB  SKIP"):
			node.visible = false
