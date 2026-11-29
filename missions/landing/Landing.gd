extends Mission
## Mars dust-storm landing (CB-002 §1.4). The autopilot has lost its radar lock:
## the player flies the last of the descent by a camera in the lander's nose,
## through the orbiter relay (Tuning.LANDING_DELAY). Owner: E.
##
## WASD tilts, SPACE / SHIFT raise / lower the throttle, E cuts the engines.
## Gusts from changing sides push it off the pad; fuel is short (LandingSim).
## Commands: tilt {x, y}, throttle {on, down}, cutoff {}. Only arriving commands
## change the TRUE lander (LandingSim); the picture and the gauges are drawn from
## Link.displayed_state().
##
## It opens with MarsEntry (entry cutscene, then "prepare for landing"); the
## lander holds still and takes no input until that is done. `intro` = false or
## --landing-phase=fly goes straight to the controls. A crash retry skips it.
##
## result.outcome: "soft" | "hard" (costs LANDING_HARD_DAMAGE hull). A "crash"
## retries from the descent start and is never a result. From the game's
## LANDING_SKIP_AFTER-th failure (GameState.story "landing_fails", gone once she
## is down) the crash screen waits instead: Enter skips (the result is "hard"
## with "assisted"), Space tries again.
##
## Under --autoplay it flies itself (autopilot): it steps a copy of the true
## lander ahead by the commands in flight and steers from there.

const HINTS := "WASD lean · SPACE / SHIFT thrust · E cut"
const CHOICE_HINTS := "ENTER skip the landing · SPACE try again"
const FAILS := "landing_fails"
const CUT_HINT_ALT_M := 18.0   # Houston's cutoff reminder
const AUTOPILOT_CUT_ALT_M := 0.6
const LESSON_MIN_ALT_M := 20.0
const AUTOPILOT_THINK_S := 0.25  # steers no more often than this, like a player
const AUTOPILOT_DECEL := 1.8     # m/s^2 it brakes at
const AUTOPILOT_FALL := 7.0      # fastest it lets the lander fall, m/s

var autopilot := GameState.has_arg("--autoplay")
var intro := GameState.arg_value("--landing-phase") != "fly"
var crashes := 0
var lessons := true    # the pause-and-teach beats
var lesson := ""       # the latest one shown

var _taught: Array[String] = []

var _sim: LandingSim
var _start_state := {}      # shown until the first telemetry arrives
var _flight: Dictionary = Tuning.pick(Tuning.LANDING_FLIGHT, Tuning.LANDING_FLIGHT_DEMO)
var _elapsed := 0.0
var _seen := ""             # outcome Earth has seen
var _after := -1.0          # seconds left before finishing / retrying
var _cut_hinted := false
var _cut_said := false
var _choosing := -1.0       # >= 0: the crash screen has waited this long for a key
var _assisted := false
var _axis := Vector2.ZERO
var _throttle := 0
var _pilot_wait := 0.0
var _pilot_sent := {"tilt": Vector2.ZERO, "throttle": 0, "cut": false}
var _feed: FeedView
var _world: LandingWorld
var _gauges: LandingGauges
var _rumble: EarthRumble
var _intro: MarsEntry
var _layer: CanvasLayer


func _ready() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	_world = LandingWorld.new()
	_feed.world.add_child(_world)
	_feed.set_quality(SceneLook.feed_quality(Tuning.LANDING_QUALITY))
	# The picture is drawn at least at the graphics quality's camera floor.
	GameState.camera_tier_changed.connect(_on_look_changed)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_layer = layer
	_gauges = LandingGauges.new()
	layer.add_child(_gauges)
	_rumble = EarthRumble.new()
	add_child(_rumble)
	Link.command_arrived.connect(_on_command_arrived)
	Audio.music("launch")
	_begin()
	if intro:
		_start_intro()
	else:
		_storm()


func _on_look_changed(_tier: int) -> void:
	_feed.set_quality(SceneLook.feed_quality(Tuning.LANDING_QUALITY))


