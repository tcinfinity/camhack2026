extends Node3D
## The 3D picture of a mining level, added under FeedView.world. It only draws: the
## terrain comes from a MiningWorld, the rover pose from a telemetry state dictionary.
## Tile (x, y) sits at world (x - 5.5, 0, y - 5.5); north is -Z. Tiles are 1 m.

const COL_GROUND_A := Color("C2643E")
const COL_GROUND_B := Color("A04A2E")
const COL_OUTSIDE := Color("7E3A25")
const COL_ROCK := Color("4E2617")
const COL_PAD := Color("6C7280")
const COL_PAD_MARK := Color("FFB547")
const COL_ORE := Color("27C9D6")
const COL_ICE_FROST := Color("5E9FD8")  # frosted slab: pale blue, clearly not Lumenite cyan
const COL_ICE_BLOCK := Color("3F7FC8")  # ice blocks: a deeper blue so the shapes read
const COL_LAVA := Color("E2401C")
const COL_DANGER := Color("FF5B5B")  # warned area: quake and debris
const COL_DANGER_LAVA := Color("FF8A3D")  # warned area: eruption

const ROVER_SCENE := preload("res://art/rover.tscn")
const ROVER_SCALE := 0.48  # art/rover.tscn is about 2.4 x 2.6 m; a tile is 1 m
const ROVER_OUTLINE := 0.025  # m, the outline around the rover's silhouette
const COL_ROVER_OUTLINE := Color("1c0d09")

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
var _fallen := {}  # cell index -> Node3D: rocks from the rockfall, as Earth has seen them
var _level_root: Node3D
var _lava := {}  # cell index -> Node3D: lava tiles Earth has seen
var _areas := {}  # hazard id -> {"root": Node3D, "marker": Node3D, "cells": Array}
var _cam: Camera3D
var _cam_home := Vector3.ZERO
var _shake := 0.0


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
	_fallen.clear()
	_lava.clear()
	_areas.clear()  # their nodes lived under the old level root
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
					var mark := _box(Vector3(0.7, 0.04, 0.7), LowPoly.material(COL_PAD_MARK, 1.4))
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
## A rockfall rock Earth has just seen: it drops in from above. Returns the rock node
## (for HUD tracking), or null if a rock is already shown there.
func drop_rock(p: Vector2i) -> Node3D:
	if is_rock_shown(p):
		return null
	var rock := MeshInstance3D.new()
	rock.mesh = _grid.mesh_library.get_item_mesh(ITEM_ROCK)
	rock.rotation.y = (p.x * 3 + p.y * 5) * 0.9
	var rest := cell_to_world(p)  # rock meshes sit with their base at y = 0
	rock.position = rest + Vector3(0.0, Tuning.MINING_ROCKFALL_DROP_HEIGHT, 0.0)
	_level_root.add_child(rock)
	_fallen[p.x + p.y * MiningWorld.SIZE] = rock
	var deposit: Node3D = _deposits.get(p.x + p.y * MiningWorld.SIZE)
	if deposit != null:
		deposit.visible = false
	var tween := rock.create_tween()
	tween.tween_property(rock, "position", rest, Tuning.MINING_ROCKFALL_DROP_S) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return rock


func is_rock_shown(p: Vector2i) -> bool:
	return _fallen.has(p.x + p.y * MiningWorld.SIZE) \
		or _grid.get_cell_item(Vector3i(p.x, 0, p.y)) == ITEM_ROCK


## A change Earth has just seen in telemetry: a rock ("#") or lava ("L") on a tile.
## Returns the node drawn (for HUD tracking), or null if nothing new is drawn.
func apply_change(p: Vector2i, tile: String) -> Node3D:
	match tile:
		MiningWorld.ROCK:
			return drop_rock(p)
		MiningWorld.LAVA:
			return set_lava(p)
	return null


