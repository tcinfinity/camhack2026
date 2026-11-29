class_name EarthLaunch
extends Node
## The Earth launch (CB-002 §1.2), the first part of the Launch mission: the
## rocket on the pad at dawn, the countdown, "Hold SPACE to launch", ignition,
## the cut to orbit and the trans-Mars injection burn. Emits done; Launch then
## starts the tutorial field. Owner: E.
##
## Space is a command like any other (Link.send throttle on/off; the delay is 0
## on Earth) and only apply() changes the engines. The rest is a cutscene, so it
## is drawn straight from this node's state.
##
## Shots cross-dissolve (ShotDissolve). The clock is mission time: it jumps to
## believable values at each cut (Tuning.EARTH_MET) instead of counting the
## cutscene's seconds, and after the burn a transit card rolls it on by days.
##
## The count: from T-EARTH_COUNT_S. It holds at ignition (T-3) until SPACE is
## held; letting go before liftoff shuts the engines down and recycles to
## T-EARTH_RECYCLE_S. After liftoff the cut plays by itself (Tuning.EARTH_BEATS;
## ENTER skips it) and stops in orbit. There a fresh press of SPACE burns
## towards Mars: let go in the green. Short = press again; at EARTH_TMI_MAX the
## computer cuts the engine. Neither can fail the mission.
##
## Under --autoplay it holds SPACE by itself (autopilot).

signal done

## Radio callouts on the pad, by countdown time (negative = T-minus).
const CALLS: Array[Array] = [
	[-10.0, "launch_e_t10"], [-5.0, "launch_e_t5"], [-4.0, "launch_e_t4"],
	[-2.9, "launch_e_ignition"],
	[0.0, "launch_e_liftoff"],
]
## Callouts after liftoff: [beat, line, also in the short demo cut].
const ASCENT_CALLS: Array[Array] = [
	["tower", "launch_e_tower", true], ["roll", "launch_e_roll", false],
	["maxq", "launch_e_maxq", false], ["meco", "launch_e_meco", true],
	["ses", "launch_e_ses", false], ["seco", "launch_e_seco", true],
	["orbit", "launch_e_orbit", false],
]
## Broadcast-style flight data: [beat, altitude km, speed km/s]; "" = liftoff.
const FLIGHT: Array[Array] = [
	["", 0.0, 0.0], ["tower", 0.2, 0.08], ["maxq", 13.0, 0.46], ["meco", 68.0, 2.3],
	["ses", 92.0, 2.3], ["seco", 200.0, 7.8],
]
const TMI_SPEED := 3.6             # km/s added by the planned burn
const AUTOPILOT_RELEASE_S := 1.5   # after liftoff
const AUTOPILOT_TMI_WAIT_S := 1.5  # looking at the orbit before burning
const FADE_S := 0.7
## Distance from Earth in each shot, as camera quality.
const QUALITY := {"climb": 0.95, "staging": 0.95, "upper": 0.9, "orbit": 0.9, "burn": 0.9,
	"coast": 0.85}

var count := 0.0          # seconds; negative before liftoff
var phase := "count"      # count | ascent | tmi | coast | transit | done
var holding := false      # SPACE, as the rocket has it
var engine := 0.0         # thrust 0..1
var altitude := 0.0       # metres above the mount (pad shot)
var aborts := 0
var burn := 0.0           # trans-Mars injection, 1.0 = the planned speed
var burning := false
var autopilot := GameState.has_arg("--autoplay")
var beats: Dictionary = Tuning.pick(Tuning.EARTH_BEATS, Tuning.EARTH_BEATS_DEMO)

