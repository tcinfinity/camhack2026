extends Node3D
## A distant shield volcano (CB-001 §3): broad and low, gentle stepped flanks and
## a glowing summit caldera. It sits beyond the depth fog, so its flanks are an
## unshaded silhouette coloured just darker than the haze the feed actually
## shows at the current camera tier (lit, the sun and ACES turn it orange).
## erupting = true sets it off (VolcanoPlume: a fountain of fire, lava thrown
## high and an ash column, by graphics quality); the caldera glows hot always.

const SLOPE := Color("6b3324")
const LAVA := Color("ff8a3d")
const FOG := Color("d89a7c")
## Rendered haze near the horizon: Mk I (flat rig) and Mk II-IV (sun-scattered).
const HAZE_BY_TIER: Array[Color] = [Color("d89a7c"), Color("e3b898"), Color("e8c2a4"),
	Color("e8c2a4")]
## How far each flank tier is pulled into the haze: the base dissolves, the top reads.
const TIER_HAZE: Array[float] = [0.9, 0.8, 0.68]

var erupting := false: set = _set_erupting

## The crater in this node's space (the plume is placed there in world space:
## Run scales this node unevenly).
const CRATER := Vector3(0.0, 25.6, 0.0)

var _plume: VolcanoPlume
var _flank_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	# three stacked shallow tiers make the broad shield profile
	var tiers := [[110.0, 70.0, 10.0, 5.0], [70.0, 38.0, 9.0, 14.5], [38.0, 18.0, 6.0, 22.0]]
	for i in tiers.size():
		var t: Array = tiers[i]
		var tier := CylinderMesh.new()
		tier.bottom_radius = t[0]
		tier.top_radius = t[1]
		tier.height = t[2]
		tier.radial_segments = 16
		tier.rings = 1
		var mat := StandardMaterial3D.new()
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.disable_fog = true
		_flank_mats.append(mat)
		var mi := MeshInstance3D.new()
		mi.mesh = tier
		mi.material_override = mat
		mi.position = Vector3(0.0, t[3], 0.0)
		add_child(mi)
	var crater := CylinderMesh.new()
	crater.top_radius = 14.0
	crater.bottom_radius = 15.0
	crater.height = 0.8
	crater.radial_segments = 16
	var glow := LavaFX.glow_material(LAVA, 1.0)
	glow.disable_fog = true
	add_child(ArtKit.part(crater, glow, Vector3(0.0, 25.2, 0.0)))
	_plume = VolcanoPlume.new(1.7, Color(0.36, 0.27, 0.22))
	_plume.top_level = true
	_plume.erupting = erupting
	add_child(_plume)
	GameState.camera_tier_changed.connect(_tint)
	_tint(GameState.camera_tier)


func _process(_delta: float) -> void:
	_plume.global_position = to_global(CRATER)


func _tint(tier: int) -> void:
	var haze: Color = HAZE_BY_TIER[clampi(GraphicsSettings.look_tier(tier), 1, HAZE_BY_TIER.size()) - 1]
	for i in _flank_mats.size():
		_flank_mats[i].albedo_color = SLOPE.lerp(haze, TIER_HAZE[i])


func _set_erupting(on: bool) -> void:
	erupting = on
	if _plume != null and _plume.erupting != on:
		_plume.erupting = on
