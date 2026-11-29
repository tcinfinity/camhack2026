extends Control
## Hazards coming from behind the camera (the encounter's reverse): arrows over
## the bottom of each threatened lane, pointing up into the shot, with what to do.

const COLOR := Color("ff5a4a")
const JUMP := Color("ffb03a")
const Y := 0.775               # of the screen's height: clear of the subtitle
const HALF_W := 46.0
const LANE_SPREAD := 0.13      # lane spacing, of the screen's width

var list: Array[Dictionary] = []   # ChaseEncounterRules.warnings()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_list(warnings: Array[Dictionary]) -> void:
	list = warnings
	queue_redraw()


func _draw() -> void:
	var font := HudStyle.font("caps_bold", 18)
	for w in list:
		var lane: int = w["lane"]
		var x := size.x * (0.5 + (lane - (Tuning.RUN_LANES - 1) * 0.5) * LANE_SPREAD)
		var jump: bool = w["type"] == "crack"
		var color := JUMP if jump else COLOR
		var pulse := 0.65 + 0.35 * sin(Link.now * TAU * 3.0)
		for i in 3:   # chevrons climbing into the shot
			var y := size.y * Y - i * 18.0
			draw_polyline(PackedVector2Array([Vector2(x - HALF_W, y + 16.0), Vector2(x, y),
				Vector2(x + HALF_W, y + 16.0)]), Color(color, pulse * (1.0 - i * 0.25)), 7.0, true)
		var text := "%s %.1f s" % ["JUMP" if jump else "ROCK", w["seconds"]]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		HudStyle.draw_text(self, font, Vector2(x - width * 0.5, size.y * Y + 40.0), text, 18, color)
