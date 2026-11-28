extends Mission
## Launch mission. STUB: Worker B replaces this. Press Space to finish.


func _ready() -> void:
	Link.reset(Tuning.LAUNCH_DELAY_CLIMB)
	HUD.clear()
	HUD.set_mode("launch")
	HUD.notify("LAUNCH (stub)", "info", 5.0, "press Space to finish")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary"):
		finish({"stub": true})
