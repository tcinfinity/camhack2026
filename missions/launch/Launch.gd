extends Mission
## Launch (CB-002 §1.2-1.3). First the Earth part (EarthLaunch: pad, countdown,
## hold SPACE, liftoff), then the tutorial field.
##
## The older throttle-gauge liftoff and debris climb (build prompt §5.1) are no
## longer on the play path; `earth = false` or --launch-phase=climb reach them.
##
## Same rules as every mission: input goes through Link.send, the TRUE rocket
## (LaunchRocket) only changes when commands arrive, and the visible rocket and
## the gauge are drawn from Link.displayed_state().
##
## Debris in the climb and asteroids in the field fly at the rocket (drawn live,
## tracked as hazards). Three hits restart the current phase from its start.
## Until the radio line "launch_predictor_off" ARRIVES, a dashed outline shows
## the TRUE position: "est. true position (tutorial only)".
## For the field's last LAUNCH_BLIND_S (shorter in --demo) Houston says the targeting telemetry is
## going; when that line arrives the crosshair flickers and switches off.
## A player who has not steered at the first red crosshair is paused and told to
## move (LaunchMoveNow).
##
## The field is the tutorial (CB-002 §1.3): slow rocks, pause-and-teach beats
## (LaunchTeach) and the delay ramping 0.2 -> 1.0 s. start_tutorial() starts it
## from a clean state; it ends the mission itself. Anything that runs before it
## (Earth cutscene, orbit, TMI burn) calls start_tutorial() when done.
##
## After the field, a launch that began on the pad goes on to MarsArrival
## (approach, trim, orbit insertion) and finishes in orbit.
##
## Flags (after `--`): --launch-phase=climb|field|arrival skips ahead (captures).

const ROCKET_ART := preload("res://art/rocket_detailed.gd")
const PAD_ART := preload("res://art/launch_pad.tscn")
const EARTH_SKY_TOP := Color("3a6ea8")
const EARTH_SKY_HORIZON := Color("b9d3ea")
const SPACE_TOP := Color("05060d")
const SPACE_HORIZON := Color("141830")
const STAR_COUNT := 160
const CAM_LIFTOFF_POS := Vector3(3.2, 1.6, 8.0)
const CAM_LIFTOFF_LOOK := Vector3(0.0, 2.8, 0.0)
const HELPER_SIZE := Vector2(2.6, 2.6)
const GAUGE_OFFSET := Vector2(200.0, -190.0)   # from the screen centre (1600x900 reference)
const HELPER_LABEL := "est. true position (tutorial only)"
const NEXT_LINE := "Next stop: Mars. Delay: 2 seconds."
const ORBIT_LINE := "In Mars orbit. Next: entry and landing."

## false = start at the old throttle liftoff, without the Earth part (tests).
var earth := true

var _rocket := LaunchRocket.new()
var _earth: EarthLaunch
var _arrival: MarsArrival
var _phase := "liftoff"       # earth | liftoff | climb | field | arrival | done
var _phase_t := 0.0           # seconds in the current phase (Earth time)
var _launch_t := -1.0         # seconds since Earth saw liftoff; < 0 before
var _elapsed := 0.0
var _last_axis := Vector2.ZERO
var _delay_line_sent := false
var _shown_misses := 0
var _hits := 0                # hits Earth has seen, over all restarts
var _shown_hull := Tuning.HULL_MAX
var _restart_in := -1.0
var _objective_text := ""
var _objective_detail := ""
var _objective_progress := -2.0
var _shake := 0.0
var _helper_on := false
var _helper_track := -1
var _predictor_line_sent := false
var _targeting_line_sent := false
var _targeting_lost_s := -1.0   # seconds since Earth heard it; < 0 while targeting works
var _predictor_off_before: float = Tuning.pick(
	Tuning.LAUNCH_PREDICTOR_OFF_BEFORE, Tuning.LAUNCH_PREDICTOR_OFF_BEFORE_DEMO)
