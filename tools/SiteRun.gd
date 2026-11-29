extends Node
## One prospecting run on a chosen site with the soak's pilot at the wheel, for
## tools/media.sh. Owner: release-media.
##
## Run:  tools/godot.sh --path . res://tools/SiteRun.tscn -- --autoplay
##       --run-kind=prospect --site=polar_rim [--run-seed=<n>]

const RUN := preload("res://missions/run/Run.tscn")
const CAMERA_TIER := 3   # the clips show the terrain, not the starter camera


func _ready() -> void:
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
