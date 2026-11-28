extends Mission
## Mining mission. STUB: Worker C replaces this. Press Space to finish.


func _ready() -> void:
	Link.reset(Tuning.MINING_DELAY)
	HUD.clear()
	HUD.set_mode("mining")
	HUD.notify("MINING (stub)", "info", 5.0, "press Space to finish")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary"):
		finish({"stub": true})
