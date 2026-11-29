class_name MarsArrival
extends Node
## After the asteroid field: Mars is ahead (the same planet and chase view the
## field ended on), the player trims the periapsis into the capture corridor
## with W / S under the delay. Then the ship flips end over end on its jets to
## point the engine the way it is going, burns into orbit, trims itself on the
## jets while the camera pulls back and the orbit line closes round Mars. Emits
## done; Launch then finishes. Owner: E.
##
## A second into the approach the game pauses to say: hold S, lower the orbit
## into the green band (the gauge lights up).
##
## Trim is the launch "axis" command (y): only apply() changes the TRUE
## periapsis; the figures are drawn from Link.displayed_state(). It cannot
## fail: outside the corridor when the window closes, the computer finishes the
## correction. Under --autoplay it trims by itself.
##
## Graphics quality: the picture is drawn at least at the quality's camera floor
## (SceneLook.feed_quality); the glow follows SceneLook.space_glow (none on Low,
## a wide halo round the flames, jets and the sun on Ultra).

signal done

const ROCKET_ART := preload("res://art/rocket_detailed.gd")
const SKY := preload("res://art/space_sky.gdshader")
## Mars from the low orbit at the end: a horizon under the ship.
const ORBIT_MARS_POS := Vector3(40.0, -240.0, -150.0)
const ORBIT_MARS_RADIUS := 215.0
const SHIP_CENTRE := 2.3     # metres up the rocket art; it turns about this
## Attitude thruster pods on the ship: height, radius, first angle (pair 0 then
## pitches it in the plane the side camera sees).
const PODS := {"y": 3.1, "radius": 0.5, "angle": -PI * 0.5}
const CUTOFF_KICK := Vector3(0.11, 0.05, 0.07)   # rad/s the engine leaves behind
## The pulled-back view of the closed orbit.
const MAP_MARS_RADIUS := 9.0
const MAP_ORBIT_RADIUS := 12.5
const LINE_WIDTH := 0.0045   # of its distance from the camera: about 4 px
const SIDE_CAM := Vector3(11.0, 2.6, 6.5)
const SIDE_LOOK := Vector3(0.0, -1.0, -2.0)
const MAP_CAM := Vector3(37.0, 1.0, 9.0)
const MAP_LOOK := Vector3(0.0, -9.5, -5.0)

var phase := "approach"      # approach | flip | burn | orbit | done
var periapsis := Tuning.ARRIVAL_PERIAPSIS_KM   # TRUE, km
var on_target := false       # inside the corridor when the window closed
var autopilot := GameState.has_arg("--autoplay")

var _t := 0.0                # seconds in the phase
var _trim := 0.0             # -1..1 as the ship has it
var _axis := 0.0             # last input sent
var _window_s: float = Tuning.pick(Tuning.ARRIVAL_TRIM_S, Tuning.ARRIVAL_TRIM_DEMO_S)
var _flip_s: float = Tuning.pick(Tuning.ARRIVAL_FLIP_S, Tuning.ARRIVAL_FLIP_DEMO_S)
var _call_s: float = Tuning.pick(Tuning.ARRIVAL_CALL_S, Tuning.ARRIVAL_CALL_DEMO_S)
var _called := false         # "captured" has been said
var _closed := false         # the orbit line has met itself
var _heard := 0              # jet pulses sounded
var _rcs: Rcs
var _orbit_line := MeshInstance3D.new()
var _burn_s: float = Tuning.pick(Tuning.ARRIVAL_BURN_S, Tuning.ARRIVAL_BURN_DEMO_S)
var _orbit_s: float = Tuning.pick(Tuning.ARRIVAL_ORBIT_S, Tuning.ARRIVAL_ORBIT_DEMO_S)
var _feed: FeedView
var _dissolve: ShotDissolve
var _overlay: MarsArrivalOverlay
var _overlay_layer := CanvasLayer.new()
var _env := Environment.new()
var _taught := false
var _camera := Camera3D.new()
var _mars := MarsPlanet.new()
var _ship := Node3D.new()
var _rocket: Node3D


func _init() -> void:
	name = "MarsArrival"


