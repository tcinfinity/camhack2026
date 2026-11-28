class_name EarthLaunch
extends Node
## The Earth launch (CB-002 §1.2), the first part of the Launch mission: the
## rocket on the pad at dawn, the countdown, "Hold SPACE to launch", ignition
## and liftoff. Emits done; Launch then starts the tutorial field. Owner: E.
##
## Space is a command like any other (Link.send throttle on/off; the delay is 0
## on Earth) and only apply() changes the engines. The rest is a cutscene, so it
## is drawn straight from this node's state.
##
## The count: from T-EARTH_COUNT_S. It holds at ignition (T-3) until SPACE is
## held; letting go before liftoff shuts the engines down and recycles to
## T-EARTH_RECYCLE_S. After liftoff ENTER skips the rest.
##
## Under --autoplay it holds SPACE by itself (autopilot).

signal done

## Radio callouts by countdown time (negative = T-minus).
const CALLS: Array[Array] = [
	[-10.0, "launch_e_t10"], [-5.0, "launch_e_t5"], [-2.9, "launch_e_ignition"],
	[0.0, "launch_e_liftoff"], [4.0, "launch_e_tower"],
]
const AUTOPILOT_RELEASE_S := 1.5   # after liftoff
const FADE_S := 0.7

var count := 0.0          # seconds; negative before liftoff
var phase := "count"      # count | ascent | done
var holding := false      # SPACE, as the rocket has it
var engine := 0.0         # thrust 0..1
var altitude := 0.0       # metres above the mount
var aborts := 0
var autopilot := GameState.has_arg("--autoplay")
var ascent_s: float = Tuning.pick(Tuning.EARTH_ASCENT_S, Tuning.EARTH_ASCENT_DEMO_S)

var _next_call := 0
var _hold_called := false
var _pilot_holding := false
var _feed: FeedView
var _world: EarthPadWorld
var _overlay: EarthOverlay
var _rumble: EarthRumble


func _init() -> void:
	name = "EarthLaunch"
	count = -float(Tuning.pick(Tuning.EARTH_COUNT_S, Tuning.EARTH_COUNT_DEMO_S))


func _ready() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	_world = EarthPadWorld.new()
	_feed.world.add_child(_world)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_overlay = EarthOverlay.new()
	layer.add_child(_overlay)
	_rumble = EarthRumble.new()
	add_child(_rumble)
	while _next_call < CALLS.size() and float(CALLS[_next_call][0]) < count:
		_next_call += 1
	render(0.0)


## Called by Launch once it has reset Link and the HUD.
func begin() -> void:
	HUD.set_hints("SPACE hold through ignition")
	HUD.set_status({"hull": Tuning.HULL_MAX, "hull_max": Tuning.HULL_MAX})
	Link.radio("launch_e_pad")


## A command that has reached the rocket.
func apply(cmd: Dictionary) -> void:
	if cmd.get("type", "") == "throttle":
		holding = bool(cmd.get("on", false))


func ignition_at() -> float:
	return -Tuning.EARTH_IGNITION_AT_S


## Waiting at ignition for SPACE.
func held_at_ignition() -> bool:
	return phase == "count" and not holding and count >= ignition_at() - 0.001


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary"):
		Link.send({"type": "throttle", "on": true, "label": "Ignition"})
	elif event.is_action_released("primary"):
		Link.send({"type": "throttle", "on": false, "label": "Release"})
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		skip()


## Skips the rest of the cutscene (not the countdown's one input).
func skip() -> void:
	if phase == "ascent":
		_finish()


func _physics_process(delta: float) -> void:
	step(delta)


func _process(delta: float) -> void:
	render(delta)


func step(dt: float) -> void:
	if phase == "done":
		return
	if autopilot:
		_fly()
	if phase == "count":
		_step_count(dt)
	else:
		count += dt
		engine = 1.0
		altitude = 0.5 * Tuning.EARTH_ACCEL * count * count
		if count >= ascent_s:
			_finish()
	while _next_call < CALLS.size() and count >= float(CALLS[_next_call][0]):
		var id: String = CALLS[_next_call][1]
		# "Ignition" only once the engines really are lighting.
		if id == "launch_e_ignition" and not holding:
			break
		Link.radio(id)
		_next_call += 1


