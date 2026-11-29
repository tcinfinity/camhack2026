class_name RoadsideSet
extends RefCounted
## The set for a meeting by the road, on the surface run's Mars: its road and
## ground (RunRoad: track, ruts, dunes, craters, canyon walls), its far ridges
## (RunHorizon) and its air (RoadWorld), with broken rock and blown dust. The
## road runs along -Z. Seeded, so every viewing (and capture) is the same place.
##
## Graphics quality: the rig's (MarsEnvironment), the run's ground detail and
## dust layers, and motes over the road (SceneLook.motes: none on Low).

const World := preload("res://cutscenes/sets/RoadWorld.gd")
const Rocks := preload("res://cutscenes/sets/MarsRocks.gd")

const FROM_M := -200.0        # metres of road behind the start ...
const TO_M := 360.0           # ... and ahead of it
## The flat top of the ridge (x, z), where actors stand at PERCH_M.
const PERCH := Rect2(-11.8, -16.4, 3.6, 8.2)
const PERCH_M := 3.5
const RIDGE_X := Vector2(-19.0, -6.4)    # the ridge's back and front feet
const RIDGE_Z := Vector2(-78.0, 16.0)
const RIDGE_CELL := Vector2(0.35, 0.45)
const LEFT_WALL_KEEP := 0.15  # the far wall is lowered there so the sun clears it
const HORIZON_KEEP := 0.55
## Where actors stand or lie: no loose rock within CLEAR_M.
const SPOTS: Array[Vector2] = [Vector2(5.0, -9.0), Vector2(-1.8, -6.5), Vector2(-3.4, -15.0)]
const CLEAR_M := 4.5
const DUST := Color(0.92, 0.7, 0.54, 0.12)

static var _road: ArrayMesh
static var _low_road: ArrayMesh
static var _crest: FastNoiseLite
static var _rough: FastNoiseLite


static func build() -> Node3D:
	return _make(false)


## The same road under a broken rock ridge on the left, flat on top at PERCH_M
## around (-10, -12), with the low sun behind it.
static func ridge() -> Node3D:
	return _make(true)


## The ridge's height above the road at (x, z); 0 off the ridge.
static func ridge_height(x: float, z: float) -> float:
	if x >= RIDGE_X.y or x <= RIDGE_X.x or z <= RIDGE_Z.x or z >= RIDGE_Z.y:
		return 0.0
	_init_noise()
	var face := 1.0 - smoothstep(PERCH.end.x, RIDGE_X.y, x)
	var back := smoothstep(RIDGE_X.x, PERCH.position.x - 0.5, x)
	var ends := smoothstep(RIDGE_Z.x, RIDGE_Z.x + 8.0, z) * (1.0 - smoothstep(RIDGE_Z.y - 6.0, RIDGE_Z.y, z))
	var off_perch := maxf(PERCH.position.y - z, z - PERCH.end.y)
	var perch := 1.0 - smoothstep(0.0, 3.0, off_perch)
	var crest := lerpf(3.1 + 3.6 * _crest.get_noise_1d(z), PERCH_M, perch)
	var h := maxf(crest, 0.6) * face * back * ends
	# Rock ledges down the face, and rough stone everywhere but the standing top.
	var ledge := (floorf(h / 0.9) + smoothstep(0.5, 1.0, fposmod(h / 0.9, 1.0))) * 0.9
	h = lerpf(ledge, h, smoothstep(0.85, 1.0, face))
	var standing := perch * smoothstep(0.95, 1.0, face) * smoothstep(0.95, 1.0, back)
	h += _rough.get_noise_2d(x, z) * 0.9 * face * back * ends * (1.0 - standing)
	return maxf(h, 0.0)


static func _make(with_ridge: bool) -> Node3D:
	RunTerrain.warm_up()
	var root := World.new(with_ridge)
	root.name = "Ridge" if with_ridge else "Roadside"
	var road := RunRoad.instance(_road_mesh(with_ridge))
	if with_ridge:   # nor the ground behind it: long stippled shadows over the top
		road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(road)
	var horizon := RunHorizon.new()
	if with_ridge:
		horizon.scale.y = HORIZON_KEEP
	root.add_child(horizon)
	var ground := road.material_override
	var level := RunLevel.endless("cutscene")
	var on_ground := func(x: float, z: float) -> float:
		var lowered := RunTerrain.wall(x, -z) * (1.0 - LEFT_WALL_KEEP) if with_ridge and x < 0.0 else 0.0
		return RunTerrain.height(level, x, -z) - lowered
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	# [count, nearest |x|, furthest |x|, furthest z, nearest z, smallest, largest]
	for row: Array in [[700, 4.6, 20.0, -70.0, 16.0, 0.03, 0.16], [110, 6.0, 32.0, -90.0, 16.0, 0.2, 1.0],
			[46, 24.0, 90.0, -220.0, 60.0, 1.0, 4.5]]:
		var places: Array[Transform3D] = []
		while places.size() < int(row[0]):
			var x: float = rng.randf_range(row[1], row[2]) * (1.0 if rng.randf() < 0.5 else -1.0)
			var z := rng.randf_range(row[3], row[4])
			var size: float = lerpf(row[5], row[6], pow(rng.randf(), 2.0))
			if SPOTS.all(func(s: Vector2) -> bool: return s.distance_to(Vector2(x, z)) > CLEAR_M + size) \
					and not (with_ridge and ridge_height(x, z) > 0.0):
				places.append(_place(rng, Vector3(x, on_ground.call(x, z), z), size))
		_scatter(root, ground, rng, places)
	if with_ridge:
		root.add_child(_ridge_mesh(ground))
		_ridge_rubble(root, ground, rng, on_ground)
	root.add_child(_blown_dust())
	var motes := SceneLook.motes(60, Vector3(16.0, 2.5, 18.0), Color(1.0, 0.85, 0.7, 0.4), 0.08,
		Vector3(1.2, 0.05, 0.3), 9.0)
	motes.position = Vector3(0.0, 2.0, -24.0)   # beyond the lenses: none fills a shot
	root.add_child(motes)
	return root


