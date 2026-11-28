class_name ThrottleGauge
extends Control
## Crisp liftoff gauge beside the rocket: a vertical bar that fills with the
## DISPLAYED throttle (amber: telemetry) and a green release zone.

const BAR := Rect2(0.0, 30.0, 34.0, 300.0)

var level := 0.0: set = _set_level


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(260.0, 400.0)
	# CB-001 HUD style: floating text with the soft shadow, readable over bright sky.
	var title := HudStyle.text("THROTTLE", HudStyle.LABEL, HudStyle.TEXT, "caps")
	title.position = Vector2(0.0, -4.0)
	add_child(title)
	var hint := HudStyle.text("Hold SPACE\nLet go in the green", 24, HudStyle.TEXT, "medium")
	hint.position = Vector2(BAR.size.x + 18.0, BAR.position.y + BAR.size.y * 0.08)
	add_child(hint)


func _set_level(v: float) -> void:
	level = clampf(v, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(BAR, HudStyle.PANEL_BG)
	var y_of := func(v: float) -> float: return BAR.end.y - v * BAR.size.y
	var g_top: float = y_of.call(Tuning.LAUNCH_GREEN_MAX)
	var g_bottom: float = y_of.call(Tuning.LAUNCH_GREEN_MIN)
	draw_rect(Rect2(BAR.position.x, g_top, BAR.size.x, g_bottom - g_top), Color(HudStyle.GREEN, 0.22))
	var fill_top: float = y_of.call(level)
	var fill := HudStyle.GREEN if LaunchRocket.in_green(level) else HudStyle.AMBER
	draw_rect(Rect2(BAR.position.x + 5.0, fill_top, BAR.size.x - 10.0, BAR.end.y - fill_top), fill)
	draw_line(Vector2(BAR.position.x - 6.0, g_top), Vector2(BAR.end.x + 6.0, g_top), HudStyle.GREEN, 1.0)
	draw_line(Vector2(BAR.position.x - 6.0, g_bottom), Vector2(BAR.end.x + 6.0, g_bottom),
		HudStyle.GREEN, 1.0)
	draw_rect(BAR, HudStyle.BORDER, false, 1.0)
