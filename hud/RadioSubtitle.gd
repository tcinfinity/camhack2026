extends VBoxContainer
## Bottom centre (design 06), no box: an amber "HOUSTON" tag, with ", received
## x.xs late" when the feed is late, and the line under it. Fed by
## Link.radio_arrived.
## Owner: A (restyle: D).

const WIDTH := 700.0  # clear of the in-flight rows and the status block
const BOTTOM := 44.0
const FADE_S := 0.4

## Centre x in the parent; negative = the middle. HUD sets it in mining and dig,
## where the radio sits left of the block editor.
var centre := -1.0
## Narrower column when the space left of the editor is tight (dig).
var width := WIDTH: set = _set_width
var bottom := BOTTOM  # parent bottom to the line's
## A dark plate under the words: the boss fight's shield bubble sits behind them.
var plate := false: set = _set_plate
var _tag: Label
var _line: Label
var _ttl := 0.0


func _init() -> void:
	add_theme_constant_override("separation", 2)
	custom_minimum_size.x = WIDTH
	_tag = HudStyle.text("", HudStyle.LABEL, HudStyle.AMBER, "caps_bold")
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


func _set_width(v: float) -> void:
	width = v
	custom_minimum_size.x = v
	_line.custom_minimum_size.x = v


func _set_plate(on: bool) -> void:
	plate = on
	queue_redraw()


func _draw() -> void:
	if not plate:
		return
	var words := minf(_line.get_theme_font("font").get_string_size(_line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x, width)
	var w := maxf(words, _tag.get_minimum_size().x) + 28.0
	draw_rect(Rect2((size.x - w) * 0.5, -6.0, w, size.y + 12.0), Color(HudStyle.PANEL_BG, 0.78))


func show_line(text: String, lateness: float) -> void:
	_tag.text = Strings.MISSION_CONTROL
	if snappedf(lateness, 0.1) > 0.0:  # a live line is not "0.0s late"
		_tag.text += ", received %.1fs late" % lateness
	_line.text = "“%s”" % text
	_ttl = 2.5 + 0.055 * text.length()
	modulate.a = 1.0
	visible = true
	queue_redraw()
	place.call_deferred()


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


func place() -> void:
	var parent := get_parent_control()
	if parent == null:
		return
	size = get_combined_minimum_size()
	var cx := centre if centre >= 0.0 else parent.size.x * 0.5
	position = Vector2(cx - size.x * 0.5, parent.size.y - bottom - size.y)
