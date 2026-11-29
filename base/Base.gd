extends Control
## The hub's BASE view (CB-003 §1.1): the diorama through the camera feed at the
## player's current camera tier. Owner: WS-1.
##
## Run alone: tools/godot.sh --path . res://base/Base.tscn
## Capture:   ... -- --capture=out/base.png --capture-after=3 [--camera-tier=4]
##            [--base-state=reference|all3|empty]

const World := preload("res://base/BaseWorld.gd")
## Stand-alone set-ups: id -> [built tier, under construction]. "reference" is
## docs/design/11-base-hub-mk4.png.
const SAMPLES := {
	"reference": {"command_hab": [2, false], "comms_array": [2, false], "water_plant": [2, false],
		"return_launcher": [1, false], "optics_lab": [1, false], "sensor_mast": [2, false],
		"workshop": [1, false], "refinery": [1, false], "greenhouse": [1, false], "armoury": [0, true]},
	"empty": {"command_hab": [1, false], "comms_array": [1, false]},
}

var feed: FeedView
var world: World


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	feed = FeedView.new()
	add_child(feed)
	world = World.new()
	feed.world.add_child(world)
	if get_tree().current_scene == self:
		_standalone()


func _exit_tree() -> void:
	HUD.clear()


func _standalone() -> void:
	HUD.set_mode("")
	if not GameState.has_arg("--camera-tier"):
		GameState.camera_tier = 4
	var sample := GameState.arg_value("--base-state", "reference")
	if sample == "all3":
		for id: String in BaseArt.PLOTS:
			world.set_building(id, 1 if id == "greenhouse" else 3, false)
		return
	var states: Dictionary = SAMPLES.get(sample, {})
	for id: String in states:
		world.set_building(id, states[id][0], states[id][1])
