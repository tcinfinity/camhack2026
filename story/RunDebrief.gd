extends VBoxContainer
## The hub after each of the first runs: Houston ties what was banked to what
## can now be built, or says how far short the next building is. Bottom centre
## of the globe, no box. Main adds one when it comes back from a run or dig.

const Sieve := preload("res://data/Sieve.gd")
const RUNS := 3                     # how many runs get one
const COUNT := "debriefs"           # GameState.story: how many have had one
## The buildings a new base wants, in the order it wants them.
const WANTED: Array[String] = ["workshop", "refinery", "optics_lab"]
const NAMES := {"iron": "iron", "ice": "ice", "lumenite": "lumenite", "rare": "rare ore"}
const WIDTH := 760.0

var _line_id := ""
var _said := false


## The debrief for a finished run or dig, counting it: {"line": radio id,
## "banked": text, "build": text}. {} once the first RUNS have had theirs.
static func take(result: Dictionary) -> Dictionary:
	var n := int(GameState.story.get(COUNT, 0)) + 1
	if n > RUNS:
		return {}
	GameState.story[COUNT] = n
	var gained := Sieve.process(int(result.get("banked", 0)), str(result.get("site_id", "")),
			Buildings.tier("refinery"))
	var parts := PackedStringArray()
	for r: String in gained:
		if gained[r] > 0:
			parts.append("+%d %s" % [gained[r], NAMES.get(r, r)])
	var ready := ""
	var short := ""
	for id in WANTED:
		var check := Buildings.can_build(id)
		if Buildings.tier(id) > 0:
			continue
		if check["ok"]:
			ready = id
			break
		if short == "" and check["reason"] == "Not enough resources":
			short = id
	var line := "debrief_short_%d" % n
	var build := ""
	if ready != "":
		line = "debrief_ready_" + ready
		var spec := Buildings.info(ready)
		build = "Ready to build: %s (BASE tab) · %s" % [spec["name"], spec["tiers"][0]["unlocks"]]
	elif short != "":
		build = "Next build: %s · %s" % [Buildings.info(short)["name"], _shortfall(short)]
	if parts.is_empty():
		line = "debrief_nothing"
	return {"line": line, "build": build,
			"banked": "Banked: " + ("nothing" if parts.is_empty() else " · ".join(parts))}


## Every radio id take() can give.
static func line_ids() -> Array[String]:
	var out: Array[String] = ["debrief_nothing"]
	for id in WANTED:
		out.append("debrief_ready_" + id)
	for n in RUNS:
		out.append("debrief_short_%d" % (n + 1))
	return out


## "24 more iron and 3 more ice".
static func _shortfall(id: String) -> String:
	var cost: Dictionary = Buildings.info(id)["tiers"][0].get("cost", {})
	var missing := PackedStringArray()
	for r: String in cost:
		var more := int(cost[r]) - Economy.amount(r)
		if more > 0:
			missing.append("%d more %s" % [more, NAMES.get(r, r)])
	return " and ".join(missing)


func _init(debrief := {}) -> void:
	name = "RunDebrief"
	_line_id = str(debrief.get("line", ""))
	add_theme_constant_override("separation", 2)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_bottom = -HudStyle.INSET
	offset_top = offset_bottom
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_add(Strings.MISSION_CONTROL, HudStyle.LABEL, HudStyle.AMBER, "caps_bold")
	_add("“%s”" % RadioLines.text(_line_id), 21, HudStyle.TEXT)
	_add(str(debrief.get("banked", "")), 16, HudStyle.TEXT_DIM, "medium")
	_add(str(debrief.get("build", "")), 17, HudStyle.CYAN, "medium")
	HudStyle.ignore_mouse(self)
	visible = false


## Shown and spoken once any chapter cutscene over the hub is done.
func _process(_delta: float) -> void:
	if _said or Cutscene.is_playing():
		return
	_said = true
	visible = true
	Audio.voice(RadioLines.text(_line_id), "control", "radio:" + _line_id)


func _add(text: String, size: int, color: Color, kind := "label") -> void:
	if text == "":
		return
	var l := HudStyle.text(text, size, color, kind)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH
	add_child(l)