func _step_count(dt: float) -> void:
	var ignite := ignition_at()
	if holding:
		count += dt
		if count >= ignite:
			engine = minf(engine + dt / Tuning.EARTH_ENGINE_SPOOL_S, 1.0)
	elif count > ignite + 0.001:
		_abort()
	else:
		count = minf(count + dt, ignite)
		engine = maxf(engine - dt * 1.5, 0.0)
		if count >= ignite and not _hold_called:
			_hold_called = true
			Link.radio("launch_e_hold")
	if count >= 0.0:
		phase = "ascent"
		Audio.sfx("powerup")


## SPACE let go during ignition: engines off, recycle the count.
func _abort() -> void:
	aborts += 1
	count = -Tuning.EARTH_RECYCLE_S
	_hold_called = false
	_next_call = 0
	while float(CALLS[_next_call][0]) < count:
		_next_call += 1
	Link.radio("launch_e_abort")
	HUD.notify("ENGINE SHUTDOWN", "hazard", 3.0, "count recycled · hold SPACE through ignition")


## --autoplay: hold from the prompt, let go after liftoff.
func _fly() -> void:
	var want := phase == "count" and count >= -Tuning.EARTH_PROMPT_AT_S + 0.6
	want = want or (phase == "ascent" and count < AUTOPILOT_RELEASE_S)
	if want != _pilot_holding:
		_pilot_holding = want
		Link.send({"type": "throttle", "on": want, "label": "Ignition" if want else "Release"})


func _finish() -> void:
	if phase == "done":
		return
	phase = "done"
	_rumble.set_level(0.0)
	done.emit()


func render(dt: float) -> void:
	_world.update(engine, altitude, count, dt)
	_rumble.set_level(engine, clampf(1.0 - altitude / 260.0, 0.25, 1.0))
	# Earth footage: no stream glitches (CB-002: the camera is full quality here).
	_feed.suppress_glitch(1.0)
	_draw_overlay()
	_update_objective()


func _draw_overlay() -> void:
	var secs := absi(floori(count) if count >= 0.0 else ceili(-count - 0.001))
	_overlay.clock_text = "T%s%02d:%02d" % ["+" if count >= 0.0 else "−", secs / 60, secs % 60]
	_overlay.state_color = HudStyle.TEXT_DIM
	if phase != "count":
		_overlay.state_text = "Liftoff" if count < 4.0 else "Tower clear"
	elif held_at_ignition():
		_overlay.state_text = "Count holding"
		_overlay.state_color = HudStyle.AMBER
	elif count >= ignition_at() and holding:
		_overlay.state_text = "Ignition sequence"
		_overlay.state_color = HudStyle.AMBER
	else:
		_overlay.state_text = "Terminal count" if count >= -10.0 else "Count running"
	var prompting := phase == "count" and count >= -Tuning.EARTH_PROMPT_AT_S - 0.001
	_overlay.prompt = ""
	if prompting:
		_overlay.prompt = "Keep holding SPACE" if holding else "Hold SPACE to launch"
	_overlay.prompt_held = holding
	_overlay.prompt_fill = clampf((count - ignition_at()) / Tuning.EARTH_IGNITION_AT_S, 0.0, 1.0)
	_overlay.hint = "ENTER  skip" if phase == "ascent" else ""
	_overlay.fade = clampf((count - (ascent_s - FADE_S)) / FADE_S, 0.0, 1.0) if phase != "count" else 0.0
	_overlay.queue_redraw()


func _update_objective() -> void:
	var text := "Countdown"
	if phase != "count":
		text = "Clear the tower"
	elif count >= -Tuning.EARTH_PROMPT_AT_S:
		text = "Hold SPACE through ignition"
	HUD.set_objective("LAUNCH", text, -1.0, "Pad 1 · dawn")
