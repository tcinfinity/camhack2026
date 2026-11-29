extends Label
## The hub's "NEXT: …" line (CB-003 §7.2). Instance story/NextGoal.tscn anywhere;
## it only reads StoryDirector.next_goal() and hides when there is none, and in
## --demo once the run is done: the demo never moves the goal on.

const SIZE := 17


func _init() -> void:
	add_theme_font_override("font", HudStyle.font("medium", SIZE))
	add_theme_font_size_override("font_size", SIZE)
	add_theme_color_override("font_color", HudStyle.AMBER)
	HudStyle.floating(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_refresh()


## Polled: the goal also changes without a chapter starting (landing, the finale).
func _process(_delta: float) -> void:
	_refresh()


func _refresh() -> void:
	var goal := StoryDirector.next_goal()
	if goal != text:
		text = goal
	visible = goal != "" and not (GameState.demo_mode and GameState.results.has("run"))
