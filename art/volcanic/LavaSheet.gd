class_name LavaSheet
extends MeshInstance3D
## The lava a hazard leaves on the road, timed to its rule window: it wells up
## at the source while warned, its front has covered the footprint by strike_at,
## it stays molten until end_at and then cools to black where it lies. A puddle
## (radial) spreads from a bomb's impact. Driven by Link.now, or show_at().
## While molten, embers lift off it, the air shimmers over it (High up) and it
## lights the road and the rover round it (Medium up, LavaFX).

const CELL_M := 0.22
## Ragged margin of mesh beyond the footprint, across the flow.
const MARGIN_M := 0.5
## Welling up at the source before the front sets off, as part of the length.
const WELL := 0.16
## A puddle is already this wide as the bomb lands, and full after SPREAD_S.
const SPLAT := 0.7
const SPREAD_S := 0.2

var warned_at := 0.0
var strike_at := 0.0
var end_at := INF
var radial := false
var length := 1.0                  # flows: source to the far edge of the footprint

var _mat: ShaderMaterial
var _embers: CPUParticles3D
var _shimmer: MeshInstance3D
var _light: LavaLight


## 0..1 of the flow's length reached by `now`: 1 from strike_at on, for good.
static func front_at(now: float, warned: float, strike: float) -> float:
	var advance := minf(Tuning.LAVA_ADVANCE_S, strike - warned)
	var k := clampf((now - (strike - advance)) / maxf(advance, 0.01), 0.0, 1.0)
	var welled := WELL * smoothstep(warned, maxf(strike - advance, warned + 0.01), now)
	# viscous: it surges, then slows as it spreads
	return 1.0 if now >= strike else lerpf(welled, 1.0, 1.0 - pow(1.0 - k, 1.6))


## 1 while the rules can hurt (until `end`), then cooling to 0.
static func heat_at(now: float, end: float) -> float:
	return 1.0 - clampf((now - end) / Tuning.LAVA_COOL_S, 0.0, 1.0)


## A flow from `source_x` across to `far_x`, `half` metres either side of `at`.
static func flow(level: RunLevel, source_x: float, far_x: float, at: float, half: float,
		preset := "cinder") -> LavaSheet:
	var sheet := LavaSheet.new()
	sheet.length = absf(far_x - source_x)
	var dir := signf(far_x - source_x)
	sheet._build(level, preset, Vector2(-0.3, sheet.length + 0.25), half + MARGIN_M,
		func(uv: Vector2) -> Vector2: return Vector2(source_x + dir * uv.x, at + uv.y))
	sheet._mat.set_shader_parameter("half_size", Vector2(sheet.length, half))
	sheet._dress(Vector2((source_x + far_x) * 0.5, at), Vector2(sheet.length * 0.5, half), level)
	sheet.show_at(0.0)
	return sheet


## A puddle filling half_x by half_z around (x, at).
static func puddle(level: RunLevel, x: float, at: float, half_x: float, half_z: float,
		preset := "cinder") -> LavaSheet:
	var sheet := LavaSheet.new()
	sheet.radial = true
	sheet._build(level, preset, Vector2(-half_x - 0.3, half_x + 0.3), half_z + MARGIN_M,
		func(uv: Vector2) -> Vector2: return Vector2(x + uv.x, at + uv.y))
	sheet._mat.set_shader_parameter("radial", true)
	sheet._mat.set_shader_parameter("half_size", Vector2(half_x, half_z))
	sheet._dress(Vector2(x, at), Vector2(half_x, half_z), level)
	sheet.show_at(0.0)
	return sheet


## A level channel in its own space, for a flood that is not tied to the road's
## ground: `half` metres either side, from its source `far` metres ahead (-Z)
## back `length` metres. Pose it yourself.
static func channel(half: float, far: float, length_m: float, preset := "cinder") -> LavaSheet:
	var sheet := LavaSheet.new()
	sheet.length = length_m
	sheet._build(null, preset, Vector2(-0.3, length_m + 0.25), half + MARGIN_M,
		func(uv: Vector2) -> Vector2: return Vector2(uv.y, far - uv.x))
	sheet._mat.set_shader_parameter("half_size", Vector2(length_m, half))
	sheet._dress(Vector2(0.0, far - length_m * 0.5), Vector2(half, length_m * 0.5), null)
	sheet.set_process(false)
	sheet.pose(0.0, 1.0)
	return sheet


