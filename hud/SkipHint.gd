class_name SkipHint
extends Control
## "This can be skipped": a faint Enter keycap and SKIP, bottom right, above the
## HUD's bottom line and clear of the centred subtitles. Add one as a child of
## whatever can be skipped, keep can_skip true while it can, and take the key
## with SkipHint.pressed().

const DELAY_S := 1.0
const FADE_S := 0.5
const ALPHA := 0.6          # faint
const SIZE := Vector2(124.0, 34.0)
const BOTTOM := 70.0        # screen bottom to the hint's bottom edge
const CAP := Vector2(40.0, 32.0)

var can_skip := false
var delay_s := DELAY_S      # of being skippable before it fades in
var _age := 0.0


## A skip: a fresh press of Enter. Shift+Enter is the dev skip (Debug).
static func pressed(event: InputEvent) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and not key.shift_pressed \
			and (key.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] or key.keycode in [KEY_ENTER, KEY_KP_ENTER])


func _init() -> void:
	name = "SkipHint"
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_right = -HudStyle.INSET
	offset_left = offset_right - SIZE.x
	offset_bottom = -BOTTOM
	offset_top = offset_bottom - SIZE.y
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0


func _process(delta: float) -> void:
	advance(delta)


func advance(dt: float) -> void:
	_age = _age + dt if can_skip else 0.0
	var to := 1.0 if _age >= delay_s else 0.0
	modulate.a = move_toward(modulate.a, to, dt / FADE_S)


func _draw() -> void:
	var colour := Color(HudStyle.TEXT, ALPHA)
	var cap := Rect2(Vector2(0.0, (SIZE.y - CAP.y) * 0.5), CAP)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.0, 0.0, 0.0, 0.35)
	box.border_color = colour
	box.set_border_width_all(2)
	box.border_width_bottom = 4  # the side of the key
	box.set_corner_radius_all(6)
	draw_style_box(box, cap)
	# The return arrow: down the right, along to the left, with a head.
	var c := cap.get_center() + Vector2(0.0, -1.0)
	var tip := c + Vector2(-10.0, 4.0)
	draw_polyline([c + Vector2(9.0, -8.0), c + Vector2(9.0, 4.0), tip], colour, 2.0, true)
	draw_polyline([tip + Vector2(6.0, -5.0), tip, tip + Vector2(6.0, 5.0)], colour, 2.0, true)
	HudStyle.draw_text(self, HudStyle.font("caps_bold", HudStyle.LABEL), Vector2(CAP.x + 12.0, 23.0),
			"SKIP", HudStyle.LABEL, colour)
