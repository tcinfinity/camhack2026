extends Node3D
## The asteroid field's high-detail rocket: the pad rocket (EarthRocket: white
## body, black thrust section and interstage, orange stripe, grid fins, strakes,
## five engines, LAST SIGNAL) at the field's size. Same frame as art/rocket.gd:
## nose up (+Y), engine plane at y = 0, about 5 m long; in flight local +Z is up.
## Looks only: the hit box is Tuning.LAUNCH_ROCKET_RADIUS around the origin.
##
## `flame` (0..1) is the throttle shown. make() picks this or the flat model.

const FLAT := preload("res://art/rocket.tscn")
const HULL := preload("res://art/rocket_hull.gdshader")
const RADIUS := 0.46
const FAIRING_RADIUS := 0.54
const ENGINE_RING := 0.27   # outer engines this far off the axis
const WHITE := Color("e8e6e1")
const BLACK := Color("1b1c20")
const STEEL := Color("6f7480")
const ORANGE := Color("d8662c")

var flame := 0.0: set = _set_flame
## The five exhaust plumes (tests).
var plumes: Array[MeshInstance3D] = []

var _glows: Array[MeshInstance3D] = []
var _halo: MeshInstance3D
var _bell_mat: ShaderMaterial
var _aft_mat: ShaderMaterial
var _t := 0.0


## The rocket of `style`: "flat" (low graphics) or anything else for this one.
static func make(style: String) -> Node3D:
	if style == "flat":
		return FLAT.instantiate()
	return (load("res://art/rocket_detailed.gd") as GDScript).new()


func _init() -> void:
	var paint := _material(WHITE, 0.3, 0.08)
	var dark := _material(BLACK, 0.45, 0.25, 0.6)
	var steel := _material(STEEL, 0.34, 0.85, 0.4)
	var stripe := _material(ORANGE, 0.36, 0.1, 0.5)
	_bell_mat = _material(Color("8b7a70"), 0.3, 0.9, 0.0)
	_aft_mat = _material(Color("34343a"), 0.6, 0.5)
	_build_engines(steel)
	_build_body(paint, dark, stripe)
	_build_fins(paint, dark, steel, stripe)
	_add_livery()
	_set_flame(flame)


func _process(delta: float) -> void:
	_t += delta
	var flicker := 1.0 + 0.08 * sin(_t * 47.0) + 0.05 * sin(_t * 91.0)
	for glow in _glows:
		glow.scale = Vector3.ONE * flicker
	_halo.scale = Vector3.ONE * (2.0 - flicker)


func _set_flame(v: float) -> void:
	flame = clampf(v, 0.0, 1.0)
	var on := flame > 0.02
	for plume in plumes:
		plume.visible = on
		plume.scale = Vector3(1.0, lerpf(0.35, 1.5, flame), 1.0)
		(plume.material_override as ShaderMaterial).set_shader_parameter("power",
			lerpf(0.3, 0.8, flame))
	for glow in _glows:
		glow.visible = on
	_halo.visible = on
	(_halo.material_override as StandardMaterial3D).albedo_color.a = lerpf(0.1, 0.3, flame)
	_bell_mat.set_shader_parameter("heat", minf(flame * 1.6, 0.8))
	_aft_mat.set_shader_parameter("underglow", flame + 0.3 if on else 0.0)


func _build_engines(steel: ShaderMaterial) -> void:
	var bell := EarthFx.lathe(PackedVector2Array([Vector2(0.145, -0.14), Vector2(0.115, -0.02),
		Vector2(0.08, 0.1), Vector2(0.065, 0.24)]), 32)
	var lip := TorusMesh.new()
	lip.inner_radius = 0.135
	lip.outer_radius = 0.155
	lip.rings = 32
	lip.ring_segments = 8
	for i in 5:
		var at := Vector3.ZERO if i == 0 \
			else Vector3(cos(TAU * i / 4.0), 0.0, sin(TAU * i / 4.0)) * ENGINE_RING
		add_child(ArtKit.part(bell, _bell_mat, at))
		add_child(ArtKit.part(lip, steel, at + Vector3(0.0, -0.14, 0.0)))
		var plume := EarthFx.plume(0.065, 1.0)
		plume.position = at + Vector3(0.0, -0.1, 0.0)
		add_child(plume)
		plumes.append(plume)
		var glow := _billboard(0.24, Color(1.0, 0.55, 0.2, 0.4))
		glow.position = at + Vector3(0.0, -0.13, 0.0)
		add_child(glow)
		_glows.append(glow)
	_halo = _billboard(1.5, Color(1.0, 0.42, 0.12, 0.3))
	_halo.position = Vector3(0.0, -0.45, 0.0)
	add_child(_halo)


func _build_body(paint: ShaderMaterial, dark: ShaderMaterial, stripe: ShaderMaterial) -> void:
	# aft heat shield, with a raised ring around the outer engines
	add_child(_band(_aft_mat, [Vector2(0.03, 0.19), Vector2(0.42, 0.2), Vector2(RADIUS * 1.03, 0.25)]))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.405
	ring.outer_radius = 0.45
	ring.rings = 48
	ring.ring_segments = 8
	add_child(ArtKit.part(ring, dark, Vector3(0.0, 0.2, 0.0)))
	add_child(_tube(dark, RADIUS * 1.04, 0.24, 0.62))
	add_child(_tube(paint, RADIUS, 0.62, 2.4))
	add_child(_tube(stripe, RADIUS * 1.012, 2.24, 2.34))
	add_child(_tube(dark, RADIUS * 1.015, 2.4, 2.68))
	add_child(_tube(paint, RADIUS, 2.68, 3.5))
	add_child(_tube(dark, RADIUS * 1.012, 3.3, 3.34))
	var fairing: Array[Vector2] = [Vector2(RADIUS, 3.5), Vector2(FAIRING_RADIUS, 3.64),
		Vector2(FAIRING_RADIUS, 3.98)]
	for i in range(1, 13):
		var s := i / 12.0
		fairing.append(Vector2(maxf(FAIRING_RADIUS * sqrt(1.0 - s * s), 0.008), 3.98 + 1.02 * s))
	add_child(_band(paint, fairing))
	# raceway up the side, as on real stages
	for side: float in [-1.0, 1.0]:
		var duct := ArtKit.part(ArtKit.rounded_box(Vector3(0.07, 1.7, 0.07), 0.03), dark,
			Vector3(side * (RADIUS + 0.02), 1.5, 0.0))
		add_child(duct)


