extends PanelContainer
## Right: speed with a segment bar, slope gauge, power-up slot, hull, ore, and
## battery for mining. Driven by HUD.set_status(). Owner: A.
##
## A row shows if the mode lists it or if its key has been set since clear().

const WIDTH := 250.0
const MODE_ROWS := {
	"launch": ["hull"],
	"run": ["speed", "slope", "powerup", "hull", "ore"],
	"mining": ["battery", "hull", "ore"],
}
## status key -> row it reveals
const KEY_ROW := {
	"speed": "speed", "speed_step": "speed", "speed_steps": "speed",
	"slope": "slope", "slope_label": "slope", "slope_effect": "slope",
	"powerup": "powerup", "hull": "hull", "hull_max": "hull", "shield_armed": "hull",
	"ore": "ore", "ore_goal": "ore", "battery": "battery",
}
## powerup id -> [title, description]
const POWERUPS := {
	"shield": ["SHIELD READY", "absorbs one impact"],
	"booster": ["BOOSTER READY", "short burst of speed"],
	"predictor": ["PREDICTOR READY", "true position for 5 s"],
	"signal_boost": ["SIGNAL BOOST READY", "delay halved for 5 s"],
}


## A row of equal segments, `on` of them lit.
class SegBar:
	extends Control
	var count := 7
	var on := 0
	var color := HudStyle.TEXT

	func _init(height := 8.0, min_width := 0.0) -> void:
		custom_minimum_size = Vector2(min_width, height)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_value(new_on: int, new_count: int, new_color := HudStyle.TEXT) -> void:
		on = new_on
		count = maxi(new_count, 1)
		color = new_color
		queue_redraw()

	func _draw() -> void:
		var gap := 4.0
		var w := (size.x - gap * (count - 1)) / count
		for i in count:
			var r := Rect2(i * (w + gap), 0.0, w, size.y)
			if i < on:
				draw_rect(r, color)
			else:
				draw_rect(r, HudStyle.SEGMENT_OFF)