var _teach := LaunchTeach.new(GameState.demo_mode)
var _climb_s: float = Tuning.pick(Tuning.LAUNCH_CLIMB_S, Tuning.LAUNCH_CLIMB_DEMO_S)
var _field_s: float = Tuning.pick(Tuning.LAUNCH_FIELD_S, Tuning.LAUNCH_FIELD_DEMO_S)
var _blind_s: float = Tuning.pick(Tuning.LAUNCH_BLIND_S, Tuning.LAUNCH_BLIND_DEMO_S)

var _camera: Camera3D
var _rocket_view: Node3D
var _pad: Node3D
var _sky: ProceduralSkyMaterial
var _stars: MeshInstance3D
var _gauge: ThrottleGauge
var _feed: FeedView
var _tag_anchor: Node3D
var _field: LaunchField
var _helper: MeshInstance3D
var _reticle := LaunchReticle.new()
var _move_now := LaunchMoveNow.new()


func _ready() -> void:
	var skip := GameState.arg_value("--launch-phase")
	var demo_cut := has_meta("demo_cut")   # --demo: straight into the field
	if earth and skip == "" and not demo_cut:
		_earth = EarthLaunch.new()
		add_child(_earth)   # before the tutorial's feed, so the HUD keeps that one
	_build_world()
	add_child(_move_now)
	_move_now.resumed.connect(func() -> void: _resend_axis.call_deferred())
	Debug.skip_mission.connect(_move_now.close)
	Link.reset(0.0)
	Link.set_craft(self)
	Link.command_arrived.connect(_on_command_arrived)
	Link.radio_arrived.connect(_on_radio_arrived)
	HUD.clear()
	HUD.set_mode("launch")
	HUD.set_hints("SPACE hold to throttle")
	HUD.set_telemetry_anchor(_tag_anchor)
	_update_objective(Tuning.HULL_MAX)
	Audio.music("launch")
	HUD.teach_done.connect(func(_id: String) -> void: _resend_axis.call_deferred())
	if _earth != null:
		_start_earth()
	elif skip == "field" or (demo_cut and skip == ""):
		start_tutorial()
	elif skip == "arrival":
		start_tutorial.call_deferred()
		_start_arrival.call_deferred()
	elif skip == "climb":
		_rocket.launched = true
		_launch_t = Tuning.LAUNCH_PITCH_S
		_enter("climb")
	else:
		Link.radio("launch_hold")
	if _earth == null:
		_draw_displayed(0.0)


## The Earth part is on screen: the tutorial's feed waits, hidden and undrawn.
func _start_earth() -> void:
	_phase = "earth"
	_feed.hide()
	_feed.world.disable_3d = true
	_gauge.hide()   # the old liftoff's gauge
	HUD.set_telemetry_anchor(null)
	_earth.done.connect(start_tutorial)
	_earth.begin()


func _end_earth() -> void:
	if _earth == null:
		return
	_earth.process_mode = Node.PROCESS_MODE_DISABLED
	_earth.queue_free()
	_earth = null
	_feed.show()
	_feed.world.disable_3d = false
	HUD.set_telemetry_anchor(_tag_anchor)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.get_parent().add_child(black)
	var tween := black.create_tween()
	tween.tween_property(black, "color:a", 0.0, Tuning.EARTH_FADE_IN_S)
	tween.tween_callback(black.queue_free)


## Mars ahead: the field's last picture dissolves into the arrival.
func _start_arrival() -> void:
	_phase = "arrival"
	_helper_on = false
	_update_helper()
	_reticle.hide()
	_field.mode = ""
	_gauge.hide()
	HUD.clear()
	_arrival = MarsArrival.new()
	add_child(_arrival)
	_arrival.done.connect(_enter.bind("done"))
	_arrival.begin(_feed)
	_feed.hide()
	_feed.world.disable_3d = true


