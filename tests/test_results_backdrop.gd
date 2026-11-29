extends "res://tests/TestCase.gd"
## The yard behind the "Back safe" page: the surface run's ground, horizon, dust
## and light, so every Mars scene shares one look.

var _screen: ResultsScreen
var _economy := {}


func before() -> void:
	_economy = Economy.to_dict()


func after() -> void:
	_screen.free()
	Economy.from_dict(_economy)


func _open(kind: String) -> BankedScene:
	_screen = load("res://scenes/Results.tscn").instantiate()
	_screen.result = {"reason": "returned", "kind": kind, "site_id": "deep_canyon",
			"banked": 0 if kind == "chase" else 20}
	tree.root.add_child(_screen)
	return _screen.scene


func _ground(scene: BankedScene) -> MeshInstance3D:
	return scene.find_child("Road", true, false) as MeshInstance3D


func test_after_a_run_the_yard_has_the_runs_ground_horizon_dust_and_light() -> void:
	_check_mars_look(_open("prospect"))


func test_after_the_chase_too() -> void:
	_check_mars_look(_open("chase"))


func _check_mars_look(scene: BankedScene) -> void:
	var ground := _ground(scene)
	check(ground != null, "the run's ground")
	if ground == null:
		return
	check_eq((ground.material_override as ShaderMaterial).shader, RunRoad.SHADER, "the run's shader")
	check(ground.mesh.get_aabb().size.y > 10.0, "dunes and canyon walls, not a slab")
	check(scene.find_children("*", "RunHorizon", true, false).size() == 1, "layered ridges")
	check(scene.find_children("*", "RunAtmosphere", true, false).size() == 1, "drifting dust")
	var air: MarsEnvironment = scene.find_children("*", "MarsEnvironment", true, false)[0]
	check_eq(air.tier, 4, "the full feed's light")


func test_the_hopper_stands_on_the_ground() -> void:
	var scene := _open("prospect")
	var ground := _ground(scene)
	if ground == null:
		check(false, "no ground")
		return
	var at := BankedScene.HOPPER.rotated(Vector3.UP, BankedScene.SET_YAW)
	var level := RunLevel.new()
	var under := ground.position.y + RunTerrain.height(level, at.x, -at.z)
	check_near(under, BankedScene.GROUND_Y, 0.01, "neither buried nor floating")
