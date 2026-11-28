class_name RunLaneGuides
extends MeshInstance3D
## The rover's projected lane guides (CB-001 §3): thin dashed cyan lines on the
## lane boundaries, lit only on a stretch of road ahead of the DISPLAYED rover
## and fading with distance. They replace painted lines, so lanes stay readable.
##
## Kept deliberately quieter than the command markers: thin, translucent, flat
## on the road, no beam and no pulse. The dashes are fixed to the road (the
## projection reveals them), so they also carry the sense of speed.

const CYAN := Color("6fe3e8")
const LIFT := 0.04            # metres above the road

var level: RunLevel

var _mesh := ImmediateMesh.new()


func _init() -> void:
	name = "LaneGuides"
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat


## Redraws the guides for the displayed rover at distance `shown`.
func update(shown: float) -> void:
	_mesh.clear_surfaces()
	var from := shown + Tuning.RUN_GUIDE_START_M
	var to := shown + Tuning.RUN_GUIDE_RANGE_M
	var period := Tuning.RUN_GUIDE_DASH_M + Tuning.RUN_GUIDE_GAP_M
	var d := floorf(from / period) * period
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	while d < to:
		var d0 := maxf(d, from)
		var d1 := minf(d + Tuning.RUN_GUIDE_DASH_M, to)
		if d1 > d0:
			for x in line_xs():
				var outer := absf(x) > Tuning.RUN_LANE_WIDTH
				_dash(x, d0, d1, shown, Tuning.RUN_GUIDE_EDGE_ALPHA if outer else 1.0)
				any = true
		d += period
	if any:
		_mesh.surface_end()
	else:
		_mesh.clear_surfaces()


## x of every guide line: the lane boundaries and the two road edges.
static func line_xs() -> Array[float]:
	var half := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5
	var xs: Array[float] = []
	for i in Tuning.RUN_LANES + 1:
		xs.append(-half + i * Tuning.RUN_LANE_WIDTH)
	return xs


## Opacity of a guide at `ahead` metres in front of the displayed rover: fades
## in over the first metres and out towards the end of the range.
static func alpha_at(ahead: float) -> float:
	var start := Tuning.RUN_GUIDE_START_M
	var span := Tuning.RUN_GUIDE_RANGE_M - start
	var k := clampf((ahead - start) / span, 0.0, 1.0)
	var fade_in := clampf((ahead - start) / 3.0, 0.0, 1.0)
	return Tuning.RUN_GUIDE_ALPHA * fade_in * pow(1.0 - k, 1.5)


func _dash(x: float, d0: float, d1: float, shown: float, strength: float) -> void:
	var w := Tuning.RUN_GUIDE_WIDTH_M * 0.5
	var a0 := Color(CYAN, alpha_at(d0 - shown) * strength)
	var a1 := Color(CYAN, alpha_at(d1 - shown) * strength)
	var p0 := Vector3(x, RunTerrain.height(level, x, d0) + LIFT, -d0)
	var p1 := Vector3(x, RunTerrain.height(level, x, d1) + LIFT, -d1)
	var verts := [p0 + Vector3(-w, 0, 0), p0 + Vector3(w, 0, 0), p1 + Vector3(w, 0, 0),
		p1 + Vector3(-w, 0, 0)]
	var cols := [a0, a0, a1, a1]
	for i: int in [0, 1, 2, 0, 2, 3]:
		_mesh.surface_set_color(cols[i])
		_mesh.surface_add_vertex(verts[i])