## ENTRY POINT for whatever runs before the tutorial: starts the asteroid field
## from a clean state (fresh ship in the chase view, link reset to the tutorial's
## first delay, beats, helper) whatever came before. The field ends with finish().
func start_tutorial() -> void:
	_end_earth()
	_rocket = LaunchRocket.new()
	_rocket.launched = true
	_launch_t = maxf(_launch_t, Tuning.LAUNCH_PITCH_S + _climb_s)   # chase view, ground gone
	_field.clear()
	_restart_in = -1.0
	_targeting_lost_s = -1.0
	_shown_hull = Tuning.HULL_MAX
	_shown_misses = 0
	_last_axis = Vector2.ZERO
	# --demo has no climb: the delay is there from the first second.
	Link.reset(Tuning.LAUNCH_DELAY_FIELD if has_meta("demo_cut") else Tuning.LAUNCH_DELAY_CLIMB)
	Link.set_craft(self)
	HUD.set_hints("WASD steer")
	_enter("field")


## Still on the Earth part: pad, ascent, staging, orbit or the burn for Mars.
func in_prologue() -> bool:
	return _phase == "earth"


## --present's TAB: cuts the rest of the Earth part, its lines with it, and
## starts the asteroid field as its end would have.
func skip_to_field() -> void:
	if not in_prologue():
		return
	Audio.stop_voice()
	HUD.clear()
	_objective_text = ""   # the Earth part wrote over it
	start_tutorial()


## A key held through a teach pause has to be sent again once the game resumes.
func _resend_axis() -> void:
	if _phase in ["climb", "field"] and is_inside_tree():
		send_axis(Vector2(Input.get_axis("move_left", "move_right"),
			Input.get_axis("move_down", "move_up")))


func _build_world() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	var world := Node3D.new()
	world.name = "LaunchWorld"
	_feed.world.add_child(world)
	world.add_child(_environment())
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, -30.0, 0.0)
	sun.light_energy = 0.9
	world.add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 60.0
	_camera.far = 1000.0
	_camera.current = true
	world.add_child(_camera)
	_pad = PAD_ART.instantiate()
	_pad.position.y = -0.3
	world.add_child(_pad)
	_rocket_view = ROCKET_ART.new()
	world.add_child(_rocket_view)
	_tag_anchor = Node3D.new()   # the telemetry tag hangs below the rocket, not on its engine
	_tag_anchor.name = "TelemetryAnchor"
	world.add_child(_tag_anchor)
	_stars = _make_stars()
	world.add_child(_stars)
	_field = LaunchField.new()
	world.add_child(_field)
	_helper = _make_helper()
	world.add_child(_helper)
	_reticle.visible = false
	world.add_child(_reticle)
	var overlay := CanvasLayer.new()
	overlay.layer = 5
	add_child(overlay)
	_gauge = ThrottleGauge.new()
	overlay.add_child(_gauge)
	_place_gauge()
	get_viewport().size_changed.connect(_place_gauge)


## The gauge sits right of the rocket, measured from the screen centre so it
## stays beside it on any aspect ratio.
func _place_gauge() -> void:
	var view := get_viewport().get_visible_rect().size
	_gauge.position = Vector2(view.x * 0.5 + GAUGE_OFFSET.x, view.y * 0.5 + GAUGE_OFFSET.y)


func _environment() -> WorldEnvironment:
	_sky = ProceduralSkyMaterial.new()
	_sky.sky_top_color = EARTH_SKY_TOP
	_sky.sky_horizon_color = EARTH_SKY_HORIZON
	_sky.ground_horizon_color = EARTH_SKY_HORIZON
	_sky.ground_bottom_color = EARTH_SKY_TOP
	_sky.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = _sky
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c8d0e0")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	return we


