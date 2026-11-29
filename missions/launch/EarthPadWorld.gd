class_name EarthPadWorld
extends Node3D
## The 3D side of the Earth launch at full quality (CB-002 §1.2): a dawn sky and
## sun, the launch mount, tower and floodlights, venting steam, engine fire,
## the smoke plume, heat haze and the camera with its building shake.
## fx/MarsEnvironment is Mars-only, so Earth carries its own. Owner: E.
##
## EarthLaunch calls update() every frame; nothing here reads input or time of
## its own except for flicker. y = 0 is the pad deck; the rocket's engines sit
## at y = MOUNT_H on the launch mount.
##
## Graphics quality (GraphicsSettings; GraphicsQuality already drops AO, fog and
## bloom on Low and thins the smoke): Low also loses the heat haze, the motes
## and the far shadows; Medium keeps the haze; High is the tuned look; Ultra is
## the dawn of the reference: warm haze that takes the sky's colour, light
## shafts from the sun and the floodlights, a soft far blur, a softer warmer
## grade, and at ignition incandescent fire rolling out of the flame trench,
## embers, a slow cloud that hangs round the pad lit orange from below, and the
## fire casting the tower's shadow.

const SKY_SHADER := preload("res://missions/launch/earth_sky.gdshader")
const MOUNT_H := 4.5
const GROUND_Y := -6.0
const CAM_POS := Vector3(26.0, 5.0, 74.0)
const CAM_LOOK := Vector3(0.5, 23.0, 0.0)
const CAM_FOV := 44.0
const TOWER_X := -9.5
const SUN_DIR := Vector3(0.78, 0.13, -0.6)   # towards the sun: low, behind and to the right

var rocket := EarthRocket.new()
var camera := Camera3D.new()
var environment := Environment.new()

var _arms: Array[Node3D] = []
var _beacons: Array[MeshInstance3D] = []
var _vents: Array[GPUParticles3D] = []
var _billow: Array[GPUParticles3D] = []
var _trail: GPUParticles3D
var _flame_core: GPUParticles3D
var _plumes: Array[MeshInstance3D] = []
var _haze: MeshInstance3D
var _fire_light := OmniLight3D.new()
var _sun := DirectionalLight3D.new()
var _spots: Array[SpotLight3D] = []
var _motes: CPUParticles3D
var _blur := SceneLook.far_blur(230.0, 420.0, 0.045)
# Ultra only (built on demand, freed below Ultra).
var _fireballs: Array[GPUParticles3D] = []
var _embers: GPUParticles3D
var _cloud: GPUParticles3D
var _deck_light: OmniLight3D
var _time := 0.0
var _look := CAM_LOOK
var _noise := FastNoiseLite.new()


func _init() -> void:
	_noise.seed = 4
	_noise.frequency = 1.0
	_build_sky()
	_build_ground()
	_build_mount()
	_build_tower()
	_build_scenery()
	add_child(rocket)
	rocket.position.y = MOUNT_H
	_build_fx()
	camera.fov = CAM_FOV
	camera.far = 4000.0
	camera.current = true
	camera.position = CAM_POS
	camera.basis = Basis.looking_at(CAM_LOOK - CAM_POS)
	add_child(camera)


func _enter_tree() -> void:
	GameState.camera_tier_changed.connect(_on_look_changed)
	apply_quality()


func _exit_tree() -> void:
	GameState.camera_tier_changed.disconnect(_on_look_changed)


func _on_look_changed(_tier: int) -> void:
	apply_quality()


