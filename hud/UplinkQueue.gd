extends VBoxContainer
## Bottom-left (design 06): one row per in-flight command, with icon, label, a
## thin progress line and the seconds remaining. The row nearest arrival is the
## brightest; rows slide out when their command arrives. Control hints sit under
## the rows, the command status light above them. Reads Link.in_flight_commands()
## by itself. Owner: A (restyle: D).

const CHIP_SIZE := Vector2(300.0, 34.0)
const GAP := 6.0
const MAX_CHIPS := 5
const SLIDE_S := 0.2
const LABEL_X := 34.0
const TRACK_W := 212.0
## type -> [icon, label]
const COMMANDS := {
	"speed_up": ["up", "Speed up"],
	"slow_down": ["down", "Slow down"],
	"lane_left": ["left", "Lane left"],
	"lane_right": ["right", "Lane right"],
	"jump": ["jump", "Jump"],
	"use_powerup": ["powerup", "Use power-up"],
	"bank": ["bank", "Bank cargo"],
	"return": ["retreat", "Return"],
	"forward": ["forward", "Forward"],
	"turn_left": ["turn_left", "Turn left"],
	"turn_right": ["turn_right", "Turn right"],
	"drill": ["drill", "Drill"],
	"program": ["program", "Upload"],
	"abort": ["abort", "Abort"],
	"retreat": ["retreat", "Retreat"],
}


## One in-flight command: icon, label, a 2 px progress line and the seconds
## left, floating on the feed. The one nearest arrival is drawn brightest.
class Chip:
	extends Control
	var entry_id := 0
	var progress := 0.0
	var leaving := false
	var target_y := 0.0
	var nearest := false
	var title: Label
	var seconds: Label

	func _init(entry: Dictionary) -> void:
		entry_id = entry["id"]
		size = CHIP_SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var look: Array = _look(entry["cmd"])
		var icon := HudIcon.new(look[0], HudStyle.CYAN, 18.0)
		icon.position = Vector2(2.0, 6.0)
		icon.size = Vector2(18.0, 18.0)
		add_child(icon)
		title = HudStyle.text(look[1], 16, HudStyle.TEXT)
		# clip and ellipsis before size, or the label keeps its full text width.
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.position = Vector2(LABEL_X, 0.0)
		title.size = Vector2(TRACK_W, 22.0)
		add_child(title)
		seconds = HudStyle.text("", 20, HudStyle.CYAN, "mono")
		seconds.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		seconds.position = Vector2(CHIP_SIZE.x - 64.0, 2.0)
		seconds.size = Vector2(64.0, 26.0)
		add_child(seconds)
		set_nearest(false)

	func set_nearest(on: bool) -> void:
		nearest = on
		HudStyle.recolor(title, HudStyle.TEXT if on else HudStyle.TEXT_DIM)
		seconds.modulate.a = 1.0 if on else 0.8
		queue_redraw()

	func update_from(entry: Dictionary) -> void:
		progress = entry["progress"]
		seconds.text = "%.1fs" % entry["remaining"]
		queue_redraw()

	func _draw() -> void:
		var from := Vector2(LABEL_X, 27.0)
		HudStyle.draw_rule(self, from, from + Vector2(TRACK_W, 0.0), HudStyle.SEGMENT_OFF, 2.0)
		draw_line(from, from + Vector2(TRACK_W * progress, 0.0),
				HudStyle.CYAN if nearest else Color(HudStyle.CYAN, 0.75), 2.0)

	static func _look(cmd: Dictionary) -> Array:
		var type: String = cmd.get("type", "")
		var look: Array = COMMANDS.get(type, ["", type.replace("_", " ").capitalize()]).duplicate()
		match type:
			"axis":
				var x: float = cmd.get("x", 0.0)
				var y: float = cmd.get("y", 0.0)
				if absf(x) >= absf(y) and x != 0.0:
					look = ["left" if x < 0.0 else "right", "Steer left" if x < 0.0 else "Steer right"]
				elif y != 0.0:
					look = ["up" if y < 0.0 else "down", "Steer up" if y < 0.0 else "Steer down"]
				else:
					look = ["hold", "Hold"]
			"throttle":
				look = ["throttle", "Throttle on"] if cmd.get("on", false) else ["hold", "Throttle off"]
			"program":
				if cmd.has("name"):
					look[1] = "Upload · %s" % cmd["name"]
		if cmd.has("label"):
			look[1] = str(cmd["label"])
		return look


const StatusLightScript := preload("res://hud/StatusLight.gd")

var status_light: Control  # CB-002 command status light, above the rows
var _title: Label
var _area: Control
var _hints: Label
var _offline: Label
var _chips := {}  # id -> Chip


const TITLE := "IN FLIGHT TO %s"
var _craft := "ROVER"


func _init() -> void:
	add_theme_constant_override("separation", 8)
	custom_minimum_size.x = CHIP_SIZE.x
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = HudStyle.text(TITLE % _craft, HudStyle.LABEL, HudStyle.TEXT_DIM, "caps_bold")
	add_child(_title)
	status_light = StatusLightScript.new()
	add_child(status_light)
	_offline = HudStyle.text("Uplink offline: commands held on Earth", 15, HudStyle.RED)
	_offline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_offline.custom_minimum_size.x = CHIP_SIZE.x
	_offline.visible = false
	add_child(_offline)
	_area = Control.new()
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_area)
	# Full white with the strong shadow: hints sit over the pale launch pad too.
	_hints = HudStyle.floating(HudStyle.label("", HudStyle.SMALL, HudStyle.TEXT), HudStyle.TRACK_SHADOW)
	_hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hints.custom_minimum_size.x = CHIP_SIZE.x
	add_child(_hints)


## The craft the commands fly to, for the header: "ROVER", or "ROCKET" in launch.
func set_craft(noun: String) -> void:
	_craft = noun
	_title.text = TITLE % _craft


func set_hints(text: String) -> void:
	_hints.text = text
	_hints.visible = text != ""


## Puts every row where it is heading, without the slide-in: the teach overlay
## freezes the HUD, so a command sent just before a beat must already show.
func settle() -> void:
	_process(0.0)
	for id: int in _chips.keys():
		var chip: Chip = _chips[id]
		if chip.leaving:
			chip.queue_free()
			_chips.erase(id)
		else:
			chip.position = Vector2(0.0, chip.target_y)
			chip.modulate.a = 1.0
	status_light.refresh()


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
	_title.text = TITLE % _craft if entries.size() <= MAX_CHIPS \
			else "%s · +%d" % [TITLE % _craft, entries.size() - MAX_CHIPS]

	var k := minf(delta / SLIDE_S, 1.0)
	for id: int in _chips.keys():
		var chip: Chip = _chips[id]
		if not live.has(id) and not chip.leaving:
			chip.leaving = true
			chip.progress = 1.0
			chip.seconds.text = "0.0s"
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
