extends VBoxContainer
## The hub after the first Echo (CB-005 step 6): Houston recommends a simple
## weapon, and a shield as an extra. Bottom centre of the globe, no box. Main
## adds one when take() gives it something to say.

const SAID := "echo_debriefed"      # GameState.story
const LINE := "echo_debrief"        # story/radio.json
const WIDTH := 760.0

var _said := false


## {"line": radio id, "build": text, "optional": text}, once, after the chase;
## {} otherwise.
static func take() -> Dictionary:
	if not StoryDirector.flag("chase_finished") or StoryDirector.flag(SAID):
		return {}
	StoryDirector.set_flag(SAID)
	return {"line": LINE,
			"build": "Recommended: build the Armoury (BASE tab), then fit the Rover cannon",
			"optional": "Optional: a Shield module takes one hit for you"}


func _init(debrief := {}) -> void:
	name = "EchoDebrief"
	add_theme_constant_override("separation", 2)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_bottom = -HudStyle.INSET
	offset_top = offset_bottom
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_add(Strings.MISSION_CONTROL, HudStyle.LABEL, HudStyle.AMBER, "caps_bold")
	_add("“%s”" % RadioLines.text(str(debrief.get("line", LINE))), 21, HudStyle.TEXT)
	_add(str(debrief.get("build", "")), 17, HudStyle.CYAN, "medium")
	_add(str(debrief.get("optional", "")), 15, HudStyle.TEXT_DIM, "medium")
	HudStyle.ignore_mouse(self)
	visible = false


## Shown and spoken once any cutscene over the hub is done.
func _process(_delta: float) -> void:
	if _said or Cutscene.is_playing():
		return
	_said = true
	visible = true
	Audio.voice(RadioLines.text(LINE), "control", "radio:" + LINE)


func _add(text: String, size: int, color: Color, kind := "label") -> void:
	if text == "":
		return
	var l := HudStyle.text(text, size, color, kind)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH
	add_child(l)
