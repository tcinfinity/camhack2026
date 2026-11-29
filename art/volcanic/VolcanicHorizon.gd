class_name VolcanicHorizon
extends Node3D
## The far view on a volcanic site: three rings of black ridges beyond the depth
## fog round the camera, each further one lost deeper in the ash haze, with big
## volcanoes standing in front of them: real lit cones (volcano_mesh), gullied
## and ridged, thin lava veins down their upper flanks and their craters
## glowing; the nearest erupts (VolcanoPlume). The road's end never shows against the sky.
## VolcanicScenery moves it with the camera (follow()); it never comes closer.

## [radius m, base height m, peak height m, haze share at the top, seed]
const RANGES: Array = [[700.0, 30.0, 135.0, 0.86, 37], [575.0, 18.0, 90.0, 0.72, 11],
	[480.0, 8.0, 52.0, 0.5, 23]]
## Volcanoes in the near ring: [angle (PI: straight ahead, -Z), height m,
## base half-width m, erupting]
const VOLCANOES: Array = [[PI - 0.42, 150.0, 210.0, true], [PI + 0.55, 115.0, 170.0, false],
	[PI * 0.35, 120.0, 180.0, false]]
const SEGMENTS := 200
const ROWS := 6
const BELOW_M := 50.0
## A volcano's mesh: rings from the foot up to the rim, and round it.
const CONE_RINGS := 40
const CONE_SECTORS := 144
const RIM := 0.09               # the crater's radius, as a share of the base half-width
const PEAK := 0.94              # the rim's height, as a share of the volcano's
const SHADER := preload("res://art/volcanic/volcanic_horizon.gdshader")
const CONE_SHADER := preload("res://art/volcanic/volcano_far.gdshader")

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
	var cone_mat := ShaderMaterial.new()
	cone_mat.shader = CONE_SHADER
	cone_mat.set_shader_parameter("rock", Color("1a1110"))
	cone_mat.set_shader_parameter("haze", fog.lerp(horizon, 0.55))
	for key: String in ["hot", "warm"]:
		cone_mat.set_shader_parameter(key, VolcanicLook.colour(p["lava"][key]))
	LavaFX.track(cone_mat)
	var near: float = RANGES[RANGES.size() - 1][0]
	for i in VOLCANOES.size():
		var v: Array = VOLCANOES[i]
		var a: float = v[0]
		var cone := MeshInstance3D.new()
		cone.name = "Volcano%d" % i
		cone.mesh = volcano_mesh(float(v[1]), float(v[2]), 71 + i * 13)
		cone.material_override = cone_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.position = Vector3(sin(a) * near, 0.0, cos(a) * near)
		cone.rotation.y = a
		add_child(cone)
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


## A volcano `height` m tall, `half` m from its middle to its foot: concave
## flanks cut by gullies running down from a ragged rim, a crater bowl on top,
## and a skirt down to BELOW_M under the ground. UV: x round it (0..1), y up it
## (0 foot .. 1 rim, past 1 down into the crater).
static func volcano_mesh(height: float, half: float, seed_value: int) -> ArrayMesh:
	var gully := FastNoiseLite.new()
	gully.seed = seed_value
	gully.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	gully.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	gully.fractal_octaves = 4
	gully.frequency = 1.0
	var lumps := FastNoiseLite.new()
	lumps.seed = seed_value + 5
	lumps.frequency = 0.012
	lumps.fractal_octaves = 4
	var peak := height * PEAK
	# rows: the skirt, the flank from foot to rim, then down into the crater
	var rows: Array[Vector2] = [Vector2(1.18, -BELOW_M / maxf(peak, 1.0))]   # (radius share, up)
	for r in CONE_RINGS + 1:
		var t := float(r) / CONE_RINGS
		var k := lerpf(1.0, RIM, t)
		rows.append(Vector2(k, pow((1.0 - k) / (1.0 - RIM), 1.6)))
	for r in [1, 2, 3]:
		rows.append(Vector2(RIM * (1.0 - r * 0.28), 1.0 + r * 0.03))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rows.size():
		var share: float = rows[row].x
		var up: float = rows[row].y
		for s in CONE_SECTORS + 1:
			var a := TAU * float(s % CONE_SECTORS) / CONE_SECTORS
			var dir := Vector2(cos(a), sin(a))
			var flank := clampf(up, 0.0, 1.0)
			# gullies: ridged noise stretched down the slope, deepest mid-flank
			var g := gully.get_noise_2d(dir.x * 3.2 + share * 0.6, dir.y * 3.2 + share * 0.6)
			var cut := g * sin(PI * minf(flank * 1.1, 1.0)) * 0.07
			var p := Vector2(dir.x, dir.y) * share * half
			var bump := lumps.get_noise_2d(p.x, p.y)
			var rim_jag := 0.035 * gully.get_noise_2d(dir.x * 1.3, dir.y * 1.3) * smoothstep(0.85, 1.0, flank)
			var y: float = up * peak
			if up >= 0.0 and up <= 1.0:
				y = peak * (up + cut + rim_jag) + bump * height * 0.045 * (1.0 - flank * 0.5)
			elif up > 1.0:
				y = peak * (1.0 + rim_jag - (up - 1.0) * 1.4)
			var reach := share * half * (1.0 + cut * 0.6)
			st.set_uv(Vector2(float(s) / CONE_SECTORS, up))
			st.add_vertex(Vector3(dir.x * reach, y, dir.y * reach))
	var w := CONE_SECTORS + 1
	for row in rows.size() - 1:
		for s in CONE_SECTORS:
			var i := row * w + s
			for k: int in [i, i + 1, i + w + 1, i, i + w + 1, i + w]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()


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
		var near := false   # the volcanoes are meshes of their own now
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
