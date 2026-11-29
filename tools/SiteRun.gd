extends Node
## One prospecting run on a chosen site with the soak's pilot at the wheel, for
## tools/media.sh. Owner: release-media.
##
## Run:  tools/godot.sh --path . res://tools/SiteRun.tscn -- --autoplay
##       --run-kind=prospect --site=polar_rim [--run-seed=<n>] [--fire]
## --fire fits the rover cannon and presses F every few seconds.

const RUN := preload("res://missions/run/Run.tscn")
const CAMERA_TIER := 3   # the clips show the terrain, not the starter camera
const FIRE_EVERY_S := 3.5
const Hints := preload("res://tools/HideHints.gd")


func _ready() -> void:
	add_child(Hints.new())
	var armed := GameState.has_arg("--fire")
	if armed:
		GameState.buildings["armoury"] = 1
		StoryDirector.set_flag("unlocked_armoury")
		Loadout.restore_garage({"chassis": ["pathfinder"], "modules": ["rover_cannon"]})
		Loadout.from_dict({"chassis": "pathfinder", "modules": ["rover_cannon"]})
		GameState.story["taught_fire"] = true
	var mission: Mission = RUN.instantiate()
	mission.finished.connect(func(result: Dictionary) -> void:
		print("SITE RUN ended %s" % JSON.stringify(result))
		get_tree().quit(), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	add_child(mission)
	GameState.camera_tier = CAMERA_TIER
	var pilot := DemoPilot.new()
	pilot.mission = mission
	pilot.kind = "run"
	mission.add_child(pilot)
	print("SITE RUN %s" % RunState.site_id)
	while armed:
		await get_tree().create_timer(FIRE_EVERY_S, false).timeout
		if is_instance_valid(mission) and not Link.displayed_state().is_empty():
			mission._cannon.press(Link.displayed_state())
