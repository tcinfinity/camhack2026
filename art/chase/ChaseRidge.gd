class_name ChaseRidge
extends MeshInstance3D
## The silhouette ridge line (CB-004 §3) where the cliffhanger crowd stands.
## Its crest runs along local X at z = 0 and faces +Z. Unshaded and fog-free, so
## it stays a dark shape against the dusk sky from far away. Put the crowd at
## stand_points() (local space); the middle STAGE_M is the near-flat stage.

const WIDTH_M := 260.0     # its ends run into the canyon walls
const STAGE_M := 44.0
const HEIGHT_M := 15.0
const STEP_M := 0.5
const FOOT_M := 5.0        # reaches this far below the road
# Shares of the face (see _point): rim, bare rock, haze rising, foot fading out.
const RIM_TO := 0.2
const ROCK_TO := 0.45
const FADE_FROM := 0.82
const GULLY_SHADE := 0.35  # how much darker the gullies are than the spurs
const ROCK := Color("44222a")
const HAZY := Color("75403a")   # low down, the dusk haze washes the rock out
const RIM := Color("c8683c")    # the last sun catching the crest


static func crest_height(x: float) -> float:
	var ax := absf(x)
	var envelope := 1.0 - smoothstep(WIDTH_M * 0.25, WIDTH_M * 0.5, ax)
	# Jagged off the stage, nearly flat on it.
	var off := smoothstep(STAGE_M * 0.5, STAGE_M * 0.75, ax)
	var rough := lerpf(0.35, 3.2, off)
	var jag := sin(x * 0.23) * 0.5 + sin(x * 0.61 + 2.0) * 0.3 + sin(x * 0.097 + 1.0) * 0.6
	# Towers and notches beside the stage break up the skyline.
	var tower := 5.0 * off * pow(maxf(sin(x * 0.081 + 0.6), 0.0), 6.0)
	return maxf((HEIGHT_M + jag * rough + tower) * envelope, 0.0)


## `count` places on the crest, left to right, feet height in y.
static func stand_points(count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var half := STAGE_M * 0.5 - 1.0
	for i in count:
		var x := lerpf(-half, half, i / maxf(count - 1, 1.0))
		out.append(Vector3(x, crest_height(x), 0.0))
	return out


func _init() -> void:
	name = "Ridge"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.disable_fog = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(WIDTH_M / STEP_M)
	for i in n:
		var a := -WIDTH_M * 0.5 + i * STEP_M
		var b := a + STEP_M
		# Spurs and gullies down the face, so it is not one flat shape.
		var gully := GULLY_SHADE * maxf(sin(a * 0.37) * sin(a * 0.13 + 1.0), 0.0)
		var rock := ROCK.darkened(gully)
		var hazy := HAZY.darkened(gully * 0.5)
		_band(st, a, b, 0.0, RIM_TO, RIM, rock)
		_band(st, a, b, RIM_TO, ROCK_TO, rock, rock)
		_band(st, a, b, ROCK_TO, FADE_FROM, rock, hazy)
		_band(st, a, b, FADE_FROM, 1.0, hazy, Color(hazy, 0.0))
	mesh = st.commit()


## One slice of the face between two heights down it (0 = crest, 1 = foot).
static func _band(st: SurfaceTool, a: float, b: float, from: float, to: float, upper: Color,
		lower: Color) -> void:
	var p := [_point(a, from), _point(b, from), _point(b, to), _point(a, to)]
	var colours := [upper, upper, lower, lower]
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(colours[k])
		st.add_vertex(p[k])


## A point on the face: t = 0 the crest, t = 1 the foot, which leans towards +Z.
static func _point(x: float, t: float) -> Vector3:
	var top := crest_height(x)
	var lean := top * 0.5 + 1.0
	# t squared: the first band is a thin rim just under the crest.
	return Vector3(x, lerpf(top, -FOOT_M, t * t), lean * t)
