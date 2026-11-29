extends VBoxContainer
## After a won chase (on the "Back safe" page): Houston does not know what that
## was, and guesses. One line at a time, bottom centre, no box. While it talks
## the page waits for it under --autoplay (ResultsScreen.waiting).

## story/radio/chase.json
const LINES: Array[String] = ["chase_after_what", "chase_after_guess", "chase_after_theory"]
const SECONDS: Array[float] = [1.6, 2.0, 2.4]   # each on screen, or its clip if longer
## --demo says it shorter (the soak has a time limit).
const DEMO_LINES: Array[String] = ["chase_after_what", "chase_after_short"]
const DEMO_SECONDS: Array[float] = [1.6, 2.4]
const WIDTH := 760.0
const ABOVE_FOOT := 64.0

var _screen: ResultsScreen
var _words := HudStyle.text("", 24, HudStyle.TEXT)
var _at := -1
var _lines := DEMO_LINES if GameState.demo_mode else LINES
var _seconds := DEMO_SECONDS if GameState.demo_mode else SECONDS
var _left := 0.0


func _init(screen: ResultsScreen) -> void:
	name = "ChaseTalk"
	_screen = screen
	_screen.waiting = true
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_bottom = -HudStyle.INSET - ABOVE_FOOT
	offset_top = offset_bottom
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var who := HudStyle.text(Strings.MISSION_CONTROL, HudStyle.LABEL, HudStyle.AMBER, "caps_bold")
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(who)
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.custom_minimum_size.x = WIDTH
	add_child(_words)
	HudStyle.ignore_mouse(self)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	if _at + 1 >= _lines.size():
		_screen.waiting = false   # the last line stays up
		return
	_at += 1
	var said := RadioLines.text(_lines[_at])
	_words.text = "“%s”" % said
	_left = maxf(_seconds[_at], Audio.voice(said, "control", "radio:" + _lines[_at]))