func _unhandled_input(event: InputEvent) -> void:
	if _finished or _arrival != null:
		return
	if _phase == "liftoff":
		if event.is_action_pressed("primary"):
			Link.send({"type": "throttle", "on": true})
		elif event.is_action_released("primary"):
			Link.send({"type": "throttle", "on": false})
		return
	if _launch_t < 0.0:
		return
	for action: String in ["move_left", "move_right", "move_up", "move_down"]:
		if event.is_action(action):
			send_axis(Vector2(Input.get_axis("move_left", "move_right"),
				Input.get_axis("move_down", "move_up")))
			return


# --- Read-only accessors (scenes/DemoPilot.gd and tests) ---------------------
# They read the TRUE state. Never use them to draw anything the player sees.

## TRUE throttle level, 0..1.
func throttle() -> float:
	return _rocket.throttle


## True once Earth has seen the liftoff (steering is open from then on).
func is_flying() -> bool:
	return _launch_t >= 0.0 and _arrival == null


## Rocks still in play, as copies: {pos: Vector3, radius: float, crossed: bool}.
## pos.z < 0 is ahead; a rock reaches the rocket's plane at z = 0.
func incoming_rocks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rock in _field.rocks:
		out.append({"pos": rock["pos"], "radius": rock["radius"], "crossed": rock["crossed"]})
	return out


## TRUE rocket position in the steering box.
func true_rocket_pos() -> Vector2:
	return _rocket.pos


## Sends the held direction when it changes (contract: axis, -1..1).
func send_axis(axis: Vector2) -> void:
	if axis == _last_axis or _arrival != null:
		return
	_last_axis = axis
	if axis != Vector2.ZERO:
		_move_now.steered()
	Link.send({"type": "axis", "x": axis.x, "y": axis.y})


func _physics_process(delta: float) -> void:
	if _earth != null or _arrival != null:
		return
	_rocket.step(delta)
	_field.step(delta, _rocket)


func _on_command_arrived(cmd: Dictionary) -> void:
	if _earth != null:
		_earth.apply(cmd)
		return
	if _arrival != null:
		_arrival.apply(cmd)
		return
	_rocket.apply(cmd)


func _on_radio_arrived(line_id: String, _lateness: float) -> void:
	if line_id == "launch_predictor_off":
		_helper_on = false
	elif line_id == "launch_targeting_off":
		_targeting_lost_s = 0.0


func _process(delta: float) -> void:
	_elapsed += delta
	if _earth != null:
		# The HUD's camera tag reads this feed (hidden): keep it with the one on screen.
		_feed.set_quality(_earth._feed.quality)
		return
	if _arrival != null:
		_feed.set_quality(_arrival._feed.quality)
		return
	_phase_t += delta
	var shown := Link.displayed_state()
	if _launch_t < 0.0 and shown.get("launched", false):
		_launch_t = 0.0
		_enter("climb")
	elif _launch_t >= 0.0:
		_launch_t += delta
	_watch_misses(int(shown.get("misses", 0)))
	match _phase:
		"climb":
			if not _delay_line_sent and _phase_t >= _climb_s * 0.5:
				_delay_line_sent = true
				Link.radio("launch_delay_03")   # once the delay has reached 0.2 s
			if _phase_t >= _climb_s:
				_enter("field")
		"field":
			_teach.update(_phase_t, _field, _rocket)
			if Tuning.FEED_DELAY > 0.0 and not _predictor_line_sent \
					and _phase_t >= _field_s - _blind_s - _predictor_off_before:
				_predictor_line_sent = true
				Link.radio("launch_predictor_off")   # the helper goes when it arrives
			if not _targeting_line_sent and _phase_t >= _field_s - _blind_s:
				_targeting_line_sent = true
				Link.radio("launch_targeting_off")   # the crosshair goes when it arrives
			if _phase_t >= _field_s:
				if earth and not has_meta("demo_cut"):
					_start_arrival()
					return
				_enter("done")
	var hull := int(shown.get("hull", Tuning.HULL_MAX))
	_watch_hull(hull)
	if _restart_in >= 0.0:
		_restart_in -= delta
		if _restart_in < 0.0:
			_restart()
	_field.update_view()
	# The camera link weakens as the ship gets further from Earth.
	var gone := clampf(_phase_t / _field_s, 0.0, 1.0) if _phase == "field" else float(_phase == "done")
	_feed.set_quality(lerpf(Tuning.FIELD_QUALITY.x, Tuning.FIELD_QUALITY.y, gone))
	var shown_pos: Vector3 = shown.get("position", Vector3.ZERO)
	if _field.next_arrival_in(Vector2(shown_pos.x, shown_pos.y)) <= Tuning.GLITCH_HAZARD_GUARD:
		_feed.suppress_glitch(Tuning.GLITCH_HAZARD_GUARD)
	_update_helper()
	_update_reticle(Vector2(shown_pos.x, shown_pos.y), delta)
	_draw_displayed(delta)
	_watch_first_red()
	HUD.set_status({"hull": hull, "hull_max": Tuning.HULL_MAX})
	_update_objective(hull)