var _calls: Array[Array] = []
var _next_call := 0
var _hold_called := false
var _pilot_holding := false
var _accel: float = Tuning.pick(Tuning.EARTH_ACCEL, Tuning.EARTH_ACCEL_DEMO)
var _burn_s: float = Tuning.pick(Tuning.EARTH_TMI_BURN_S, Tuning.EARTH_TMI_BURN_DEMO_S)
var _coast_s: float = Tuning.pick(Tuning.EARTH_TMI_COAST_S, Tuning.EARTH_TMI_COAST_DEMO_S)
var _transit_s: float = Tuning.pick(Tuning.EARTH_TRANSIT_S, Tuning.EARTH_TRANSIT_DEMO_S)
var _dissolve_s: float = Tuning.pick(Tuning.EARTH_DISSOLVE_S, Tuning.EARTH_DISSOLVE_DEMO_S)
var _phase_t := 0.0       # seconds in tmi / coast / transit
var _shown_shot := ""     # last shot drawn ("" = the pad)
var _met_cut := ""        # the cut the mission clock last jumped to
var _met_from := 0.0      # what it showed then
var _met_since := 0.0     # seconds since that jump
var _met_at := 0.0        # count (or phase time) at the jump
var _met := 0.0           # mission seconds on screen
var _dissolve: ShotDissolve
var _heard := Vector3i.ZERO   # staging cutoffs, separations and pulses sounded
var _burn_t := -1.0       # seconds since the first press of the burn; < 0 before
var _feed: FeedView
var _world: EarthPadWorld     # freed at the cut off the pad
var _orbit: EarthOrbitWorld   # built early, in the tree from that cut
var _overlay: EarthOverlay
var _rumble: EarthRumble


func _init() -> void:
	name = "EarthLaunch"
	count = -float(Tuning.pick(Tuning.EARTH_COUNT_S, Tuning.EARTH_COUNT_DEMO_S))
	_calls = CALLS.duplicate()
	for call: Array in ASCENT_CALLS:
		if call[2] or not GameState.demo_mode:
			_calls.append([beats[call[0]], call[1]])
	_calls.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_orbit) and not _orbit.is_inside_tree():
		_orbit.free()


func _ready() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	_world = EarthPadWorld.new()
	_feed.world.add_child(_world)
	_orbit = EarthOrbitWorld.new()
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_dissolve = ShotDissolve.new()
	layer.add_child(_dissolve)
	_overlay = EarthOverlay.new()
	_overlay.gauge_max = Tuning.EARTH_TMI_MAX
	_overlay.gauge_green = Tuning.EARTH_TMI_GREEN
	layer.add_child(_overlay)
	_rumble = EarthRumble.new()
	add_child(_rumble)
	_skip_calls_before(count)
	render(0.0)


## Called by Launch once it has reset Link and the HUD.
func begin() -> void:
	HUD.set_hints("SPACE hold through ignition")
	HUD.set_status({"hull": Tuning.HULL_MAX, "hull_max": Tuning.HULL_MAX})
	Link.radio("launch_e_pad")


## A command that has reached the rocket.
func apply(cmd: Dictionary) -> void:
	if cmd.get("type", "") != "throttle":
		return
	holding = bool(cmd.get("on", false))
	if phase != "tmi":
		return
	# Only a press made in orbit burns: one held since the pad does nothing.
	if holding:
		burning = true
		_burn_t = maxf(_burn_t, 0.0)
	elif burning:
		_end_burn()


func ignition_at() -> float:
	return -Tuning.EARTH_IGNITION_AT_S


## Waiting at ignition for SPACE.
func held_at_ignition() -> bool:
	return phase == "count" and not holding and count >= ignition_at() - 0.001


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary"):
		Link.send({"type": "throttle", "on": true, "label": "Burn" if phase == "tmi" else "Ignition"})
	elif event.is_action_released("primary"):
		Link.send({"type": "throttle", "on": false, "label": "Cutoff" if phase == "tmi" else "Release"})
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		skip()


## Skips the cut to orbit (never the two inputs: the countdown and the burn).
func skip() -> void:
	if phase != "ascent":
		return
	count = beats["end"]
	_skip_calls_before(count + 0.001)
	_enter_tmi()
	render(0.0)


func _skip_calls_before(t: float) -> void:
	_next_call = 0
	while _next_call < _calls.size() and float(_calls[_next_call][0]) < t:
		_next_call += 1


func _physics_process(delta: float) -> void:
	step(delta)


func _process(delta: float) -> void:
	render(delta)


func step(dt: float) -> void:
	if phase == "done":
		return
	if autopilot:
		_fly()
	match phase:
		"count":
			_step_count(dt)
		"ascent":
			count += dt
			engine = _thrust(count)
			altitude = 0.5 * _accel * count * count
			if count >= beats["end"]:
				_enter_tmi()
		"tmi":
			count += dt
			_step_tmi(dt)
		"coast":
			count += dt
			_phase_t += dt
			engine = 0.0
			if _phase_t >= _coast_s:
				phase = "transit"
				_phase_t = 0.0
		"transit":
			_phase_t += dt
			if _phase_t >= _transit_s:
				_finish()
				return
	while _next_call < _calls.size() and count >= float(_calls[_next_call][0]):
		var id: String = _calls[_next_call][1]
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
	_skip_calls_before(count)
	Link.radio("launch_e_abort")
	HUD.notify("ENGINE SHUTDOWN", "hazard", 3.0, "count recycled · hold SPACE through ignition")


