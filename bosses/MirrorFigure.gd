extends Node3D
## How The Mirror looks: a tall figure of polished shards round a core, with the
## ring timer. The real one and its copies are the same model; a copy only
## differs by the Mk I artefacts the camera is good enough to show. Owner: WS-7.

const GHOST := preload("res://bosses/mk1_ghost.gdshader")
const HEIGHT := 2.6
const CORE := Color("ff5b8f")
const CORE_OPEN := Color("ffc46b")
const SHARD := Color("aebdd6")

var _model := Node3D.new()
var _core_mat := ArtKit.material(CORE, 0.3, 0.0, 0.8)
var _core: MeshInstance3D
var _ring := RingTimer.new(2.0)
var _parts: Array[MeshInstance3D] = []
var _originals: Array[Material] = []


func _init() -> void:
	add_child(_model)
	var glass := ArtKit.material(SHARD, 0.12, 0.85, 0.12, 0.6)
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
		_add(mi)
	_core = ArtKit.part(ArtKit.sphere(0.34, 0.68, 12), _core_mat, Vector3(0, 0.25, 0.25))
	_add(_core)
	_ring.position = Vector3(0, HEIGHT, 0.6)
	add_child(_ring)


## 0 = as the real one; above 0, Mk I artefacts of that strength.
func set_ghost(strength: float) -> void:
	for i in _parts.size():
		if strength <= 0.0:
			_parts[i].material_override = _originals[i]
		else:
			var mat := ShaderMaterial.new()
			mat.shader = GHOST
			mat.set_shader_parameter("albedo", (_originals[i] as StandardMaterial3D).albedo_color)
			mat.set_shader_parameter("strength", strength)
			_parts[i].material_override = mat


func is_ghost() -> bool:
	return _parts[0].material_override is ShaderMaterial


## Draws the core and ring as `body`'s cycle stood at time `t`.
func show_at(body: Damageable, t: float) -> void:
	var color := CORE_OPEN if body.is_open(t) else CORE
	_core_mat.albedo_color = color
	_core_mat.emission = color
	_core_mat.emission_energy_multiplier = 3.0 if body.is_open(t) else 0.8
	_model.position.y = HEIGHT + sin(t * 1.6) * 0.15
	_ring.show_at(body, t)


func _add(mi: MeshInstance3D) -> void:
	_model.add_child(mi)
	_parts.append(mi)
	_originals.append(mi.material_override)