## Top-right objective (HUD.set_objective): what to do in this phase and how far
## through it Earth is. Re-sent only when what it shows changes.
func _update_objective(hull: int) -> void:
	var text := ""
	var progress := -1.0
	match _phase:
		"liftoff":
			text = "Lift off: let go in the green"
		"climb":
			text = "Climb out through the debris"
			progress = clampf(_phase_t / _climb_s, 0.0, 1.0)
		"field":
			text = "Cross the asteroid field"
			progress = clampf(_phase_t / _field_s, 0.0, 1.0)
		_:
			text = "Clear of the field"
			progress = 1.0
	var detail := "Hull %d / %d" % [hull, Tuning.HULL_MAX]
	if text == _objective_text and detail == _objective_detail \
			and absf(progress - _objective_progress) < 0.002:
		return
	_objective_text = text
	_objective_detail = detail
	_objective_progress = progress
	HUD.set_objective("LAUNCH", text, progress, detail)


## Hits and hull breach, as Earth sees them in telemetry.
func _watch_hull(hull: int) -> void:
	if hull >= _shown_hull:
		_shown_hull = hull
		return
	_hits += _shown_hull - hull
	_shown_hull = hull
	_shake = Tuning.LAUNCH_SHAKE_S
	Audio.sfx("impact")
	if hull > 0:
		HUD.notify("HULL HIT", "hazard", 2.0, "hull %d/%d" % [hull, Tuning.HULL_MAX])
	elif _restart_in < 0.0 and _phase in ["climb", "field"]:
		_restart_in = Tuning.LAUNCH_RESTART_S
		HUD.banner("HULL BREACH · RESTARTING %s" % _phase.to_upper(), "critical",
			Tuning.LAUNCH_RESTART_S)


## Checkpoint: the start of the current phase, with a fresh rocket and link.
func _restart() -> void:
	var phase := _phase
	if phase == "field":
		start_tutorial()   # the beats already shown stay shown
		HUD.notify("CHECKPOINT", "info", 2.5, "hull restored")
		return
	_rocket = LaunchRocket.new()
	_rocket.launched = true
	_field.clear()
	Link.reset(0.0)
	Link.set_craft(self)
	_shown_hull = Tuning.HULL_MAX
	_shown_misses = 0
	_last_axis = Vector2.ZERO
	_enter(phase)
	HUD.notify("CHECKPOINT", "info", 2.5, "hull restored")


## The targeting crosshair (tutorial): predicted from the commands in flight.
## Once targeting is lost it flickers, then stays off.
func _update_reticle(shown: Vector2, delta: float) -> void:
	_reticle.visible = _phase in ["climb", "field"]
	if _reticle.visible and _targeting_lost_s >= 0.0:
		var before := _targeting_lost_s
		_targeting_lost_s += delta
		var flickering := _targeting_lost_s < Tuning.LAUNCH_RETICLE_FLICKER_S
		_reticle.visible = flickering \
			and fmod(_targeting_lost_s * Tuning.LAUNCH_RETICLE_FLICKER_HZ, 1.0) < 0.5
		if not flickering and before < Tuning.LAUNCH_RETICLE_FLICKER_S:
			HUD.notify("TARGETING LOST", "hazard", 3.0, "fly by eye")
	if _reticle.visible:
		_reticle.update(_rocket, shown, Link.in_flight_commands(), Link.delay, _field.rocks, delta)


