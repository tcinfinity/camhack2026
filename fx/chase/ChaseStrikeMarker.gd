class_name ChaseStrikeMarker
extends Node3D
## The strike marker on the track (CB-004 §2): the marked lane and stretch, a
## ring that empties and closes as the missile comes, and the seconds left.
## Cyan like the player's other commands; red in the last URGENT_S. Place it at
## the strike point, call set_countdown(left, total) each frame, free it at
## impact.

const CYAN := Color("6fe3e8")
const RED := Color("ff4a2e")
const URGENT_S := 2.0
const LIFT := 0.07
const SEGMENTS := 48
const CLOSE_FROM := 2.2
const RING := 0.66              # countdown ring radius, in lane widths

var progress := 0.0             # 0 = just placed, 1 = impact
var _total := 6.0
var _size: Vector2              # footprint: lane width, stretch length (metres)
var _parts: Array[MeshInstance3D] = []
var _closing: MeshInstance3D
var _arc := ImmediateMesh.new()
var _label := Label3D.new()


func _init(width := Tuning.RUN_LANE_WIDTH * 0.9, length := 6.0) -> void:
	_size = Vector2(width, length)
	_add(_slab(width, length), 0.12, Vector3.ZERO)
	for side in [-0.5, 0.5]:
		_add(_slab(0.14, length), 0.9, Vector3(side * width, 0.01, 0.0))
		_add(_slab(width, 0.14), 0.9, Vector3(0.0, 0.01, side * length))
	var radius := width * RING
	var arc := _add(_arc, 1.0, Vector3.UP * 0.03)
	arc.scale = Vector3(radius, 1.0, radius)
	_closing = _add(ChaseEffect.flat_ring(0.9), 0.85, Vector3.UP * 0.04)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 96
	_label.outline_size = 24
	_label.pixel_size = 0.016
	_label.position.y = 1.3
	add_child(_label)
	set_progress(0.0)


func set_countdown(left: float, total: float) -> void:
	_total = maxf(total, 0.001)
	set_progress(1.0 - left / _total)


func set_progress(p: float) -> void:
	progress = clampf(p, 0.0, 1.0)
	var color := RED if urgent() else CYAN
	for part in _parts:
		var mat := part.material_override as StandardMaterial3D
		mat.albedo_color = Color(color, mat.albedo_color.a)
	_label.modulate = color
	_label.text = text()
	var radius := _size.x * RING
	_closing.scale = Vector3.ONE * radius * lerpf(CLOSE_FROM, 1.0, progress)
	_closing.scale.y = 0.05
	_draw_arc(1.0 - progress)


func seconds_left() -> float:
	return (1.0 - progress) * _total


func urgent() -> bool:
	return seconds_left() <= URGENT_S


func text() -> String:
	return "%.1f" % seconds_left()


func _add(mesh: Mesh, alpha: float, at: Vector3) -> MeshInstance3D:
	var part := ChaseEffect.glow(mesh, Color(CYAN, alpha))
	var mat := part.material_override as StandardMaterial3D
	mat.disable_fog = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	part.position = at + Vector3.UP * LIFT
	add_child(part)
	_parts.append(part)
	return part


func _slab(width: float, length: float) -> Mesh:
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.01, length)
	return box


## The countdown arc, unit radius: `share` of a full turn, clockwise from -Z.
func _draw_arc(share: float) -> void:
	_arc.clear_surfaces()
	var steps := ceili(SEGMENTS * share)
	if steps <= 0:
		return
	_arc.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in steps + 1:
		var a := TAU * share * i / steps
		var dir := Vector3(sin(a), 0.0, -cos(a))
		_arc.surface_add_vertex(dir)
		_arc.surface_add_vertex(dir * 0.66)
	_arc.surface_end()