func _ready() -> void:
	_feed = FeedView.new()
	add_child(_feed)
	_build_world()
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_dissolve = ShotDissolve.new()
	layer.add_child(_dissolve)
	_overlay_layer.layer = layer.layer
	add_child(_overlay_layer)
	_overlay = MarsArrivalOverlay.new()
	_overlay_layer.add_child(_overlay)
	render()


## `last` is the field's feed: its picture dissolves into this one.
func begin(last: FeedView) -> void:
	_dissolve.grab(last, Tuning.pick(Tuning.EARTH_DISSOLVE_S, Tuning.EARTH_DISSOLVE_DEMO_S))
	Link.reset(Tuning.ARRIVAL_DELAY)
	Link.set_craft(self)
	HUD.set_feed(_feed)
	HUD.set_telemetry_anchor(null)
	HUD.set_hints("W raise · S lower the periapsis")
	Link.radio("arrival_approach")


func apply(cmd: Dictionary) -> void:
	if cmd.get("type", "") == "axis" and phase == "approach":
		_trim = clampf(cmd.get("y", 0.0), -1.0, 1.0)


func get_true_state() -> Dictionary:
	return {"periapsis": periapsis, "hull": GameState.hull}


func in_corridor(km: float) -> bool:
	return absf(km - Tuning.ARRIVAL_TARGET_KM) <= Tuning.ARRIVAL_CORRIDOR_KM


func _unhandled_input(event: InputEvent) -> void:
	if phase == "approach" and (event.is_action("move_up") or event.is_action("move_down")):
		_send(Input.get_axis("move_down", "move_up"))


func _send(axis: float) -> void:
	if axis == _axis:
		return
	_axis = axis
	Link.send({"type": "axis", "x": 0.0, "y": axis,
		"label": "Trim up" if axis > 0.0 else ("Trim down" if axis < 0.0 else "Trim stop")})


func _physics_process(delta: float) -> void:
	step(delta)


func _process(_delta: float) -> void:
	render()


func step(dt: float) -> void:
	if phase == "done":
		return
	_t += dt
	match phase:
		"approach":
			if not _taught and _t >= Tuning.ARRIVAL_TEACH_AT_S:
				_teach()
				return
			if autopilot:
				_fly()
			periapsis += _trim * Tuning.ARRIVAL_TRIM_KM_S * dt
			if _t >= _window_s:
				_close_window()
		"flip":
			_correct(dt)
			if _t >= _flip_s:
				_rcs.mode = "gimbal"   # the engine steers while it burns
				_enter("burn")
				Audio.sfx("impact", 0.6)
		"burn":
			_correct(dt)
			if _t >= _burn_s:
				_rcs.mode = "hold"
				_rcs.kick(CUTOFF_KICK)
				_enter("orbit")
				Audio.sfx("impact", 0.45)
				if not GameState.demo_mode:
					Link.radio("arrival_cutoff")
		"orbit":
			if not _called and _t >= _call_s:
				_called = true
				Link.radio("arrival_orbit")
			if not _closed and orbit_closed() >= 1.0:
				_closed = true
				Audio.sfx("powerup")
			if _t >= _orbit_s:
				phase = "done"
				done.emit()
	_rcs.step(dt)
	if _rcs.pulses > _heard:
		_heard = _rcs.pulses
		Audio.sfx("impact", 3.5)


## The computer brings the periapsis the rest of the way while it turns and burns.
func _correct(dt: float) -> void:
	periapsis = move_toward(periapsis, Tuning.ARRIVAL_TARGET_KM, Tuning.ARRIVAL_TRIM_KM_S * dt * 2.0)


## How much of the orbit line is drawn, 0..1.
func orbit_closed() -> float:
	if phase == "done":
		return 1.0
	if phase != "orbit":
		return 0.0
	return smoothstep(0.08, Tuning.ARRIVAL_CLOSED, _t / _orbit_s)


## Pause-and-teach, with the gauge lifted above the dim.
func _teach() -> void:
	_taught = true
	var id := str(LaunchTeach.ARRIVAL_BEATS[0]["id"])
	var text := StoryText.text("teach", id)
	Audio.voice(text, "control", "teach:" + id)
	HUD.teach("", text)
	_overlay.highlight = true
	_overlay_layer.layer = Tuning.ARRIVAL_TEACH_LAYER
	_overlay.queue_redraw()