## Before the blind stretch: has the player moved at the first red crosshair?
func _watch_first_red() -> void:
	if _phase != "field" or _phase_t >= _field_s - _blind_s or _restart_in >= 0.0 \
			or HUD.is_teaching():
		return
	var moving := _last_axis != Vector2.ZERO or Link.in_flight_commands().any(
		func(e: Dictionary) -> bool:
			return e["cmd"].get("type", "") == "axis" \
				and Vector2(e["cmd"]["x"], e["cmd"]["y"]) != Vector2.ZERO)
	_move_now.watch(_feed, _rocket.pos, _reticle.blocking if _reticle.state == "blocked" else {},
		Link.delay, moving)


## The dashed TRUE-position outline (tutorial only), from Link.true_state().
func _update_helper() -> void:
	var show := _helper_on and _phase in ["climb", "field"] and Tuning.FEED_DELAY > 0.0
	_helper.visible = show
	if show:
		_helper.position = Link.true_state().get("position", Vector3.ZERO)
		if _helper_track < 0:
			_helper_track = HUD.track(_helper, "info", HELPER_LABEL,
				{"size": Vector3(HELPER_SIZE.x, HELPER_SIZE.y, 0.3)})
	elif _helper_track >= 0:
		HUD.untrack(_helper_track)
		_helper_track = -1


func _enter(phase: String) -> void:
	_phase = phase
	_phase_t = 0.0
	match phase:
		"climb":
			HUD.set_hints("WASD steer")
			Link.ramp_delay(Tuning.LAUNCH_DELAY_CLIMB, _climb_s * 0.5)
			_delay_line_sent = false
			_field.mode = "debris"
			_helper_on = true
		"field":
			Link.ramp_delay(Tuning.LAUNCH_DELAY_FIELD,
				(_field_s - _blind_s) * Tuning.LAUNCH_FIELD_RAMP_SHARE)
			Link.radio("launch_field")
			_field.mode = "asteroids"
			_field.hold_s = _teach.calm_s() if not _teach.finished() else 0.0
			_predictor_line_sent = false
			_targeting_line_sent = false
			_helper_on = true
		"done":
			_field.mode = ""
			_helper_on = false
			finish({"title": "LAUNCH COMPLETE", "hits": _hits, "time": _elapsed,
				"next": NEXT_LINE if _arrival == null else ORBIT_LINE})


func _watch_misses(misses: int) -> void:
	if misses > _shown_misses:
		HUD.notify("MISSED THE GREEN", "hazard", 2.0, "hold SPACE and try again")
	_shown_misses = misses


## Link calls this for every downlink snapshot.
func get_true_state() -> Dictionary:
	return _rocket.get_true_state()