func set_lava(p: Vector2i) -> Node3D:
	var cell := p.x + p.y * MiningWorld.SIZE
	if _lava.has(cell):
		return null
	var pool := _box(Vector3(0.96, 0.06, 0.96), LowPoly.material(COL_LAVA, 1.1))
	pool.position = cell_to_world(p) + Vector3(0.0, 0.03, 0.0)
	_level_root.add_child(pool)
	_lava[cell] = pool
	var deposit: Node3D = _deposits.get(cell)
	if deposit != null:
		deposit.visible = false
	return pool


func is_lava_shown(p: Vector2i) -> bool:
	return _lava.has(p.x + p.y * MiningWorld.SIZE)


## Marks a warned hazard area on the grid. Returns a node at its centre, sized by
## area_size(), for HUD tracking.
func mark_area(id: int, tiles: Array, type: String) -> Node3D:
	clear_area(id)
	var root := Node3D.new()
	_level_root.add_child(root)
	var color := COL_DANGER_LAVA if type == "eruption" else COL_DANGER
	var mat := LowPoly.material(color, 1.2)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color, 0.42)
	var cells: Array = []
	var centre := Vector3.ZERO
	for p: Vector2i in tiles:
		if p.x < 0 or p.y < 0 or p.x >= MiningWorld.SIZE or p.y >= MiningWorld.SIZE:
			continue
		var tile := _box(Vector3(0.9, 0.02, 0.9), mat)
		tile.position = cell_to_world(p) + Vector3(0.0, 0.07, 0.0)
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(tile)
		cells.append(p.x + p.y * MiningWorld.SIZE)
		centre += cell_to_world(p)
	var marker := Node3D.new()
	marker.position = centre / maxf(cells.size(), 1.0) + Vector3(0.0, 0.3, 0.0)
	root.add_child(marker)
	_areas[id] = {"root": root, "marker": marker, "cells": cells}
	return marker


func clear_area(id: int) -> void:
	var a: Dictionary = _areas.get(id, {})
	if not a.is_empty():
		a["root"].queue_free()
		_areas.erase(id)


func is_area_marked(p: Vector2i) -> bool:
	var cell := p.x + p.y * MiningWorld.SIZE
	for a: Dictionary in _areas.values():
		if cell in a["cells"]:
			return true
	return false


## A bare node at the centre of `tiles`, freed with the level (HUD tracking).
func area_marker(tiles: Array) -> Node3D:
	var centre := Vector3.ZERO
	for p: Vector2i in tiles:
		centre += cell_to_world(p)
	var marker := Node3D.new()
	marker.position = centre / maxf(tiles.size(), 1.0) + Vector3(0.0, 0.3, 0.0)
	_level_root.add_child(marker)
	return marker


## World-space box covering `tiles`, for HUD.track's size option.
static func area_size(tiles: Array) -> Vector3:
	if tiles.is_empty():
		return Vector3.ONE
	var lo: Vector2i = tiles[0]
	var hi: Vector2i = tiles[0]
	for p: Vector2i in tiles:
		lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
		hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
	return Vector3(hi.x - lo.x + 1, 0.6, hi.y - lo.y + 1)


## Camera shake amplitude in metres (the quake warning); 0 stops it.
func shake(amount: float) -> void:
	_shake = amount


func _process(_delta: float) -> void:
	if _cam == null:
		return
	if _shake > 0.0:
		_cam.position = _cam_home + Vector3(randf_range(-_shake, _shake), randf_range(-_shake, _shake) * 0.5, 0.0)
	else:
		_cam.position = _cam_home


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
	var mars := MarsEnvironment.new()
	mars.preset = "top_down"  # higher, softer sun for a map camera (Mk II and up)
	mars.set_visibility(Tuning.MINING_CAM_DISTANCE + 4.0, Tuning.MINING_CAM_DISTANCE + 40.0)
	add_child(mars)
	var outside := _box(Vector3(120.0, 0.2, 120.0), LowPoly.material(COL_OUTSIDE))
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
	_cam = cam
	_cam_home = cam.position


func _make_library() -> MeshLibrary:
	var lib := MeshLibrary.new()
	var floors := [COL_GROUND_A, COL_GROUND_B, COL_PAD]
	for i in floors.size():
		var tile := BoxMesh.new()
		tile.size = Vector3(1.0, 1.0, 1.0)
		tile.material = LowPoly.material(floors[i])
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
	var mat := LowPoly.material(COL_ROCK)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()


