class_name LandingWorld
extends Node3D
## The 3D side of the landing: Mars ground under a camera that looks straight
## down from the lander's nose, its engines (LanderEngines) at the corners,
## the lander's shadow, dust thrown up near the ground and the storm closing in.
## update() takes the DISPLAYED state. Light and sky come from MarsEnvironment
## (CONTRACTS §9). Owner: E.
##
## World x = lander pos.x, world z = -pos.y (screen-up is -z), y = altitude.
##
## The storm is a thin one: the depth fog starts well short of the ground and
## never quite closes (STORM_FOG), so the ground stays readable from the top.
##
## Graphics quality (GraphicsSettings): Low is plain ground (no fine grit or
## small craters), no pebbles and thin dust; Medium adds the grit and a few
## sheets of storm dust blowing across the view; High is the tuned look with
## more of them; Ultra adds sand streaming over the ground, a dense lit cloud
## the thrusters blast out of the ground near touchdown, the engines' light on
## the ground and the dust, a wide bloom round the plumes and a soft far blur.

const GROUND_SHADER := preload("res://missions/landing/mars_ground.gdshader")
const NOSE_M := 1.8             # camera height above the footpads
const DUST_FROM_M := 28.0       # engines start throwing dust below this
const STORM_FOG := 0.55         # the storm's depth fog at most this opaque
const STORM_WIND := Vector3(7.0, 0.0, 2.5)   # m/s the storm dust streams past
## Sheets of storm dust between the camera and the ground, per quality.
const SHEETS: Array[int] = [0, 14, 26, 40]
const SHEETS_FLOOR_M := 6.0
## The ground shader's detail per quality (see mars_ground.gdshader).
const GROUND_DETAIL: Array[int] = [0, 1, 2, 3]

var camera := Camera3D.new()

var _env := MarsEnvironment.new()
var _engines := LanderEngines.new()
var _dust: GPUParticles3D
var _shadow := Node3D.new()
var _noise := FastNoiseLite.new()
var _time := 0.0
var _ground: ShaderMaterial
var _pebbles: MultiMeshInstance3D
var _sheets: GPUParticles3D
var _blur := SceneLook.far_blur(140.0, 260.0, 0.03)
# Ultra only (built on demand, freed below Ultra).
var _blast: GPUParticles3D
var _ground_glow: OmniLight3D


func _init() -> void:
	_noise.seed = 12
	_noise.frequency = 1.0
	_env.preset = "top_down"
	add_child(_env)
	_build_ground()
	_build_rocks()
	_build_pad()
	_build_lander()
	_build_dust()
	camera.fov = 74.0
	camera.near = 0.1
	camera.far = 2500.0
	camera.current = true
	add_child(camera)


func _enter_tree() -> void:
	GameState.camera_tier_changed.connect(_on_look_changed)
	apply_quality()


func _exit_tree() -> void:
	GameState.camera_tier_changed.disconnect(_on_look_changed)


func _on_look_changed(_tier: int) -> void:
	apply_quality()


## The graphics quality's share of this scene (see the header); safe to repeat.
## Runs after MarsEnvironment's own apply (it connected first).
func apply_quality() -> void:
	var q := GraphicsSettings.level()
	var ultra := q == GraphicsSettings.ULTRA
	_ground.set_shader_parameter("detail", GROUND_DETAIL[q])
	_pebbles.visible = q >= GraphicsSettings.MEDIUM
	var sheets: int = SHEETS[q]
	_sheets.visible = sheets > 0
	if sheets > 0 and _sheets.amount != sheets:
		_sheets.amount = sheets
	var env := _env.environment
	env.fog_density = STORM_FOG
	if ultra:
		env.set_glow_level(6, 0.45)   # the wide halo the map preset leaves off
		env.fog_sun_scatter = 0.12
	camera.attributes = _blur if ultra else null
	if ultra and _blast == null:
		_build_ultra_fx()
	elif not ultra and _blast != null:
		_blast.queue_free()
		_ground_glow.queue_free()
		_blast = null
		_ground_glow = null


