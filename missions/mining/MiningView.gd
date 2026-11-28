extends Node3D
## The 3D picture of a mining level, added under FeedView.world. It only draws: the
## terrain comes from a MiningWorld, the rover pose from a telemetry state dictionary.
## Tile (x, y) sits at world (x - 5.5, 0, y - 5.5); north is -Z. Tiles are 1 m.

const COL_SKY := Color("4E3040")
const COL_FOG := Color("D89A7C")
const COL_GROUND_A := Color("C2643E")
const COL_GROUND_B := Color("A04A2E")
const COL_OUTSIDE := Color("7E3A25")
const COL_ROCK := Color("4E2617")
const COL_PAD := Color("6C7280")
const COL_PAD_MARK := Color("FFB547")
const COL_ORE := Color("5CE1E6")
const COL_ICE := Color("D6F1FF")
const COL_BODY := Color("C9CCD4")
const COL_PANEL := Color("3E64A6")
const COL_WHEEL := Color("1E1A1C")

const ROVER_SCALE := 1.35  # oversized so it reads at 320x180

const ITEM_GROUND_A := 0
const ITEM_GROUND_B := 1
const ITEM_PAD := 2
const ITEM_ROCK := 3
## GridMap orientation indices of the four rotations about Y.
const Y_ROTATIONS: Array[int] = [0, 16, 10, 22]

## The rover as Earth sees it (drawn from Link.displayed_state()).
var rover: Node3D
## The TRUE rover; hidden unless the debug ghost is on.
var ghost: Node3D

var _grid: GridMap
var _deposits := {}  # cell index (x + y * SIZE) -> Node3D
var _level_root: Node3D


func _ready() -> void:
	_add_environment()
	_add_camera()
	rover = _make_rover(false)
	add_child(rover)
	ghost = _make_rover(true)
	ghost.visible = false
	add_child(ghost)


static func cell_to_world(p: Vector2i) -> Vector3:
	var half := (MiningWorld.SIZE - 1) * 0.5
	return Vector3(p.x - half, 0.0, p.y - half)


## Heading (MiningWorld.NORTH..WEST) to yaw in radians. The rover model faces -Z.
static func dir_to_yaw(dir: int) -> float:
	return -dir * PI * 0.5


## Rebuilds the terrain for a level.
func build(world: MiningWorld) -> void:
	if _level_root != null:
		_level_root.queue_free()
	_level_root = Node3D.new()
	add_child(_level_root)
	_deposits.clear()
	_grid = GridMap.new()
	_grid.mesh_library = _make_library()
	_grid.cell_size = Vector3.ONE
	_grid.position = Vector3(-MiningWorld.SIZE * 0.5, 0.0, -MiningWorld.SIZE * 0.5)
	_level_root.add_child(_grid)
	for y in MiningWorld.SIZE:
		for x in MiningWorld.SIZE:
			var p := Vector2i(x, y)
			var ch := world.tile(p)
			var floor_item := ITEM_GROUND_A if (x + y) % 2 == 0 else ITEM_GROUND_B
			_grid.set_cell_item(Vector3i(x, -1, y), ITEM_PAD if ch == MiningWorld.BASE else floor_item)
			match ch:
				MiningWorld.ROCK:
					set_rock(p)
				MiningWorld.ORE, MiningWorld.ICE:
					var d := _make_deposit(ch == MiningWorld.ICE, x * 7 + y * 13)
					d.position = cell_to_world(p)
					_level_root.add_child(d)
					_deposits[x + y * MiningWorld.SIZE] = d
				MiningWorld.BASE:
					var mark := _box(Vector3(0.7, 0.04, 0.7), _mat(COL_PAD_MARK, true))
					mark.position = cell_to_world(p) + Vector3(0.0, 0.02, 0.0)
					_level_root.add_child(mark)


## Puts a rock on a tile (level build, and the rockfall).
func set_rock(p: Vector2i) -> void:
	_grid.set_cell_item(Vector3i(p.x, 0, p.y), ITEM_ROCK, Y_ROTATIONS[(p.x * 3 + p.y * 5) % 4])
	var deposit: Node3D = _deposits.get(p.x + p.y * MiningWorld.SIZE)
	if deposit != null:
		deposit.visible = false


## Draws the rover and the drilled deposits from a telemetry state
## (keys: position, rotation, drilled).
func show_state(state: Dictionary) -> void:
	_pose(rover, state)
	var drilled: Array = state.get("drilled", [])
	for cell: int in _deposits:
		var node: Node3D = _deposits[cell]
		if node.visible and cell in drilled:
			node.visible = false


func show_ghost(state: Dictionary, on: bool) -> void:
	ghost.visible = on
	if on:
		_pose(ghost, state)


func _pose(node: Node3D, state: Dictionary) -> void:
	node.position = state.get("position", Vector3.ZERO)
	node.rotation.y = state.get("rotation", 0.0)


# --- Construction ------------------------------------------------------------