## Thrust after liftoff: full first stage, nothing while it separates, then the
## second stage until its cutoff.
func _thrust(t: float) -> float:
	if t < beats["meco"]:
		return 1.0
	if t < beats["ses"] or t >= beats["seco"]:
		return 0.0
	return 0.7


func _enter_tmi() -> void:
	phase = "tmi"
	_phase_t = 0.0
	engine = 0.0
	Link.radio("launch_e_tmi")
	HUD.set_hints("SPACE hold to burn · let go in the green")


func _step_tmi(dt: float) -> void:
	_phase_t += dt
	if _burn_t >= 0.0:
		_burn_t += dt
	engine = 0.7 if burning else 0.0
	if burning:
		burn = minf(burn + dt / _burn_s, Tuning.EARTH_TMI_MAX)
		if burn >= Tuning.EARTH_TMI_MAX:
			_end_burn()


func _end_burn() -> void:
	burning = false
	engine = 0.0
	if burn < Tuning.EARTH_TMI_GREEN.x:
		Link.radio("launch_e_tmi_short")
		HUD.notify("BURN SHORT", "hazard", 3.0, "hold SPACE again")
		return
	Link.radio("launch_e_tmi_good" if burn <= Tuning.EARTH_TMI_GREEN.y else "launch_e_tmi_long")
	Audio.sfx("powerup")
	phase = "coast"
	_phase_t = 0.0
	HUD.set_hints("")


## --autoplay: hold from the prompt, let go after liftoff; in orbit, burn and
## let go at the planned speed.
func _fly() -> void:
	var want := false
	match phase:
		"count":
			want = count >= -Tuning.EARTH_PROMPT_AT_S + 0.6
		"ascent":
			want = count < AUTOPILOT_RELEASE_S
		"tmi":
			want = _phase_t >= AUTOPILOT_TMI_WAIT_S and burn < 1.0
	if want != _pilot_holding:
		_pilot_holding = want
		Link.send({"type": "throttle", "on": want, "label": "Burn" if want else "Release"})


func _finish() -> void:
	if phase == "done":
		return
	phase = "done"
	_rumble.set_level(0.0)
	done.emit()


# --- Drawing -----------------------------------------------------------------

## On the pad cameras until the cut, then the high world.
func on_pad() -> bool:
	return phase == "count" or (phase == "ascent" and count < float(beats["high"]))


func render(dt: float) -> void:
	_step_clock(dt)
	if on_pad():
		_world.update(engine, altitude, count, dt)
		# Roll programme: the stack turns onto its heading.
		var roll: float = beats["roll"]
		_world.rocket.rotation.y = smoothstep(roll - 0.5, roll + 2.5, count) * 1.3
		_rumble.set_level(engine, clampf(1.0 - altitude / 260.0, 0.25, 1.0))
		_feed.set_quality(1.0)
	else:
		var shot := _shot()
		if shot != _shown_shot:
			# A hard cut at main engine cutoff: a dissolve would hide it.
			if shot != "staging":
				_dissolve.grab(_feed, _dissolve_s)   # still the old shot's last frame
			_shown_shot = shot
		_leave_pad()
		_feed.set_quality(QUALITY[shot])
		_orbit.update(shot, _shot_time(), _look(), dt)
		_rumble.set_level(maxf(engine, maxf(_orbit.staging.first, _orbit.staging.upper)), 0.3)
		_sound_staging()
	# Earth footage: no stream glitches (CB-002: the camera is full quality here).
	_feed.suppress_glitch(1.0)
	_draw_overlay()
	_update_objective()
	if phase == "ascent" and not on_pad():
		HUD.set_hints("")


## A thud at each cutoff, a clunk as the stages part, a hiss per cold-gas pulse
## (Audio's one-shots, pitched).
func _sound_staging() -> void:
	var fx := _orbit.staging
	var now := Vector3i(fx.cutoffs, fx.separations, fx.upper_rcs.pulses)
	if now.x > _heard.x:
		Audio.sfx("impact", 0.45)
	if now.y > _heard.y:
		Audio.sfx("impact", 0.7)
	if now.z > _heard.z:
		Audio.sfx("impact", 3.5)
	_heard = now


