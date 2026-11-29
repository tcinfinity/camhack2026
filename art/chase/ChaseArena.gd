class_name ChaseArena
extends Node3D
## The chase track (CB-004): one flat chunk (levels/chase/chase_loop.json) whose
## ground and dressing repeat without a seam, so the runner can drive it for as
## long as the chase lasts. Built from the Run's own road, terrain and dressing.
##
## Runner use: drive level(n) and call follow() with the drawn distance. Stand
## things on height(x, d), not RunTerrain.height (they differ near the seam).

const PATH := "res://levels/chase/chase_loop.json"
const COPIES := 5          # two behind, the one being driven, two ahead: a long view
const BLEND_M := 30.0      # the start of the chunk fades in from the terrain past its end

static var _mesh: ArrayMesh
static var _arrays := []             # made ahead by prepare(), until committed
static var _flat := RunLevel.new()   # no segments: road height 0 everywhere


static func chunk() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(PATH))["chunks"]["arena"]


static func loop_length() -> float:
	return float(chunk()["length"])


## A flat road of `loops` chunks, the chunk's hazards repeated in each.
static func level(loops: int, with_hazards := true) -> RunLevel:
	var data := chunk()
	var length := float(data["length"])
	var out := RunLevel.new()
	out.name = "Chase ridge"
	for i in loops:
		var hazards: Array = []
		if with_hazards:
			for h: Dictionary in data["hazards"]:
				hazards.append(h.merged({"at": float(h["at"]) + i * length}, true))
		out.append_chunk({"length": length, "slope": 0.0, "hazards": hazards})
	return out


## Ground height at (x, distance): RunTerrain's, made to repeat every chunk.
static func height(x: float, d: float) -> float:
	var length := loop_length()
	var local := fposmod(d, length)
	var here := RunTerrain.height(_flat, x, local)
	if local >= BLEND_M:
		return here
	return lerpf(RunTerrain.height(_flat, x, local + length), here,
		smoothstep(0.0, BLEND_M, local))


## RunRoad's mesh arrays for one chunk, its first BLEND_M cross-faded from the
## stretch that follows the chunk, so the last row equals the first.
static func loop_arrays() -> Array:
	RunTerrain.warm_up()
	var length := loop_length()
	var arrays := RunRoad.arrays(0.0, length, _flat)
	var after := RunRoad.arrays(length, length + BLEND_M, _flat)
	var cols := RunRoad.columns().size()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for r in int(BLEND_M / RunRoad.SLICE_M):
		var k := smoothstep(0.0, BLEND_M, r * RunRoad.SLICE_M)
		for c in cols:
			var i := r * cols + c
			verts[i].y = lerpf(after[Mesh.ARRAY_VERTEX][i].y, verts[i].y, k)
			normals[i] = (after[Mesh.ARRAY_NORMAL][i] as Vector3).lerp(normals[i], k).normalized()
			colours[i] = (after[Mesh.ARRAY_COLOR][i] as Color).lerp(colours[i], k)
			uvs[i] = (after[Mesh.ARRAY_TEX_UV][i] as Vector2).lerp(uvs[i], k)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	return arrays


## The slow part of the road, ahead of time. Safe on a worker thread once
## RunTerrain.warm_up() has run.
static func prepare() -> void:
	if _mesh == null and _arrays.is_empty():
		_arrays = loop_arrays()


func _init() -> void:
	name = "Arena"
	if _mesh == null:
		prepare()
		_mesh = RunRoad.commit("", _arrays)
		_arrays = []
	var one := level(1, false)
	for i in COPIES:
		var copy := Node3D.new()
		var road := RunRoad.instance(_mesh)
		# With a dusk sun the canyon walls would shade the whole floor; rocks still cast.
		road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copy.add_child(road)
		var dressing := RunDressing.new()
		dressing.build(one, 0.0, one.length)   # same seed: every copy is the same
		for piece: Node3D in dressing.get_children():
			piece.position.y = height(piece.position.x, -piece.position.z)
		copy.add_child(dressing)
		add_child(copy)
	follow(0.0)


## Moves the copies so ground lies behind and well ahead of `distance`.
func follow(distance: float) -> void:
	var length := loop_length()
	var first := floori(distance / length) - (COPIES - 1) / 2
	for i in get_child_count():
		(get_child(i) as Node3D).position.z = -(first + i) * length