## A road line that tilts with the slope (-1 downhill .. 1 uphill).
class SlopeIcon:
	extends Control
	var slope := 0.0: set = _set_slope

	func _init() -> void:
		custom_minimum_size = Vector2(46.0, 30.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _set_slope(v: float) -> void:
		slope = clampf(v, -1.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var mid := size * 0.5
		var rise := slope * size.y * 0.42
		var pts := PackedVector2Array([
			Vector2(0.0, mid.y + rise), Vector2(size.x * 0.3, mid.y + rise),
			Vector2(size.x * 0.7, mid.y - rise), Vector2(size.x, mid.y - rise),
		])
		draw_polyline(pts, HudStyle.AMBER, 1.6, true)
		draw_circle(Vector2(mid.x, mid.y), 2.2, HudStyle.AMBER)


var _values := {}
var _mode := ""
var _rows := {}  # row name -> Control
var _speed: Label
var _speed_bar: SegBar
var _slope_icon: SlopeIcon
var _slope_label: Label
var _slope_effect: Label
var _power_icon: HudIcon
var _power_title: Label
var _power_text: Label
var _hull_bar: SegBar
var _armed: HBoxContainer  # green shield glyph + ARMED beside the hull segments
var _ore: Label
var _battery_bar: SegBar
var _battery: Label


func _init() -> void:
	add_theme_stylebox_override("panel", HudStyle.panel(HudStyle.BORDER, HudStyle.PANEL_BG, 16.0))
	custom_minimum_size.x = WIDTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)

	# Speed: big number, unit, 7-segment bar.
	var speed := VBoxContainer.new()
	speed.add_theme_constant_override("separation", 6)
	var speed_top := _row(speed, "SPEED")
	_speed = HudStyle.label("0", 27, HudStyle.TEXT, "mono_bold")
	speed_top.add_child(_speed)
	var unit := HudStyle.label("km/h", 12, HudStyle.TEXT, "mono")
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_top.add_child(unit)
	_speed_bar = SegBar.new(8.0)
	speed.add_child(_speed_bar)
	_add("speed", box, speed)

	# Slope: line icon, amber label, effect text.
	var slope := HBoxContainer.new()
	slope.add_theme_constant_override("separation", 14)
	_slope_icon = SlopeIcon.new()
	_slope_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slope.add_child(_slope_icon)
	var slope_text := VBoxContainer.new()
	slope_text.add_theme_constant_override("separation", 0)
	slope_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slope_label = HudStyle.label("LEVEL", 15, HudStyle.AMBER, "bold")
	slope_text.add_child(_slope_label)
	_slope_effect = HudStyle.label("", 12, HudStyle.TEXT_DIM)
	_slope_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slope_text.add_child(_slope_effect)
	slope.add_child(slope_text)
	_add("slope", box, slope)

	# Power-up slot, with a rule above it.
	var power := VBoxContainer.new()
	power.add_theme_constant_override("separation", 12)
	var rule := ColorRect.new()
	rule.color = HudStyle.SEGMENT_OFF
	rule.custom_minimum_size.y = 1.0
	power.add_child(rule)
	var power_row := HBoxContainer.new()
	power_row.add_theme_constant_override("separation", 12)
	_power_icon = HudIcon.new("powerup", HudStyle.GREEN, 30.0)
	_power_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	power_row.add_child(_power_icon)
	var power_text := VBoxContainer.new()
	power_text.add_theme_constant_override("separation", 0)
	_power_title = HudStyle.label("", 15, HudStyle.GREEN, "bold")
	power_text.add_child(_power_title)
	_power_text = HudStyle.label("", 12, HudStyle.TEXT_DIM)
	power_text.add_child(_power_text)
	power_row.add_child(power_text)
	power.add_child(power_row)
	_add("powerup", box, power)

	_battery_bar = SegBar.new(10.0, 96.0)
	var battery := _row(null, "BATTERY")
	battery.add_child(_battery_bar)
	_battery = HudStyle.label("100%", 14, HudStyle.TEXT, "mono_bold")
	_battery.custom_minimum_size.x = 44.0
	_battery.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	battery.add_child(_battery)
	_add("battery", box, battery)

	_hull_bar = SegBar.new(10.0, 92.0)
	var hull := _row(null, "HULL")
	# An armed shield (used, waiting to absorb the next hit) shows here, so it is
	# visible even when the power-up slot holds something else.
	_armed = HBoxContainer.new()
	_armed.add_theme_constant_override("separation", 4)
	var glyph := HudIcon.new("shield", HudStyle.GREEN, 13.0)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_armed.add_child(glyph)
	_armed.add_child(HudStyle.label("ARMED", 11, HudStyle.GREEN, "caps"))
	_armed.visible = false
	hull.add_child(_armed)
	var gap := Control.new()
	gap.custom_minimum_size.x = 6.0
	hull.add_child(gap)
	hull.add_child(_hull_bar)
	_add("hull", box, hull)

	var ore := _row(null, "ORE")
	_ore = HudStyle.label("0", 17, HudStyle.TEXT, "mono_bold")
	ore.add_child(_ore)
	_add("ore", box, ore)

	clear()


func set_mode(mode: String) -> void:
	_mode = mode
	_refresh()


func clear() -> void:
	_values = {}
	_refresh()


func set_status(values: Dictionary) -> void:
	_values.merge(values, true)
	_refresh()


## A caps label on the left with a spacer; the caller adds the value on the right.
func _row(parent: Node, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := HudStyle.label(title, 11, HudStyle.TEXT_DIM, "caps")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if parent != null:
		parent.add_child(row)
	return row


func _add(row_name: String, box: Node, row: Control) -> void:
	_rows[row_name] = row
	box.add_child(row)


func _refresh() -> void:
	var show: Array = MODE_ROWS.get(_mode, []).duplicate()
	for key: String in _values:
		if KEY_ROW.has(key) and KEY_ROW[key] not in show:
			show.append(KEY_ROW[key])
	for row_name: String in _rows:
		_rows[row_name].visible = row_name in show
	visible = not show.is_empty()

	_speed.text = "%d" % roundi(_values.get("speed", 0.0))
	_speed_bar.set_value(int(_values.get("speed_step", 0)), int(_values.get("speed_steps", 7)))
	_slope_icon.slope = _values.get("slope", 0.0)
	_slope_label.text = _values.get("slope_label", "LEVEL")
	_slope_effect.text = _values.get("slope_effect", "")
	_slope_effect.visible = _slope_effect.text != ""

	var powerup: String = _values.get("powerup", "")
	var info: Array = POWERUPS.get(powerup, ["NO POWER-UP", "slot empty"])
	var power_color := HudStyle.GREEN if powerup != "" else HudStyle.TEXT_DIM
	_power_icon.icon = powerup if powerup != "" else "powerup"
	_power_icon.color = power_color
	_power_title.text = info[0]
	_power_title.add_theme_color_override("font_color", power_color)
	_power_text.text = info[1]

	var hull: int = _values.get("hull", Tuning.HULL_MAX)
	_armed.visible = bool(_values.get("shield_armed", false))
	_hull_bar.set_value(hull, _values.get("hull_max", Tuning.HULL_MAX), HudStyle.RED if hull <= 1 else HudStyle.TEXT)
	var goal: int = _values.get("ore_goal", 0)
	_ore.text = "%d / %d" % [_values.get("ore", 0), goal] if goal > 0 else "%d" % _values.get("ore", 0)
	var battery: float = clampf(_values.get("battery", 1.0), 0.0, 1.0)
	_battery_bar.set_value(ceili(battery * 10.0 - 0.001), 10, HudStyle.RED if battery <= 0.2 else HudStyle.TEXT)
	_battery.text = "%d%%" % roundi(battery * 100.0)