func _add_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = COL_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("E2A684")
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = COL_FOG
	env.fog_depth_begin = Tuning.MINING_CAM_DISTANCE + 4.0
	env.fog_depth_end = Tuning.MINING_CAM_DISTANCE + 40.0
	env.fog_density = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_color = Color("FFE2C4")
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	var outside := _box(Vector3(120.0, 0.2, 120.0), _mat(COL_OUTSIDE))
	outside.position.y = -0.14
	add_child(outside)


## A high 45 degree camera. h_offset slides the grid left, clear of the block editor
## that covers the right third of the screen.
func _add_camera() -> void:
	var cam := Camera3D.new()
	var pitch := deg_to_rad(Tuning.MINING_CAM_PITCH_DEG)
	var target := Vector3(0.0, 0.0, Tuning.MINING_CAM_TARGET_Z)
	cam.position = target + Vector3(0.0, sin(pitch), cos(pitch)) * Tuning.MINING_CAM_DISTANCE
	cam.rotation.x = -pitch
	cam.fov = Tuning.MINING_CAM_FOV
	cam.h_offset = Tuning.MINING_CAM_H_OFFSET
	cam.current = true
	add_child(cam)


func _make_library() -> MeshLibrary:
	var lib := MeshLibrary.new()
	var floors := [COL_GROUND_A, COL_GROUND_B, COL_PAD]
	for i in floors.size():
		var tile := BoxMesh.new()
		tile.size = Vector3(1.0, 1.0, 1.0)
		tile.material = _mat(floors[i])
		lib.create_item(i)
		lib.set_item_mesh(i, tile)
	lib.create_item(ITEM_ROCK)
	lib.set_item_mesh(ITEM_ROCK, _rock_mesh())
	lib.set_item_mesh_transform(ITEM_ROCK, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.5, 0.0)))
	return lib


## A lopsided flat-shaded boulder: a square base tapering to a smaller, shifted top.
func _rock_mesh() -> ArrayMesh:
	var b: Array[Vector3] = [
		Vector3(-0.46, 0.0, -0.44), Vector3(0.45, 0.0, -0.46),
		Vector3(0.47, 0.0, 0.44), Vector3(-0.44, 0.0, 0.47),
	]
	var m: Array[Vector3] = [
		Vector3(-0.4, 0.5, -0.3), Vector3(0.36, 0.62, -0.38),
		Vector3(0.42, 0.45, 0.33), Vector3(-0.3, 0.55, 0.4),
	]
	var top := Vector3(0.06, 0.92, -0.04)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var j := (i + 1) % 4
		for v: Vector3 in [b[i], m[i], m[j], b[i], m[j], b[j], m[i], top, m[j]]:
			st.add_vertex(v)
	st.generate_normals()
	var mat := _mat(COL_ROCK)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()


## A cluster of three crystals. Ore is cyan and glows; ice is pale and squat.
func _make_deposit(ice: bool, variant: int) -> Node3D:
	var root := Node3D.new()
	var mat := _mat(COL_ICE if ice else COL_ORE, true)
	if ice:
		mat.emission_energy_multiplier = 0.6
	var spots: Array[Vector3] = [Vector3(-0.18, 0.0, 0.1), Vector3(0.16, 0.0, -0.12), Vector3(0.05, 0.0, 0.22)]
	var heights: Array[float] = [0.55, 0.4, 0.28]
	for i in 3:
		var mesh := PrismMesh.new()
		var h := heights[i] * (0.7 if ice else 1.0)
		mesh.size = Vector3(0.26, h, 0.26)
		mesh.material = mat
		var crystal := MeshInstance3D.new()
		crystal.mesh = mesh
		crystal.position = spots[i] + Vector3(0.0, h * 0.5, 0.0)
		crystal.rotation.y = (variant + i * 2) * 0.7
		root.add_child(crystal)
	return root


## Placeholder rover, facing -Z. Swap for res://art/rover.tscn when Worker B has one.
func _make_rover(as_ghost: bool) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * ROVER_SCALE
	var body := _mat(COL_BODY)
	var panel := _mat(COL_PANEL)
	var wheel := _mat(COL_WHEEL)
	if as_ghost:
		body = _mat(Color(1.0, 0.71, 0.28, 0.45))
		body.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		body.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		panel = body
		wheel = body
	var parts := [
		[Vector3(0.5, 0.2, 0.7), Vector3(0.0, 0.26, 0.0), body],
		[Vector3(0.56, 0.04, 0.5), Vector3(0.0, 0.39, 0.06), panel],
		[Vector3(0.06, 0.3, 0.06), Vector3(0.0, 0.52, -0.26), body],
		[Vector3(0.2, 0.1, 0.12), Vector3(0.0, 0.68, -0.28), body],
	]
	for x: float in [-0.31, 0.31]:
		for z: float in [-0.24, 0.24]:
			parts.append([Vector3(0.12, 0.22, 0.24), Vector3(x, 0.11, z), wheel])
	for part: Array in parts:
		var node := _box(part[0], part[2])
		node.position = part[1]
		node.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if as_ghost
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		root.add_child(node)
	return root


func _box(size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


func _mat(color: Color, emissive := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.4
	return mat
