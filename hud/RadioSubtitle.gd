extends PanelContainer
## Bottom centre: amber "HOUSTON · +x.x s" tag (how late the line arrived) and
## the line. Fed by Link.radio_arrived, so it is always late. Owner: A.

const WIDTH := 760.0
const BOTTOM := 40.0
const FADE_S := 0.4

var _tag: Label
var _line: Label
var _ttl := 0.0


func _init() -> void:
	var sb := HudStyle.panel(HudStyle.BORDER, HudStyle.PANEL_BG, 0.0)
	sb.set_border_width_all(0)
	sb.border_width_left = 2
	sb.border_color = HudStyle.AMBER
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size.x = WIDTH
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	add_child(row)
	_tag = HudStyle.label("", 11, HudStyle.AMBER, "caps")
	_tag.custom_minimum_size.x = 150.0
	_tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_tag.custom_minimum_size.y = 22.0
	_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_tag)
	_line = HudStyle.label("", 17, HudStyle.TEXT)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# An autowrapped label needs a fixed width, or its minimum height explodes.
	_line.custom_minimum_size.x = WIDTH - 36.0 - 16.0 - 150.0
	row.add_child(_line)
	HudStyle.ignore_mouse(self)
	visible = false


func show_line(text: String, lateness: float) -> void:
	_tag.text = "%s · +%.1f s" % [Strings.MISSION_CONTROL, lateness]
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