func update(state: Dictionary, dt: float) -> void:
	_time += dt
	var at: Vector3 = state["position"]
	var tilt: Vector2 = state["tilt"]
	var level: float = state["level"]
	var burning: bool = state["engines"]
	var alt := maxf(at.y, 0.0)
	var down := Vector3(at.x, alt + NOSE_M, -at.z)
	# Shake from the engines and the storm's buffeting.
	var amount := (0.02 if burning else 0.0) + 0.015 * (state["wind"] as Vector2).length()
	if state["outcome"] != "":
		amount = 0.0
	var shake := Vector3(_noise.get_noise_2d(_time * 17.0, 0.0), 0.0,
		_noise.get_noise_2d(_time * 21.0, 9.0)) * amount
	# Looking straight down; leaning tips the view towards the lean.
	var basis := Basis(Vector3.RIGHT, -PI * 0.5)
	basis = Basis(Vector3.BACK, tilt.x) * Basis(Vector3.RIGHT, tilt.y) * basis
	camera.position = down + shake
	camera.basis = basis
	_engines.position = camera.position
	_engines.basis = basis * Basis(Vector3.RIGHT, PI * 0.5)

	var near := clampf(1.0 - alt / DUST_FROM_M, 0.0, 1.0)
	_dust.emitting = burning and near > 0.02
	_dust.amount_ratio = clampf(near * (0.5 + level), 0.05, 1.0)
	_dust.position = Vector3(down.x, 0.3, down.z)
	_engines.update(level, burning, near, dt)
	var wind: Vector2 = state["wind"]
	# Between the camera and the ground, never lower than SHEETS_FLOOR_M: near the
	# ground they pass over the camera and the pad stays clear.
	var mid := maxf(alt * 0.5, SHEETS_FLOOR_M + 4.0)
	_sheets.position = Vector3(down.x, mid, down.z) - STORM_WIND * 2.0
	var sheet_mat := _sheets.process_material as ParticleProcessMaterial
	sheet_mat.emission_box_extents = Vector3(70.0, maxf(mid - SHEETS_FLOOR_M, 2.0), 50.0)
	sheet_mat.gravity = Vector3(wind.x, 0.0, -wind.y) * 1.5
	if _blast != null:
		var thrust := level if burning else 0.0
		_blast.emitting = burning and near > 0.05
		_blast.amount_ratio = clampf(near * (0.3 + thrust), 0.05, 1.0)
		_blast.position = Vector3(down.x, 0.3, down.z)
		_ground_glow.position = Vector3(down.x, minf(alt, 6.0) + 1.0, down.z)
		_ground_glow.light_energy = thrust * (0.3 + 1.4 * near)
	# The shadow slides under the lander as it comes down.
	_shadow.position = Vector3(down.x + alt * 0.22 + 1.4, 0.05, down.z - alt * 0.12 - 0.6)

	# The storm: visibility closes and opens in slow waves, worse up high.
	var wave := 0.5 + 0.5 * sin(_time * 0.7) * sin(_time * 0.23 + 1.0)
	var see := lerpf(1.5, 1.05, wave) * maxf(alt, 14.0) + 14.0
	_env.set_visibility(see * 0.55, see * 3.2)


func _build_ground() -> void:
	_ground = ShaderMaterial.new()
	_ground.shader = GROUND_SHADER
	_ground.set_shader_parameter("noise", EarthFx.noise_texture(29, 0.03))
	_ground.set_shader_parameter("wind", Vector2(STORM_WIND.x, STORM_WIND.z))
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	add_child(ArtKit.part(plane, _ground))


