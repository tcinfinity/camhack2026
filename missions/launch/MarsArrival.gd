class_name MarsArrival
extends Node
## After the asteroid field: Mars is ahead (the same planet and chase view the
## field ended on), the player trims the periapsis into the capture corridor
## with W / S under the delay, then the ship turns, burns into orbit and
## settles. Emits done; Launch then finishes. Owner: E.
##
## A second into the approach the game pauses to say: hold S, lower the orbit
## into the green band (the gauge lights up).
##
## Trim is the launch "axis" command (y): only apply() changes the TRUE
## periapsis; the figures are drawn from Link.displayed_state(). It cannot
## fail: outside the corridor when the window closes, the computer finishes the
## correction. Under --autoplay it trims by itself.

signal done

const ROCKET_ART := preload("res://art/rocket_detailed.gd")
const SKY := preload("res://art/space_sky.gdshader")
## Mars from the low orbit at the end: a horizon under the ship.
const ORBIT_MARS_POS := Vector3(40.0, -240.0, -150.0)
const ORBIT_MARS_RADIUS := 215.0
const SHIP_CENTRE := 2.3     # metres up the rocket art; it turns about this

var phase := "approach"      # approach | burn | orbit | done
var periapsis := Tuning.ARRIVAL_PERIAPSIS_KM   # TRUE, km
var on_target := false       # inside the corridor when the window closed
var autopilot := GameState.has_arg("--autoplay")

var _t := 0.0                # seconds in the phase
var _trim := 0.0             # -1..1 as the ship has it
var _axis := 0.0             # last input sent
var _window_s: float = Tuning.pick(Tuning.ARRIVAL_TRIM_S, Tuning.ARRIVAL_TRIM_DEMO_S)
var _burn_s: float = Tuning.pick(Tuning.ARRIVAL_BURN_S, Tuning.ARRIVAL_BURN_DEMO_S)
var _orbit_s: float = Tuning.pick(Tuning.ARRIVAL_ORBIT_S, Tuning.ARRIVAL_ORBIT_DEMO_S)
var _feed: FeedView
var _dissolve: ShotDissolve
var _overlay: MarsArrivalOverlay
var _overlay_layer := CanvasLayer.new()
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
		"burn":
			periapsis = move_toward(periapsis, Tuning.ARRIVAL_TARGET_KM, Tuning.ARRIVAL_TRIM_KM_S * dt * 2.0)
			if _t >= _burn_s:
				_enter("orbit")
				Link.radio("arrival_orbit")
				Audio.sfx("powerup")
		"orbit":
			if _t >= _orbit_s:
				phase = "done"
				done.emit()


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
	_enter("burn")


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


## How far through the turn-and-burn: 0 while approaching, 1 in orbit.
func _capture() -> float:
	match phase:
		"approach":
			return 0.0
		"burn":
			return smoothstep(0.0, 1.0, _t / _burn_s)
	return 1.0


func render() -> void:
	if _overlay.highlight and not HUD.is_teaching():
		_end_teach()
	var near := clampf(_t / _window_s, 0.0, 1.0) if phase == "approach" else 1.0
	var c := _capture()
	_mars.scale = Vector3.ONE * lerpf(MarsPlanet.END_RADIUS * lerpf(1.0, 1.35, near), ORBIT_MARS_RADIUS, c)
	_mars.position = MarsPlanet.END_POS.lerp(ORBIT_MARS_POS, c)
	if phase == "orbit" or phase == "done":
		_mars.rotation.y = MarsPlanet.SPIN_Y + _t * 0.03
	# Turn engine-first, burn, and stay that way in orbit.
	var turn := smoothstep(0.0, 0.35, c)
	_ship.rotation.x = lerpf(-PI * 0.5, PI * 0.5, turn)
	_ship.rotation.y = 0.0
	var burning := phase == "burn" and turn >= 1.0
	_rocket.flame = 1.0 if burning else (0.35 if phase == "approach" and _trim != 0.0 else 0.0)
	# From the field's chase view round to the ship's side.
	var swing := smoothstep(0.0, 0.6, c)
	var pos := Vector3(0.0, Tuning.LAUNCH_CAM_UP, Tuning.LAUNCH_CAM_BACK).lerp(Vector3(11.0, 2.6, 6.5), swing)
	var look := Vector3(0.0, 0.0, -20.0).lerp(Vector3(0.0, -1.0, -2.0), swing)
	_camera.position = pos
	_camera.look_at(look)
	_feed.set_quality(lerpf(Tuning.FIELD_QUALITY.y, Tuning.MARS_QUALITY, maxf(near * 0.5, c)))
	_feed.suppress_glitch(1.0)
	_draw_overlay()


func _draw_overlay() -> void:
	var shown: float = Link.displayed_state().get("periapsis", periapsis)
	_overlay.phase = phase
	_overlay.periapsis = shown
	_overlay.in_corridor = in_corridor(shown)
	_overlay.countdown = maxf(_window_s - _t, 0.0)
	_overlay.alpha = smoothstep(0.0, 1.0, _t) if phase == "approach" else 1.0
	_overlay.clock_text = EarthLaunch.clock_string(Tuning.ARRIVAL_MET[phase if phase != "done" else "orbit"]
		+ _t)
	_overlay.queue_redraw()
	var text: String = {"approach": "Lower the orbit into the green band", "burn": "Orbit insertion burn"}.get(phase,
		"In Mars orbit")
	HUD.set_objective("ARRIVAL", text, -1.0, "Mars")


func _build_world() -> void:
	var world := Node3D.new()
	_feed.world.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("05060d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c8d0e0")
	env.ambient_light_energy = 0.35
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
	world.add_child(ArtKit.part(sky, mat))
	_mars.approach(1.0)
	world.add_child(_mars)
	world.add_child(_ship)
	_rocket = ROCKET_ART.new()
	_rocket.position.y = -SHIP_CENTRE
	var hull := Node3D.new()   # nose-down-range: the art's origin is the tail
	hull.add_child(_rocket)
	hull.position.y = SHIP_CENTRE
	_ship.add_child(hull)
	_camera.fov = 60.0
	_camera.far = 2000.0
	_camera.current = true
	world.add_child(_camera)
