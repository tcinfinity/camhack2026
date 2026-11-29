class_name RingTimer
extends MeshInstance3D
## The visible cadence of a weak point (CB-003 §6.2): a ring that fills while
## the core is shut, then turns amber and drains for as long as it is open.
## Owner: WS-2.

const SHUT := Color("f4f1ec", 0.8)
const OPEN := Color("ffc46b")
const STEPS := 48

var radius := 1.7

var _mesh := ImmediateMesh.new()


func _init(ring_radius := 1.7) -> void:
	radius = ring_radius
	mesh = _mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.disable_fog = true
	material_override = mat


## Draws `body`'s cycle as it was at time `t`.
func show_at(body: Damageable, t: float) -> void:
	var window: Dictionary = body.weak_windows[0]
	var length: float = window["to"] - window["from"]
	var open := body.is_open(t)
	var share: float = (window["to"] - body.phase(t)) / length if open \
			else 1.0 - body.time_to_open(t) / (body.cycle_s - length)
	var color := OPEN if open else SHUT
	var width := 0.24 if open else 0.12
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ceili(STEPS * clampf(share, 0.0, 1.0)):
		var a0 := PI * 0.5 - TAU * i / STEPS
		var a1 := PI * 0.5 - TAU * (i + 1) / STEPS
		var p0 := Vector3(cos(a0), sin(a0), 0.0)
		var p1 := Vector3(cos(a1), sin(a1), 0.0)
		for v: Vector3 in [p0 * radius, p1 * radius, p1 * (radius - width),
				p0 * radius, p1 * (radius - width), p0 * (radius - width)]:
			_mesh.surface_set_color(color)
			_mesh.surface_add_vertex(v)
	# A surface must not be empty.
	for i in 3:
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(Vector3.ZERO)
	_mesh.surface_end()
