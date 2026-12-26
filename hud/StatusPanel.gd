extends VBoxContainer
## Bottom-right (design 06): big speed numeral with a thin step bar, slope,
## power-up slot, cargo (CB-002: amber UNBANKED and BANKED counters with the
## hold's fill), depth in a dig, battery, then hull and ore on one line. No
## panel: text floats on the feed. Driven by HUD.set_status(). Owner: A
## (restyle and CB-002 rows: D).
##
## A row shows if the mode lists it or if its key has been set since clear().
## Rows are right-aligned; set_align_left(true) mirrors them for the bottom-left.

const MODE_ROWS := {
	"launch": ["hull"],
	"run": ["speed", "slope", "powerup", "hull", "ore"],
	"boss": ["speed", "hull"],   # a boss road: no slope, power-up slot or ore
	"mining": ["battery", "hull", "ore"],
	"landing": ["hull"],
	"dig": ["cargo", "depth", "battery", "hull"],
}
## status key -> row it reveals
const KEY_ROW := {
	"speed": "speed", "speed_step": "speed", "speed_steps": "speed",
	"slope": "slope", "slope_label": "slope", "slope_effect": "slope",
	"powerup": "powerup", "hull": "hull", "hull_max": "hull", "shield_armed": "hull",
	"ore": "ore", "ore_goal": "ore", "battery": "battery",
	"unbanked": "cargo", "banked": "cargo", "cargo_max": "cargo", "depth": "depth",
}
## powerup id -> [title, description]
const POWERUPS := {
	"shield": ["SHIELD READY", "absorbs one impact"],
	"booster": ["BOOSTER READY", "short burst of speed"],
	"predictor": ["PREDICTOR READY", "landing ghost for 5 s"],
	"signal_boost": ["SIGNAL BOOST READY", "delay halved for 5 s"],
}


