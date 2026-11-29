class_name RunCargoArt
extends RefCounted
## Models for prospecting cargo: rich soil patches, uplink pads, the extraction
## pad. Cyan is reserved for command markers, so pads
## are white and green and the soil glints amber.

const SOIL := Color("2a120d")        # darker than the track
const VEIN := Color("ffd48a")
const DECK := Color("8d929e")
const BEACON := Color("7dffb0")
const EXTRACT := Color("ffb347")
const ROCKET_X := 6.8                # off the road, outside the right-hand mast
const ROCKET_AHEAD_M := 18.0         # beyond the pad
const PAD_SIZE := Vector3(3.0, 3.6, 4.0)
const PATCH_HALF_WIDTH := 1.25
const LIFT := 0.04                   # above the road surface
const STEP := 0.5                    # patch grid spacing


## Rich soil in `lane` from `at` for `length` metres, following the road's
## bumps: dark soil with soft edges and a few glinting veins.
static func patch(level: RunLevel, lane: int, at: float, length: float) -> Node3D:
	RunTerrain.warm_up()
	var root := Node3D.new()
	var cx := RunRover.lane_x(lane)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2(at, lane))
	var soil := SurfaceTool.new()
	soil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := ceili(2.0 * PATCH_HALF_WIDTH / STEP)
	var rows := ceili(length / STEP)
	for r in rows:
		for c in cols:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1),
					Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				var u := float(c + corner.x) / cols
				var v := float(r + corner.y) / rows
				var x := cx + lerpf(-PATCH_HALF_WIDTH, PATCH_HALF_WIDTH, u)
				var d := at + v * length
				# soft, ragged edge: fade out over the outer part of the ellipse
				var e := Vector2((u - 0.5) * 2.0, (v - 0.5) * 2.0)
				var edge := Vector2(e.x * e.x, pow(e.y, 6.0)).length()
				var ragged := 0.15 * sin(d * 3.1 + x * 5.7)
				soil.set_color(Color(SOIL, 0.92 * (1.0 - smoothstep(0.55, 1.0, edge + ragged))))
				soil.set_normal(Vector3.UP)
				soil.add_vertex(Vector3(x, RunTerrain.height(level, x, d) + LIFT, -d))
	var soil_mat := StandardMaterial3D.new()
	soil_mat.vertex_color_use_as_albedo = true
	soil_mat.vertex_color_is_srgb = true
	soil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	soil_mat.roughness = 1.0
	soil_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := MeshInstance3D.new()
	mesh.mesh = soil.commit()
	mesh.material_override = soil_mat
	root.add_child(mesh)
	root.add_child(_veins(level, cx, at, length, rng))
	return root


## The veins of a patch twinkle.
static func glint(patch_root: Node3D, clock: float) -> void:
	var veins: MeshInstance3D = patch_root.get_child(1)
	var mat: StandardMaterial3D = veins.material_override
	var wave := 0.5 + 0.5 * sin(clock * 5.0 + patch_root.get_instance_id() % 7)
	mat.albedo_color = Color(VEIN, lerpf(0.45, 1.0, wave * wave))


## An uplink pad: a deck in its lane and beacon masts either side. Its rocket
## (BankRocket) stands ROCKET_X to the side and ROCKET_AHEAD_M further on.
static func pad() -> Node3D:
	return _platform(BEACON)


## Where RETURN ends: the same platform, lit amber across all lanes.
static func extraction() -> Node3D:
	var root := _platform(EXTRACT)
	var bar := ArtKit.part(ArtKit.rounded_box(Vector3(10.4, 0.22, 0.22), 0.05),
		_glow(EXTRACT), Vector3(0.0, 4.2, 0.0))
	root.add_child(bar)
	return root


static func _platform(colour: Color) -> Node3D:
	var root := Node3D.new()
	var x := RunRover.lane_x(Tuning.RUN_PAD_LANE)
	var length := Tuning.RUN_PAD_LENGTH_M
	root.add_child(ArtKit.part(ArtKit.rounded_box(Vector3(2.7, 0.16, length), 0.06),
		ArtKit.material(DECK, 0.5, 0.4), Vector3(x, 0.02, 0.0)))
	for side: float in [-1.0, 1.0]:   # lit deck edges
		root.add_child(ArtKit.part(ArtKit.rounded_box(Vector3(0.14, 0.08, length), 0.03),
			_glow(colour), Vector3(x + side * 1.25, 0.12, 0.0)))
	var half_road := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5 + 0.7
	for side: float in [-1.0, 1.0]:   # masts beside the road, seen from far off
		root.add_child(ArtKit.part(ArtKit.cylinder(0.09, 4.2, 8), ArtKit.material(DECK, 0.5, 0.4),
			Vector3(side * half_road, 2.1, 0.0)))
		root.add_child(ArtKit.part(ArtKit.sphere(0.3, 0.6, 12), _glow(colour),
			Vector3(side * half_road, 4.35, 0.0)))
	return root


static func _veins(level: RunLevel, cx: float, at: float, length: float,
		rng: RandomNumberGenerator) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := maxi(roundi(length / 2.0), 4)
	for i in count:
		var x := cx + rng.randf_range(-0.8, 0.8)
		var d := at + (i + rng.randf_range(0.2, 0.8)) * length / count
		var along := Vector2(rng.randf_range(-0.35, 0.35), rng.randf_range(0.2, 0.55))
		var across := Vector2(-along.y, along.x).normalized() * 0.13
		var pts: Array[Vector2] = [Vector2(x, d) - along, Vector2(x, d) + across,
			Vector2(x, d) + along, Vector2(x, d) - across]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(pts[k].x,
				RunTerrain.height(level, pts[k].x, pts[k].y) + LIFT * 2.0, -pts[k].y))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = VEIN
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	mesh.material_override = mat
	return mesh


static func _glow(colour: Color) -> StandardMaterial3D:
	return ArtKit.material(colour, 0.6, 0.0, 1.6)
