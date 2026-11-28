class_name RunTerrain
extends RefCounted
## The ground surface as pure functions of (x, distance along the road): height
## and colour. RunRoad meshes it; anything that sits on the road (lane guides,
## markers, the drawn rover) reads the same height so nothing floats or sinks.
##
## CB-001 §3: a packed-dirt track, about ±8 cm of bumps, darker tyre ruts on
## each lane's wheel lines, lighter dust drifts crossing it and a soft irregular
## edge. The bumps are visual only: the TRUE rover never sees them, so they
## cannot change lane, speed or hull.

const DIRT := Color("94603f")
const RUT := Color("6f452c")
const DUST := Color("b37552")
const GROUND_DARK := Color("a3542f")
const GROUND_LIGHT := Color("c4683e")
const RUT_DEPTH_M := 0.03
const RUT_HALF_WIDTH_M := 0.22
const EDGE_BLEND_M := 0.9      # the road fades into the ground over this width
const EDGE_WANDER_M := 0.6     # the edge wanders in and out by up to this much

static var _bumps: FastNoiseLite
static var _dust: FastNoiseLite
static var _edge: FastNoiseLite
static var _ground: FastNoiseLite


## Height of the ground at sideways `x`, `d` metres along the road.
static func height(level: RunLevel, x: float, d: float) -> float:
	return level.height_at(d) + bump(x, d)


## The bump and rut offset (metres) on top of the authored road profile.
static func bump(x: float, d: float) -> float:
	_init_noise()
	var h := Tuning.RUN_BUMP_M * _bumps.get_noise_2d(x, d)
	return h - RUT_DEPTH_M * rut(x) * road_share(x, d)


## 1 on a wheel line, 0 between them.
static func rut(x: float) -> float:
	var best := 0.0
	for lane in Tuning.RUN_LANES:
		var c := RunRover.lane_x(lane)
		for w: float in [c - Tuning.RUN_WHEEL_X, c + Tuning.RUN_WHEEL_X]:
			best = maxf(best, 1.0 - smoothstep(RUT_HALF_WIDTH_M * 0.4, RUT_HALF_WIDTH_M, absf(x - w)))
	return best


## 1 on the track, 0 on the open ground, with a soft wandering edge between.
static func road_share(x: float, d: float) -> float:
	_init_noise()
	var half := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5
	var edge := half + 0.3 + EDGE_WANDER_M * _edge.get_noise_1d(d * (1.0 if x > 0.0 else -1.0))
	return 1.0 - smoothstep(edge - EDGE_BLEND_M * 0.5, edge + EDGE_BLEND_M * 0.5, absf(x))


static func colour(x: float, d: float) -> Color:
	_init_noise()
	var road := DIRT.lerp(RUT, rut(x) * 0.45)   # shallow: ruts must not read as painted lines
	var drift := smoothstep(0.2, 0.55, _dust.get_noise_2d(x * 0.35, d))   # drifts lie across the road
	road = road.lerp(DUST, drift * 0.7)
	var ground := GROUND_DARK.lerp(GROUND_LIGHT, 0.5 + 0.5 * _ground.get_noise_2d(x, d))
	return ground.lerp(road, road_share(x, d))


static func _init_noise() -> void:
	if _bumps != null:
		return
	_bumps = _noise(11, 0.35)      # features about 3 m across
	_dust = _noise(23, 0.025)      # drifts tens of metres apart
	_dust.fractal_octaves = 2
	_edge = _noise(37, 0.08)
	_ground = _noise(41, 0.04)


static func _noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_octaves = 1
	return n
