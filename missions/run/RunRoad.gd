class_name RunRoad
extends RefCounted
## Builds the road and the ground beside it as one flat-shaded, vertex-coloured
## mesh. The road runs along -Z, cut into slices that follow the level's height
## profile.

const ROAD := Color("73361f")
const EDGE := Color("d9a07a")
const DASH := Color("ebc09a")
const GROUND := Color("c2643e")
const SLICE_M := 3.0          # also the dash length
const DASH_EVERY := 3         # one slice in this many carries a dash
const EDGE_WIDTH := 0.4
const DASH_WIDTH := 0.25
const GROUND_WIDTH := 400.0


## Road from distance `from` to distance `to` (metres along the road).
static func build(from: float, to: float, level: RunLevel) -> MeshInstance3D:
	var half := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5
	# Strips across the road, left to right: xs[i]..xs[i + 1] has colours[i].
	var xs: Array[float] = [-half - EDGE_WIDTH - GROUND_WIDTH, -half - EDGE_WIDTH, -half]
	var colours: Array[Color] = [GROUND, EDGE]
	for i in range(1, Tuning.RUN_LANES):
		var line_x := -half + i * Tuning.RUN_LANE_WIDTH
		xs.append_array([line_x - DASH_WIDTH * 0.5, line_x + DASH_WIDTH * 0.5])
		colours.append_array([ROAD, DASH])
	xs.append_array([half, half + EDGE_WIDTH, half + EDGE_WIDTH + GROUND_WIDTH])
	colours.append_array([ROAD, EDGE, GROUND])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slice := floori(from / SLICE_M)
	while slice * SLICE_M < to:
		var d0 := slice * SLICE_M
		var h0 := level.height_at(d0)
		var h1 := level.height_at(d0 + SLICE_M)
		st.set_normal(Vector3(0.0, SLICE_M, h1 - h0).normalized())
		for i in colours.size():
			var colour := colours[i]
			if colour == DASH and posmod(slice, DASH_EVERY) != 0:
				colour = ROAD
			st.set_color(colour)
			var a := Vector3(xs[i], h0, -d0)
			var b := Vector3(xs[i + 1], h0, -d0)
			var c := Vector3(xs[i + 1], h1, -d0 - SLICE_M)
			var d := Vector3(xs[i], h1, -d0 - SLICE_M)
			for v: Vector3 in [a, d, c, a, c, b]:
				st.add_vertex(v)
		slice += 1

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	var road := MeshInstance3D.new()
	road.name = "Road"
	road.mesh = st.commit()
	road.material_override = material
	return road
