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
##
## Beyond the track: impact craters with raised rims and light ejecta, darker
## basalt patches, sun-bleached dune crests and desert-varnish streaks down the
## canyon walls; loose gravel along the track edge. Finer detail (pebbles,
## grain, wind ripples, tyre tread) is drawn per pixel by run_ground.gdshader.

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
const BASALT := Color("8f4a2d")     # darker rocky patches on the open ground
const CREST := Color("c97c50")      # sun-bleached dust on dune crests
const GRAVEL := Color("7d4c33")     # loose stones pushed to the track edge
const CRATER_FLOOR := Color("7a3f27")
const EJECTA := Color("c97c50")
const VARNISH := Color("6e3220")    # dark streaks running down the canyon walls
## Craters: at most one per cell of the open ground on each side of the road.
const CRATER_CELL_D := 26.0
const CRATER_CELL_X := 12.0
const CRATER_FROM_X := 11.5         # no crater rim comes closer to the road than this
const CRATER_TO_X := 44.0
const CRATER_CHANCE := 0.5

static var _bumps: FastNoiseLite
static var _dust: FastNoiseLite
static var _edge: FastNoiseLite
static var _ground: FastNoiseLite
static var _dunes: FastNoiseLite
static var _walls: FastNoiseLite
static var _patch: FastNoiseLite
static var _streaks: FastNoiseLite


## Height of the ground at sideways `x`, `d` metres along the road.
static func height(level: RunLevel, x: float, d: float) -> float:
	return level.height_at(d) + bump(x, d) + dune(x, d) + wall(x, d) + crater(x, d).x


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


## Impact craters on the open ground beside the road: Vector2(height offset,
## tint), tint < 0 on the dark floor and > 0 on the light ejecta rim. Pure and
## thread-safe (hashes, no state). Exactly zero within 9 m of the road centre.
static func crater(x: float, d: float) -> Vector2:
	var ax := absf(x)
	if ax <= 9.0 or ax > CRATER_TO_X + 12.0:
		return Vector2.ZERO
	var side := 1 if x > 0.0 else 0
	var cd := floori(d / CRATER_CELL_D)
	var cx := floori(ax / CRATER_CELL_X)
	var out := Vector2.ZERO
	for i in range(-1, 2):
		for j in range(-1, 2):
			var c := _crater_cell(cd + i, cx + j, side)
			if c.z <= 0.0:
				continue
			var r := Vector2(ax - c.y, d - c.x).length() / c.z
			if r >= 1.9:
				continue
			var depth := c.z * 0.16
			var rim := exp(-pow((r - 1.0) / 0.28, 2.0))
			var inside := 1.0 if r < 1.0 else 0.0
			out.x += depth * ((r * r - 1.0) * inside + 0.45 * rim)
			out.y += rim * 0.8 - (1.0 - r) * 0.9 * inside
	return out * smoothstep(9.0, 11.0, ax)


## Vector3(centre d, centre |x|, radius) of the crater in a cell; radius 0 if none.
static func _crater_cell(cd: int, cx: int, side: int) -> Vector3:
	if _hash(cd, cx, side, 0) > CRATER_CHANCE:
		return Vector3.ZERO
	var radius := 2.2 + 4.8 * pow(_hash(cd, cx, side, 1), 2.0)
	var cxm := (cx + 0.15 + 0.7 * _hash(cd, cx, side, 2)) * CRATER_CELL_X
	if cxm - 1.6 * radius < CRATER_FROM_X or cxm > CRATER_TO_X:
		return Vector3.ZERO
	var cdm := (cd + 0.15 + 0.7 * _hash(cd, cx, side, 3)) * CRATER_CELL_D
	return Vector3(cdm, cxm, radius)


