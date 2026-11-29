class_name ChaseHit
extends ChaseEffect
## The pursuer struck (CB-004 §2): sparks and a burst at its body. `destroyed`
## adds the kill: chained fireballs, wreckage, smoke and a screen flash.
## `ChaseHit.spawn(feed.world, pursuer_ground_pos, destroyed, feed.glitch)`.

const HEIGHT := 1.4             # where on the body it hits
const BURSTS: Array[Vector3] = [Vector3.ZERO, Vector3(0.9, 0.5, 0.2), Vector3(-0.8, -0.3, 0.4)]
const BURST_GAP_S := 0.28

var destroyed := false
var _fires: Array[MeshInstance3D] = []
var _smoke: Array[MeshInstance3D] = []
var _sparks: Array[Dictionary] = []
var _wreck: Array[Dictionary] = []


static func spawn(parent: Node, at: Vector3, kill := false, feed_glitch: GlitchFX = null) -> ChaseHit:
	var hit := ChaseHit.new()
	hit.position = at
	hit.destroyed = kill
	hit.glitch = feed_glitch
	parent.add_child(hit)
	return hit


func _ready() -> void:
	duration = 3.2 if destroyed else 0.9
	_flash_peak = 0.55 if destroyed else 0.0
	_shake = 1.0 if destroyed else 0.35
	for i in (BURSTS.size() if destroyed else 1):
		var fire := glow(puff(), Color("ffb347") * 1.8)
		_fires.append(fire)
		add_child(fire)
	_sparks = _throw(26 if destroyed else 16, Vector3(0.07, 0.07, 0.38), Color("ffe680"), 8.0, 5)
	if destroyed:
		_wreck = _throw(18, Vector3(0.42, 0.18, 0.3), Color("57140f"), 5.5, 23)
		for i in 7:
			var cloud := glow(puff(), Color("1a1210"))
			_smoke.append(cloud)
			add_child(cloud)
	_pose(0.0)


func _pose(t: float) -> void:
	var size := 1.6 if destroyed else 0.9
	for i in _fires.size():
		var local := t - i * BURST_GAP_S
		_fires[i].position = Vector3.UP * HEIGHT + BURSTS[i]
		_fires[i].scale = Vector3.ONE * size * lerpf(0.25, 1.0, clampf(local / 0.15, 0.0, 1.0))
		set_alpha(_fires[i], (1.0 - local / 0.6) * 1.3 * _density() if local >= 0.0 else 0.0)
	fly(_sparks, Vector3.UP * HEIGHT, t, 9.0, 1.0 - t / 0.8)
	fly(_wreck, Vector3.UP * HEIGHT, t, ChaseBlast.MARS_G, (duration - t) * 1.5)
	for i in _smoke.size():
		var age := clampf((t - 0.2 - i * 0.18) / 2.2, 0.0, 1.0)
		_smoke[i].position = Vector3(sin(i * 2.4) * 0.5 + age * 0.8, HEIGHT + age * 3.5, cos(i * 1.7) * 0.4)
		_smoke[i].scale = Vector3.ONE * lerpf(0.6, 1.7, age)
		set_alpha(_smoke[i], 0.9 * minf(age * 6.0, 1.0) * (1.0 - age * age) * _density())
