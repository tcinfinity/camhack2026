extends VBoxContainer
## Left: one chip per in-flight command, with icon, label, progress bar and the
## seconds remaining. The chip nearest arrival has a solid cyan border; chips
## slide out when their command arrives. Control hints sit under the chips.
## Reads Link.in_flight_commands() by itself. Owner: A.

const CHIP_SIZE := Vector2(268.0, 46.0)
const GAP := 10.0
const MAX_CHIPS := 5
const SLIDE_S := 0.2
const BORDER_IDLE := Color(0.36, 0.88, 0.9, 0.3)
## type -> [icon, label]
const COMMANDS := {
	"speed_up": ["up", "SPEED UP"],
	"slow_down": ["down", "SLOW DOWN"],
	"lane_left": ["left", "LANE LEFT"],
	"lane_right": ["right", "LANE RIGHT"],
	"jump": ["jump", "JUMP"],
	"use_powerup": ["powerup", "USE POWER-UP"],
	"forward": ["forward", "FORWARD"],
	"turn_left": ["turn_left", "TURN LEFT"],
	"turn_right": ["turn_right", "TURN RIGHT"],
	"drill": ["drill", "DRILL"],
	"program": ["program", "UPLOAD"],
}


class Chip:
	extends Panel
	var entry_id := 0
	var progress := 0.0
	var leaving := false
	var target_y := 0.0
	var seconds: Label

	func _init(entry: Dictionary) -> void:
		entry_id = entry["id"]
		size = CHIP_SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var look: Array = _look(entry["cmd"])
		var icon := HudIcon.new(look[0], HudStyle.CYAN, 22.0)
		icon.position = Vector2(15.0, 12.0)
		icon.size = Vector2(22.0, 22.0)
		add_child(icon)
		var title := HudStyle.label(look[1], 15, HudStyle.TEXT, "bold")
		# clip and ellipsis before size, or the label keeps its full text width.
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.position = Vector2(52.0, 5.0)
		title.size = Vector2(CHIP_SIZE.x - 52.0 - 88.0, 22.0)  # stops short of the seconds
		add_child(title)
		seconds = HudStyle.label("", 15, HudStyle.CYAN, "mono_bold")
		seconds.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		seconds.position = Vector2(CHIP_SIZE.x - 82.0, 11.0)
		seconds.size = Vector2(70.0, 22.0)
		add_child(seconds)
		set_nearest(false)

	func set_nearest(on: bool) -> void:
		add_theme_stylebox_override("panel",
				HudStyle.panel(HudStyle.CYAN if on else BORDER_IDLE, HudStyle.PANEL_BG, 0.0))

	func update_from(entry: Dictionary) -> void:
		progress = entry["progress"]
		seconds.text = "%.1f s" % entry["remaining"]
		queue_redraw()

	func _draw() -> void:
		var from := Vector2(52.0, 34.5)
		var width := CHIP_SIZE.x - 52.0 - 74.0
		draw_line(from, from + Vector2(width, 0.0), HudStyle.SEGMENT_OFF, 2.0)
		draw_line(from, from + Vector2(width * progress, 0.0), HudStyle.CYAN, 2.0)

	static func _look(cmd: Dictionary) -> Array:
		var type: String = cmd.get("type", "")
		var look: Array = COMMANDS.get(type, ["", type.to_upper().replace("_", " ")]).duplicate()
		match type:
			"axis":
				var x: float = cmd.get("x", 0.0)
				var y: float = cmd.get("y", 0.0)
				if absf(x) >= absf(y) and x != 0.0:
					look = ["left" if x < 0.0 else "right", "STEER LEFT" if x < 0.0 else "STEER RIGHT"]
				elif y != 0.0:
					look = ["up" if y < 0.0 else "down", "STEER UP" if y < 0.0 else "STEER DOWN"]
				else:
					look = ["hold", "HOLD"]
			"throttle":
				look = ["throttle", "THROTTLE ON"] if cmd.get("on", false) else ["hold", "THROTTLE OFF"]
			"program":
				if cmd.has("name"):
					look[1] = "UPLOAD · %s" % cmd["name"]
		if cmd.has("label"):
			look[1] = str(cmd["label"])
		return look


var _title: Label
var _area: Control
var _hints: Label
var _offline: Label
var _chips := {}  # id -> Chip


func _init() -> void:
	add_theme_constant_override("separation", 10)
	custom_minimum_size.x = CHIP_SIZE.x
	_title = HudStyle.label("UPLINK · IN FLIGHT", 11, HudStyle.TEXT_DIM, "caps")
	HudStyle.floating(_title)
	add_child(_title)
	_offline = HudStyle.label("Uplink offline: commands held on Earth", 13, HudStyle.RED, "mono")
	HudStyle.floating(_offline)
	_offline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_offline.custom_minimum_size.x = CHIP_SIZE.x
	_offline.visible = false
	add_child(_offline)
	_area = Control.new()
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_area)
	_hints = HudStyle.label("", 12, HudStyle.TEXT_DIM, "mono")
	HudStyle.floating(_hints)
	_hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hints.custom_minimum_size.x = CHIP_SIZE.x
	add_child(_hints)


func set_hints(text: String) -> void:
	_hints.text = text


func _process(delta: float) -> void:
	var dark := Link.is_blackout()
	_offline.visible = dark
	_area.modulate.a = 0.55 if dark else 1.0  # held, not moving
	var entries := Link.in_flight_commands()
	var live := {}
	var shown := mini(entries.size(), MAX_CHIPS)
	for i in shown:
		var e: Dictionary = entries[i]
		live[e["id"]] = true
		var chip: Chip = _chips.get(e["id"])
		if chip == null:
			chip = Chip.new(e)
			chip.position = Vector2(-40.0, i * (CHIP_SIZE.y + GAP))
			chip.modulate.a = 0.0
			_area.add_child(chip)
			_chips[e["id"]] = chip
		chip.target_y = i * (CHIP_SIZE.y + GAP)
		chip.set_nearest(i == 0)
		chip.update_from(e)
	_title.text = "UPLINK · IN FLIGHT" if entries.size() <= MAX_CHIPS \
			else "UPLINK · IN FLIGHT · +%d" % (entries.size() - MAX_CHIPS)

	var k := minf(delta / SLIDE_S, 1.0)
	for id: int in _chips.keys():
		var chip: Chip = _chips[id]
		if not live.has(id) and not chip.leaving:
			chip.leaving = true
			chip.progress = 1.0
			chip.seconds.text = "0.0 s"
			chip.queue_redraw()
		if chip.leaving:
			# Slides out to the left and fades.
			chip.position.x -= (CHIP_SIZE.x + 60.0) * k
			chip.modulate.a = maxf(chip.modulate.a - k, 0.0)
			if chip.modulate.a <= 0.0:
				chip.queue_free()
				_chips.erase(id)
		else:
			chip.position.x = lerpf(chip.position.x, 0.0, minf(k * 3.0, 1.0))
			chip.position.y = lerpf(chip.position.y, chip.target_y, minf(k * 3.0, 1.0))
			chip.modulate.a = minf(chip.modulate.a + k, 1.0)
	_area.custom_minimum_size.y = maxf(shown * (CHIP_SIZE.y + GAP) - GAP, 0.0)
