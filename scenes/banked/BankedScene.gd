class_name BankedScene
extends Node3D
## The 3D half of the "Back safe" page: the rover that came home, as fitted, on a
## turntable at the base at sunset; its rear box tips and pours into a hopper.
## Rendered at native resolution (Mk IV light), not through the camera feed.
## Call update(t) with the sequence time. Owner: D.

const Rover := preload("res://art/rover.tscn")
const HINGE := Vector3(0.0, 1.26, 1.18)   # bottom rear edge of the collection box
const TIP_RAD := 1.05
const HOPPER := Vector3(0.0, 0.0, 2.75)  # outside the turntable's sweep
const HOPPER_SIZE := Vector3(1.5, 0.6, 1.1)
const TURN_RAD_S := 0.55
const GROUND_Y := -0.12
const BOUNCE_M := 0.09
## How each resource takes the light. "glow" stays low so the shading shows.
const SURFACES := {
	"iron": {"rough": 0.62, "metal": 0.7, "glow": 0.0, "coat": 0.0},
	"ice": {"rough": 0.06, "metal": 0.05, "glow": 0.18, "coat": 1.0},
	"lumenite": {"rough": 0.2, "metal": 0.2, "glow": 0.28, "coat": 0.5},
	"vantrium": {"rough": 0.34, "metal": 0.95, "glow": 0.0, "coat": 0.0},
	"areite": {"rough": 0.14, "metal": 0.4, "glow": 0.12, "coat": 0.8},
	"solite": {"rough": 0.24, "metal": 1.0, "glow": 0.2, "coat": 0.0},
}
## Turns the rover and hopper side-rear to the camera, which looks down -Z so the
## low sun is in shot.
const SET_YAW := -0.96
const SCALE := {"scrap_bot": 0.9, "prospector": 1.0, "hauler": 1.12, "pathfinder": 1.02}
## module id -> [[size, position, colour, glow], ...]
const MODULE_PARTS := {
	"shield": [[Vector3(2.1, 0.5, 0.08), Vector3(0, 0.8, -1.3), Color("6fe3e8"), 0.9]],
	"cargo_bay": [[Vector3(0.22, 0.34, 1.2), Vector3(-0.86, 1.0, 0.1), Color("8e939c"), 0.0],
			[Vector3(0.22, 0.34, 1.2), Vector3(0.86, 1.0, 0.1), Color("8e939c"), 0.0]],
	"battery": [[Vector3(0.6, 0.24, 0.5), Vector3(-0.42, 1.36, 0.25), Color("8cf5b5"), 0.5]],
	"sensors": [[Vector3(0.5, 0.5, 0.08), Vector3(0.55, 1.75, -0.35), Color("dfe2e8"), 0.0],
			[Vector3(0.06, 0.55, 0.06), Vector3(0.55, 1.4, -0.35), Color("2c3346"), 0.0]],
	"camera_mk2": [[Vector3(0.24, 0.24, 0.3), Vector3(0.25, 2.34, -0.7), Color("ffc46b"), 0.6]],
	"recall_booster": [[Vector3(0.34, 0.34, 0.5), Vector3(-0.55, 0.85, 1.32), Color("ff8a4c"), 0.8]],
}

var chassis := "scrap_bot"
var rover: Node3D
var _set: Node3D  # rover, turntable, hopper and beads
var _table: Node3D
var _box: Node3D
var _beads := {}  # resource id -> MultiMeshInstance3D
var _contact: GradientTexture2D
var _sequence: BankedSequence
var _turn_from := -1.0


func setup(sequence: BankedSequence, chassis_id: String, modules: Array) -> void:
	_sequence = sequence
	chassis = chassis_id
	_build_sky()
	_build_base()
	_set = Node3D.new()
	_set.rotation.y = SET_YAW
	add_child(_set)
	_build_rover(modules)
	_build_hopper()
	_build_beads()
	var camera := Camera3D.new()
	camera.fov = 44.0
	add_child(camera)
	camera.look_at_from_position(Vector3(0.5, 2.9, 9.1), Vector3(0.35, 0.7, 0.0))
	camera.current = true
	update(0.0)


func bead_node(resource: String) -> MultiMeshInstance3D:
	return _beads[resource]