## The graphics quality's share of this scene (see the header); safe to repeat.
func apply_quality() -> void:
	var q := GraphicsSettings.level()
	var ultra := q == GraphicsSettings.ULTRA
	_haze.visible = q >= GraphicsSettings.MEDIUM
	_sun.directional_shadow_max_distance = SceneLook.pick([110.0, 170.0, 220.0, 300.0])
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS \
		if q == GraphicsSettings.LOW else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.light_volumetric_fog_energy = 2.4 if ultra else 1.0
	for spot in _spots:
		spot.light_volumetric_fog_energy = 4.0 if ultra else 2.5
	# Dawn haze: a light depth haze far out that takes the sky's colour and
	# glows towards the sun (never a wall: the far shore stays in view).
	environment.fog_density = SceneLook.pick([0.01, 0.01, 0.06, 0.16])
	environment.fog_depth_begin = 260.0 if ultra else 400.0
	environment.fog_depth_end = 3600.0
	environment.fog_aerial_perspective = 0.4 if ultra else 0.0
	environment.fog_sun_scatter = 0.25 if ultra else 0.0
	environment.fog_light_color = Color("c99a8c") if ultra else Color("8a6a72")
	environment.volumetric_fog_density = 0.0032 if ultra else 0.002
	environment.volumetric_fog_anisotropy = 0.75 if ultra else 0.5
	environment.volumetric_fog_length = 200.0 if ultra else 160.0
	environment.glow_bloom = 0.1 if ultra else 0.04
	environment.glow_hdr_threshold = 0.92 if ultra else 1.1
	SceneLook.grade(environment, 1.0, 0.9, 1.05)
	GraphicsQuality.authored(environment, ["glow_bloom"])
	camera.attributes = _blur if ultra else null
	_fire_light.shadow_enabled = ultra
	GraphicsQuality.authored(_fire_light, ["shadow_enabled"])
	SceneLook.set_motes(_motes)
	if ultra and _cloud == null:
		_build_ultra_fx()
	elif not ultra and _cloud != null:
		var gone: Array[Node] = [_cloud, _embers, _deck_light]
		gone.append_array(_fireballs)
		for n in gone:
			n.queue_free()
		_fireballs.clear()
		_cloud = null
		_embers = null
		_deck_light = null


## engine 0..1 thrust; altitude of the rocket above the mount; count is the
## countdown clock (negative = T-minus).
func update(engine: float, altitude: float, count: float, dt: float) -> void:
	_time += dt
	rocket.position.y = MOUNT_H + altitude
	# Steam vents while fuelled; the plume blows it away at liftoff.
	for v in _vents:
		v.emitting = count < -1.0
	# Swing arms open between T-8 and T-2.
	var open := smoothstep(-8.0, -2.0, count)
	for arm in _arms:
		arm.rotation.y = open * 1.5
	var blink := 2.2 if fmod(_time, 1.6) < 0.8 else 0.1
	for b in _beacons:
		(b.material_override as StandardMaterial3D).emission_energy_multiplier = blink

	var lit := engine > 0.02
	var flicker := 1.0 + 0.18 * _noise.get_noise_1d(_time * 19.0) + 0.1 * _noise.get_noise_1d(_time * 53.0)
	_flame_core.emitting = lit
	_flame_core.amount_ratio = clampf(engine, 0.05, 1.0)
	for i in _plumes.size():
		var p := _plumes[i]
		p.visible = lit
		p.scale = Vector3(1.0, (0.35 + 0.65 * engine) * flicker, 1.0) \
				* Vector3(0.7 + 0.3 * engine, 1.0, 0.7 + 0.3 * engine)
		(p.material_override as ShaderMaterial).set_shader_parameter("power", clampf(engine * 1.6, 0.0, 1.0))
	_fire_light.light_energy = engine * 26.0 * flicker
	_fire_light.position.y = maxf(altitude - 1.0, 1.0)
	# The ground cloud only while the engines are low over the deck.
	var ground_fire := engine > 0.15 and altitude < 30.0
	for b in _billow:
		b.emitting = ground_fire
		b.amount_ratio = clampf(engine * (1.0 - altitude / 40.0), 0.05, 1.0)
	_trail.emitting = lit and altitude > 3.0
	if _cloud != null:
		for f in _fireballs:
			f.emitting = ground_fire
			f.amount_ratio = clampf(engine * (1.0 - altitude / 30.0), 0.05, 1.0)
		_embers.emitting = ground_fire
		_cloud.emitting = engine > 0.3 and altitude < 45.0
		_deck_light.light_energy = engine * 14.0 * flicker * clampf(1.0 - altitude / 50.0, 0.0, 1.0)
	(_haze.material_override as ShaderMaterial).set_shader_parameter("power", engine)
	_haze.position.y = maxf(altitude + MOUNT_H - 5.0, 3.0)
	_haze.basis = Basis.looking_at(_haze.position - camera.position)
	environment.glow_intensity = 0.7 + 0.5 * engine
	_update_camera(engine, altitude, dt)