## Deterministic hash of four ints to [0, 1].
static func _hash(a: int, b: int, c: int, k: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (k * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0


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
	var ax := absf(x)
	var wave := 0.6 * _ground.get_noise_1d(d * 0.5)
	var col := _ground_colour(x, d, ax, wall(x, d), wave, dune(x, d), crater(x, d).y)
	return _with_road(col, x, d, rut(x), road_share(x, d))


## Open ground: base noise, basalt patches, dune crests, craters and walls.
static func _ground_colour(x: float, d: float, ax: float, w: float, wave: float,
		dune_h: float, crater_tint: float) -> Color:
	var col := GROUND_DARK.lerp(GROUND_LIGHT, 0.5 + 0.5 * _ground.get_noise_2d(x, d))
	col = col.lerp(BASALT, smoothstep(0.15, 0.6, _patch.get_noise_2d(x, d)) * 0.75)
	if ax > Tuning.RUN_DUNE_FROM_X:
		col = col.lerp(CREST, clampf(dune_h / Tuning.RUN_DUNE_M - 0.45, 0.0, 0.5))
	if crater_tint > 0.0:
		col = col.lerp(EJECTA, minf(crater_tint, 0.7))
	elif crater_tint < 0.0:
		col = col.lerp(CRATER_FLOOR, minf(-crater_tint, 0.8))
	if w > 0.0:
		# strata: bands by height, a little wavy along the canyon
		var band := floori((w + wave) / Tuning.RUN_STRATA_M)
		col = col.lerp(STRATA[posmod(band, STRATA.size())], smoothstep(0.0, 2.0, w))
		# desert varnish: dark streaks running down the face
		var streak := smoothstep(0.25, 0.7, _streaks.get_noise_2d(d, 50.0 if x > 0.0 else 0.0))
		col = col.lerp(VARNISH, streak * smoothstep(1.0, 6.0, w) * 0.45)
	return col


## The track over the ground: dirt, shallow ruts, dust drifts and loose gravel
## along the soft edge, blended in by `share` (road_share).
static func _with_road(col: Color, x: float, d: float, rut_k: float, share: float) -> Color:
	if share <= 0.0:
		return col
	var road := DIRT.lerp(RUT, rut_k * 0.45)   # shallow: ruts must not read as painted lines
	var drift := smoothstep(0.2, 0.55, _dust.get_noise_2d(x * 0.35, d))   # drifts lie across the road
	road = road.lerp(DUST, drift * 0.7)
	var edge_band := share * (1.0 - share) * 4.0   # 1 halfway across the soft edge
	road = road.lerp(GRAVEL, edge_band * (0.35 + 0.35 * _patch.get_noise_2d(x * 3.0, d * 3.0)))
	return col.lerp(road, share)


## Fast path for meshing: heights and colours of one grid row at distance d,
## written to `heights` / `colours` from index `at`. Per-column and per-row terms
## are computed once; the result matches height() and colour() exactly.
## `ruts` is rut(x) per column (it depends on x only). If `shares` is not
## empty, road_share() goes into it too. Thread-safe once warm_up() has run on
## the main thread.
static func fill_row(level: RunLevel, d: float, xs: PackedFloat32Array,
		ruts: PackedFloat32Array, heights: PackedFloat32Array, colours: PackedColorArray,
		at: int, shares := PackedFloat32Array()) -> void:
	var base := level.height_at(d)
	var edges := [edge(d, false), edge(d, true)]
	var feet := [wall_foot(d, false), wall_foot(d, true)]
	var wave := 0.6 * _ground.get_noise_1d(d * 0.5)
	var want_shares := shares.size() > 0
	for c in xs.size():
		var x := xs[c]
		var ax := absf(x)
		var side := 1 if x > 0.0 else 0
		var share := _share(ax, edges[side])
		var h := Tuning.RUN_BUMP_M * _bumps.get_noise_2d(x, d) - RUT_DEPTH_M * ruts[c] * share
		var dune_h := 0.0
		if ax > Tuning.RUN_DUNE_FROM_X:
			dune_h = dune(x, d)
		var w := _terrace(ax, feet[side])
		var cr := crater(x, d)
		heights[at + c] = base + h + dune_h + w + cr.x
		colours[at + c] = _with_road(_ground_colour(x, d, ax, w, wave, dune_h, cr.y), x, d,
			ruts[c], share)
		if want_shares:
			shares[at + c] = share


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
	_patch = _noise(79, 0.05)
	_patch.fractal_octaves = 2
	_streaks = _noise(83, 0.35)


static func _noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_octaves = 1
	return n
