class_name LavaFX
extends RefCounted
## How hot lava looks at each graphics quality (GraphicsSettings), shared by every
## lava shader, glow, light and spark: the volcanic site, the hazards' lava, the
## lava bombs and cracks of the desert run, the distant volcano and the last
## fight's furnace.
##
## - Low: emissive colour only. The cheapest lava surface (noise, no crust
##   plates), saturated orange-yellow without white cores, glow halos (one
##   quad each), no lights, no screen-reading heat shimmer, few sparks.
## - Medium: the full flowing crust with white-hot cores, a light under the
##   hazards' lava and the lava bombs, a couple by the rivers near the rover.
## - High: lights along the rivers, in the craters and under the cracks, heat
##   shimmer, smoke trails.
## - Ultra: hotter, brighter cores and bloom, glints running over the melt,
##   more lights (they also glow in the haze), big sparks and falling ash, and
##   the lobbed scenery bombs light the cones.
##
## Materials made here (or passed to track()) re-apply on GameState
## .camera_tier_changed, which a quality change re-sends. Each value is set from
## the tables, never scaled from the last one, so re-applying is safe.

## HDR gain of molten lava on the lit (ACES) tiers, per quality.
const ENERGY: Array[float] = [2.5, 2.9, 3.3, 3.8]
## Mk I's flat rig has no tonemapper: anything above 1 clips, so a lower gain
## keeps the orange from washing out to yellow.
const FLAT_ENERGY := 1.4
## White-hot cores (0 none), per quality.
const CORE: Array[float] = [0.0, 0.7, 1.0, 1.35]
## Light gain per quality (0: no lights).
const LIGHT_GAIN: Array[float] = [0.0, 1.0, 1.0, 1.2]
## Lights also brighten the volumetric haze around them, per quality.
const LIGHT_FOG: Array[float] = [0.0, 0.0, 0.6, 2.2]
## Glow halos (additive quads round hot things), per quality.
const HALO_GAIN: Array[float] = [0.8, 0.9, 1.0, 1.15]

const HOT := Color("ffd257")
const WARM := Color("ff5412")
const LIGHT := Color("ff7a2e")

const _TINT := "lava_tint"      # meta on a StandardMaterial3D: its base colour
const _GAIN := "lava_gain"      # ... and its gain at High
const _KIND := "lava_kind"      # "shader" (energy/core/detail), "glow" or "halo"

static var _tracked: Array[WeakRef] = []
static var _hooked := false
static var _soft: GradientTexture2D


## The quality in use (GraphicsSettings.LOW .. ULTRA).
static func quality() -> int:
	return GraphicsSettings.level()


## True when the picture is drawn with Mk I's flat, un-tonemapped rig.
static func flat() -> bool:
	return GraphicsSettings.look_tier(GameState.camera_tier) <= 1


## The lava gain now: ENERGY on the lit tiers, FLAT_ENERGY on Mk I.
static func energy() -> float:
	return FLAT_ENERGY if flat() else ENERGY[quality()]


## White-hot core strength now (none on Mk I: it would clip to flat white).
static func core() -> float:
	return 0.0 if flat() else CORE[quality()]


## True from `min_quality` up.
static func at_least(min_quality: int) -> bool:
	return quality() >= min_quality


static func light_gain() -> float:
	return LIGHT_GAIN[quality()]


## Sets the per-quality look on a lava ShaderMaterial (any shader with the
## energy / core / detail uniforms) and keeps it so on later quality changes.
static func track(mat: ShaderMaterial) -> ShaderMaterial:
	mat.set_meta(_KIND, "shader")
	_keep(mat)
	return mat


## An unshaded glowing material: `tint` times the lava gain (HDR, so it blooms),
## kept so on quality changes. `gain` is relative to the lava's own.
static func glow_material(tint: Color, gain := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.set_meta(_TINT, tint)
	mat.set_meta(_GAIN, gain)
	mat.set_meta(_KIND, "glow")
	_keep(mat)
	return mat


## A soft round additive glow billboard (a halo round something hot). Fog does
## not dim it (it would add the haze colour), so it fades out by `fade_from` m.
static func halo_material(tint: Color, gain := 1.0, fade_from := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mat.disable_receive_shadows = true
	mat.albedo_texture = soft_texture()
	if fade_from > 0.0:
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mat.distance_fade_min_distance = fade_from * 1.6
		mat.distance_fade_max_distance = fade_from
	mat.set_meta(_TINT, tint)
	mat.set_meta(_GAIN, gain)
	mat.set_meta(_KIND, "halo")
	_keep(mat)
	return mat


## A flat additive glow lying on the ground (a hot patch's light on the rock
## round it): a quad `size` across in XZ.
static func ground_glow(size: Vector2, tint: Color, gain := 1.0) -> MeshInstance3D:
	var quad := PlaneMesh.new()
	quad.size = size
	var mat := halo_material(tint, gain)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Re-applies every tracked material (the quality or camera changed).
static func refresh() -> void:
	var alive: Array[WeakRef] = []
	for ref in _tracked:
		var mat: Variant = ref.get_ref()
		if mat != null:
			_apply(mat as Material)
			alive.append(ref)
	_tracked = alive


## How many materials are being kept up to date (tests).
static func tracked_count() -> int:
	return _tracked.filter(func(r: WeakRef) -> bool: return r.get_ref() != null).size()


static func _keep(mat: Material) -> void:
	if not _hooked:
		_hooked = true
		GameState.camera_tier_changed.connect(func(_tier: int) -> void: LavaFX.refresh())
	_apply(mat)
	_tracked.append(weakref(mat))


static func _apply(mat: Material) -> void:
	match str(mat.get_meta(_KIND, "")):
		"shader":
			var sm := mat as ShaderMaterial
			sm.set_shader_parameter("energy", energy())
			sm.set_shader_parameter("core", core())
			sm.set_shader_parameter("detail", quality())
		"glow":
			var tint: Color = mat.get_meta(_TINT)
			var k := float(mat.get_meta(_GAIN)) * energy()
			(mat as StandardMaterial3D).albedo_color = Color(tint.r * k, tint.g * k, tint.b * k, tint.a)
		"halo":
			var tint: Color = mat.get_meta(_TINT)
			var k := float(mat.get_meta(_GAIN)) * HALO_GAIN[quality()] * (0.6 if flat() else 1.0)
			(mat as StandardMaterial3D).albedo_color = Color(tint.r * k, tint.g * k, tint.b * k, tint.a)


## A soft round white blob (halos, sparks).
static func soft_texture() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.55, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.15),
			Color(1, 1, 1, 0.0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.width = 64
		_soft.height = 64
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(0.5, 0.0)
	return _soft


## A flat grid `half` metres either side of its middle, UVs in metres from the
## middle (the radial lava_sheet shader: puddles, pools).
static func disc(half: float, cells := 14) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in cells:
		for c in cells:
			for v: Vector2i in [Vector2i(c, r), Vector2i(c + 1, r), Vector2i(c + 1, r + 1),
					Vector2i(c, r), Vector2i(c + 1, r + 1), Vector2i(c, r + 1)]:
				var uv := Vector2(v) / cells * half * 2.0 - Vector2(half, half)
				st.set_uv(uv)
				st.add_vertex(Vector3(uv.x, 0.0, uv.y))
	return st.commit()
