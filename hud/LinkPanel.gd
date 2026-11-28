extends PanelContainer
## Top centre: EARTH · LIVE clock, packet strip, LAST SIGNAL clock, Δt readout.
## Reads Link by itself. Owner: A.

const PULSE_SCALE := 1.22
const PULSE_S := 0.35

var _earth: Label
var _last: Label
var _delta: Label
var _shown_delay := ""
var _pulse: Tween


func _init() -> void:
	add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.BORDER, HudStyle.PANEL_BG, 12.0))
	custom_minimum_size = Vector2(820.0, 70.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	add_child(row)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.add_child(HudStyle.label("EARTH · LIVE", 11, HudStyle.TEXT_DIM, "caps"))
	_earth = HudStyle.label("00:00:00.0", 20, HudStyle.TEXT, "mono_bold")
	left.add_child(_earth)
	row.add_child(left)

	var strip := PacketStrip.new()
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(strip)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", -4)
	_last = HudStyle.label("LAST SIGNAL · 00:00:00.0", 11, HudStyle.TEXT_DIM, "caps")
	_last.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_last)
	_delta = HudStyle.label("Δt 0.0 s", 27, HudStyle.AMBER, "mono_bold")
	_delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_delta)
	row.add_child(right)


func _process(_dt: float) -> void:
	var earth := HudStyle.earth_now()
	_earth.text = HudStyle.clock(earth)
	# Frozen during a blackout, because displayed_age() keeps counting up.
	_last.text = "LAST SIGNAL · " + HudStyle.clock(earth - Link.displayed_age())
	if Link.is_blackout():
		# The picture's age replaces Δt, in red, counting up.
		_delta.text = "age %.1f s" % Link.displayed_age()
		_delta.add_theme_color_override("font_color", HudStyle.RED)
		_shown_delay = ""
		return
	var text := "Δt %.1f s" % Link.delay
	if text != _shown_delay:
		_delta.add_theme_color_override("font_color", HudStyle.AMBER)
		if _shown_delay != "":
			_do_pulse()
		_shown_delay = text
		_delta.text = text


## The number briefly grows and flashes white when the delay changes.
func _do_pulse() -> void:
	if _pulse != null and _pulse.is_running():
		return
	_delta.pivot_offset = Vector2(_delta.size.x, _delta.size.y * 0.5)
	_delta.scale = Vector2.ONE * PULSE_SCALE
	_delta.add_theme_color_override("font_color", HudStyle.TEXT)
	_pulse = create_tween().set_parallel()
	_pulse.tween_property(_delta, "scale", Vector2.ONE, PULSE_S).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_pulse.tween_method(
			func(c: Color) -> void: _delta.add_theme_color_override("font_color", c),
			HudStyle.TEXT, HudStyle.AMBER, PULSE_S)
