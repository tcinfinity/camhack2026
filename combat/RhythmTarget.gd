extends Node3D
## The arena's practice target: an angular Echo that strafes the lanes on a beat
## and opens its core once per beat, with a ring timer around it. Its motion is
## a pure function of time, so the feed can show it `f` seconds old while the
## hit box (`body`) is where it really is. Data: weapons.json "demo_target".
## Owner: WS-2.

const ROCK := Color("4a3630")
const CORE := Color("ff6a5c")
const CORE_OPEN := Color("ffc46b")
const HEIGHT := 1.7

## The hit box and its hit points. It lives outside this node: it follows the
## true time.
var hit_box := Node3D.new()
var body := Damageable.new()
var max_hp := 0.0

var _lanes: Array = [1]
var _beat_s := 3.0
var _slide_s := 0.5
var _distance := 22.0
var _model := Node3D.new()
var _core_mat: StandardMaterial3D
var _ring := RingTimer.new()
var _hurt := 0.0


func _init(cfg: Dictionary) -> void:
	_lanes = cfg["lanes"]
	_beat_s = cfg["beat_s"]
	_slide_s = cfg["slide_s"]
	_distance = cfg["distance"]
	max_hp = cfg["hp"]
	body.hp = max_hp
	hit_box.add_child(body)
	body.radius = cfg["radius"]
	body.cycle_s = _beat_s
	body.weak_windows = [{"from": cfg["weak_from"], "to": cfg["weak_to"]}]
	body.armour_mult = cfg["armour_mult"]
	_build()


static func lane_x(lane: int) -> float:
	return (lane - (Tuning.RUN_LANES - 1) * 0.5) * Tuning.RUN_LANE_WIDTH


## The lane it holds (or is sliding into) at time `t`.
func lane_at(t: float) -> int:
	return int(_lanes[posmod(floori(t / _beat_s), _lanes.size())])


func position_at(t: float) -> Vector3:
	var beat := floori(t / _beat_s)
	var k := smoothstep(0.0, _slide_s, t - beat * _beat_s)
	var from := lane_x(int(_lanes[posmod(beat - 1, _lanes.size())]))
	return Vector3(lerpf(from, lane_x(lane_at(t)), k), 0.0, -_distance)


## Draws it as it was at time `t`.
func show_at(t: float, delta: float) -> void:
	position = position_at(t)
	_hurt = maxf(_hurt - delta * 3.0, 0.0)
	var open := body.is_open(t)
	var color := CORE_OPEN if open else CORE
	_core_mat.albedo_color = color
	_core_mat.emission = color
	_core_mat.emission_energy_multiplier = 3.0 if open else 0.6
	# Echoes flicker like corrupted frames; a hit makes it jump.
	var jitter := (0.25 if fposmod(t, 1.7) < 0.06 else 0.0) + _hurt * 0.4
	_model.position = Vector3(randf_range(-jitter, jitter), HEIGHT + sin(t * 2.0) * 0.12, 0.0)
	_ring.show_at(body, t)


func flash() -> void:
	_hurt = 1.0


func _build() -> void:
	add_child(_model)
	var shard := SphereMesh.new()
	shard.radial_segments = 5
	shard.rings = 2
	var rock := ArtKit.material(ROCK, 0.95, 0.0, 0.0, 0.7)
	# [position, scale, tilt]
	for p: Array in [
			[Vector3(0, 0, -0.3), Vector3(1.8, 2.4, 1.0), 0.0],
			[Vector3(-0.9, 0.5, 0), Vector3(0.7, 1.7, 0.6), 0.6],
			[Vector3(0.9, 0.5, 0), Vector3(0.7, 1.7, 0.6), -0.6],
			[Vector3(-0.6, -0.9, 0), Vector3(0.6, 1.2, 0.6), -0.4],
			[Vector3(0.6, -0.9, 0), Vector3(0.6, 1.2, 0.6), 0.4]]:
		var mi := ArtKit.part(shard, rock, p[0])
		mi.scale = p[1]
		mi.rotation.z = p[2]
		_model.add_child(mi)
	_core_mat = ArtKit.material(CORE, 0.3, 0.0, 0.6)
	var core := ArtKit.part(ArtKit.sphere(0.38, 0.76, 12), _core_mat, Vector3(0, 0.1, 0.35))
	_model.add_child(core)
	_ring.position = Vector3(0, HEIGHT, 0.8)
	add_child(_ring)
