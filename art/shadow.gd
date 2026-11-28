extends MeshInstance3D
## Where something falling will land: a dark disc with a thin glowing impact
## ring (#FF6A5C, CB-001 §2) on the ground. Scale it to grow it.

const RADIUS := 1.2


func _ready() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS
	disc.bottom_radius = RADIUS
	disc.height = 0.02
	disc.radial_segments = 24
	disc.rings = 1
	mesh = disc
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.1, 0.03, 0.02, 0.6)
	material_override = mat
	var ring := TorusMesh.new()
	ring.inner_radius = RADIUS * 0.94
	ring.outer_radius = RADIUS * 1.04
	ring.rings = 32
	ring.ring_segments = 4
	var glow := ArtKit.material(ArtKit.IMPACT, 0.5, 0.0, 2.5)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring_mi := ArtKit.part(ring, glow, Vector3(0.0, 0.02, 0.0))
	ring_mi.scale = Vector3(1.0, 0.3, 1.0)
	add_child(ring_mi)
