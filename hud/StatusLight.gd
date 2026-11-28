extends Control
## CB-002 §1.3 command status light, with the in-flight command list: a summary
## square for Link.command_status(), its word, then one small light per command
## from Link.command_states(), oldest first. White idle, red sent, yellow
## received (executing, confirmation not back), green confirmed (what is on
## screen now includes it). A command keeps its light after its row has left the
## list, until shortly after it is confirmed. Colours: HudStyle.LIGHT_*.
## Teach element id: "status_light". Owner: D.

const SUMMARY := 16.0      # summary square side
const SMALL := 10.0        # per-command square side
const SMALL_GAP := 4.0
const WORD_X := 34.0       # lines up with the command labels below
const WORD_W := 112.0
const MAX_LIGHTS := 12     # more than this: the newest, with "+n" for the rest
const HEIGHT := 20.0

const WORDS := {"idle": "IDLE", "sent": "SENT", "received": "RECEIVED", "confirmed": "CONFIRMED"}

var _summary := "idle"
var _lights: Array[String] = []
var _hidden := 0           # older commands without a light of their own


func _init() -> void:
	custom_minimum_size = Vector2(WORD_X + WORD_W + MAX_LIGHTS * (SMALL + SMALL_GAP), HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	refresh()


## Reads Link. Separate from _process so tests can call it.
func refresh() -> void:
	var summary := Link.command_status()
	var lights: Array[String] = []
	var states := Link.command_states()
	var hidden := maxi(states.size() - MAX_LIGHTS, 0)
	for i in range(hidden, states.size()):
		lights.append(states[i]["state"])
	if summary != _summary or lights != _lights or hidden != _hidden:
		_summary = summary
		_lights = lights
		_hidden = hidden
		queue_redraw()


## The drawn part (the control is wider, to have room for every light), in
## screen coordinates; used by the teach ring.
func content_rect() -> Rect2:
	var w := WORD_X + WORD_W + _lights.size() * (SMALL + SMALL_GAP) + (30.0 if _hidden > 0 else 0.0)
	return Rect2(global_position, Vector2(w, size.y))


func summary() -> String:
	return _summary


func lights() -> Array[String]:
	return _lights


func _draw() -> void:
	var mid := size.y * 0.5
	_square(Vector2(2.0, mid - SUMMARY * 0.5), SUMMARY, HudStyle.light_color(_summary))
	var font := HudStyle.font("caps_bold", HudStyle.LABEL)
	HudStyle.draw_text(self, font, Vector2(WORD_X, mid + 6.5), WORDS.get(_summary, ""), HudStyle.LABEL,
			HudStyle.light_color(_summary), HORIZONTAL_ALIGNMENT_LEFT, -1.0, HudStyle.CAPS_SHADOW)
	var x := WORD_X + WORD_W
	for state in _lights:
		_square(Vector2(x, mid - SMALL * 0.5), SMALL, HudStyle.light_color(state))
		x += SMALL + SMALL_GAP
	if _hidden > 0:
		HudStyle.draw_text(self, HudStyle.font("mono"), Vector2(x + 2.0, mid + 5.0), "+%d" % _hidden,
				HudStyle.SMALL, HudStyle.TEXT_DIM)


func _square(at: Vector2, side: float, color: Color) -> void:
	draw_rect(Rect2(at + Vector2(0.0, 1.0), Vector2(side, side)).grow(1.5), Color(HudStyle.SHADOW, 0.45))
	draw_rect(Rect2(at, Vector2(side, side)), color)