## The teach is over: the gauge goes back, and a key held through the pause counts.
func _end_teach() -> void:
	_overlay.highlight = false
	_overlay_layer.layer = 5
	if not autopilot:
		_send(Input.get_axis("move_down", "move_up"))


func _enter(next: String) -> void:
	phase = next
	_t = 0.0


func _close_window() -> void:
	on_target = in_corridor(periapsis)
	_trim = 0.0
	Link.radio("arrival_good" if on_target else "arrival_assist")
	HUD.set_hints("")
	_enter("flip")
	Link.radio("arrival_flip")
	# Pulse, coast, opposite pulse, and a moment to settle before the burn.
	var seconds := _flip_s * 0.86
	var pulse := _flip_s * 0.18
	_rcs.accel = PI / ((seconds - pulse) * pulse)
	_rcs.slew(_rcs.pair_axis(0), PI, seconds, pulse)


## Allows for what is still on its way: where the periapsis will be when a
## command sent now arrives.
func _fly() -> void:
	var ahead := periapsis
	var trim := _trim
	var t := 0.0
	for entry: Dictionary in Link.in_flight_commands():
		var arrives: float = entry["remaining"]
		ahead += trim * Tuning.ARRIVAL_TRIM_KM_S * (arrives - t)
		t = arrives
		trim = entry["cmd"].get("y", trim)
	ahead += trim * Tuning.ARRIVAL_TRIM_KM_S * (Link.delay - t)
	var error := Tuning.ARRIVAL_TARGET_KM - ahead
	_send(0.0 if absf(error) < Tuning.ARRIVAL_CORRIDOR_KM * 0.5 else signf(error))


## How far from the approach view to the orbit view: 0 approaching, 1 burnt.
func _arrived() -> float:
	match phase:
		"approach":
			return 0.0
		"flip":
			return smoothstep(0.0, 1.0, _t / (_flip_s + _burn_s))
		"burn":
			return smoothstep(0.0, 1.0, (_flip_s + _t) / (_flip_s + _burn_s))
	return 1.0


## How far the camera has pulled back to see the whole orbit.
func _pulled_back() -> float:
	if phase == "done":
		return 1.0
	if phase != "orbit":
		return 0.0
	return smoothstep(0.0, 1.0, _t / (_orbit_s * 0.55))


func render() -> void:
	if _overlay.highlight and not HUD.is_teaching():
		_end_teach()
	var near := clampf(_t / _window_s, 0.0, 1.0) if phase == "approach" else 1.0
	var c := _arrived()
	var back := _pulled_back()
	var com := Vector3(0.0, 0.0, -SHIP_CENTRE)
	var size := lerpf(MarsPlanet.END_RADIUS * lerpf(1.0, 1.35, near), ORBIT_MARS_RADIUS, c)
	var centre := MarsPlanet.END_POS.lerp(ORBIT_MARS_POS, c)
	_mars.scale = Vector3.ONE * lerpf(size, MAP_MARS_RADIUS, back)
	_mars.position = centre.lerp(com + Vector3.DOWN * MAP_ORBIT_RADIUS, back)
	if phase == "orbit" or phase == "done":
		_mars.rotation.y = MarsPlanet.SPIN_Y + _t * 0.03
	_rcs.apply()
	var burning := phase == "burn"
	_rocket.flame = 1.0 if burning else (0.35 if phase == "approach" and _trim != 0.0 else 0.0)
	# From the field's chase view round to the ship's side while it flips, then
	# back far enough to see the orbit.
	var swing := 0.0 if phase == "approach" else 1.0
	if phase == "flip":
		swing = smoothstep(0.0, 1.0, _t / _flip_s)
	var pos := Vector3(0.0, Tuning.LAUNCH_CAM_UP, Tuning.LAUNCH_CAM_BACK).lerp(SIDE_CAM, swing)
	var look := Vector3(0.0, 0.0, -20.0).lerp(SIDE_LOOK, swing)
	_camera.position = pos.lerp(MAP_CAM, back)
	_camera.look_at(look.lerp(MAP_LOOK, back))
	_draw_orbit(com, orbit_closed())
	_feed.set_quality(SceneLook.feed_quality(
		lerpf(Tuning.FIELD_QUALITY.y, Tuning.MARS_QUALITY, maxf(near * 0.5, c))))
	_feed.suppress_glitch(1.0)
	_draw_overlay()