## The lander waits, hidden, while the entry plays.
func _start_intro() -> void:
	_intro = MarsEntry.new()
	add_child(_intro)   # its feed is the HUD's until the nose camera takes over
	_intro.prepare.connect(_show_nose)
	_intro.done.connect(_take_control)
	_feed.hide()
	_layer.hide()
	HUD.set_hints("")
	Link.radio("landing_entry")


func _show_nose() -> void:
	_feed.show()
	HUD.set_feed(_feed)
	_storm()


func _take_control() -> void:
	if not _feed.visible:
		_show_nose()
	_intro.queue_free()
	_intro = null
	_layer.show()
	HUD.set_hints(HINTS)


func _storm() -> void:
	HUD.notify("DUST STORM", "hazard", 4.0, "radar lock lost · land by hand")
	Link.radio("landing_storm")
	Link.radio("landing_relay")


## From the descent start, with a clean link (also after a crash).
func _begin() -> void:
	_sim = LandingSim.new(_flight)
	_gauges.flight = _flight
	_seen = ""
	_after = -1.0
	_cut_hinted = false
	_cut_said = false
	_choosing = -1.0
	_gauges.verdict = ""
	_gauges.verdict_choice = ""
	_axis = Vector2.ZERO
	_throttle = 0
	_pilot_sent = {"tilt": Vector2.ZERO, "throttle": 0, "cut": false}
	Link.reset(Tuning.LANDING_DELAY)
	Link.set_craft(self)
	HUD.clear()
	HUD.set_mode("landing")
	HUD.set_hints(HINTS)
	HUD.set_status({"hull": GameState.hull, "hull_max": Tuning.HULL_MAX})
	_start_state = get_true_state()
	_draw(0.0)


func get_true_state() -> Dictionary:
	var gust := _sim.next_gust(_sim.time)
	return {
		"position": Vector3(_sim.pos.x, _sim.alt, _sim.pos.y),
		"velocity": Vector3(_sim.vel.x, _sim.vy, _sim.vel.y),
		"tilt": _sim.tilt, "level": _sim.level, "engines": _sim.engines,
		"outcome": _sim.outcome, "flameout": _sim.flameout,
		"fuel": _sim.fuel / float(_flight["fuel_s"]),
		# [push x, push y, seconds] of the announced gust, or [].
		"gust": [] if gust.is_empty() else [gust["push"].x, gust["push"].y, gust["in"]],
		# An Array, so Link takes the newest value instead of blending from zero.
		"touchdown": [_sim.touchdown.x, _sim.touchdown.y, _sim.touchdown.z], "wind": _sim.wind(_sim.time),
		"hull": GameState.hull,
	}


func _on_command_arrived(cmd: Dictionary) -> void:
	_sim.apply(cmd)


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _choosing >= Tuning.LANDING_SKIP_GUARD_S:
		if SkipHint.pressed(event):
			_skip_landing()
		elif event.is_action_pressed("primary"):   # a fresh press, not a held key
			_begin()
		return
	if _finished or _seen != "" or _intro != null:
		return
	if event.is_action_pressed("use_powerup"):
		Link.send({"type": "cutoff", "label": "Engine cutoff"})


