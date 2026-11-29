class_name ChaseBlast
extends ChaseEffect
## The interceptor landing (CB-004 §2): flash, fireball, shockwave ring, dust
## and debris. `ChaseBlast.spawn(feed.world, pos, feed.glitch)`.

const MARS_G := 3.7
const PUFFS := 11

var radius := 3.0
var _fire: MeshInstance3D
var _ring: MeshInstance3D
var _puffs: Array[MeshInstance3D] = []
var _debris: Array[Dictionary] = []


static func spawn(parent: Node, at: Vector3, feed_glitch: GlitchFX = null, blast_radius := 3.0) -> ChaseBlast:
	var blast := ChaseBlast.new()
	blast.position = at
	blast.glitch = feed_glitch
	blast.radius = blast_radius
	parent.add_child(blast)
	return blast


func _ready() -> void:
	duration = 2.0
	_flash_peak = 0.65
	_shake = 0.8
	_fire = glow(puff(), Color("ffd27a"))
	add_child(_fire)
	_ring = glow(flat_ring(0.75), Color("ffe9c9"))
	add_child(_ring)
	for i in PUFFS:
		var cloud := glow(puff(), Color("8a4a32") if i % 2 == 0 else Color("5c3428"))
		_puffs.append(cloud)
		add_child(cloud)
	_debris = _throw(22, Vector3(0.22, 0.16, 0.2), Color("4a2a20"), 6.0, 11)
	_pose(0.0)


func _pose(t: float) -> void:
	var p := t / duration
	var grow := ease(minf(t / 0.18, 1.0), 0.4)
	_fire.position.y = radius * 0.25 + t
	_fire.scale = Vector3.ONE * radius * lerpf(0.2, 0.9, grow)
	(_fire.material_override as StandardMaterial3D).albedo_color = (Color("ffd27a") * 1.8).lerp(Color("c9461f"), minf(t / 0.5, 1.0))
	set_alpha(_fire, (1.0 - t / 0.75) * 1.4 * _density())
	var wave := ease(minf(t / 0.7, 1.0), 0.45)
	_ring.position.y = 0.12
	_ring.scale = Vector3.ONE * lerpf(0.4, radius * 2.2, wave)
	_ring.scale.y = 0.3
	set_alpha(_ring, 0.9 * (1.0 - t / 0.7))
	for i in _puffs.size():
		var angle := TAU * i / _puffs.size()
		var out := radius * (0.25 + 0.75 * ease(p, 0.35)) * (1.0 if i % 3 else 0.4)
		_puffs[i].position = Vector3(cos(angle) * out, 0.3 + p * (1.0 + (i % 3) * 0.7), sin(angle) * out)
		_puffs[i].scale = Vector3.ONE * radius * (0.18 + 0.32 * ease(p, 0.4))
		set_alpha(_puffs[i], 0.85 * minf(t / 0.12, 1.0) * (1.0 - p * p) * _density())
	fly(_debris, Vector3.UP * 0.3, t, MARS_G, (1.0 - p) * 4.0)