## Ore (Lumenite) is a cluster of three cyan crystals with a soft glow. Ice is a
## frosted pale-blue slab over the tile with a few translucent blocks on it: a
## different shape and colour, and only a faint glow, so the tonemap at Mk II-IV
## cannot wash either of them out to white (PR #74 finding 11).
func _make_deposit(ice: bool, variant: int) -> Node3D:
	return _make_ice(variant) if ice else _make_ore(variant)


func _make_ore(variant: int) -> Node3D:
	var root := Node3D.new()
	var mat := LowPoly.material(COL_ORE, 0.7)
	var spots: Array[Vector3] = [Vector3(-0.18, 0.0, 0.1), Vector3(0.16, 0.0, -0.12), Vector3(0.05, 0.0, 0.22)]
	var heights: Array[float] = [0.55, 0.4, 0.28]
	for i in 3:
		var mesh := PrismMesh.new()
		mesh.size = Vector3(0.26, heights[i], 0.26)
		mesh.material = mat
		var crystal := MeshInstance3D.new()
		crystal.mesh = mesh
		crystal.position = spots[i] + Vector3(0.0, heights[i] * 0.5, 0.0)
		crystal.rotation.y = (variant + i * 2) * 0.7
		root.add_child(crystal)
	return root


func _make_ice(variant: int) -> Node3D:
	var root := Node3D.new()
	var frost := LowPoly.material(COL_ICE_FROST, 0.15)
	frost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	frost.albedo_color = Color(COL_ICE_FROST, 0.85)
	frost.roughness = 0.35
	var slab := _box(Vector3(0.88, 0.05, 0.88), frost)
	slab.position = Vector3(0.0, 0.025, 0.0)
	root.add_child(slab)
	var block_mat := LowPoly.material(COL_ICE_BLOCK, 0.25)
	block_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	block_mat.albedo_color = Color(COL_ICE_BLOCK, 0.8)
	block_mat.roughness = 0.2
	var blocks: Array[Vector4] = [  # x, z, edge, height
		Vector4(-0.16, 0.08, 0.3, 0.26), Vector4(0.17, -0.1, 0.24, 0.18), Vector4(0.06, 0.24, 0.16, 0.12)]
	for i in blocks.size():
		var b := blocks[i]
		var block := _box(Vector3(b.z, b.w, b.z), block_mat)
		block.position = Vector3(b.x, 0.05 + b.w * 0.5, b.y)
		block.rotation.y = (variant + i * 3) * 0.5
		root.add_child(block)
	return root


## The shared rover model (faces -Z), scaled to fit a tile. The ghost is the same
## model in flat translucent amber.
func _make_rover(as_ghost: bool) -> Node3D:
	var model: Node3D = ROVER_SCENE.instantiate()
	model.scale = Vector3.ONE * ROVER_SCALE
	if as_ghost:
		var mat := LowPoly.material(Color(1.0, 0.71, 0.28, 0.45))
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var part: MeshInstance3D = node
			part.material_override = mat
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		_outline(model)
	var root := Node3D.new()
	root.add_child(model)
	return root


## A thin dark outline around the rover's big parts (body, deck, head, wheels) so its
## silhouette stays readable from the map camera, even next to dark rock.
func _outline(model: Node3D) -> void:
	var rim := StandardMaterial3D.new()
	rim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim.cull_mode = BaseMaterial3D.CULL_FRONT
	rim.grow = true
	rim.grow_amount = ROVER_OUTLINE / ROVER_SCALE
	rim.albedo_color = COL_ROVER_OUTLINE
	for node in model.get_children():
		var part := node as MeshInstance3D
		if part == null or not (part.name.begins_with("Wheel") or part.name in ["Chassis", "Deck", "Head"]):
			continue
		var mat := part.material_override as BaseMaterial3D
		if mat != null:
			mat = mat.duplicate()  # the model shares materials between parts
			mat.next_pass = rim
			part.material_override = mat


func _box(size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node
