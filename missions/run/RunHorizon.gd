class_name RunHorizon
extends MeshInstance3D
## Distant mountain ranges on the horizon: two rings of jagged ridges far
## beyond the depth fog, around the camera, so the view down the canyon ends in
## layered silhouettes instead of a blank haze. Like the volcano, they are an
## unshaded silhouette tinted towards the haze the feed shows at the current
## camera tier (the nearer range darker, the far one fainter), and fog-free.
## Run moves this node with the camera (follow()); it never comes closer.

## Rendered haze near the horizon, as art/volcano.gd: Mk I and Mk II-IV.
const HAZE_BY_TIER: Array[Color] = [Color("d89a7c"), Color("e3b898"), Color("e8c2a4"),
	Color("e8c2a4")]
const ROCK := Color("6b3324")
## [radius m, base height m, peak height m, haze share at the top, seed]
const RANGES: Array = [[520.0, 14.0, 95.0, 0.8, 5], [440.0, 6.0, 60.0, 0.62, 9]]
const SEGMENTS := 180
const BELOW_M := 40.0       # ridges reach this far below the road so no gap shows

var _mat: StandardMaterial3D
var _shares := PackedFloat32Array()   # per vertex: how far into the haze


func _init() -> void:
	name = "Horizon"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.disable_fog = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _mat
	mesh = _build()
	GameState.camera_tier_changed.connect(_tint)
	_tint(GameState.camera_tier)


func _exit_tree() -> void:
	if GameState.camera_tier_changed.is_connected(_tint):
		GameState.camera_tier_changed.disconnect(_tint)


## Centres the ranges on the camera's x/z at road height `ground_y`.
func follow(camera_pos: Vector3, ground_y: float) -> void:
	position = Vector3(camera_pos.x, ground_y, camera_pos.z)


## Recolours the ridges for a tier: each vertex is pulled into that tier's haze
## by its share.
func _tint(tier: int) -> void:
	var haze: Color = HAZE_BY_TIER[clampi(GraphicsSettings.look_tier(tier), 1, HAZE_BY_TIER.size()) - 1]
	var arrays := (mesh as ArrayMesh).surface_get_arrays(0)
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in colours.size():
		colours[i] = ROCK.lerp(haze, _shares[i])
	arrays[Mesh.ARRAY_COLOR] = colours
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = m



## Heights from layered noise: broad massifs with sharper peaks on top.
func _build() -> ArrayMesh:
	var verts := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for r: Array in RANGES:
		var radius: float = r[0]
		var base_h: float = r[1]
		var peak_h: float = r[2]
		var top_share: float = r[3]
		var noise := FastNoiseLite.new()
		noise.seed = r[4]
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 1.3
		noise.fractal_octaves = 4
		noise.fractal_gain = 0.55
		var ridged := FastNoiseLite.new()
		ridged.seed = r[4] + 100
		ridged.frequency = 3.5
		ridged.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		ridged.fractal_octaves = 3
		var first := verts.size()
		for i in SEGMENTS + 1:
			var a := TAU * i / SEGMENTS
			var dir := Vector2(sin(a), cos(a))
			var n := 0.5 + 0.5 * noise.get_noise_2d(dir.x, dir.y)
			var peaks := 0.5 + 0.5 * ridged.get_noise_2d(dir.x, dir.y)
			var h := base_h + (peak_h - base_h) * clampf(n * n * 0.8 + pow(peaks, 3.0) * 0.6, 0.0, 1.0)
			verts.append(Vector3(dir.x * radius, -BELOW_M, dir.y * radius))
			verts.append(Vector3(dir.x * radius, h, dir.y * radius))
			_shares.append(0.97)        # the foot dissolves into the haze
			_shares.append(top_share)   # the crest reads against the sky
			colours.append(Color.WHITE)
			colours.append(Color.WHITE)
			if i < SEGMENTS:
				var k := first + i * 2
				indices.append_array([k, k + 1, k + 3, k, k + 3, k + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