## Where piece `i` is at `t` (it must have left the box), its size and its turn:
## a tumbling fall onto the heap, then a bounce.
func bead_transform(i: int, t: float) -> Transform3D:
	var u := clampf(_sequence.fall(i, t), 0.0, 1.0)
	var lip := HINGE + Vector3((_noise(i, 4) - 0.5) * 0.55, -0.05, 0.12)
	var rest := _rest(i)
	var at := lip.lerp(rest, u)
	at.y = lerpf(lip.y, rest.y, u * u) + 0.35 * u * (1.0 - u)
	var age := t - float(_sequence.beads[i]["at"]) - BankedSequence.FALL_S
	at.y += BOUNCE_M * (0.5 + _noise(i, 15)) * BankedSequence.bounce(age)
	var turn := Vector3(_noise(i, 5), _noise(i, 6), _noise(i, 16)) * TAU
	turn += Vector3(3.0, 1.0, 2.0) * (1.0 - u)  # tumbling until it lands
	var size := 0.75 + 0.6 * _noise(i, 17)
	return Transform3D(Basis.from_euler(turn).scaled(Vector3.ONE * size), at)


## Where it comes to rest: a mound that rises as the hopper fills.
func _rest(i: int) -> Vector3:
	var x := _noise(i, 1) - 0.5
	var z := _noise(i, 3) - 0.5
	var filled := float(i) / _sequence.beads.size()
	var mound := 1.0 - 2.0 * (x * x + z * z)
	return HOPPER + Vector3(x * (HOPPER_SIZE.x - 0.24),
			0.13 + 0.52 * filled * mound + _noise(i, 2) * 0.05, z * (HOPPER_SIZE.z - 0.28))


func update(t: float) -> void:
	_box.rotation.x = TIP_RAD * BankedSequence.tip(t)
	_table.rotation.y = maxf(t - BankedSequence.end_s(), 0.0) * TURN_RAD_S
	var used := {}
	for r: String in _beads:
		used[r] = 0
	for i in _sequence.beads.size():
		if _sequence.fall(i, t) < 0.0:
			continue
		var r: String = _sequence.beads[i]["resource"]
		var mm: MultiMesh = (_beads[r] as MultiMeshInstance3D).multimesh
		var piece := bead_transform(i, t)
		mm.set_instance_transform(used[r], piece)
		# Baked occlusion: the deeper in the heap, the darker; and no two alike.
		var depth := clampf((piece.origin.y - 0.12) / 0.5, 0.0, 1.0)
		var shade := lerpf(0.5, 1.0, depth) * (0.82 + 0.18 * _noise(i, 18))
		mm.set_instance_color(used[r], Color(shade, shade, shade))
		used[r] += 1
	for r: String in _beads:
		(_beads[r] as MultiMeshInstance3D).multimesh.visible_instance_count = used[r]


static func _noise(i: int, salt: int) -> float:
	return fposmod(sin(i * 12.9898 + salt * 78.233) * 43758.5453, 1.0)


func _block(parent: Node3D, size: Vector3, pos: Vector3, color: Color, glow := 0.0,
		roughness := 0.7) -> MeshInstance3D:
	var mi := ArtKit.part(ArtKit.rounded_box(size, 0.05),
			ArtKit.material(color, roughness, 0.1, glow, 0.4), pos)
	parent.add_child(mi)
	return mi


func _round(mesh: Mesh, pos: Vector3, color: Color, glow := 0.0, parent: Node3D = self) -> MeshInstance3D:
	var mi := ArtKit.part(mesh, ArtKit.material(color, 0.75, 0.1, glow, 0.5), pos)
	parent.add_child(mi)
	return mi


func _build_sky() -> void:
	var env := MarsEnvironment.new()
	add_child(env)
	env.apply_tier(4)
	env.set_visibility(25.0, 320.0)
	env.environment.tonemap_exposure = 0.68  # dusk
	# Occlusion at the size of the pieces, and the sky in what is shiny.
	env.environment.ssao_radius = 0.3
	env.environment.ssao_intensity = 3.0
	env.environment.ssao_light_affect = 0.35
	env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.environment.ambient_light_energy *= 0.75  # so the shadows read
	env.sun.directional_shadow_max_distance = 40.0
	# The sun is low behind the set, so the key light the camera sees is this one.
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.light_color = Color("ffdcc8")
	fill.light_energy = 1.05
	fill.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	fill.shadow_enabled = true
	fill.shadow_blur = 1.2
	fill.directional_shadow_max_distance = 18.0
	add_child(fill)
	_block(self, Vector3(400.0, 1.0, 400.0), Vector3(0.0, -0.62, 0.0), Color("8a4f3a"), 0.0, 0.95)
	for i in 70:
		var away := 4.5 + 26.0 * _noise(i, 7)
		var angle := TAU * _noise(i, 8)
		_round(ArtKit.sphere(0.06 + 0.22 * _noise(i, 9) * _noise(i, 10), 0.16, 8),
				Vector3(cos(angle) * away, -0.08, sin(angle) * away), Color("4c2c24"))