func _leave_pad() -> void:
	if _world == null:
		return
	_feed.world.remove_child(_world)
	_world.queue_free()
	_world = null
	_feed.world.add_child(_orbit)


func _shot() -> String:
	match phase:
		"tmi":
			return "orbit" if _burn_t < 0.0 else "burn"
		"coast", "transit", "done":
			return "coast"
	if count < beats["meco"]:
		return "climb"
	if count < beats["upper"]:
		return "staging"
	# The second-stage camera stays to watch its engine cut off.
	return "upper" if count < beats["orbit"] else "orbit"


func _shot_time() -> float:
	match _shot():
		"climb":
			return count - float(beats["high"])
		"staging":
			return count - float(beats["meco"])
		"upper":
			return count - float(beats["upper"])
		"burn":
			return _burn_t
		"coast":
			# The same pull-back however short the cut (the demo's is half).
			return _phase_t * Tuning.EARTH_TMI_COAST_S / _coast_s
		"transit", "done":
			return Tuning.EARTH_TMI_COAST_S + _phase_t
	return count - float(beats["seco"])


## What EarthOrbitWorld should show now.
func _look() -> Dictionary:
	var high: float = beats["high"]
	var meco: float = beats["meco"]
	var seco: float = beats["seco"]
	var pitch := _curve([[high, 0.3], [meco, 0.95], [seco, 1.52]])
	var height := _curve([[high, 45.0], [meco, 75.0], [seco, 115.0]]) + burn * 110.0
	if phase in ["coast", "transit", "done"]:
		height += pow(_shot_time(), 2.0) * 340.0
	var upper := engine if count >= float(beats["ses"]) else 0.0
	return {
		"pitch": pitch, "height": height,
		"first": engine if phase == "ascent" and count < meco else 0.0,
		"upper": upper,
		"sep": count - float(beats["sep"]) if count >= float(beats["sep"]) else -1.0,
		"sky": _curve([[high, 0.15], [meco, 0.85], [float(beats["ses"]), 1.0]]),
	}


## Piecewise linear over [time, value] points, at the current count.
func _curve(points: Array) -> float:
	var t0 := float(points[0][0])
	var v0 := float(points[0][1])
	if count <= t0:
		return v0
	for p: Array in points:
		var t1 := float(p[0])
		if count <= t1:
			return lerpf(v0, float(p[1]), (count - t0) / maxf(t1 - t0, 0.001))
		t0 = t1
		v0 = float(p[1])
	return v0


## Altitude in km and speed in km/s for the readout.
func flight_data() -> Vector2:
	var alt: Array = []
	var speed: Array = []
	for row: Array in FLIGHT:
		var t := 0.0 if row[0] == "" else float(beats[row[0]])
		alt.append([t, row[1]])
		speed.append([t, row[2]])
	return Vector2(_curve(alt), _curve(speed) + burn * TMI_SPEED)


## The event now on the broadcast clock.
func _event_name() -> String:
	if phase == "tmi":
		return "Trans-Mars injection" if _burn_t >= 0.0 else "Earth orbit"
	if phase in ["coast", "transit", "done"]:
		return "Mars bound"
	var events: Array[Array] = [["orbit", "Earth orbit"], ["seco", "Engine cutoff"],
		["ses", "Second stage burn"], ["sep", "Stage separation"], ["meco", "Main engine cutoff"],
		["maxq", "Max Q"]]
	for e: Array in events:
		if count >= float(beats[e[0]]):
			return e[1]
	if count >= float(beats["roll"]) and count >= float(beats["tower"]):
		return "Roll programme"
	return "Tower clear" if count >= float(beats["tower"]) else "Liftoff"


## Which part of the flight the mission clock is in.
func _clock_cut() -> String:
	match phase:
		"count":
			return "count"
		"tmi":
			return "tmi"
		"coast":
			return "tmi" if _met_cut == "tmi" else _met_cut
		"transit", "done":
			return "transit"
	if on_pad():
		return "count"
	return _shot() if _shot() in Tuning.EARTH_MET else _met_cut