func _build_fins(paint: ShaderMaterial, dark: ShaderMaterial, steel: ShaderMaterial,
		stripe: ShaderMaterial) -> void:
	# swept strakes at the base, white with a black root and orange tips
	var strake := _fin_mesh(PackedVector2Array([Vector2(0.0, 0.2), Vector2(0.46, 0.08),
		Vector2(0.52, 0.42), Vector2(0.0, 1.45)]), 0.075)
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var dir := Vector3(cos(a), 0.0, sin(a))
		var fin := ArtKit.part(strake, paint, dir * (RADIUS - 0.02))
		fin.rotation.y = -a
		add_child(fin)
		var tip := ArtKit.part(ArtKit.rounded_box(Vector3(0.09, 0.36, 0.11), 0.035), stripe,
			dir * (RADIUS + 0.47) + Vector3(0.0, 0.26, 0.0))
		tip.rotation.y = -a
		add_child(tip)
		var root := ArtKit.part(ArtKit.rounded_box(Vector3(0.12, 1.15, 0.14), 0.05), dark,
			dir * (RADIUS + 0.02) + Vector3(0.0, 0.8, 0.0))
		root.rotation.y = -a
		add_child(root)
		# grid fin below the interstage, deployed across the flow so its lattice
		# shows from behind
		var grid := Node3D.new()
		grid.position = dir * (RADIUS + 0.19) + Vector3(0.0, 2.52, 0.0)
		grid.rotation.y = -a
		for k in 4:
			var at := -0.13 + 0.0867 * k
			grid.add_child(ArtKit.part(ArtKit.rounded_box(Vector3(0.36, 0.035, 0.024), 0.008), steel,
				Vector3(0.0, 0.0, at)))
			grid.add_child(ArtKit.part(ArtKit.rounded_box(Vector3(0.024, 0.035, 0.28), 0.008), steel,
				Vector3(at * 1.3, 0.0, 0.0)))
		add_child(grid)


func _add_livery() -> void:
	# along the top in flight (+Z), and on both flanks for the steering views
	for turn: float in [0.0, PI * 0.5, -PI * 0.5]:
		var label := Label3D.new()
		label.text = "LAST SIGNAL"
		label.font = HudStyle.font("cond_bold")
		label.font_size = 128
		label.pixel_size = 0.0027
		label.modulate = BLACK
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		var out := Vector3(sin(turn), 0.0, cos(turn))
		var reach := RADIUS + (0.06 if turn != 0.0 else 0.006)   # clear of the raceway
		label.position = out * reach + Vector3(0.0, 1.45, 0.0)
		label.basis = Basis(Vector3.UP, turn) * Basis(Vector3.BACK, PI * 0.5)
		add_child(label)


static func _material(color: Color, roughness: float, metallic: float,
		seams := 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HULL
	mat.set_shader_parameter("paint", color)
	mat.set_shader_parameter("roughness", roughness)
	mat.set_shader_parameter("metallic", metallic)
	mat.set_shader_parameter("seams", seams)
	return mat


static func _band(mat: Material, profile: Array) -> MeshInstance3D:
	return ArtKit.part(EarthFx.lathe(PackedVector2Array(profile), 64), mat)


## An open tube from y0 to y1 with a small chamfer at each end.
static func _tube(mat: Material, radius: float, y0: float, y1: float) -> MeshInstance3D:
	return _band(mat, [Vector2(radius - 0.012, y0), Vector2(radius, y0 + 0.012),
		Vector2(radius, y1 - 0.012), Vector2(radius - 0.012, y1)])


## A flat fin: `outline` (x = out from the body, y = up), `thickness` along z.
static func _fin_mesh(outline: PackedVector2Array, thickness: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangles := Geometry2D.triangulate_polygon(outline)
	var half := thickness * 0.5
	for z: float in [half, -half]:
		st.set_normal(Vector3(0.0, 0.0, signf(z)))
		for i in triangles:
			st.add_vertex(Vector3(outline[i].x, outline[i].y, z))
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var edge := b - a
		var n := Vector2(edge.y, -edge.x).normalized()
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + n * 0.005, outline):
			n = -n
		st.set_normal(Vector3(n.x, n.y, 0.0))
		for v: Vector3 in [Vector3(a.x, a.y, half), Vector3(b.x, b.y, half), Vector3(b.x, b.y, -half),
				Vector3(a.x, a.y, half), Vector3(b.x, b.y, -half), Vector3(a.x, a.y, -half)]:
			st.add_vertex(v)
	return st.commit()


## A soft additive glow facing the camera.
static func _billboard(size: float, color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = EarthFx.puff_texture()
	mat.albedo_color = color
	mat.disable_fog = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var mi := ArtKit.part(quad, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