## Simple silhouettes of the base behind the rover (docs/design/11). The hook for
## WS-1: once base/Base.tscn exists, instance it here instead.
func _build_base() -> void:
	var base := Node3D.new()
	base.name = "BaseBackdrop"
	add_child(base)
	# Placed along the camera's line of sight: `ahead` metres past the rover,
	# `side` metres to the right of it.
	var at := func(ahead: float, side: float, y: float) -> Vector3:
		return Vector3(side, y, -ahead)
	var hull := Color("b9aaa6")
	for dome: Array in [[17.0, 0.0, 2.6], [22.0, -7.5, 1.7], [20.0, 7.0, 1.9]]:
		_round(ArtKit.sphere(dome[2], dome[2] * 2.0, 32), at.call(dome[0], dome[1], -0.2), hull)
		for i in 5:
			_round(ArtKit.sphere(0.13, 0.26, 8), at.call(dome[0] - dome[2] * 0.95, dome[1] + (i - 2) * 0.45, 0.6),
					Color("ffd9a0"), 2.5)
	for tank: float in [-12.0, -10.4]:
		_round(ArtKit.cylinder(0.7, 3.2), at.call(19.0, tank, 1.5), hull)
	_round(ArtKit.cylinder(0.45, 7.0), at.call(30.0, -15.0, 3.4), hull)  # launcher
	_round(ArtKit.cylinder(0.08, 9.0, 8), at.call(24.0, 11.0, 4.4), Color("4a3b3f"))  # mast
	_round(ArtKit.sphere(0.18, 0.36, 8), at.call(24.0, 11.0, 9.0), Color("ff6a5c"), 3.0)
	for i in 4:
		var panel := _block(base, Vector3(1.6, 0.08, 1.1), at.call(14.0, 8.0 + i * 1.8, 0.5), Color("27324f"), 0.0, 0.3)
		panel.rotation.x = 0.45
	for i in 26:  # mesas on the horizon, lower where the sun sets
		var side := -100.0 + i * 8.0 + 4.0 * _noise(i, 13)
		var height := (2.0 + 7.0 * _noise(i, 11)) * clampf(absf(side - 14.0) / 40.0, 0.35, 1.0)
		var mesa := _block(base, Vector3(6.0 + 7.0 * _noise(i, 14), height, 8.0),
				at.call(125.0 + 25.0 * _noise(i, 12), side, height * 0.5 - 0.5), Color.BLACK)
		mesa.material_override = ArtKit.material(Color("6e3d33"), 0.95)  # no rim: back-lit


func _build_rover(modules: Array) -> void:
	var disc := _round(ArtKit.cylinder(1.95, 0.16, 48), Vector3(0.0, -0.06, 0.0), Color("3a3340"), 0.0, _set)
	disc.name = "Turntable"
	_round(ArtKit.cylinder(2.02, 0.05, 48), Vector3(0.0, -0.1, 0.0), Color("6fe3e8"), 1.2, _set)
	_table = Node3D.new()
	_set.add_child(_table)
	_contact_shadow(Vector3(0.0, 0.025, 0.0), Vector2(3.0, 3.4), 0.7)
	rover = Rover.instantiate()
	rover.position.y = 0.02
	rover.scale = Vector3.ONE * float(SCALE.get(chassis, 1.0))
	_table.add_child(rover)
	for id: String in modules:
		var group := Node3D.new()
		group.name = id
		rover.add_child(group)
		for p: Array in MODULE_PARTS.get(id, []):
			_block(group, p[0], p[1], p[2], p[3])
	_box = Node3D.new()
	_box.position = HINGE
	rover.add_child(_box)
	var metal := Color("d08a3c")
	_block(_box, Vector3(1.2, 0.06, 0.6), Vector3(0, 0.03, -0.3), metal)    # floor
	_block(_box, Vector3(0.06, 0.4, 0.6), Vector3(-0.6, 0.23, -0.3), metal)
	_block(_box, Vector3(0.06, 0.4, 0.6), Vector3(0.6, 0.23, -0.3), metal)
	_block(_box, Vector3(1.2, 0.4, 0.06), Vector3(0, 0.23, -0.6), metal)    # front; the back is open


