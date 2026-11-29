extends Node3D
## How The Mirror looks: a tall figure of polished shards round a core, with the
## ring timer. The real one and its copies are the same model; a copy only
## differs by the Mk I artefacts the camera is good enough to show. Owner: WS-7.
##
## Graphics quality (set_quality, the same on the real one and its copies, so
## it tells nothing apart): Low has plain matte shards and no light; Medium
## lets the core light the road round it; High polishes the glass (it mirrors
## the sky, BossLook) and the light reaches further; Ultra adds a bright rim on
## the shards and a stronger glow.

const HEIGHT := 2.6
const CORE := Color("ff5b8f")
const CORE_OPEN := Color("ffc46b")
const SHARD := Color("aebdd6")

var _model := Node3D.new()
var _core_mat := ArtKit.material(CORE, 0.3, 0.0, 0.8)
var _core: MeshInstance3D
var _ring := RingTimer.new(2.0)
var _glass: StandardMaterial3D
var _light := OmniLight3D.new()
var _light_scale := 0.0        # 0 on Low
## Per quality, Low .. Ultra: [glass roughness, metallic, rim, light range, light scale].
const LOOKS: Array = [[0.45, 0.3, 0.0, 0.0, 0.0], [0.3, 0.6, 0.0, 5.0, 0.8],
	[0.12, 0.85, 0.25, 8.0, 1.0], [0.06, 0.9, 0.6, 10.0, 1.3]]


func _init() -> void:
	add_child(_model)
	var glass := ArtKit.material(SHARD, 0.12, 0.85, 0.12, 0.6)
	_glass = glass
	var dark := ArtKit.material(Color("2a2638"), 0.5, 0.4, 0.0, 0.5)
	var shard := PrismMesh.new()
	shard.size = Vector3(1.0, 1.0, 0.35)
	# [position, size, tilt, material]
	for p: Array in [
			[Vector3(0, 0.0, -0.2), Vector3(1.5, 2.6, 1.0), PI, glass],
			[Vector3(0, 1.75, -0.1), Vector3(0.8, 1.0, 1.0), 0.0, glass],
			[Vector3(-1.05, 0.55, 0), Vector3(0.5, 2.4, 0.8), 0.45, glass],
			[Vector3(1.05, 0.55, 0), Vector3(0.5, 2.4, 0.8), -0.45, glass],
			[Vector3(-0.45, -1.7, 0), Vector3(0.45, 1.7, 0.8), PI + 0.15, dark],
			[Vector3(0.45, -1.7, 0), Vector3(0.45, 1.7, 0.8), PI - 0.15, dark]]:
		var mi := ArtKit.part(shard, p[3], p[0])
		mi.scale = p[1]
		mi.rotation.z = p[2]
		_model.add_child(mi)
	_core = ArtKit.part(ArtKit.sphere(0.34, 0.68, 12), _core_mat, Vector3(0, 0.25, 0.25))
	_model.add_child(_core)
	_ring.position = Vector3(0, HEIGHT, 0.6)
	add_child(_ring)
	_light.name = "CoreLight"
	_light.position = Vector3(0, 0.25, 0.9)
	_light.shadow_enabled = false
	_light.omni_attenuation = 1.3
	_light.set_meta(GraphicsQuality.MANAGED, true)
	_model.add_child(_light)
	set_quality(GraphicsSettings.level())


## The glass and the core's light for graphics quality `q`.
func set_quality(q: int) -> void:
	var look: Array = LOOKS[clampi(q, 0, LOOKS.size() - 1)]
	_glass.roughness = look[0]
	_glass.metallic = look[1]
	_glass.rim_enabled = float(look[2]) > 0.0
	_glass.rim = look[2]
	_glass.rim_tint = 0.6
	_light.omni_range = look[3]
	_light_scale = look[4]
	_light.visible = _light_scale > 0.0


## Draws the core and ring as `body`'s cycle stood at time `t`.
func show_at(body: Damageable, t: float) -> void:
	var color := CORE_OPEN if body.is_open(t) else CORE
	_core_mat.albedo_color = color
	_core_mat.emission = color
	_core_mat.emission_energy_multiplier = 3.0 if body.is_open(t) else 0.8
	_light.light_color = color
	_light.light_energy = (2.6 if body.is_open(t) else 0.9) * _light_scale
	_model.position.y = HEIGHT + sin(t * 1.6) * 0.15
	_ring.show_at(body, t)
