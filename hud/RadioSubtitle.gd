extends VBoxContainer
## Bottom centre (design 06), no box: an amber "HOUSTON · RECEIVED x.xs LATE"
## tag and the line under it. Fed by Link.radio_arrived, so it is always late.
## Owner: A (restyle: D).

const WIDTH := 820.0
const BOTTOM := 44.0
const FADE_S := 0.4

var _tag: Label
var _line: Label
var _ttl := 0.0


func _init() -> void:
	add_theme_constant_override("separation", 2)
	custom_minimum_size.x = WIDTH
	_tag = HudStyle.text("", 13, HudStyle.AMBER, "caps_bold")
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.uppercase = false  # keeps the lower-case s in "2.3s"
	add_child(_tag)
	_line = HudStyle.text("", 21, HudStyle.TEXT)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# An autowrapped label needs a fixed width, or its minimum height explodes.
	_line.custom_minimum_size.x = WIDTH
	add_child(_line)
	HudStyle.ignore_mouse(self)
	visible = false


func show_line(text: String, lateness: float) -> void:
	_tag.text = "%s · RECEIVED %.1fs LATE" % [Strings.MISSION_CONTROL, lateness]
	_line.text = "“%s”" % text
	_ttl = 2.5 + 0.055 * text.length()
	modulate.a = 1.0
	visible = true
	_place.call_deferred()


func clear() -> void:
	_ttl = 0.0
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_ttl -= delta
	if _ttl <= 0.0:
		modulate.a = maxf(modulate.a - delta / FADE_S, 0.0)
		if modulate.a <= 0.0:
			visible = false


func _place() -> void:
	var parent := get_parent_control()
	if parent == null:
		return
	size = get_combined_minimum_size()
	position = Vector2((parent.size.x - size.x) * 0.5, parent.size.y - BOTTOM - size.y)