## Boulders and pebbles, as two MultiMeshes so they are cheap.
func _build_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 212
	for spec: Array in [[260, 110.0, 0.5, 2.6], [900, 45.0, 0.08, 0.45]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ArtKit.sphere(0.5, 1.0, 10)
		mm.instance_count = spec[0]
		for i in mm.instance_count:
			var at := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * float(spec[1])
			var s := rng.randf_range(spec[2], spec[3])
			if at.length() < Tuning.LANDING_PAD_M + 1.0:
				at = (at if at != Vector2.ZERO else Vector2.RIGHT).normalized() * (Tuning.LANDING_PAD_M + 1.0 + at.length())
			var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(
				Vector3(s, s * rng.randf_range(0.35, 0.65), s * rng.randf_range(0.6, 1.0)))
			mm.set_instance_transform(i, Transform3D(turn, Vector3(at.x, s * 0.08, at.y)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = ArtKit.material(ArtKit.BOULDER.lightened(0.08), 0.9)
		add_child(mi)
		_pebbles = mi   # the second (small) set


## The landing pad at the centre: a graded deck as wide as a soft touchdown
## reaches, a bright rim and inner ring, a cross and beacons. Unfogged, so it
## reads through the storm.
func _build_pad() -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.34, 0.68, 0.74)   # brighter, it reads as an overlay up close
	paint.disable_fog = true
	var radius := Tuning.LANDING_PAD_M
	var deck := StandardMaterial3D.new()
	deck.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	deck.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	deck.albedo_color = Color(0.16, 0.34, 0.4, 0.6)
	deck.disable_fog = true
	add_child(ArtKit.part(ArtKit.cylinder(radius, 0.02, 64), deck, Vector3(0.0, 0.02, 0.0)))
	for spec: Array in [[radius, 0.8], [radius * 0.4, 0.35]]:
		var ring := TorusMesh.new()
		ring.outer_radius = spec[0]
		ring.inner_radius = float(spec[0]) - float(spec[1])
		ring.rings = 64
		var mi := ArtKit.part(ring, paint, Vector3(0.0, 0.4, 0.0))
		mi.scale.y = 0.15
		add_child(mi)
	for arm: Vector3 in [Vector3(radius * 0.6, 0.05, 0.25), Vector3(0.25, 0.05, radius * 0.6)]:
		add_child(ArtKit.part(ArtKit.rounded_box(arm, 0.02), paint, Vector3(0.0, 0.4, 0.0)))
	for i in 8:
		var a := TAU * i / 8.0 + PI * 0.125
		add_child(ArtKit.part(ArtKit.sphere(0.5, 1.0, 10), paint,
			Vector3(cos(a), 0.0, sin(a)) * radius + Vector3(0.0, 0.6, 0.0)))


## The engines round the picture and the lander's shadow on the ground.
func _build_lander() -> void:
	add_child(_engines)
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_color = Color(0.06, 0.02, 0.02, 0.55)
	add_child(_shadow)
	_shadow.add_child(ArtKit.part(ArtKit.cylinder(0.8, 0.02, 24), shade))
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var dir := Vector3(cos(a), 0.0, sin(a))
		var leg := ArtKit.part(ArtKit.rounded_box(Vector3(0.9, 0.02, 0.14), 0.01), shade, dir * 1.1)
		leg.rotation.y = -a
		_shadow.add_child(leg)
		_shadow.add_child(ArtKit.part(ArtKit.cylinder(0.24, 0.02, 12), shade, dir * 1.65))


func _build_dust() -> void:
	_dust = EarthFx.particles({"amount": 260, "life": 1.7, "direction": Vector3(1, 0.05, 0),
		"spread": 180.0, "flatness": 0.94, "speed": Vector2(5.0, 13.0), "damping": Vector2(1.5, 3.0),
		"gravity": Vector3(0.0, 0.5, 0.0), "size": 1.7, "grow": Vector2(0.5, 2.8),
		"box": Vector3(1.2, 0.1, 1.2), "turbulence": 1.5,
		"colors": [Color(0.85, 0.55, 0.36, 0.0), Color(0.85, 0.55, 0.36, 0.38), Color(0.8, 0.55, 0.4, 0.0)],
		"offsets": [0.0, 0.15, 1.0]})
	add_child(_dust)
	# Sheets of storm dust streaming across between the camera and the ground.
	_sheets = EarthFx.particles({"amount": SHEETS[2], "life": 7.0, "direction": STORM_WIND.normalized(),
		"spread": 12.0, "speed": Vector2(STORM_WIND.length() * 0.7, STORM_WIND.length() * 1.4),
		"size": 26.0, "grow": Vector2(0.7, 1.6), "turbulence": 0.4, "box": Vector3(70.0, 20.0, 50.0),
		"colors": [Color(0.9, 0.62, 0.44, 0.0), Color(0.9, 0.62, 0.44, 0.24), Color(0.86, 0.6, 0.45, 0.18),
			Color(0.86, 0.6, 0.45, 0.0)], "offsets": [0.0, 0.25, 0.7, 1.0]})
	_sheets.preprocess = 7.0
	_sheets.emitting = true
	_sheets.set_meta(GraphicsQuality.MANAGED, true)   # apply_quality sets its amount
	add_child(_sheets)


## Ultra: the thick cloud blasted out of the ground under the engines, rolling
## out and up round the lander, and the engines' light on the ground and dust.
func _build_ultra_fx() -> void:
	_blast = EarthFx.particles({"amount": 120, "life": 2.4, "direction": Vector3(1, 0.05, 0),
		"spread": 180.0, "flatness": 0.96, "speed": Vector2(12.0, 24.0), "damping": Vector2(3.0, 5.0),
		"gravity": Vector3(0.0, 0.2, 0.0), "size": 3.2, "grow": Vector2(0.5, 3.0),
		"box": Vector3(2.5, 0.1, 2.5), "turbulence": 1.2,
		"colors": [Color(1.1, 0.7, 0.45, 0.0), Color(0.95, 0.62, 0.42, 0.2), Color(0.86, 0.58, 0.42, 0.1),
			Color(0.8, 0.56, 0.42, 0.0)], "offsets": [0.0, 0.1, 0.5, 1.0]})
	_blast.set_meta(GraphicsQuality.MANAGED, true)
	add_child(_blast)
	_ground_glow = OmniLight3D.new()
	_ground_glow.light_color = Color("ff9a4a")
	_ground_glow.light_energy = 0.0
	_ground_glow.omni_range = 16.0
	_ground_glow.omni_attenuation = 1.4
	_ground_glow.shadow_enabled = false
	add_child(_ground_glow)