## Throttle and tilt are read from the keys as they are, not from their events:
## a key let go while paused, or held through a crash retry, sends none.
func _read_keys() -> void:
	_send_tilt(Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_down", "move_up")))
	var want := int(Input.is_action_pressed("primary")) - int(Input.is_physical_key_pressed(KEY_SHIFT))
	if want != _throttle:
		_command_throttle(want)


func _send_tilt(axis: Vector2) -> void:
	if axis == _axis:
		return
	_axis = axis
	var names: Array[String] = []
	if axis.x != 0.0:
		names.append("right" if axis.x > 0.0 else "left")
	if axis.y != 0.0:
		names.append("forward" if axis.y > 0.0 else "back")
	Link.send({"type": "tilt", "x": axis.x, "y": axis.y,
		"label": "Tilt " + " ".join(names) if not names.is_empty() else "Tilt hold"})


func _command_throttle(dir: int) -> void:
	_throttle = dir
	Link.send({"type": "throttle", "on": dir > 0, "down": dir < 0,
		"label": ["Throttle down", "Throttle hold", "Throttle up"][dir + 1]})


# --- Simulation and what Earth sees ------------------------------------------

func _physics_process(delta: float) -> void:
	if _finished or _intro != null:
		return
	_elapsed += delta
	if _choosing >= 0.0:
		_choosing += delta
	if _seen == "":
		if autopilot:
			_fly(delta)
		else:
			_read_keys()
	_sim.step(delta)
	if _after >= 0.0:
		_after -= delta
		if _after < 0.0:
			_conclude()


func _process(delta: float) -> void:
	_draw(delta)
	_teach()


# --- Lessons (pause-and-teach) -------------------------------------------------

## The controls as soon as they are live, then the first gust as it is
## announced. Not to a lander that is already nearly down.
func _teach() -> void:
	if not lessons or _finished or _intro != null or _seen != "" or _sim.alt < LESSON_MIN_ALT_M:
		return
	if not "landing_teach_fly" in _taught:
		_pause_to_teach("landing_teach_fly")
	elif not "landing_teach_gust" in _taught and not (Link.displayed_state().get("gust", []) as Array).is_empty():   # its banner is up
		_pause_to_teach("landing_teach_gust")


func _pause_to_teach(id: String) -> void:
	_taught.append(id)
	lesson = id
	var text := StoryText.text("radio", id)
	if not autopilot:   # nobody to read to, and it would run into the next lines
		Audio.voice(text, "control", "radio:" + id)
	HUD.teach("", text)


func _draw(delta: float) -> void:
	if _intro != null and _intro.phase == "entry":
		return
	var shown := Link.displayed_state()
	if shown.is_empty():
		shown = _start_state
	_world.update(shown, delta)
	_gauges.show_state(shown, delta)
	var alt: float = (shown["position"] as Vector3).y
	var burning: bool = shown["engines"]
	_rumble.set_level(0.35 + 0.45 * float(shown["level"]) if burning else 0.0)
	if alt < 10.0:
		_feed.suppress_glitch(0.5)
	HUD.set_objective("LANDING", "Land on the pad" if burning else "Coming down", -1.0, "Dust storm · manual")
	if _seen == "" and not burning and shown["outcome"] == "" and not _cut_said:
		_cut_said = true
		Link.radio("landing_cutoff")
	if not _cut_hinted and burning and alt < CUT_HINT_ALT_M:
		_cut_hinted = true
		Link.radio("landing_cut")
		HUD.notify("CUT ENGINES JUST ABOVE THE GROUND", "delay", 4.0, "press E · the command takes %.1f s" % Link.delay)
	if _seen == "" and shown["outcome"] != "":
		_saw(shown["outcome"], shown["touchdown"])


## Earth sees the touchdown.
func _saw(outcome: String, at: Array) -> void:
	_seen = outcome
	Link.radio("landing_" + outcome)
	var pad: Vector3 = Link.displayed_state().get("position", Vector3.ZERO)
	var detail := "%.1f m/s down · %.1f m/s drift · %.0f° tilt · %.0f m from the pad" % [at[0], at[1],
		rad_to_deg(at[2]), Vector2(pad.x, pad.z).length()]
	_gauges.verdict = {"soft": "SOFT LANDING", "hard": "HARD LANDING", "crash": "LANDER LOST"}[outcome]
	_gauges.verdict_detail = detail
	_gauges.verdict_color = {"soft": HudStyle.GREEN, "hard": HudStyle.AMBER, "crash": HudStyle.RED}[outcome]
	Audio.sfx("powerup" if outcome == "soft" else "impact")
	if outcome == "crash":
		crashes += 1
		var fails := int(GameState.story.get(FAILS, 0)) + 1
		GameState.story[FAILS] = fails
		if fails >= Tuning.LANDING_SKIP_AFTER and not autopilot:
			_offer_skip()
		else:
			_after = Tuning.LANDING_RETRY_S
		return
	_come_down(outcome)


## Down for good, softly or hard: the count starts again and the mission ends.
func _come_down(outcome: String) -> void:
	GameState.story.erase(FAILS)
	if outcome == "hard":
		GameState.hull = maxi(GameState.hull - Tuning.LANDING_HARD_DAMAGE, 1)
		HUD.set_status({"hull": GameState.hull})
	_after = Tuning.pick(Tuning.LANDING_OUTCOME_S, Tuning.LANDING_OUTCOME_DEMO_S)


## The crash screen stays up until the player says which way to go on.
func _offer_skip() -> void:
	_choosing = 0.0
	_gauges.verdict_choice = "ENTER · SKIP LANDING      SPACE · TRY AGAIN"
	HUD.set_hints(CHOICE_HINTS)


## The orbiter flies the last of it down: a hard landing, so the story goes on.
func _skip_landing() -> void:
	_choosing = -1.0
	_assisted = true
	_seen = "hard"
	_gauges.verdict = "ASSISTED LANDING"
	_gauges.verdict_detail = "flown down from orbit · hull damaged"
	_gauges.verdict_color = HudStyle.AMBER
	_gauges.verdict_choice = ""
	HUD.set_hints("")
	Link.radio("landing_assist")
	Audio.sfx("impact")
	_come_down("hard")


func _conclude() -> void:
	_after = -1.0
	if _seen == "crash":
		_begin()
		return
	_rumble.set_level(0.0)
	finish({"outcome": _seen, "assisted": _assisted, "hits": crashes, "time": _elapsed, "ore": 0})


# --- Autopilot (--autoplay) ---------------------------------------------------

## The lander as it will be when a command sent now arrives.
func _predicted() -> LandingSim:
	var ahead := _sim.copy()
	var t := 0.0
	for entry: Dictionary in Link.in_flight_commands():
		var arrives: float = entry["remaining"]
		_advance(ahead, arrives - t)
		t = arrives
		ahead.apply(entry["cmd"])
	_advance(ahead, Link.delay - t)
	return ahead


func _advance(sim: LandingSim, seconds: float) -> void:
	var left := seconds
	while left > 0.001:
		sim.step(minf(left, 1.0 / 30.0))
		left -= 1.0 / 30.0


func _fly(dt: float) -> void:
	if _pilot_sent["cut"]:
		return
	var ahead := _predicted()
	if ahead.outcome != "" or ahead.alt <= AUTOPILOT_CUT_ALT_M:
		_pilot_sent["cut"] = true
		Link.send({"type": "cutoff", "label": "Engine cutoff"})
		return
	_pilot_wait -= dt
	if _pilot_wait > 0.0:
		return
	_pilot_wait = AUTOPILOT_THINK_S
	_fly_sideways(ahead)
	_fly_down(ahead)


## Lean back over the pad, against the drift and the wind.
func _fly_sideways(ahead: LandingSim) -> void:
	var want := (-ahead.pos * 0.3).limit_length(2.0)
	var push := (want - ahead.vel) * 1.0 - ahead.wind(ahead.time + 0.3)
	var lean := (push / float(_flight["tilt_accel"])).limit_length(0.26 if ahead.alt > 7.0 else 0.1)
	var error := lean - ahead.tilt
	var axis := Vector2(_bang(error.x, 0.035), _bang(error.y, 0.035))
	if axis != _pilot_sent["tilt"]:
		_pilot_sent["tilt"] = axis
		Link.send({"type": "tilt", "x": axis.x, "y": axis.y, "label": "Tilt"})


## Fall fast up high, then brake along a curve down to a gentle last few metres.
func _fly_down(ahead: LandingSim) -> void:
	var curve := sqrt(1.6 * 1.6 + 2.0 * AUTOPILOT_DECEL * maxf(ahead.alt - 2.0, 0.0))
	var target := minf(curve, AUTOPILOT_FALL)
	var feed := AUTOPILOT_DECEL if curve < AUTOPILOT_FALL and ahead.alt > 2.0 else 0.0
	var accel := float(_flight["gravity"]) + feed + 1.5 * (-target - ahead.vy)
	var level := clampf(accel / float(_flight["thrust"]), 0.0, 1.0)
	var dir := int(_bang(level - ahead.level, 0.07))
	if dir != _pilot_sent["throttle"]:
		_pilot_sent["throttle"] = dir
		_command_throttle(dir)


static func _bang(error: float, deadband: float) -> float:
	return 0.0 if absf(error) < deadband else signf(error)
