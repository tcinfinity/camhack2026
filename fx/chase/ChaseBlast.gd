class_name ChaseBlast
extends ChaseEffect
## The interceptor landing (CB-004 §2): flash, fireball, shockwave ring, dust
## and debris. `ChaseBlast.spawn(feed.world, pos, feed.glitch)`.
##
## Graphics quality: Low draws fewer dust puffs and pieces; Medium lights the
## ground orange round the fireball; High lets the sun light the dust (lit,
## soft-edged puffs); Ultra adds glowing embers and a column of dark smoke that
## rises after the fire, and the fireball's light casts shadows.

const MARS_G := 3.7
const PUFFS := 11
## Per quality, Low .. Ultra.
const PUFFS_BY_QUALITY: Array[int] = [7, 11, 11, 12]
const DEBRIS_BY_QUALITY: Array[int] = [12, 22, 22, 26]
const EMBERS := 14             # Ultra
const SMOKE := 5               # Ultra
const FIRE := Color("ffd27a")
const LIGHT := Color("ffa65c")
const LIGHT_ENERGY := 6.0
const EMBER := Color(3.2, 1.3, 0.35)   # HDR: blooms
const SMOKE_COLOR := Color("3a2620")

var radius := 3.0
var _fire: MeshInstance3D
var _ring: MeshInstance3D
var _puffs: Array[MeshInstance3D] = []
var _debris: Array[Dictionary] = []
var _embers: Array[Dictionary] = []   # Ultra
var _smoke: Array[MeshInstance3D] = []   # Ultra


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
	var q := GraphicsSettings.level()
	_fire = glow(puff(), FIRE)
	add_child(_fire)
	_ring = glow(flat_ring(0.75), Color("ffe9c9"))
	add_child(_ring)
	for i in int(by_quality(PUFFS_BY_QUALITY)):
		var cloud := glow(puff(), Color("8a4a32") if i % 2 == 0 else Color("5c3428"))
		if q >= GraphicsSettings.HIGH:
			_dust_lit(cloud, q == GraphicsSettings.ULTRA)
		_puffs.append(cloud)
		add_child(cloud)
	_debris = _throw(int(by_quality(DEBRIS_BY_QUALITY)), Vector3(0.22, 0.16, 0.2), Color("4a2a20"), 6.0, 11)
	if q == GraphicsSettings.ULTRA:
		_embers = _throw(EMBERS, Vector3(0.09, 0.09, 0.09), EMBER, 7.5, 29)
		for i in SMOKE:
			var cloud := glow(puff(), SMOKE_COLOR)
			_dust_lit(cloud, true)
			_smoke.append(cloud)
			add_child(cloud)
	_add_light(LIGHT, radius * 5.0, Vector3.UP * radius * 0.4)
	_pose(0.0)


## The sun lights the dust; soft where it meets the ground on Ultra.
static func _dust_lit(cloud: MeshInstance3D, soft: bool) -> void:
	var mat := cloud.material_override as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.roughness = 1.0
	if soft:
		mat.proximity_fade_enabled = true
		mat.proximity_fade_distance = 0.8


func _pose(t: float) -> void:
	var p := t / duration
	var grow := ease(minf(t / 0.18, 1.0), 0.4)
	_fire.position.y = radius * 0.25 + t
	_fire.scale = Vector3.ONE * radius * lerpf(0.2, 0.9, grow)
	(_fire.material_override as StandardMaterial3D).albedo_color = (FIRE * 1.8).lerp(Color("c9461f"), minf(t / 0.5, 1.0))
	set_alpha(_fire, (1.0 - t / 0.75) * 1.4 * _density())
	_set_light(LIGHT_ENERGY * minf(t / 0.05, 1.0) * maxf(1.0 - t / 0.9, 0.0) * _density())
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
	if not _embers.is_empty():
		fly(_embers, Vector3.UP * radius * 0.3, t, MARS_G, (1.0 - p * 1.4) * 3.0)
	for i in _smoke.size():
		var age := clampf((t - 0.25 - i * 0.12) / 1.7, 0.0, 1.0)
		var drift := Vector3(sin(i * 2.1) * 0.4 + age * 0.9, radius * 0.4 + age * radius * 1.6, cos(i * 1.3) * 0.4)
		_smoke[i].position = drift
		_smoke[i].scale = Vector3.ONE * radius * lerpf(0.2, 0.55, age)
		set_alpha(_smoke[i], 0.7 * minf(age * 5.0, 1.0) * (1.0 - age) * _density())
