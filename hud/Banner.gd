extends Control
## One high-priority warning band under the link panel: dark red fill, red
## border, hazard stripes at both ends, bold text, optional big countdown.
## Wipes in horizontally and pulses while active. Owner: A.

const LEVELS := {"warning": 0, "danger": 1, "critical": 2}
const WIDTH := 820.0  # the link panel width
const HEIGHT := 62.0
const TOP := 132.0
const STRIPES := 64.0
const WIPE_S := 0.22
const FADE_S := 0.2
const FILL := Color(0.30, 0.03, 0.04, 0.86)

var text := ""
var level := -1          # -1 = nothing showing
var remaining := -1.0    # countdown seconds, -1 = none
var _t := 0.0
var _fading := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	size = custom_minimum_size
	clip_contents = true
	visible = false


## Returns false when a higher-level banner is already up.
func show_banner(new_text: String, new_level: String, countdown: float) -> bool:
	var lv: int = LEVELS.get(new_level, 0)
	if is_active() and lv < level:
		return false
	text = new_text
	level = lv
	remaining = countdown if countdown > 0.0 else -1.0
	_t = 0.0
	_fading = false
	modulate.a = 1.0
	visible = true
	Audio.sfx("alarm")
	return true


func hide_banner() -> void:
	if is_active():
		_fading = true
		_t = 0.0


func clear() -> void:
	level = -1
	text = ""
	_fading = false
	visible = false


func is_active() -> bool:
	return level >= 0 and not _fading


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if level < 0:
		return
	_t += delta
	if _fading:
		modulate.a = maxf(1.0 - _t / FADE_S, 0.0)
		if modulate.a <= 0.0:
			clear()
		return
	if remaining > 0.0:
		remaining -= delta
		if remaining <= 0.0:
			remaining = 0.0
			hide_banner()
	queue_redraw()


func _draw() -> void:
	# Horizontal wipe from the centre outwards.
	var reveal := clampf(_t / WIPE_S, 0.0, 1.0) if not _fading else 1.0
	reveal = 1.0 - pow(1.0 - reveal, 3.0)
	var w := WIDTH * reveal
	var r := Rect2((WIDTH - w) * 0.5, 0.0, w, HEIGHT)
	var speed := 9.0 if level >= 2 else 5.0
	var pulse := 0.5 + 0.5 * sin(_t * speed)
	draw_rect(r, FILL.lerp(Color(0.45, 0.05, 0.06, 0.9), pulse * 0.5))
	if reveal < 0.98:
		draw_rect(r, HudStyle.RED, false, 1.5)
		return
	_stripes(Rect2(0.0, 0.0, STRIPES, HEIGHT))
	_stripes(Rect2(WIDTH - STRIPES, 0.0, STRIPES, HEIGHT))
	draw_rect(r, Color(HudStyle.RED, 0.7 + 0.3 * pulse), false, 1.5)

	var bold := HudStyle.font("bold")
	var mono := HudStyle.font("mono_bold")
	var has_count := remaining >= 0.0
	var text_w := WIDTH - STRIPES * 2.0 - (130.0 if has_count else 40.0)
	var text_x := STRIPES + 24.0
	var fs := 24
	var tw := bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if not has_count:
		text_x = (WIDTH - minf(tw, text_w)) * 0.5
	draw_string(bold, Vector2(text_x, HEIGHT * 0.5 + 9.0), text, HORIZONTAL_ALIGNMENT_LEFT, text_w, fs, HudStyle.TEXT)
	if has_count:
		var count := "%d" % ceili(remaining) if remaining >= 1.0 else "%.1f" % remaining
		draw_string(mono, Vector2(WIDTH - STRIPES - 120.0, HEIGHT * 0.5 + 14.0), count,
				HORIZONTAL_ALIGNMENT_RIGHT, 100.0, 38, HudStyle.RED.lerp(HudStyle.TEXT, pulse * 0.4))


func _stripes(area: Rect2) -> void:
	var clip := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end,
			Vector2(area.position.x, area.end.y)])
	var step := 14.0
	var x := area.position.x - HEIGHT
	while x < area.end.x:
		var band := PackedVector2Array([
			Vector2(x, HEIGHT), Vector2(x + step * 0.5, HEIGHT),
			Vector2(x + step * 0.5 + HEIGHT, 0.0), Vector2(x + HEIGHT, 0.0)])
		for poly in Geometry2D.intersect_polygons(band, clip):
			draw_colored_polygon(poly, Color(HudStyle.RED, 0.85))
		x += step