## A row of equal thin segments, `on` of them lit.
class SegBar:
	extends Control
	var count := 7
	var on := 0
	var color := HudStyle.TEXT

	func _init(height := 2.0, min_width := 0.0) -> void:
		custom_minimum_size = Vector2(min_width, height + 1.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_value(new_on: int, new_count: int, new_color := HudStyle.TEXT) -> void:
		on = new_on
		count = maxi(new_count, 1)
		color = new_color
		queue_redraw()

	func _draw() -> void:
		var gap := 5.0
		var h := size.y - 1.0
		var w := (size.x - gap * (count - 1)) / count
		for i in count:
			var r := Rect2(i * (w + gap), 0.0, w, h)
			draw_rect(Rect2(r.position + Vector2(0.0, 1.0), r.size), Color(HudStyle.SHADOW, 0.35))
			draw_rect(r, color if i < on else HudStyle.SEGMENT_OFF)


## The hold: a thin bar filled to `fraction` with the unbanked cargo.
class CargoBar:
	extends Control
	var fraction := 0.0: set = _set_fraction

	func _init() -> void:
		custom_minimum_size = Vector2(190.0, 4.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _set_fraction(v: float) -> void:
		fraction = clampf(v, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(0.0, 1.0, size.x, 3.0), Color(HudStyle.SHADOW, 0.35))
		draw_rect(Rect2(0.0, 0.0, size.x, 3.0), HudStyle.SEGMENT_OFF)
		draw_rect(Rect2(0.0, 0.0, size.x * fraction, 3.0), HudStyle.AMBER)


## A road line that tilts with the slope (-1 downhill .. 1 uphill).
class SlopeIcon:
	extends Control
	var slope := 0.0: set = _set_slope

	func _init() -> void:
		custom_minimum_size = Vector2(36.0, 18.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _set_slope(v: float) -> void:
		slope = clampf(v, -1.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var mid := size * 0.5
		var rise := slope * size.y * 0.42
		var pts := PackedVector2Array([
			Vector2(0.0, mid.y + rise), Vector2(size.x * 0.35, mid.y + rise),
			Vector2(size.x * 0.75, mid.y - rise), Vector2(size.x, mid.y - rise),
		])
		draw_polyline(pts, HudStyle.AMBER, 1.6, true)


var _values := {}
var _mode := ""
var _left := false
var _rows := {}  # row name -> Control
var _bottom: HBoxContainer  # hull and ore share a line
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
var _unbanked: Label
var _banked: Label
var _cargo_bar: CargoBar
var _cargo_text: Label
var _depth: Label


func _init() -> void:
	add_theme_constant_override("separation", 10)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Speed: big numeral, KM/H, thin step bar.
	var speed := VBoxContainer.new()
	speed.add_theme_constant_override("separation", 0)
	var speed_top := _hbox(8)
	_speed = HudStyle.text("0", 60, HudStyle.TEXT, "mono")
	speed_top.add_child(_speed)
	var unit := HudStyle.text("KM/H", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	HudStyle.share_baseline(unit, _speed)
	speed_top.add_child(unit)
	speed.add_child(speed_top)
	_speed_bar = SegBar.new(2.0, 150.0)
	speed.add_child(_speed_bar)
	_add("speed", speed)

	# Slope: line icon, amber label, effect under it.
	var slope := VBoxContainer.new()
	slope.add_theme_constant_override("separation", 0)
	var slope_top := _hbox(10)
	_slope_icon = SlopeIcon.new()
	_slope_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slope_top.add_child(_slope_icon)
	_slope_label = HudStyle.text("LEVEL", HudStyle.LABEL, HudStyle.AMBER, "caps_bold")
	slope_top.add_child(_slope_label)
	slope.add_child(slope_top)
	_slope_effect = HudStyle.text("", HudStyle.SMALL, HudStyle.TEXT_DIM)
	slope.add_child(_slope_effect)
	_add("slope", slope)

	# Power-up slot.
	var power := VBoxContainer.new()
	power.add_theme_constant_override("separation", 0)
	var power_top := _hbox(8)
	_power_icon = HudIcon.new("powerup", HudStyle.GREEN, 18.0)
	_power_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	power_top.add_child(_power_icon)
	_power_title = HudStyle.text("", HudStyle.LABEL, HudStyle.GREEN, "caps_bold")
	power_top.add_child(_power_title)
	power.add_child(power_top)
	_power_text = HudStyle.text("", HudStyle.SMALL, HudStyle.TEXT_DIM)
	power.add_child(_power_text)
	_add("powerup", power)

	# Cargo: what is at risk (amber) and what is safe, then the hold.
	var cargo := VBoxContainer.new()
	cargo.add_theme_constant_override("separation", 2)
	var counts := _hbox(10)
	var at_risk := HudStyle.text("UNBANKED", HudStyle.LABEL, HudStyle.AMBER, "caps_bold")
	counts.add_child(at_risk)
	_unbanked = HudStyle.text("0", 26, HudStyle.AMBER, "mono")
	counts.add_child(_unbanked)
	HudStyle.share_baseline(at_risk, _unbanked)
	var gap := Control.new()
	gap.custom_minimum_size.x = 8.0
	counts.add_child(gap)
	var safe := HudStyle.text("BANKED", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	counts.add_child(safe)
	_banked = HudStyle.text("0", 26, HudStyle.TEXT, "mono")
	counts.add_child(_banked)
	HudStyle.share_baseline(safe, _banked)
	cargo.add_child(counts)
	_cargo_bar = CargoBar.new()
	cargo.add_child(_cargo_bar)
	_cargo_text = HudStyle.text("", HudStyle.SMALL, HudStyle.TEXT_DIM)
	cargo.add_child(_cargo_text)
	_add("cargo", cargo)

	var depth := _hbox(12)
	var depth_label := HudStyle.text("DEPTH", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	depth.add_child(depth_label)
	_depth = HudStyle.text("0 m", 26, HudStyle.AMBER, "mono")
	depth.add_child(_depth)
	HudStyle.share_baseline(depth_label, _depth)
	_add("depth", depth)

	var battery := _hbox(12)
	battery.add_child(HudStyle.text("BATTERY", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold"))
	_battery_bar = SegBar.new(3.0, 110.0)
	_battery_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	battery.add_child(_battery_bar)
	_battery = HudStyle.text("100%", 16, HudStyle.TEXT, "mono")
	_battery.custom_minimum_size.x = 44.0
	_battery.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	battery.add_child(_battery)
	_add("battery", battery)

	_bottom = _hbox(28)
	var hull := _hbox(12)
	hull.add_child(HudStyle.text("HULL", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold"))
	# An armed shield (used, waiting to absorb the next hit) shows here, so it is
	# visible even when the power-up slot holds something else.
	_armed = _hbox(4)
	var glyph := HudIcon.new("shield", HudStyle.GREEN, 13.0)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_armed.add_child(glyph)
	_armed.add_child(HudStyle.text("ARMED", HudStyle.LABEL, HudStyle.GREEN, "caps_bold"))
	_armed.visible = false
	hull.add_child(_armed)
	_hull_bar = SegBar.new(3.0, 96.0)
	_hull_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hull.add_child(_hull_bar)
	_rows["hull"] = hull
	_bottom.add_child(hull)
	var ore := _hbox(10)
	ore.add_child(HudStyle.text("ORE", HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold"))
	_ore = HudStyle.text("0", 16, HudStyle.TEXT, "mono_bold")
	ore.add_child(_ore)
	_rows["ore"] = ore
	_bottom.add_child(ore)
	add_child(_bottom)

	set_align_left(false)
	clear()


## A row by name ("speed", "slope", "powerup", "hull", "ore"...), or null.
func row(row_name: String) -> Control:
	return _rows.get(row_name)


func set_mode(mode: String) -> void:
	_mode = mode
	_refresh()


## Mining puts the panel bottom-left, so its rows line up on the left edge.
func set_align_left(left: bool) -> void:
	_left = left
	var flag := Control.SIZE_SHRINK_BEGIN if left else Control.SIZE_SHRINK_END
	var align := HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
	for row: Control in get_children():
		row.size_flags_horizontal = flag
		for child in row.get_children():
			if child is Control:
				child.size_flags_horizontal = flag
	_cargo_bar.size_flags_horizontal = Control.SIZE_FILL  # spans the counters
	for l: Label in [_slope_effect, _power_text, _cargo_text]:
		l.horizontal_alignment = align


func clear() -> void:
	_values = {}
	_refresh()


func set_status(values: Dictionary) -> void:
	_values.merge(values, true)
	_refresh()


func _hbox(separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row


func _add(row_name: String, row: Control) -> void:
	_rows[row_name] = row
	add_child(row)


func _refresh() -> void:
	var show: Array = MODE_ROWS.get(_mode, []).duplicate()
	for key: String in _values:
		if KEY_ROW.has(key) and KEY_ROW[key] not in show:
			show.append(KEY_ROW[key])
	# A run that carries cargo counts that instead of the old ore score, which
	# stays 0 there even though the Run still sends it.
	if "cargo" in show:
		show.erase("ore")
	for row_name: String in _rows:
		_rows[row_name].visible = row_name in show
	_bottom.visible = _rows["hull"].visible or _rows["ore"].visible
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
	HudStyle.recolor(_power_title, power_color)
	_power_text.text = info[1]

	var hull: int = _values.get("hull", Tuning.HULL_MAX)
	_armed.visible = bool(_values.get("shield_armed", false))
	_hull_bar.set_value(hull, _values.get("hull_max", Tuning.HULL_MAX), HudStyle.RED if hull <= 1 else HudStyle.TEXT)
	var goal: int = _values.get("ore_goal", 0)
	_ore.text = "%d / %d" % [_values.get("ore", 0), goal] if goal > 0 else "%d" % _values.get("ore", 0)
	var unbanked: int = _values.get("unbanked", 0)
	var cargo_max: int = _values.get("cargo_max", 0)
	_unbanked.text = "%d" % unbanked
	_banked.text = "%d" % _values.get("banked", 0)
	_cargo_bar.visible = cargo_max > 0
	_cargo_text.visible = cargo_max > 0
	if cargo_max > 0:
		# rich ore: "unbanked" is its worth, "load" the space it takes
		var load: int = _values.get("load", unbanked)
		var full := load >= cargo_max
		_cargo_bar.fraction = float(load) / cargo_max
		_cargo_text.text = "Hold full, bank it to keep scooping" if full else "hold %d / %d" % [load, cargo_max]
		var richness: int = _values.get("richness", 1)
		if richness > 1 and not full:
			_cargo_text.text += ", each scoop ×%d" % richness
		HudStyle.recolor(_cargo_text, HudStyle.AMBER if full else HudStyle.TEXT_DIM)
	_depth.text = "%d m" % roundi(_values.get("depth", 0.0))
	var battery: float = clampf(_values.get("battery", 1.0), 0.0, 1.0)
	_battery_bar.set_value(ceili(battery * 10.0 - 0.001), 10, HudStyle.RED if battery <= 0.2 else HudStyle.TEXT)
	_battery.text = "%d%%" % roundi(battery * 100.0)