func _update_camera(engine: float, altitude: float, dt: float) -> void:
	# The camera holds the pad, then tilts up after the rocket and eases back.
	var want := CAM_LOOK + Vector3(0.0, maxf(altitude - 6.0, 0.0) * 0.82, 0.0)
	_look = _look.lerp(want, minf(dt * 3.0, 1.0)) if dt > 0.0 else want
	var pos := CAM_POS + Vector3(0.0, 0.0, minf(altitude * 0.25, 18.0))
	# Shake builds with thrust and fades as the rocket gets away.
	var k := engine * engine * Tuning.EARTH_SHAKE_M * clampf(1.0 - altitude / 140.0, 0.12, 1.0)
	var shake := Vector3(_noise.get_noise_2d(_time * 23.0, 0.0),
		_noise.get_noise_2d(_time * 27.0, 50.0), 0.0) * k * 2.0
	camera.position = pos + shake
	camera.basis = Basis.looking_at(_look + shake * 0.35 - camera.position)


# --- Building ----------------------------------------------------------------

func _build_sky() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	mat.set_shader_parameter("clouds", EarthFx.noise_texture(3, 0.02))
	mat.set_shader_parameter("sun_dir", SUN_DIR.normalized())
	var sky := Sky.new()
	sky.sky_material = mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.9
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.7
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.1
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.ssao_enabled = true
	environment.ssao_radius = 1.5
	environment.ssao_intensity = 1.4
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = Color("8a6a72")
	environment.fog_depth_begin = 140.0
	environment.fog_depth_end = 1600.0
	environment.fog_sky_affect = 0.0
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = 0.0035
	environment.volumetric_fog_albedo = Color("d8c4c0")
	environment.volumetric_fog_anisotropy = 0.5
	environment.volumetric_fog_length = 160.0
	environment.volumetric_fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)
	_sun.light_color = Color("ffa665")
	_sun.light_energy = 2.1
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 220.0
	_sun.basis = Basis.looking_at(-SUN_DIR)
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_sun)


func _build_ground() -> void:
	var land := ArtKit.material(Color("2b2722"), 0.95)
	land.albedo_texture = EarthFx.noise_texture(13, 0.025)
	land.uv1_scale = Vector3(40, 40, 1)
	var ground := PlaneMesh.new()
	ground.size = Vector2(900, 900)
	add_child(ArtKit.part(ground, land, Vector3(0, GROUND_Y, 100)))
	var sea := PlaneMesh.new()
	sea.size = Vector2(4000, 1500)
	add_child(ArtKit.part(sea, ArtKit.material(Color("2a3a52"), 0.12, 0.5), Vector3(0, GROUND_Y - 0.1, -1100)))
	var apron := PlaneMesh.new()
	apron.size = Vector2(110, 110)
	add_child(ArtKit.part(apron, ArtKit.material(Color("55524f"), 0.9), Vector3(0, GROUND_Y + 0.05, 0)))


## The concrete pad, its flame trench walls and the mount the rocket stands on.
func _build_mount() -> void:
	var concrete := ArtKit.material(Color("77736d"), 0.9)
	concrete.albedo_texture = EarthFx.noise_texture(17, 0.09)
	concrete.uv1_scale = Vector3(4, 4, 1)
	var steel := ArtKit.material(Color("4c4e55"), 0.5, 0.8)
	var deck := BoxMesh.new()
	deck.size = Vector3(32, -GROUND_Y, 26)
	add_child(ArtKit.part(deck, concrete, Vector3(-2, GROUND_Y * 0.5, 0)))
	var ramp := BoxMesh.new()
	ramp.size = Vector3(12, 0.6, 34)
	var r := ArtKit.part(ramp, concrete, Vector3(0, GROUND_Y * 0.5 - 0.2, 28))
	r.rotation.x = atan2(-GROUND_Y, 32.0)
	add_child(r)
	for x: float in [-2.6, 2.6]:
		for z: float in [-2.6, 2.6]:
			add_child(ArtKit.part(ArtKit.rounded_box(Vector3(1.1, MOUNT_H, 1.1), 0.1), steel,
				Vector3(x, MOUNT_H * 0.5, z)))
	var ring := TorusMesh.new()
	ring.inner_radius = 2.2
	ring.outer_radius = 3.1
	add_child(ArtKit.part(ring, steel, Vector3(0, MOUNT_H - 0.25, 0)))
	var trench := ArtKit.material(Color("1d1a19"), 0.95)
	var slot := BoxMesh.new()
	slot.size = Vector3(5.0, 0.12, 4.2)
	add_child(ArtKit.part(slot, trench, Vector3(0, 0.07, 0)))