## Mission time ticks from the value of the last cut; a cut rolls the clock up
## to its new value while the shots dissolve.
func _step_clock(dt: float) -> void:
	var cut := _clock_cut()
	var now := count
	if cut != _met_cut:
		_met_cut = cut
		_met_from = _met
		_met_since = 0.0
		_met_at = now
	_met_since += dt
	if cut == "count":
		_met = count
		return
	var target: float = Tuning.EARTH_MET[cut] + maxf(now - _met_at, 0.0)
	_met = lerpf(_met_from, target, smoothstep(0.0, 1.0, _met_since / _dissolve_s))


## Seconds of mission time on the clock; negative before liftoff.
func mission_time() -> float:
	return _met


static func clock_string(t: float) -> String:
	var secs := absi(floori(t) if t >= 0.0 else ceili(-t - 0.001))
	var sign := "+" if t >= 0.0 else "−"
	if secs >= 86400:
		return "T%s%d d %02d:%02d" % [sign, secs / 86400, secs / 3600 % 24, secs / 60 % 60]
	return "T%s%02d:%02d:%02d" % [sign, secs / 3600, secs / 60 % 60, secs % 60]


func _draw_overlay() -> void:
	_overlay.clock_text = clock_string(_met)
	_overlay.state_color = HudStyle.TEXT_DIM
	_overlay.readout = ""
	if phase != "count":
		_overlay.state_text = _event_name()
		var data := flight_data()
		_overlay.readout = "ALT %3.0f km   %4.1f km/s" % [data.x, data.y]
	elif held_at_ignition():
		_overlay.state_text = "Count holding"
		_overlay.state_color = HudStyle.AMBER
	elif count >= ignition_at() and holding:
		_overlay.state_text = "Ignition sequence"
		_overlay.state_color = HudStyle.AMBER
	else:
		_overlay.state_text = "Terminal count" if count >= -10.0 else "Count running"
	_draw_prompt()
	_overlay.transit = clampf(_phase_t / 0.6, 0.0, 1.0) if phase == "transit" else 0.0
	_overlay.hint = "ENTER  skip" if phase == "ascent" else ""
	_overlay.fade = _fade()
	_overlay.queue_redraw()


func _draw_prompt() -> void:
	_overlay.prompt = ""
	_overlay.prompt_detail = ""
	_overlay.gauge = -1.0
	_overlay.prompt_held = holding
	_overlay.prompt_alpha = 1.0
	_overlay.prompt_fill = clampf((count - ignition_at()) / Tuning.EARTH_IGNITION_AT_S, 0.0, 1.0)
	if phase == "count" and count >= -Tuning.EARTH_PROMPT_AT_S - 0.001:
		_overlay.prompt = "Keep holding SPACE" if holding else "Hold SPACE to launch"
	elif phase == "tmi":
		_overlay.prompt_held = burning
		_overlay.prompt = "Start burn toward Mars"
		if burning:
			_overlay.prompt = "Let go now" if burn >= Tuning.EARTH_TMI_GREEN.x else "Burning"
		_overlay.prompt_detail = "Trans-Mars injection"
		_overlay.gauge = burn
		_overlay.gauge_text = "%.2f" % (burn * TMI_SPEED)
		_overlay.gauge_target = "/ %.2f km/s" % TMI_SPEED
		# Slow fade-in; at once if the player is already burning.
		var wait: float = Tuning.pick(Tuning.EARTH_TMI_FADE_S, Tuning.EARTH_TMI_FADE_DEMO_S)
		_overlay.prompt_alpha = 1.0 if _burn_t >= 0.0 else smoothstep(0.0, wait, _phase_t - wait * 0.25)


func _fade() -> float:
	match phase:
		"coast":
			return clampf((_phase_t - (_coast_s - FADE_S)) / FADE_S, 0.0, 1.0)
		"transit", "done":
			return 1.0
	return 0.0


func _update_objective() -> void:
	var text := "Countdown"
	var detail := "Pad 1 · dawn"
	match phase:
		"count":
			if count >= -Tuning.EARTH_PROMPT_AT_S:
				text = "Hold SPACE through ignition"
		"ascent":
			text = "Ride to orbit"
			detail = "Ascent"
		"tmi":
			text = "Burn toward Mars"
			detail = "Low Earth orbit"
		"coast", "transit", "done":
			text = "Leaving Earth"
			detail = "Next stop: Mars"
	HUD.set_objective("LAUNCH", text, -1.0, detail)
