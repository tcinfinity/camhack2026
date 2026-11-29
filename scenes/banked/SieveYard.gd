class_name SieveYard
extends Node3D
## The yard behind the "Back safe" page, made of the surface run's own pieces so
## every Mars scene shares one look: its ground (track, dunes, craters, canyon
## walls), dressing, layered horizon, drifting dust and the Mk IV sun, with the
## base's buildings standing on it. The track runs away down -Z towards the sun.
## Add to the tree, then call setup() and, once the camera exists, add_air().
## Owner: D.

const GROUND_FROM_M := -20.0  # along -Z: from behind the camera ...
const GROUND_TO_M := 220.0    # ... to past where the haze closes
const STONES := 90
## [building, tier, sideways x, metres ahead]
const BUILDINGS := [
	["command_hab", 2, -21.0, 48.0],
	["refinery", 2, 17.0, 40.0],
	["water_plant", 2, -34.0, 40.0],
	["comms_array", 2, 27.0, 58.0],
	["return_launcher", 1, -30.0, 80.0],
]

var env: MarsEnvironment
var _level := RunLevel.new()  # flat: only its name and heights are used
var _drop := 0.0              # the ground's y below the run's own


## `rest` is a point that must stand on the ground, at height `rest.y`.
func setup(rest: Vector3) -> void:
	env = MarsEnvironment.new()
	add_child(env)
	env.apply_tier(Tuning.CAMERA_TIERS.size())  # full feed quality
	_level.name = "sieve_yard"
	RunTerrain.warm_up()
	_drop = rest.y - RunTerrain.height(_level, rest.x, -rest.z)
	var ground := RunRoad.build(GROUND_FROM_M, GROUND_TO_M, _level)
	ground.position.y = _drop
	add_child(ground)
	var dressing := RunDressing.new()
	dressing.position.y = _drop
	add_child(dressing)
	dressing.build(_level, 0.0, GROUND_TO_M * 0.6)
	_add_buildings()
	_add_stones()


## The far ridges and the drifting dust, both placed round `camera`.
func add_air(camera: Camera3D) -> void:
	var horizon := RunHorizon.new()
	add_child(horizon)
	horizon.follow(camera.position, _drop)
	horizon._tint(env.tier)  # the page's tier, whatever the rover's camera is
	var air := RunAtmosphere.new()
	add_child(air)
	air.set("ground_y", _drop)  # where the Ultra quality's low dust skims
	air.setup(env, camera)


## Ground height at (x, z).
func height(x: float, z: float) -> float:
	return _drop + RunTerrain.height(_level, x, -z)


func _add_buildings() -> void:
	for b: Array in BUILDINGS:
		var building := BaseArt.building(b[0], b[1])
		var x: float = b[2]
		var z: float = -b[3]
		building.position = Vector3(x, height(x, z) - 0.15, z)
		add_child(building)


func _add_stones() -> void:
	var lump := ArtKit.sphere(1.0, 1.6, 9)
	var stone := BankedScene._faceted(lump, 0.5)
	var mat := ArtKit.material(ArtKit.BOULDER, 0.95, 0.0, 0.0, 0.25)
	for i in STONES:
		var away := 4.2 + 26.0 * BankedScene._noise(i, 7)
		var angle := TAU * BankedScene._noise(i, 8)
		var size := 0.05 + 0.3 * BankedScene._noise(i, 9) * BankedScene._noise(i, 10)
		var x := cos(angle) * away
		var z := sin(angle) * away
		var piece := ArtKit.part(stone, mat, Vector3(x, height(x, z) + size * 0.2, z))
		piece.scale = Vector3(size, size * 0.8, size * 1.2)
		piece.rotation.y = TAU * BankedScene._noise(i, 11)
		add_child(piece)