## Sets the front (metres from the source) and heat by hand.
func pose(front_m: float, heat_now: float) -> void:
	_mat.set_shader_parameter("front_m", front_m)
	_mat.set_shader_parameter("heat", heat_now)
	_embers.emitting = heat_now > 0.6 and front_m > 1.0
	_shimmer.visible = false
	_light.heat = heat_now * clampf(front_m / maxf(length, 0.01), 0.0, 1.0)


## Sets the times; until then the sheet sits fully spread and molten.
func run(warned: float, strike: float, end: float) -> void:
	warned_at = warned
	strike_at = strike
	end_at = end
	show_at(Link.now)


func show_at(now: float) -> void:
	var heat := heat_at(now, end_at)
	var front := front_at(now, warned_at, strike_at)
	if radial:
		front = lerpf(SPLAT, 1.0, clampf((now - strike_at) / SPREAD_S, 0.0, 1.0))
	_mat.set_shader_parameter("front_m", front if radial else front * length)
	_mat.set_shader_parameter("heat", heat)
	var molten := heat > 0.6 and now >= strike_at
	_embers.emitting = molten
	_shimmer.visible = molten and LavaFX.at_least(GraphicsSettings.HIGH)
	_light.heat = heat * (front if radial else clampf(front, 0.0, 1.0))


func heat() -> float:
	return _mat.get_shader_parameter("heat")


func _process(_delta: float) -> void:
	show_at(Link.now)


func _build(level: RunLevel, preset: String, along: Vector2, half: float,
		place: Callable) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := maxi(ceili((along.y - along.x) / CELL_M), 1)
	var rows := maxi(ceili(2.0 * half / CELL_M), 1)
	for r in rows + 1:
		for c in columns + 1:
			var uv := Vector2(lerpf(along.x, along.y, float(c) / columns),
				lerpf(-half, half, float(r) / rows))
			var p: Vector2 = place.call(uv)
			st.set_uv(uv)
			st.add_vertex(Vector3(p.x, _ground(level, p) + LavaViews.LIFT + 0.02, -p.y))
	for r in rows:
		for c in columns:
			var i := r * (columns + 1) + c
			for k: int in [i, i + columns + 1, i + columns + 2, i, i + columns + 2, i + 1]:
				st.add_index(k)
	mesh = st.commit()
	var p := VolcanicLook.preset(preset)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://art/volcanic/lava_sheet.gdshader")
	for key: String in ["hot", "warm", "crust"]:
		_mat.set_shader_parameter(key, VolcanicLook.colour(p["lava"][key]))
	material_override = LavaFX.track(_mat)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _ground(level: RunLevel, p: Vector2) -> float:
	return RunTerrain.height(level, p.x, p.y) if level != null else 0.0


## Embers lifting off the melt and the air shimmering above it.
func _dress(centre: Vector2, half: Vector2, level: RunLevel) -> void:
	var ground := _ground(level, centre)
	_embers = CPUParticles3D.new()
	_embers.position = Vector3(centre.x, ground + 0.3, -centre.y)
	_embers.amount = maxi(roundi(half.x * half.y * 5.0), 8)
	_embers.lifetime = 1.4
	_embers.local_coords = false
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_embers.emission_box_extents = Vector3(half.x, 0.05, half.y)
	_embers.direction = Vector3.UP
	_embers.spread = 30.0
	_embers.gravity = Vector3(0.3, 0.5, 0.0)
	_embers.initial_velocity_min = 0.3
	_embers.initial_velocity_max = 1.6
	_embers.scale_amount_min = 0.4
	_embers.scale_amount_max = 1.3
	var spark := QuadMesh.new()
	spark.size = Vector2(0.07, 0.07)
	spark.material = VolcanicCone.glow_material(Color("ffb347"), 1.25)
	_embers.mesh = spark
	add_child(_embers)
	var quad := QuadMesh.new()
	quad.size = Vector2(half.x * 2.0 + 0.6, 1.3)
	var haze := ShaderMaterial.new()
	haze.shader = preload("res://art/volcanic/heat_haze.gdshader")
	haze.set_shader_parameter("strength", 0.0022)
	haze.render_priority = -100
	_shimmer = MeshInstance3D.new()
	_shimmer.mesh = quad
	_shimmer.material_override = haze
	_shimmer.position = Vector3(centre.x, ground + 0.85, -centre.y - half.y)
	_shimmer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shimmer)
	var reach := maxf(half.x, half.y) * 1.6 + 4.0
	_light = LavaLight.new(LavaFX.LIGHT, 2.6, reach, GraphicsSettings.MEDIUM)
	_light.position = Vector3(centre.x, ground + 1.4, -centre.y)
	add_child(_light)
