class_name RunTerrain
extends RefCounted
## The ground surface as pure functions of (x, distance along the road): height
## and colour. RunRoad meshes it; anything that sits on the road (lane guides,
## markers, the drawn rover) reads the same height so nothing floats or sinks.
##
## CB-001 §3: a packed-dirt track, about ±8 cm of bumps, darker tyre ruts on
## each lane's wheel lines, lighter dust drifts crossing it and a soft irregular
## edge. Beyond the road: gentle dunes, then terraced canyon walls with strata.
## All of it is visual only: the TRUE rover never sees it, so it cannot change
## lane, speed or hull (the authored slopes still come from the level).

const DIRT := Color("94603f")
const RUT := Color("6f452c")
const DUST := Color("b37552")
const GROUND_DARK := Color("a3542f")
const GROUND_LIGHT := Color("c4683e")
const RUT_DEPTH_M := 0.03
const RUT_HALF_WIDTH_M := 0.22
const EDGE_BLEND_M := 0.9      # the road fades into the ground over this width
const EDGE_WANDER_M := 0.6     # the edge wanders in and out by up to this much
const STRATA: Array[Color] = [Color("b8673d"), Color("9c4d2c"), Color("c97b4b"), Color("8c4329"),
	Color("ad5c36")]

static var _bumps: FastNoiseLite
static var _dust: FastNoiseLite
static var _edge: FastNoiseLite
static var _ground: FastNoiseLite
static var _dunes: FastNoiseLite
static var _walls: FastNoiseLite


## Height of the ground at sideways `x`, `d` metres along the road.
static func height(level: RunLevel, x: float, d: float) -> float:
	return level.height_at(d) + bump(x, d) + dune(x, d) + wall(x, d)


## Gentle dunes, flat near the road (crates and the Solkin stand there).
static func dune(x: float, d: float) -> float:
	_init_noise()
	var ramp := smoothstep(Tuning.RUN_DUNE_FROM_X, Tuning.RUN_DUNE_FROM_X + 15.0, absf(x))
	return Tuning.RUN_DUNE_M * (0.5 + 0.5 * _dunes.get_noise_2d(x, d)) * ramp


## Terraced canyon wall: flat ledges with steep risers, starting at a wandering
## distance from the road on each side.
static func wall(x: float, d: float) -> float:
	return _terrace(absf(x), wall_foot(d, x > 0.0))


## Where the canyon wall starts (|x|) at distance d on the right or left side.
static func wall_foot(d: float, right: bool) -> float:
	_init_noise()
	return Tuning.RUN_WALL_X + Tuning.RUN_WALL_WANDER_M * _walls.get_noise_1d(d + (0.0 if right else 700.0))


static func _terrace(ax: float, foot: float) -> float:
	var rise := (ax - foot) * Tuning.RUN_WALL_RISE
	if rise <= 0.0:
		return 0.0
	var step := Tuning.RUN_TERRACE_M
	var k := rise / step
	return minf((floorf(k) + smoothstep(0.55, 1.0, k - floorf(k))) * step, Tuning.RUN_WALL_MAX_M)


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
	return _share(absf(x), edge(d, x > 0.0))


## The track's (wandering) edge |x| at distance d on the right or left side.
static func edge(d: float, right: bool) -> float:
	_init_noise()
	var half := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5
	return half + 0.3 + EDGE_WANDER_M * _edge.get_noise_1d(d * (1.0 if right else -1.0))


static func _share(ax: float, edge_x: float) -> float:
	return 1.0 - smoothstep(edge_x - EDGE_BLEND_M * 0.5, edge_x + EDGE_BLEND_M * 0.5, ax)


static func colour(x: float, d: float) -> Color:
	_init_noise()
	var road := DIRT.lerp(RUT, rut(x) * 0.45)   # shallow: ruts must not read as painted lines
	var drift := smoothstep(0.2, 0.55, _dust.get_noise_2d(x * 0.35, d))   # drifts lie across the road
	road = road.lerp(DUST, drift * 0.7)
	var ground := GROUND_DARK.lerp(GROUND_LIGHT, 0.5 + 0.5 * _ground.get_noise_2d(x, d))
	var w := wall(x, d)
	if w > 0.0:
		# strata: bands by height, a little wavy along the canyon
		var band := floori((w + 0.6 * _ground.get_noise_1d(d * 0.5)) / Tuning.RUN_STRATA_M)
		ground = ground.lerp(STRATA[posmod(band, STRATA.size())], smoothstep(0.0, 2.0, w))
	return ground.lerp(road, road_share(x, d))


## Fast path for meshing: heights and colours of one grid row at distance d,
## written to `heights` / `colours` from index `at`. Per-column and per-row terms
## are computed once; the result matches height() and colour() exactly.
## `ruts` is rut(x) per column (it depends on x only). Thread-safe once
## warm_up() has run on the main thread.
static func fill_row(level: RunLevel, d: float, xs: PackedFloat32Array,
		ruts: PackedFloat32Array, heights: PackedFloat32Array, colours: PackedColorArray,
		at: int) -> void:
	var base := level.height_at(d)
	var edges := [edge(d, false), edge(d, true)]
	var feet := [wall_foot(d, false), wall_foot(d, true)]
	var wave := 0.6 * _ground.get_noise_1d(d * 0.5)
	for c in xs.size():
		var x := xs[c]
		var ax := absf(x)
		var side := 1 if x > 0.0 else 0
		var share := _share(ax, edges[side])
		var h := Tuning.RUN_BUMP_M * _bumps.get_noise_2d(x, d) - RUT_DEPTH_M * ruts[c] * share
		if ax > Tuning.RUN_DUNE_FROM_X:
			h += dune(x, d)
		var w := _terrace(ax, feet[side])
		h += w
		var col := GROUND_DARK.lerp(GROUND_LIGHT, 0.5 + 0.5 * _ground.get_noise_2d(x, d))
		if w > 0.0:
			var band := floori((w + wave) / Tuning.RUN_STRATA_M)
			col = col.lerp(STRATA[posmod(band, STRATA.size())], smoothstep(0.0, 2.0, w))
		if share > 0.0:
			var road := DIRT.lerp(RUT, ruts[c] * 0.45)
			var drift := smoothstep(0.2, 0.55, _dust.get_noise_2d(x * 0.35, d))
			col = col.lerp(road.lerp(DUST, drift * 0.7), share)
		heights[at + c] = base + h
		colours[at + c] = col


## Creates the noise generators. Call on the main thread before meshing on workers.
static func warm_up() -> void:
	_init_noise()


static func _init_noise() -> void:
	if _bumps != null:
		return
	_bumps = _noise(11, 0.35)      # features about 3 m across
	_dust = _noise(23, 0.025)      # drifts tens of metres apart
	_dust.fractal_octaves = 2
	_edge = _noise(37, 0.08)
	_ground = _noise(41, 0.04)
	_dunes = _noise(53, 0.012)
	_dunes.fractal_octaves = 2
	_walls = _noise(67, 0.006)


static func _noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_octaves = 1
	return n
