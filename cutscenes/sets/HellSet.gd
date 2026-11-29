extends RefCounted
## The set for the last fight's ground (CB-005 §9): black rock split by lava
## under a burning sky, and the mountain the Silence stands before, at -Z.
## Seeded, so every viewing is the same place. The lava is LavaFX's: flowing
## pools that light the rock round them (Medium up), white-hot on the lit look,
## and the mountain erupts (VolcanoPlume).

const SKY := Color("1c0604")
const HAZE := Color("6e1c0c")
const BASALT := Color("160d0b")
const CRUST := Color("2a1610")
const LAVA := Color("ff5a1e")
const MOUNTAIN_Z := -70.0
const Crack := preload("res://art/lava_crack.tscn")
const Bomb := preload("res://art/lava_bomb.tscn")


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Hell"
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = SKY
	sky.sky_horizon_color = HAZE
	sky.ground_horizon_color = HAZE
	sky.ground_bottom_color = SKY
	sky.sun_angle_max = 0.0
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a04a30")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = HAZE
	env.fog_depth_begin = 45.0
	env.fog_depth_end = 260.0
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ff9a5a")
	sun.light_energy = 0.7
	sun.rotation_degrees = Vector3(-18.0, 25.0, 0.0)
	root.add_child(sun)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(500.0, 500.0)
	root.add_child(ArtKit.part(floor_mesh, ArtKit.material(CRUST, 1.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 66
	# Cracks across the track and pools beside it.
	for i in 26:
		var crack: Node3D = Crack.instantiate()
		var side := -1.0 if i % 2 == 0 else 1.0
		crack.position = Vector3(side * rng.randf_range(1.0, 14.0), 0.0, rng.randf_range(-55.0, 8.0))
		crack.rotation.y = rng.randf_range(-0.9, 0.9)
		crack.scale = Vector3(rng.randf_range(0.8, 2.2), 1.0, rng.randf_range(0.5, 1.2))
		root.add_child(crack)
	var look := VolcanicLook.preset("hell")
	for i in 6:
		var half := rng.randf_range(2.0, 5.0)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://art/volcanic/lava_sheet.gdshader")
		mat.set_shader_parameter("radial", true)
		mat.set_shader_parameter("half_size", Vector2(half, half) * 0.8)
		mat.set_shader_parameter("front_m", 1.0)
		for key: String in ["hot", "warm", "crust"]:
			mat.set_shader_parameter(key, VolcanicLook.colour(look["lava"][key]))
		var pool := ArtKit.part(LavaFX.disc(half), LavaFX.track(mat))
		var x := (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(11.0, 24.0)
		pool.position = Vector3(x, 0.02, -6.0 - i * 8.0)
		root.add_child(pool)
		var light := LavaLight.new(LAVA, 2.5, 12.0, GraphicsSettings.MEDIUM)
		light.position = pool.position + Vector3(0.0, 1.0, 0.0)
		root.add_child(light)
	# Jagged basalt lining the way.
	var rock := ArtKit.material(BASALT, 0.9)
	for i in 70:
		var side := -1.0 if i % 2 == 0 else 1.0
		var tall := PrismMesh.new()
		tall.size = Vector3(rng.randf_range(1.0, 4.0), rng.randf_range(1.0, 6.0), rng.randf_range(1.0, 3.0))
		var piece := ArtKit.part(LowPoly.flat(tall), rock, Vector3(side * rng.randf_range(8.0, 34.0),
				tall.size.y * 0.4, rng.randf_range(-60.0, 10.0)))
		piece.rotation = Vector3(0.0, rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
		root.add_child(piece)
	root.add_child(_mountain())
	for at: Vector3 in [Vector3(-16.0, 15.0, -45.0), Vector3(11.0, 22.0, -55.0), Vector3(24.0, 9.0, -40.0)]:
		var bomb: Node3D = Bomb.instantiate()
		bomb.position = at
		bomb.scale = Vector3.ONE * 1.4
		root.add_child(bomb)
	return root


## The erupting cone behind it all, unfogged so it stands out against the sky.
static func _mountain() -> Node3D:
	var n := Node3D.new()
	n.name = "Mountain"
	n.position = Vector3(0.0, 0.0, MOUNTAIN_Z)
	var cone := CylinderMesh.new()
	cone.bottom_radius = 46.0
	cone.top_radius = 9.0
	cone.height = 30.0
	cone.radial_segments = 11
	cone.rings = 1
	n.add_child(ArtKit.part(LowPoly.flat(cone), ArtKit.material(BASALT, 1.0), Vector3(0.0, 15.0, 0.0)))
	var fire := LavaFX.glow_material(LAVA, 1.0)
	n.add_child(ArtKit.part(ArtKit.cylinder(8.6, 0.8, 11), fire, Vector3(0.0, 30.2, 0.0)))
	for i in 5:
		var jet := PrismMesh.new()
		jet.size = Vector3(4.0 - absf(i - 2), 16.0 - absf(i - 2) * 5.0, 3.0)
		n.add_child(ArtKit.part(LowPoly.flat(jet), fire, Vector3((i - 2) * 2.8, 30.0 + jet.size.y * 0.5, 0.0)))
	for x: float in [-1.0, 0.6]:  # streams down the near face
		var stream := BoxMesh.new()
		stream.size = Vector3(1.6, 0.4, 47.0)
		var run := ArtKit.part(stream, fire, Vector3(x * 13.0, 15.0, 27.0))
		run.rotation = Vector3(deg_to_rad(39.0), x * 0.3, 0.0)
		n.add_child(run)
	var plume := VolcanoPlume.new(0.55)
	plume.position.y = 31.0
	plume.erupting = true
	n.add_child(plume)
	return n
