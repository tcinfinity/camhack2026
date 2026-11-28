extends Mission
## Run mission. STUB: Worker B replaces this. Press Space to finish.


func _ready() -> void:
	Link.reset(Tuning.RUN_DELAY_START)
	HUD.clear()
	HUD.set_mode("run")
	HUD.notify("RUN (stub)", "info", 5.0, "press Space to finish")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary"):
		finish({"stub": true})
