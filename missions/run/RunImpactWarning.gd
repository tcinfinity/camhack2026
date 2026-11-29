class_name RunImpactWarning
extends Node3D
## CB-005: where a falling asteroid will land. A disc on the road flashes and a
## ring closes in on it, faster as the impact nears, each flash with a beep that
## climbs. Drawn live, over the haze. RunSky calls update() every frame.

const COLOR := Color("ff5b3d")
const RADIUS := 1.4
const RING_FROM := 2.6     # the closing ring starts this many times wider

var _disc: StandardMaterial3D
var _ring: MeshInstance3D
var _phase := 0.0          # flashes so far
var _last := -1.0


func _init() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS
	disc.bottom_radius = RADIUS
	disc.height = 0.02
	disc.rings = 0
	_disc = _material(Color(COLOR, 0.5))
	add_child(_piece(disc, _disc, 0.03))
	add_child(_piece(_torus(RADIUS, 0.18), _material(COLOR), 0.06))
	_ring = _piece(_torus(RADIUS, 0.22), _material(Color(1.0, 0.8, 0.3)), 0.08)
	add_child(_ring)


## Flashes per second, `k` of the way from warning (0) to impact (1).
static func rate_at(k: float) -> float:
	return lerpf(1.5, 9.0, k * k)


static func pitch_at(k: float) -> float:
	return lerpf(0.55, 1.6, k)


## `now` is Link.now. True when a new flash starts (time to beep).
func update(k: float, now: float) -> bool:
	var before := floori(_phase)
	var first := _last < 0.0
	if not first:
		_phase += rate_at(k) * maxf(now - _last, 0.0)
	_last = now
	var pulse := 1.0 - fposmod(_phase, 1.0)
	_disc.albedo_color.a = lerpf(0.15, 0.85, pulse * pulse)
	var wide := lerpf(RING_FROM, 1.0, k)
	_ring.scale = Vector3(wide, 1.0, wide)
	return first or floori(_phase) > before


static func _torus(radius: float, thick: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thick
	mesh.outer_radius = radius
	mesh.rings = 32
	mesh.ring_segments = 4
	return mesh


static func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true
	mat.albedo_color = color
	return mat


static func _piece(mesh: Mesh, mat: Material, lift: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position.y = lift
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