func _build_hopper() -> void:
	var w := HOPPER_SIZE.x * 0.5
	var d := HOPPER_SIZE.z * 0.5
	var h := HOPPER_SIZE.y
	var steel := Color("5b5f6b")
	_block(_set, Vector3(HOPPER_SIZE.x, 0.1, HOPPER_SIZE.z), HOPPER + Vector3(0, 0.03, 0), steel)
	for side: float in [-1.0, 1.0]:  # skids, so it stands on the ground
		_block(_set, Vector3(0.14, 0.12, HOPPER_SIZE.z), HOPPER + Vector3(side * (w - 0.1), GROUND_Y + 0.06, 0),
				Color("2c3346"))
	_contact_shadow(HOPPER + Vector3(0, GROUND_Y + 0.006, 0), Vector2(HOPPER_SIZE.x, HOPPER_SIZE.z) * 1.7, 0.75)
	for side: float in [-1.0, 1.0]:
		_block(_set, Vector3(0.07, h, HOPPER_SIZE.z), HOPPER + Vector3(side * w, h * 0.5, 0), steel)
		_block(_set, Vector3(HOPPER_SIZE.x, h, 0.07), HOPPER + Vector3(0, h * 0.5, side * d), steel)
		_block(_set, Vector3(HOPPER_SIZE.x + 0.1, 0.05, 0.1), HOPPER + Vector3(0, h, side * d), Color("ffc46b"), 0.8)


## A soft dark patch where something meets what it stands on.
func _contact_shadow(at: Vector3, size: Vector2, strength: float) -> void:
	if _contact == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.65), Color(1, 1, 1, 0.0)])
		_contact = GradientTexture2D.new()
		_contact.gradient = g
		_contact.fill = GradientTexture2D.FILL_RADIAL
		_contact.fill_from = Vector2(0.5, 0.5)
		_contact.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true
	mat.albedo_texture = _contact
	mat.albedo_color = Color(0.05, 0.02, 0.02, strength)
	var plane := PlaneMesh.new()
	plane.size = size
	var patch := ArtKit.part(plane, mat, at)
	patch.name = "Contact"
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_set.add_child(patch, true)


## A mesh with hard facets, its corners pushed in and out by `rough`.
static func _faceted(mesh: Mesh, rough := 0.0) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null \
			else PackedInt32Array()
	if indices.is_empty():
		indices = PackedInt32Array(range(points.size()))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in indices:
		var p := points[i]
		# Keyed on the position, so corners shared between faces move together.
		var key := roundi(p.x * 997.0) * 31 + roundi(p.y * 997.0) * 17 + roundi(p.z * 997.0)
		st.add_vertex(p * (1.0 + rough * (_noise(key, 19) - 0.5)))
	st.generate_normals()
	return st.commit()


## A double-pointed crystal: one ring of corners between two tips.
static func _crystal(radius: float, height: float, sides: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return mesh


## One bead shape per resource: lumps, shards, spikes and cut gems.
func _build_beads() -> void:
	var lump := ArtKit.sphere(0.065, 0.11, 7)
	var shard := PrismMesh.new()
	shard.size = Vector3(0.1, 0.13, 0.085)
	var spike := _crystal(0.048, 0.19, 6)
	var gem := _crystal(0.088, 0.15, 5)
	var ingot := BoxMesh.new()
	ingot.size = Vector3(0.11, 0.07, 0.08)
	var nodule := ArtKit.sphere(0.065, 0.13, 10)
	var meshes := {"iron": _faceted(lump, 0.45), "ice": _faceted(shard, 0.2),
			"lumenite": _faceted(spike), "vantrium": _faceted(ingot), "areite": _faceted(nodule, 0.15),
			"solite": _faceted(gem)}
	for r: String in meshes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[r]
		mm.instance_count = Tuning.BANKED_BEADS_MAX
		mm.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		var surface: Dictionary = SURFACES[r]
		var mat := ArtKit.material(ResourceIcon.color(r), surface["rough"], surface["metal"],
				surface["glow"])
		mat.vertex_color_use_as_albedo = true
		if r == "ice":  # pale, with light catching its edges
			mat.albedo_color = mat.albedo_color.lerp(Color.WHITE, 0.15)
			mat.rim_enabled = true
			mat.rim = 1.0
			mat.rim_tint = 0.3
		mat.clearcoat_enabled = float(surface["coat"]) > 0.0
		mat.clearcoat = surface["coat"]
		mat.clearcoat_roughness = 0.05
		node.material_override = mat
		node.custom_aabb = AABB(Vector3(-4, -1, -1), Vector3(8, 5, 6))
		_set.add_child(node)
		_beads[r] = node
