extends "res://tests/TestCase.gd"
## CB-003 §2.2: the command marker jumps to the patch exit and the command says
## WAITING FOR GRIP, whether the feed is live or as late as the commands.

const DELAY := 1.5
const SPEED := 12.0


func after() -> void:
	Tuning.FEED_DELAY = 0.0


## Markers for one command sent while the rover on screen is at `shown`. It
## lands v * (d + FEED_DELAY) further on.
func _land(shown: float, f: float, cmd: Dictionary) -> Dictionary:
	var markers := IceMarkers.new()
	markers.ice = IceTrack.new([{"lane": 1, "at": 30.0, "length": 18.0}])
	var rover := IceRover.new()
	rover.distance = shown
	rover.speed = SPEED
	markers._sent.append({"id": 1, "cmd": cmd, "arrive_at": DELAY + f})
	var out: Dictionary = markers.predict(rover.get_true_state(), 0.0)[1]
	markers.free()
	return out


func test_a_command_landing_on_ice_is_marked_at_the_exit() -> void:
	for f: float in [0.0, DELAY]:
		Tuning.FEED_DELAY = f
		var landing := SPEED * (DELAY + f)
		var cmd := {"type": "lane_left"}
		var mark := _land(35.0 - landing, f, cmd)
		check_near(float(mark["distance"]), 48.0, 0.001, "f=%.1f: the exit" % f)
		check_eq(cmd.get("label"), IceMarkers.WAITING, "chip")


func test_a_command_landing_on_dry_road_is_marked_where_it_lands() -> void:
	for f: float in [0.0, DELAY]:
		Tuning.FEED_DELAY = f
		var cmd := {"type": "lane_left", "label": IceMarkers.WAITING}
		var mark := _land(60.0, f, cmd)
		check_near(float(mark["distance"]), 60.0 + SPEED * (DELAY + f), 0.05, "f=%.1f" % f)
		check(not cmd.has("label"), "no longer waiting")
