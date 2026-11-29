extends Control
## CB-002 §1.3 command status light, with the in-flight command list: a summary
## square for Link.command_status(), its word, then one small light per command
## from Link.command_states(), oldest first. White idle, red sent, yellow
## received (executing, confirmation not back), green confirmed (what is on
## screen now includes it). A command keeps its light after its row has left the
## list, until shortly after it is confirmed. Colours: HudStyle.LIGHT_*.
## Each colour stays at least Tuning.COMMAND_STEP_MIN_S (on a live feed yellow
## would last one snapshot), so a light may lag Link but never runs ahead of it.
## Teach element id: "status_light". Owner: D.

const SUMMARY := 16.0      # summary square side
const SMALL := 10.0        # per-command square side
const SMALL_GAP := 4.0
const WORD_X := 34.0       # lines up with the command labels below
const WORD_W := 112.0
const MAX_LIGHTS := 12     # more than this: the newest, with "+n" for the rest
const HEIGHT := 20.0

const WORDS := {"idle": "IDLE", "sent": "SENT", "received": "RECEIVED", "confirmed": "CONFIRMED"}

const STEPS: Array[String] = ["sent", "received", "confirmed"]

## id -> {truth, shown: index into STEPS, since}: Link's state and what is drawn
var _commands := {}
var _seen_now := 0.0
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
	_follow_link()
	var hidden := maxi(_commands.size() - MAX_LIGHTS, 0)
	var lights: Array[String] = []
	var least := STEPS.size()
	var ids := _commands.keys()
	for i in ids.size():
		var step: int = _commands[ids[i]]["shown"]
		least = mini(least, step)
		if i >= hidden:
			lights.append(STEPS[step])
	var summary := "idle" if ids.is_empty() else STEPS[least]
	if summary != _summary or lights != _lights or hidden != _hidden:
		_summary = summary
		_lights = lights
		_hidden = hidden
		queue_redraw()


## Moves each command's light one step towards Link's state, once the step it
## shows has had its minimum time. Every command starts red: it was sent.
func _follow_link() -> void:
	var now := Link.now
	if now < _seen_now:
		_commands.clear()  # Link.reset
	_seen_now = now
	var live := {}
	for c in Link.command_states():  # oldest first, so new ids append in order
		live[c["id"]] = true
		if not _commands.has(c["id"]):
			_commands[c["id"]] = {"truth": 0, "shown": 0, "since": now}
		_commands[c["id"]]["truth"] = STEPS.find(c["state"])
	for id: int in _commands.keys():
		var c: Dictionary = _commands[id]
		var held: bool = now - float(c["since"]) < Tuning.COMMAND_STEP_MIN_S
		if not live.has(id):
			# Link forgets a command after its green hold, or when it is cleared.
			if c["truth"] < STEPS.size() - 1 or (c["shown"] == c["truth"] and not held):
				_commands.erase(id)
				continue
		if c["shown"] < c["truth"] and not held:
			c["shown"] += 1
			c["since"] = now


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