## The path round Mars, from the ship forward, as far as `closed` (0..1).
func _draw_orbit(com: Vector3, closed: float) -> void:
	var mesh := _orbit_line.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if closed <= 0.0:
		return
	var out := com - _mars.position
	var radius := out.length()
	out /= radius
	var ahead := (Vector3.FORWARD - out * Vector3.FORWARD.dot(out)).normalized()
	var side := out.cross(ahead)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var steps := maxi(ceili(closed * 128.0), 1)
	for i in steps + 1:
		var a := TAU * closed * i / steps
		var spoke := out * cos(a) + ahead * sin(a)
		var at := _mars.position + spoke * radius
		# A cross of two ribbons would be overkill: one, turned to the camera.
		var across := (_camera.position - at).cross(side.cross(spoke)).normalized() \
			* _camera.position.distance_to(at) * LINE_WIDTH * 0.5
		mesh.surface_add_vertex(at - across)
		mesh.surface_add_vertex(at + across)
	mesh.surface_end()


func _draw_overlay() -> void:
	var shown: float = Link.displayed_state().get("periapsis", periapsis)
	_overlay.phase = phase
	_overlay.periapsis = shown
	_overlay.in_corridor = in_corridor(shown)
	_overlay.countdown = maxf(_window_s - _t, 0.0)
	_overlay.closed = orbit_closed()
	_overlay.alpha = smoothstep(0.0, 1.0, _t) if phase == "approach" else 1.0
	_overlay.clock_text = EarthLaunch.clock_string(Tuning.ARRIVAL_MET[phase if phase != "done" else "orbit"]
		+ _t)
	_overlay.queue_redraw()
	var text: String = {"approach": "Lower the orbit into the green band", "flip": "Flipping engine first",
		"burn": "Orbit insertion burn"}.get(phase, "In Mars orbit" if orbit_closed() >= 1.0 else "Settling into orbit")
	HUD.set_objective("ARRIVAL", text, -1.0, "Mars")


func _build_world() -> void:
	var world := Node3D.new()
	_feed.world.add_child(world)
	var env := _env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("05060d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c8d0e0")
	env.ambient_light_energy = 0.35
	SceneLook.space_glow(env)
	GameState.camera_tier_changed.connect(_on_look_changed)
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, -30.0, 0.0)   # as in the field
	world.add_child(sun)
	var sky := SphereMesh.new()
	sky.radius = SpaceScenery.SKY_RADIUS
	sky.height = SpaceScenery.SKY_RADIUS * 2.0
	var mat := ShaderMaterial.new()
	mat.shader = SKY
	mat.render_priority = -100   # first, or it paints over the jets and flames
	world.add_child(ArtKit.part(sky, mat))
	_mars.approach(1.0)
	world.add_child(_mars)
	world.add_child(_ship)
	_ship.rotation.x = -PI * 0.5   # nose down-range; the art's origin is the tail
	var hull := Node3D.new()       # turned about the centre of mass by the jets
	_ship.add_child(hull)
	_rocket = ROCKET_ART.new()
	hull.add_child(_rocket)
	var metal := ArtKit.material(Color("3a3c44"), 0.45, 0.7)
	for k in 4:
		var a: float = float(PODS["angle"]) + TAU * k / 4.0
		var pod := ArtKit.part(ArtKit.rounded_box(Vector3(0.09, 0.2, 0.14), 0.03), metal,
			Vector3(cos(a), 0.0, sin(a)) * (float(PODS["radius"]) - 0.02) + Vector3(0.0, float(PODS["y"]), 0.0))
		pod.rotation.y = -a
		hull.add_child(pod)
	_rcs = Rcs.new(hull, Vector3(0.0, SHIP_CENTRE, 0.0), PODS, Vector2(2.4, 0.36), 1.0, 1.6)
	var line := StandardMaterial3D.new()
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.albedo_color = HudStyle.GREEN
	line.cull_mode = BaseMaterial3D.CULL_DISABLED
	line.disable_fog = true
	_orbit_line.mesh = ImmediateMesh.new()
	_orbit_line.material_override = line
	_orbit_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_orbit_line)
	_camera.fov = 60.0
	_camera.far = 2000.0
	_camera.current = true
	world.add_child(_camera)


func _on_look_changed(_tier: int) -> void:
	SceneLook.space_glow(_env)