## The service tower: a lattice, swing arms to the rocket and a crane.
func _build_tower() -> void:
	var red := ArtKit.material(Color("a3432c"), 0.6, 0.4)
	var grey := ArtKit.material(Color("8b8f96"), 0.55, 0.6)
	var half := 2.4
	var top := 50.0
	var leg := ArtKit.rounded_box(Vector3(0.45, top, 0.45), 0.08)
	for x: float in [-half, half]:
		for z: float in [-half, half]:
			add_child(ArtKit.part(leg, red, Vector3(TOWER_X + x, top * 0.5, z)))
	var bay := 4.5
	var flat := BoxMesh.new()
	flat.size = Vector3(half * 2.0, 0.22, 0.22)
	var brace := BoxMesh.new()
	brace.size = Vector3(Vector2(half * 2.0, bay).length(), 0.16, 0.16)
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(half * 2.0 + 0.6, 0.14, half * 2.0 + 0.6)
	for i in int(top / bay):
		var y := i * bay
		for side in 4:
			var turn := Basis(Vector3.UP, side * PI * 0.5)
			var centre := Vector3(TOWER_X, y + bay, 0) + turn * Vector3(0, 0, half)
			var h := ArtKit.part(flat, red, centre)
			h.basis = turn
			add_child(h)
			var d := ArtKit.part(brace, grey, centre - Vector3(0, bay * 0.5, 0))
			d.basis = turn * Basis(Vector3.BACK, atan2(bay, half * 2.0) * (1 if i % 2 == 0 else -1))
			add_child(d)
		if i % 3 == 2:
			add_child(ArtKit.part(floor_mesh, grey, Vector3(TOWER_X, y + bay, 0)))
	var mast := ArtKit.cylinder(0.12, 12.0, 8)
	add_child(ArtKit.part(mast, grey, Vector3(TOWER_X, top + 6.0, 0)))
	var boom := BoxMesh.new()
	boom.size = Vector3(9.0, 0.5, 0.5)
	add_child(ArtKit.part(boom, red, Vector3(TOWER_X + 2.5, top + 0.4, 0)))
	for at: Vector3 in [Vector3(TOWER_X, top + 12.2, 0), Vector3(TOWER_X + 7.0, top + 0.9, 0),
			Vector3(TOWER_X - half, top * 0.5, half)]:
		var lamp := ArtKit.part(ArtKit.sphere(0.22, 0.44, 8), ArtKit.material(Color("ff2a1a"), 0.4, 0.0, 2.0), at)
		add_child(lamp)
		_beacons.append(lamp)
	var gap := -TOWER_X - half - EarthRocket.RADIUS
	for y: float in [MOUNT_H + 20.0, MOUNT_H + 29.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(TOWER_X + half, y, 0.0)
		var arm := ArtKit.part(ArtKit.rounded_box(Vector3(gap, 0.6, 0.9), 0.1), grey, Vector3(gap * 0.5, 0, 0))
		hinge.add_child(arm)
		var hose := ArtKit.part(ArtKit.rounded_box(Vector3(gap, 0.18, 0.18), 0.05), red, Vector3(gap * 0.5, -0.6, 0))
		hinge.add_child(hose)
		add_child(hinge)
		_arms.append(hinge)


## Floodlights, lightning masts and the dark shapes of the space centre.
func _build_scenery() -> void:
	var pole := ArtKit.material(Color("3b3d43"), 0.6, 0.5)
	var lamp := ArtKit.material(Color("fff1d8"), 0.4, 0.0, 6.0)
	for at: Vector3 in [Vector3(24, GROUND_Y, 26), Vector3(-30, GROUND_Y, 24), Vector3(28, GROUND_Y, -18)]:
		add_child(ArtKit.part(ArtKit.cylinder(0.25, 9.0, 8), pole, at + Vector3(0, 4.5, 0)))
		var head := at + Vector3(0, 9.2, 0)
		var target := Vector3(0, MOUNT_H + 22.0, 0)
		var box := ArtKit.part(ArtKit.rounded_box(Vector3(1.8, 1.0, 0.5), 0.1), lamp, head)
		box.basis = Basis.looking_at(target - head)
		add_child(box)
		var spot := SpotLight3D.new()
		spot.position = head
		spot.basis = Basis.looking_at(target - head)
		spot.light_color = Color("dfe8ff")
		spot.light_energy = 16.0
		spot.spot_range = 80.0
		spot.spot_angle = 22.0
		spot.light_volumetric_fog_energy = 2.5
		add_child(spot)
		_spots.append(spot)
	for at: Vector3 in [Vector3(20, GROUND_Y, -30), Vector3(-28, GROUND_Y, -26), Vector3(-8, GROUND_Y, -48)]:
		add_child(ArtKit.part(ArtKit.cylinder(0.18, 60.0, 8), pole, at + Vector3(0, 30, 0)))
	var dark := ArtKit.material(Color("1c1a1f"), 0.9)
	var lit := ArtKit.material(Color("ffc477"), 0.6, 0.0, 1.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 22:
		var at := Vector3(rng.randf_range(-260, 260), GROUND_Y, rng.randf_range(-330, -150))
		var size := Vector3(rng.randf_range(8, 30), rng.randf_range(3, 12), rng.randf_range(8, 18))
		var box := BoxMesh.new()
		box.size = size
		add_child(ArtKit.part(box, dark, at + Vector3(0, size.y * 0.5, 0)))
		var window := BoxMesh.new()
		window.size = Vector3(size.x * 0.5, 0.4, 0.2)
		add_child(ArtKit.part(window, lit, at + Vector3(0, size.y * 0.55, size.z * 0.5 + 0.1)))
	# A water tower and the far tree line.
	add_child(ArtKit.part(ArtKit.cylinder(0.8, 20.0, 10), dark, Vector3(125, GROUND_Y + 10, -190)))
	add_child(ArtKit.part(ArtKit.sphere(4.5, 7.0, 16), dark, Vector3(125, GROUND_Y + 22, -190)))
	for i in 90:
		var r := rng.randf_range(2.0, 6.0)
		var at := Vector3(rng.randf_range(-420, 420), GROUND_Y, rng.randf_range(-390, -340))
		add_child(ArtKit.part(ArtKit.sphere(r, r * 1.4, 8), dark, at))


func _build_fx() -> void:
	# LOX boil-off venting from the rocket and the pad.
	for vent: Array in [[Vector3(2.1, 20.0, 0.6), Vector3(1, -0.1, 0.3)],
			[Vector3(-0.8, 30.5, 1.9), Vector3(-0.3, 0.0, 1)],
			[Vector3(1.6, 9.0, 1.4), Vector3(1, -0.3, 0.8)],
			[Vector3(2.8, 0.4 - MOUNT_H, 3.0), Vector3(0.6, 0.25, 0.8)]]:
		var steam := EarthFx.particles({"amount": 60, "life": 2.8, "direction": vent[1], "spread": 14.0,
			"speed": Vector2(2.0, 4.5), "gravity": Vector3(0.5, -0.9, 0.0), "damping": Vector2(0.6, 1.2),
			"size": 1.0, "grow": Vector2(0.5, 4.2), "turbulence": 1.2,
			"colors": [Color(0.95, 0.96, 1.0, 0.0), Color(0.95, 0.96, 1.0, 0.42), Color(0.9, 0.92, 0.98, 0.0)],
			"offsets": [0.0, 0.12, 1.0]})
		steam.position = vent[0]
		rocket.add_child(steam)
		_vents.append(steam)

	# The bright flame core: hot sparks of exhaust shooting down.
	_flame_core = EarthFx.particles({"amount": 220, "life": 0.22, "direction": Vector3.DOWN, "spread": 7.0,
		"speed": Vector2(38.0, 60.0), "size": 2.2, "grow": Vector2(0.9, 1.9), "glow": true,
		"box": Vector3(1.3, 0.2, 1.3), "local": true,
		"colors": [Color(3.4, 2.8, 2.0, 0.55), Color(3.0, 1.15, 0.25, 0.5), Color(1.1, 0.25, 0.05, 0.0)],
		"offsets": [0.0, 0.35, 1.0]})
	rocket.add_child(_flame_core)
	for spec: Array in [[1.45, 17.0], [0.75, 9.0]]:
		var p := EarthFx.plume(spec[0], spec[1])
		p.visible = false
		rocket.add_child(p)
		_plumes.append(p)

	# Smoke and steam blasting out sideways from under the mount, then rising.
	var smoke_colors := [Color(1.3, 0.9, 0.55, 0.0), Color(1.45, 1.2, 1.0, 0.95),
		Color(1.25, 1.22, 1.22, 0.85), Color(0.9, 0.9, 0.96, 0.0)]
	var smoke_offsets := [0.0, 0.06, 0.4, 1.0]
	for side: float in [-1.0, 1.0]:
		var jet := EarthFx.particles({"amount": 300, "life": 6.5, "direction": Vector3(side, 0.12, 0.15),
			"spread": 22.0, "speed": Vector2(14.0, 34.0), "damping": Vector2(4.5, 8.0),
			"gravity": Vector3(side * 0.8, 1.5, 0.0), "size": 5.0, "grow": Vector2(0.5, 3.4),
			"box": Vector3(1.0, 0.5, 2.0), "turbulence": 2.0,
			"colors": smoke_colors, "offsets": smoke_offsets})
		jet.position = Vector3(side * 2.5, 1.2, 0.0)
		add_child(jet)
		_billow.append(jet)
	var roll := EarthFx.particles({"amount": 280, "life": 7.5, "direction": Vector3(1, 0, 0),
		"spread": 180.0, "flatness": 0.92, "speed": Vector2(7.0, 19.0), "damping": Vector2(2.5, 4.5),
		"gravity": Vector3(0.0, 0.9, 0.0), "size": 5.5, "grow": Vector2(0.5, 3.0),
		"box": Vector3(2.5, 0.4, 2.5), "turbulence": 1.5,
		"colors": smoke_colors, "offsets": smoke_offsets})
	roll.position = Vector3(0, 1.5, 0)
	add_child(roll)
	_billow.append(roll)

	# The column left behind on the way up.
	_trail = EarthFx.particles({"amount": 360, "life": 7.0, "direction": Vector3.DOWN, "spread": 10.0,
		"speed": Vector2(9.0, 20.0), "damping": Vector2(4.0, 7.0), "gravity": Vector3(0.4, 0.5, 0.0),
		"size": 3.2, "grow": Vector2(0.6, 3.6), "box": Vector3(0.8, 0.4, 0.8), "turbulence": 1.4,
		"colors": [Color(1.3, 0.9, 0.5, 0.0), Color(1.5, 1.15, 0.9, 0.9), Color(1.2, 1.15, 1.15, 0.7),
			Color(0.9, 0.9, 0.95, 0.0)], "offsets": [0.0, 0.05, 0.35, 1.0]})
	_trail.position = Vector3(0, -8.0, 0)
	rocket.add_child(_trail)

	_fire_light.light_color = Color("ff9a3c")
	_fire_light.light_energy = 0.0
	_fire_light.omni_range = 70.0
	_fire_light.omni_attenuation = 1.2
	_fire_light.light_volumetric_fog_energy = 1.5
	_fire_light.position = Vector3(0, 1.5, 2.0)
	add_child(_fire_light)

	_haze = EarthFx.haze(Vector2(13.0, 13.0))
	_haze.position = Vector3(0, 3.0, 4.0)
	add_child(_haze)

	# Dust and insects caught in the low sun and the floodlights (none on Low).
	_motes = SceneLook.motes(70, Vector3(30.0, 6.0, 22.0), Color(1.0, 0.86, 0.68, 0.32), 0.13,
		Vector3(0.8, 0.1, 0.3), 12.0)
	_motes.position = Vector3(8.0, 4.0, 40.0)
	add_child(_motes)


## Ultra: fire in the trench, embers, the cloud hanging over the pad and the
## light of the fire on the deck and the smoke.
func _build_ultra_fx() -> void:
	# Incandescent gas rolling out of both ends of the flame trench: additive and
	# over-bright, so the wide bloom turns the foot of the cloud into fire.
	for side: float in [-1.0, 1.0]:
		var fire := EarthFx.particles({"amount": 90, "life": 1.1, "direction": Vector3(side, 0.18, 0.12),
			"spread": 26.0, "speed": Vector2(12.0, 26.0), "damping": Vector2(9.0, 14.0),
			"gravity": Vector3(0.0, 3.0, 0.0), "size": 4.2, "grow": Vector2(0.6, 2.6), "glow": true,
			"box": Vector3(0.8, 0.4, 1.6), "turbulence": 1.5,
			"colors": [Color(4.0, 2.6, 1.2, 0.0), Color(3.6, 1.7, 0.45, 0.55), Color(1.6, 0.45, 0.1, 0.25),
				Color(0.5, 0.12, 0.03, 0.0)], "offsets": [0.0, 0.1, 0.5, 1.0]})
		fire.position = Vector3(side * 2.2, 0.9, 0.0)
		fire.set_meta(GraphicsQuality.MANAGED, true)
		add_child(fire)
		_fireballs.append(fire)
	_embers = EarthFx.particles({"amount": 140, "life": 1.8, "direction": Vector3(0, 0.6, 0.2),
		"spread": 75.0, "speed": Vector2(10.0, 24.0), "damping": Vector2(0.5, 1.5),
		"gravity": Vector3(0.0, -9.8, 0.0), "size": 0.28, "grow": Vector2(1.0, 0.4), "glow": true,
		"box": Vector3(3.0, 0.4, 2.0),
		"colors": [Color(6.0, 3.6, 1.4, 1.0), Color(4.0, 1.5, 0.3, 0.9), Color(1.2, 0.3, 0.05, 0.0)],
		"offsets": [0.0, 0.5, 1.0]})
	_embers.position = Vector3(0, 1.0, 0.0)
	_embers.set_meta(GraphicsQuality.MANAGED, true)
	add_child(_embers)
	# The cloud that builds up round the pad and hangs there, lit by the fire.
	_cloud = EarthFx.particles({"amount": 70, "life": 16.0, "direction": Vector3(0, 0.25, 1),
		"spread": 180.0, "flatness": 0.6, "speed": Vector2(4.0, 11.0), "damping": Vector2(1.0, 2.0),
		"gravity": Vector3(0.7, 0.45, 0.0), "size": 12.0, "grow": Vector2(0.5, 2.6),
		"box": Vector3(10.0, 2.0, 8.0), "turbulence": 0.8,
		"colors": [Color(1.2, 0.95, 0.75, 0.0), Color(1.15, 1.0, 0.92, 0.5), Color(1.0, 0.98, 1.0, 0.35),
			Color(0.95, 0.95, 1.0, 0.0)], "offsets": [0.0, 0.12, 0.6, 1.0]})
	_cloud.position = Vector3(0, 3.0, 0.0)
	_cloud.set_meta(GraphicsQuality.MANAGED, true)
	add_child(_cloud)
	# Fire light low in the trench mouth, on the deck and the underside of the smoke.
	_deck_light = OmniLight3D.new()
	_deck_light.light_color = Color("ff7a2a")
	_deck_light.light_energy = 0.0
	_deck_light.omni_range = 45.0
	_deck_light.omni_attenuation = 1.6
	_deck_light.light_volumetric_fog_energy = 3.0
	_deck_light.position = Vector3(0, 0.6, 6.0)
	add_child(_deck_light)