## Rocket, flame, gauge, ground, sky and camera from what Earth has received.
func _draw_displayed(_delta: float) -> void:
	var shown := Link.displayed_state()
	var pos: Vector3 = shown.get("position", Vector3.ZERO)
	# Liftoff is the zero-delay phase (§5.1): until liftoff the gauge and flame
	# show the TRUE throttle, because 10 Hz interpolated telemetry lags it by
	# about 0.07 and the release is judged on the TRUE value.
	var throttle := float(shown.get("throttle", 0.0))
	if _launch_t < 0.0:
		throttle = float(Link.true_state().get("throttle", throttle))
	_gauge.visible = _launch_t < 0.0
	_gauge.level = throttle
	var p := 0.0 if _launch_t < 0.0 else smoothstep(0.0, 1.0, _launch_t / Tuning.LAUNCH_PITCH_S)
	_rocket_view.rotation.x = -PI * 0.5 * p
	_rocket_view.position = Vector3(pos.x, pos.y, 0.0) + Vector3(0.0, 0.3 * (1.0 - p), 0.0)
	# Upright, the flame points down, so the tag sits beside the base; as the rocket
	# pitches over it swings to below the body, clear of the engine either way.
	_tag_anchor.position = _rocket_view.position + Vector3(Tuning.LAUNCH_TAG_SIDE_M * (1.0 - p),
		0.4 * (1.0 - p) - Tuning.LAUNCH_TAG_BELOW_M * p, -2.0 * p)
	_rocket_view.flame = lerpf(1.0, 0.45, p) if _launch_t >= 0.0 else throttle * 0.6
	var altitude := 0.0 if _launch_t < 0.0 else 0.5 * Tuning.LAUNCH_ALTITUDE_ACCEL * _launch_t * _launch_t
	_pad.position.y = -0.3 - altitude
	_pad.visible = altitude < 400.0 and _phase in ["liftoff", "climb"]
	var space := 0.0
	if _phase == "climb":
		space = clampf(_phase_t / _climb_s, 0.0, 1.0)
	elif _phase in ["field", "done"]:
		space = 1.0
	_sky.sky_top_color = EARTH_SKY_TOP.lerp(SPACE_TOP, space)
	_sky.sky_horizon_color = EARTH_SKY_HORIZON.lerp(SPACE_HORIZON, space)
	_sky.ground_horizon_color = _sky.sky_horizon_color
	_sky.ground_bottom_color = _sky.sky_top_color
	(_stars.material_override as StandardMaterial3D).albedo_color.a = space
	var f := Tuning.LAUNCH_CAM_FOLLOW
	var chase := Vector3(pos.x * f, pos.y * f + Tuning.LAUNCH_CAM_UP, Tuning.LAUNCH_CAM_BACK)
	var chase_look := Vector3(pos.x * f, pos.y * f, -20.0)
	_camera.position = CAM_LIFTOFF_POS.lerp(chase, p)
	_camera.look_at(CAM_LIFTOFF_LOOK.lerp(chase_look, p))
	if _shake > 0.0:
		_shake = maxf(_shake - _delta, 0.0)
		var k := _shake / Tuning.LAUNCH_SHAKE_S * Tuning.LAUNCH_SHAKE_M
		_camera.position += Vector3(randf_range(-k, k), randf_range(-k, k), 0.0)


## Dashed white rectangle around where the rocket really is.
func _make_helper() -> MeshInstance3D:
	const DASH := 0.32
	const GAP := 0.2
	const THICK := 0.06
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	var h := HELPER_SIZE * 0.5
	var corners: Array[Vector2] = [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y),
		Vector2(-h.x, h.y)]
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var side := Vector2(-dir.y, dir.x) * THICK * 0.5
		var t := 0.0
		while t < length:
			var p0 := a + dir * t
			var p1 := a + dir * minf(t + DASH, length)
			var quad: Array[Vector2] = [p0 - side, p1 - side, p1 + side, p0 + side]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(Vector3(quad[k].x, quad[k].y, 0.0))
			t += DASH + GAP
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.92, 0.95, 1.0)
	mat.disable_fog = true
	mi.material_override = mat
	mi.visible = false
	return mi


## Tiny star points on a far shell, faded in as the sky turns to space.
func _make_stars() -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in STAR_COUNT:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 0.2))
		var c := dir.normalized() * 400.0
		var s := rng.randf_range(0.6, 1.4)
		var right := dir.cross(Vector3.UP).normalized() * s
		var up := right.cross(dir).normalized() * s
		for v: Vector3 in [c - right - up, c + right - up, c + right + up,
				c - right - up, c + right + up, c - right + up]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1, 1, 1, 0)
	mi.material_override = mat
	return mi
