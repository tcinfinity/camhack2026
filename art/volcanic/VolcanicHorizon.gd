class_name VolcanicHorizon
extends Node3D
## The far view on a volcanic site: two rings of black ridges beyond the depth
## fog round the camera, fading into the ash haze, with big volcanoes standing
## up out of them, lava running down their flanks and their craters glowing;
## the nearest erupts (VolcanoPlume). The road's end never shows against the sky.
## VolcanicScenery moves it with the camera (follow()); it never comes closer.

## [radius m, base height m, peak height m, haze share at the top, seed]
const RANGES: Array = [[575.0, 18.0, 90.0, 0.72, 11], [480.0, 8.0, 52.0, 0.5, 23]]
## Volcanoes in the near ring: [angle (PI: straight ahead, -Z), height m,
## base half-width m, erupting]
const VOLCANOES: Array = [[PI - 0.42, 150.0, 210.0, true], [PI + 0.55, 115.0, 170.0, false],
	[PI * 0.35, 120.0, 180.0, false]]
const SEGMENTS := 200
const ROWS := 6
const BELOW_M := 50.0
const SHADER := preload("res://art/volcanic/volcanic_horizon.gdshader")

var _mat: ShaderMaterial
var _plumes: Array[VolcanoPlume] = []


func _init(preset := "cinder") -> void:
	name = "Horizon"
	var p := VolcanicLook.preset(preset)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var fog := VolcanicLook.colour(p["fog"]["colour"])
	var horizon := VolcanicLook.colour(p["sky"]["horizon"])
	_mat.set_shader_parameter("rock", Color("120a0a"))
	_mat.set_shader_parameter("haze", fog.lerp(horizon, 0.55))
	for key: String in ["hot", "warm"]:
		_mat.set_shader_parameter(key, VolcanicLook.colour(p["lava"][key]))
	var ring := MeshInstance3D.new()
	ring.mesh = _build()
	ring.material_override = LavaFX.track(_mat)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.extra_cull_margin = 200.0
	add_child(ring)
	var near: float = RANGES[1][0]
	for v: Array in VOLCANOES:
		var a: float = v[0]
		var plume := VolcanoPlume.new(1.6 if v[3] else 1.0)
		plume.position = Vector3(sin(a) * near, float(v[1]) * 0.94, cos(a) * near)
		plume.erupting = v[3]
		add_child(plume)
		_plumes.append(plume)


## Centres the ranges on the camera's x/z at road height `ground_y`.
func follow(camera_pos: Vector3, ground_y: float) -> void:
	position = Vector3(camera_pos.x, ground_y, camera_pos.z)


## The volcano's own height at angle `a` on the ring of `radius` (0 off it), and
## how far up its cone that is (0 foot .. 1 crater rim) as y.
static func volcano_at(a: float, radius: float) -> Vector2:
	var best := Vector2.ZERO
	for v: Array in VOLCANOES:
		var off := absf(wrapf(a - float(v[0]), -PI, PI)) * radius
		var k := 1.0 - off / float(v[2])
		if k > 0.0:
			# concave flanks, a flat crater on top
			var h := float(v[1]) * minf(pow(k, 1.6), 0.94)
			if h > best.x:
				best = Vector2(h, minf(pow(k, 1.6) / 0.94, 1.0))
	return best


func _build() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: Array in RANGES:
		var radius: float = r[0]
		var base_h: float = r[1]
		var peak_h: float = r[2]
		var top_share: float = r[3]
		var noise := FastNoiseLite.new()
		noise.seed = r[4]
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 1.4
		noise.fractal_octaves = 4
		var ridged := FastNoiseLite.new()
		ridged.seed = r[4] + 100
		ridged.frequency = 3.8
		ridged.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		ridged.fractal_octaves = 3
		var near: bool = r == RANGES[1]
		var cols: Array = []
		for i in SEGMENTS + 1:
			var a := TAU * i / SEGMENTS
			var dir := Vector2(sin(a), cos(a))
			var n := 0.5 + 0.5 * noise.get_noise_2d(dir.x, dir.y)
			var peaks := 0.5 + 0.5 * ridged.get_noise_2d(dir.x, dir.y)
			var h := base_h + (peak_h - base_h) * clampf(n * n * 0.8 + pow(peaks, 3.0) * 0.6, 0.0, 1.0)
			var cone := volcano_at(a, radius) if near else Vector2.ZERO
			var share := top_share
			if cone.x > h:
				h = cone.x
				share = lerpf(top_share, 0.32, smoothstep(0.0, 0.4, cone.y))   # it stands out of the haze
			var col: Array = []
			for row in ROWS + 1:
				var t := float(row) / ROWS
				var y := lerpf(-BELOW_M, h, t)
				# UV: x metres along the ring, y the share of haze
				# UV2: x 1 on a volcano, y how far up its cone (0 foot .. 1 rim)
				var up := cone.y * clampf(y / maxf(h, 1.0), 0.0, 1.0) if cone.x >= h else 0.0
				col.append([Vector3(dir.x * radius, y, dir.y * radius),
					Vector2(a * radius, lerpf(0.97, share, t)),
					Vector2(1.0 if cone.x >= h and cone.x > 0.0 else 0.0, up)])
			cols.append(col)
		for i in SEGMENTS:
			for row in ROWS:
				var c00: Array = cols[i][row]
				var c01: Array = cols[i][row + 1]
				var c10: Array = cols[i + 1][row]
				var c11: Array = cols[i + 1][row + 1]
				for c: Array in [c00, c01, c11, c00, c11, c10]:
					st.set_uv(c[1])
					st.set_uv2(c[2])
					st.add_vertex(c[0])
	return st.commit()