static func _road_mesh(with_ridge: bool) -> ArrayMesh:
	if _road == null:
		var level := RunLevel.endless("cutscene")
		var arrays := RunRoad.arrays(FROM_M, TO_M, level)
		_road = RunRoad.commit("", arrays)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			var wall := RunTerrain.wall(verts[i].x, -verts[i].z) if verts[i].x < 0.0 else 0.0
			if wall > 0.0:
				verts[i].y -= wall * (1.0 - LEFT_WALL_KEEP)
				normals[i] = normals[i].lerp(Vector3.UP, 1.0 - LEFT_WALL_KEEP).normalized()
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		_low_road = RunRoad.commit("", arrays)
	return _low_road if with_ridge else _road


## The ridge as its own fine grid in the run's ground material, strata on its
## faces; its feet sink under the road's ground.
static func _ridge_mesh(mat: Material) -> MeshInstance3D:
	var cols := ceili((RIDGE_X.y - RIDGE_X.x) / RIDGE_CELL.x) + 1
	var rows := ceili((RIDGE_Z.y - RIDGE_Z.x) / RIDGE_CELL.y) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)   # broken rock, not dough
	var point := func(r: int, c: int) -> void:
		var x := minf(RIDGE_X.x + c * RIDGE_CELL.x, RIDGE_X.y)
		var z := maxf(RIDGE_Z.y - r * RIDGE_CELL.y, RIDGE_Z.x)
		var h := ridge_height(x, z)
		var band := floori((h + 0.3 * _rough.get_noise_1d(z * 0.4)) / 0.55)
		var colour := RunTerrain.colour(x, -z).lerp(
				RunTerrain.STRATA[posmod(band, RunTerrain.STRATA.size())].darkened(0.25),
				smoothstep(0.2, 1.4, h))
		st.set_color(colour)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(Vector3(x, h - 0.25 * (1.0 - clampf(h, 0.0, 1.0)), z))
	for r in rows - 1:
		for c in cols - 1:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1),
					Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				point.call(r + corner.x, c + corner.y)
	st.generate_normals()
	var mi := ArtKit.part(st.commit(), mat)
	mi.name = "RidgeRock"
	# The sun is behind it: its shadow would black out the road, and the grazing
	# light stipples its own top.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Scree at the foot of the face and outcrops along the crest, clear of the perch.
static func _ridge_rubble(root: Node3D, mat: Material, rng: RandomNumberGenerator,
		on_ground: Callable) -> void:
	var places: Array[Transform3D] = []
	for i in 320:
		var x := rng.randf_range(-8.0, -5.2)
		var z := rng.randf_range(-60.0, 12.0)
		var size := lerpf(0.05, 0.6, pow(rng.randf(), 3.0))
		places.append(_place(rng, Vector3(x, maxf(on_ground.call(x, z), ridge_height(x, z)), z), size))
	while places.size() < 400:
		var x := rng.randf_range(-15.0, -8.8)
		var z := rng.randf_range(-70.0, 12.0)
		if not PERCH.grow(2.6).has_point(Vector2(x, z)):
			places.append(_place(rng, Vector3(x, ridge_height(x, z), z), rng.randf_range(0.12, 0.55)))
	_scatter(root, mat, rng, places)


static func _place(rng: RandomNumberGenerator, at: Vector3, size: float) -> Transform3D:
	var basis := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU,
			rng.randf_range(-0.3, 0.3))).scaled(Vector3(size, size * rng.randf_range(0.6, 1.2), size))
	return Transform3D(basis, at + Vector3.UP * size * 0.12)


## One MultiMesh per rock shape.
static func _scatter(root: Node3D, mat: Material, rng: RandomNumberGenerator,
		places: Array[Transform3D]) -> void:
	var first := rng.randi()
	for v in Rocks.VARIANTS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Rocks.mesh(first + v)
		mm.instance_count = ceili(float(places.size() - v) / Rocks.VARIANTS)
		for i in mm.instance_count:
			mm.set_instance_transform(i, places[v + i * Rocks.VARIANTS])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		root.add_child(mmi)


## Low sheets of dust skimming the ground on the run's cross-wind.
static func _blown_dust() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "BlownDust"
	p.amount = 90
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.use_fixed_seed = true
	p.local_coords = false
	p.position = Vector3(0.0, 0.35, -20.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22.0, 0.2, 32.0)
	p.direction = RunAtmosphere.WIND.normalized()
	p.spread = 10.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.7
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.3, Color.WHITE)
	fade.add_point(0.7, Color.WHITE)
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(4.0, 0.9)
	var mat := RunAtmosphere.soft_material(DUST)
	mat.proximity_fade_enabled = true   # no hard line where a sheet meets rock
	mat.proximity_fade_distance = 0.6
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func _init_noise() -> void:
	if _crest != null:
		return
	_crest = FastNoiseLite.new()
	_crest.seed = 7
	_crest.frequency = 0.09
	_rough = FastNoiseLite.new()
	_rough.seed = 19
	_rough.frequency = 0.45
