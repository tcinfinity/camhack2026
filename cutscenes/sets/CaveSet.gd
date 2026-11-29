extends RefCounted
## The set for the first Lumenite: a dug chamber deep under the site, dark but
## for the bot's lamp, with a seam of Lumenite ("Seam") in the far wall at
## z = -7. Seeded, so every viewing is the same place.
##
## Graphics quality (GraphicsQuality does the environment and the lamp shadows;
## Low drops the dusty air and the shadows): dust hangs in the air, so the
## bot's lamp and the seam throw beams through it and the blocks cast shadows;
## dust motes drift in the lamplight (SceneLook.motes: none on Low).

const ROCK := Color("6a3a28")
const SHADE := Color("3a2018")
const DARK := Color("070404")
const SEAM := Vector3(0.0, 1.5, -7.0)


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Cave"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = DARK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8a6a62")
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.04
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.02
	env.volumetric_fog_albedo = Color("b08a74")
	env.volumetric_fog_anisotropy = 0.4
	env.volumetric_fog_length = 24.0
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)

	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	var rock := ArtKit.material(ROCK, 1.0)
	var shade := ArtKit.material(SHADE, 1.0)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(40.0, 40.0)
	root.add_child(ArtKit.part(floor_mesh, shade))
	# Walls left, right, back and roof: overlapping broken blocks.
	for i in 150:
		var at := Vector3.ZERO
		match i % 4:
			0, 1:
				at = Vector3((-1.0 if i % 4 == 0 else 1.0) * rng.randf_range(5.2, 6.8), rng.randf_range(0.0, 5.0),
						rng.randf_range(-8.0, 10.0))
			2:
				at = Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(0.0, 5.5), rng.randf_range(-9.6, -8.4))
			3:
				at = Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(5.4, 6.4), rng.randf_range(-8.0, 10.0))
		_block(root, rock if i % 3 else shade, Vector3.ONE * rng.randf_range(1.4, 3.0), at, rng)
	# Rubble along the foot of the walls.
	for i in 40:
		var size := rng.randf_range(0.15, 0.6)
		var x := (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(2.4, 4.6)
		_block(root, rock, Vector3.ONE * size, Vector3(x, size * 0.3, rng.randf_range(-6.5, 7.0)), rng)
	root.add_child(_seam(rng))
	var lamp := OmniLight3D.new()  # the bot's
	lamp.name = "Lamp"
	lamp.light_color = Color("ffd2a0")
	lamp.light_energy = 2.2
	lamp.omni_range = 9.0
	lamp.position = Vector3(0.6, 2.4, 0.5)
	lamp.shadow_enabled = true
	lamp.light_volumetric_fog_energy = 1.5
	root.add_child(lamp)
	var motes := SceneLook.motes(50, Vector3(3.5, 2.0, 6.0), Color(1.0, 0.86, 0.7, 0.45), 0.04,
		Vector3(0.1, 0.02, -0.05), 12.0)
	motes.position = Vector3(0.0, 2.0, -1.0)
	root.add_child(motes)
	return root


## Crystals bursting out of the face, thickest in the middle, and their light.
static func _seam(rng: RandomNumberGenerator) -> Node3D:
	var seam := Node3D.new()
	seam.name = "Seam"
	seam.position = SEAM
	var glass := ArtKit.material(ArtKit.CRYSTAL, 0.3, 0.0, ArtKit.CRYSTAL_GLOW * 1.4)
	for i in 34:
		var reach := pow(rng.randf(), 1.6)
		var angle := rng.randf() * TAU
		var at := Vector3(cos(angle) * reach * 2.6, sin(angle) * reach * 1.4, rng.randf_range(-0.5, 0.4))
		var prism := PrismMesh.new()
		var long := rng.randf_range(0.3, 1.1) * (1.2 - reach * 0.7)
		prism.size = Vector3(long * 0.32, long, long * 0.32)
		var piece := ArtKit.part(LowPoly.flat(prism), glass, at)
		# Pointing out of the wall and away from the middle.
		piece.rotation = Vector3(rng.randf_range(0.5, 1.2), 0.0, -at.x * 0.45 + rng.randf_range(-0.4, 0.4))
		seam.add_child(piece)
	var glow := OmniLight3D.new()
	glow.light_color = ArtKit.LUMENITE
	glow.light_energy = 2.6
	glow.omni_range = 10.0
	glow.position = Vector3(0.0, 0.2, 1.3)
	seam.add_child(glow)
	return seam


static func _block(parent: Node3D, mat: Material, size: Vector3, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var box := BoxMesh.new()
	box.size = size
	var piece := ArtKit.part(LowPoly.flat(box), mat, pos)
	piece.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
	parent.add_child(piece)
