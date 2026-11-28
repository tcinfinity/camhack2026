extends Mission
## Launch (build prompt §5.1): the tutorial. Liftoff with the throttle at delay
## 0, climb out while the delay ramps to 0.3 s, then the asteroid field while it
## ramps to 0.6 s.
##
## Same rules as every mission: input goes through Link.send, the TRUE rocket
## (LaunchRocket) only changes when commands arrive, and the visible rocket and
## the gauge are drawn from Link.displayed_state().
##
## Flags (after `--`): --launch-phase=climb|field starts already launched (captures).

const ROCKET_ART := preload("res://art/rocket.tscn")
const PAD_ART := preload("res://art/launch_pad.tscn")
const EARTH_SKY_TOP := Color("3a6ea8")
const EARTH_SKY_HORIZON := Color("b9d3ea")
const SPACE_TOP := Color("05060d")
const SPACE_HORIZON := Color("141830")
const STAR_COUNT := 160
const CAM_LIFTOFF_POS := Vector3(3.2, 1.6, 8.0)
const CAM_LIFTOFF_LOOK := Vector3(0.0, 2.8, 0.0)

var _rocket := LaunchRocket.new()
var _phase := "liftoff"       # liftoff | climb | field | done
var _phase_t := 0.0           # seconds in the current phase (Earth time)
var _launch_t := -1.0         # seconds since Earth saw liftoff; < 0 before
var _elapsed := 0.0
var _last_axis := Vector2.ZERO
var _delay_line_sent := false
var _shown_misses := 0
var _climb_s: float = Tuning.pick(Tuning.LAUNCH_CLIMB_S, Tuning.LAUNCH_CLIMB_DEMO_S)
var _field_s: float = Tuning.pick(Tuning.LAUNCH_FIELD_S, Tuning.LAUNCH_FIELD_DEMO_S)

var _camera: Camera3D
var _rocket_view: Node3D
var _pad: Node3D
var _sky: ProceduralSkyMaterial
var _stars: MeshInstance3D
var _gauge: ThrottleGauge


func _ready() -> void:
	_build_world()
	Link.reset(0.0)
	Link.set_craft(self)
	Link.command_arrived.connect(_rocket.apply)
	HUD.clear()
	HUD.set_mode("launch")
	HUD.set_hints("SPACE hold to throttle")
	HUD.set_telemetry_anchor(_rocket_view)
	Audio.music("launch")
	var skip := GameState.arg_value("--launch-phase")
	if skip in ["climb", "field"]:
		_rocket.launched = true
		_launch_t = Tuning.LAUNCH_PITCH_S
		_enter("climb")
		if skip == "field":
			_enter("field")
	else:
		Link.radio("launch_hold")
	_draw_displayed(0.0)


func _build_world() -> void:
	var feed := FeedView.new()
	add_child(feed)
	var world := Node3D.new()
	world.name = "LaunchWorld"
	feed.world.add_child(world)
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
	_rocket_view = ROCKET_ART.instantiate()
	world.add_child(_rocket_view)
	_stars = _make_stars()
	world.add_child(_stars)
	var overlay := CanvasLayer.new()
	overlay.layer = 5
	add_child(overlay)
	_gauge = ThrottleGauge.new()
	_gauge.position = Vector2(1000.0, 260.0)
	overlay.add_child(_gauge)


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
	if _finished:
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


## Sends the held direction when it changes (contract: axis, -1..1).
func send_axis(axis: Vector2) -> void:
	if axis == _last_axis:
		return
	_last_axis = axis
	Link.send({"type": "axis", "x": axis.x, "y": axis.y})


func _physics_process(delta: float) -> void:
	_rocket.step(delta)


func _process(delta: float) -> void:
	_elapsed += delta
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
				Link.radio("launch_delay_03")   # once the delay has reached 0.3 s
			if _phase_t >= _climb_s:
				_enter("field")
		"field":
			if _phase_t >= _field_s:
				_enter("done")
	_draw_displayed(delta)
	HUD.set_status({"hull": int(shown.get("hull", Tuning.HULL_MAX)), "hull_max": Tuning.HULL_MAX})


func _enter(phase: String) -> void:
	_phase = phase
	_phase_t = 0.0
	match phase:
		"climb":
			HUD.set_hints("WASD steer")
			Link.ramp_delay(Tuning.LAUNCH_DELAY_CLIMB, _climb_s * 0.5)
			_delay_line_sent = false
		"field":
			Link.ramp_delay(Tuning.LAUNCH_DELAY_FIELD, _field_s * 0.5)
			Link.radio("launch_field")
		"done":
			finish({"hits": Tuning.HULL_MAX - _rocket.hull, "time": _elapsed,
				"next": "Next stop: Mars. Delay: 2 seconds."})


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
	var throttle := float(shown.get("throttle", 0.0))
	_gauge.visible = _launch_t < 0.0
	_gauge.level = throttle
	var p := 0.0 if _launch_t < 0.0 else smoothstep(0.0, 1.0, _launch_t / Tuning.LAUNCH_PITCH_S)
	_rocket_view.rotation.x = -PI * 0.5 * p
	_rocket_view.position = Vector3(pos.x, pos.y, 0.0) + Vector3(0.0, 0.3 * (1.0 - p), 0.0)
	_rocket_view.flame = lerpf(1.0, 0.45, p) if _launch_t >= 0.0 else throttle * 0.6
	var altitude := 0.0 if _launch_t < 0.0 else 0.5 * Tuning.LAUNCH_ALTITUDE_ACCEL * _launch_t * _launch_t
	_pad.position.y = -0.3 - altitude
	_pad.visible = altitude < 400.0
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
