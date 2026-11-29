extends "res://tests/TestCase.gd"
## Playtest fixes: one hazard box per object (never over an empty lane), and a
## success sound of its own for banking at an uplink pad.

var course: RunCourse


func before() -> void:
	course = RunCourse.new()
	tree.root.add_child(course)


func after() -> void:
	course.free()
	HUD.clear()
	RunState.active = false


func test_a_rock_in_two_lanes_gets_a_box_over_each_and_none_between() -> void:
	for lanes: Array in [[0, 2], [0, 1], [1, 2]]:
		var boxes := _boxes({"type": "rock", "lanes": lanes, "at": 30.0})
		check_eq(boxes.size(), 2, "lanes %s: two boxes" % [lanes])
		for i in mini(boxes.size(), 2):
			var node: Node3D = boxes[i]["node"]
			check_near(node.global_position.x, RunRover.lane_x(lanes[i]), 0.01, "over its lane")
			check(boxes[i]["size"].x < Tuning.RUN_LANE_WIDTH, "no wider than the lane")
			check_near(node.global_position.y, boxes[i]["size"].y * 0.5, 0.01,
				"round the rock, not half under the road")
			check_eq(boxes[i]["label"], "ROCK · LANE %d" % (lanes[i] + 1), "names its lane")


func test_a_crack_across_the_whole_road_is_one_box_over_all_of_it() -> void:
	var boxes := _boxes({"type": "lava", "lanes": [0, 1, 2], "at": 30.0})
	check_eq(boxes.size(), 1, "one object, one box")
	check_near((boxes[0]["node"] as Node3D).global_position.x, 0.0, 0.01, "centred on the road")
	check(boxes[0]["size"].x > 2.0 * Tuning.RUN_LANE_WIDTH, "spans the outer lanes")
	check_eq(boxes[0]["label"], "RIDGE · JUMP", "says to jump")


func test_the_jump_hazard_is_a_rock_ridge_except_on_volcanic_ground() -> void:
	for molten: bool in [false, true]:
		course.prune(INF)
		course.molten = molten
		course.build(RunLevel.endless("ridge"), INF)
		course.add_entries([{"type": "lava", "lanes": [0, 1, 2], "at": 30.0}])
		var item: Dictionary = course.items[-1]
		var piece: Node3D = item["view"].get_child(0)
		check_eq(piece.scene_file_path,
			"res://art/lava_crack.tscn" if molten else "res://art/rock_ridge.tscn")
		check_eq(RunCourse.label(item), "LAVA CRACK · JUMP" if molten else "RIDGE · JUMP")


func test_every_box_is_tracked_and_released() -> void:
	var before_count: int = HUD._tracker.count()
	_boxes({"type": "rock", "lanes": [0, 2], "at": 30.0})
	course.update_view(0.0)
	check_eq(HUD._tracker.count(), before_count + 2, "two brackets on the HUD")
	course.update_view(31.0)
	check_eq(HUD._tracker.count(), before_count, "released once passed")


func test_banking_at_a_pad_has_its_own_rising_sound() -> void:
	check_eq(RunCargo.BANKED_SFX, "uplink", "not the upload buzz or the alarm")
	var wav: AudioStreamWAV = Audio._sfx_stream("uplink")
	check(wav != null, "synthesised")
	if wav == null:
		return
	var seconds := wav.data.size() / 2.0 / wav.mix_rate
	check(seconds > 0.2 and seconds < 0.6, "short: %.2f s" % seconds)
	check(_pitch(wav, 0.65, 0.9) > 1.3 * _pitch(wav, 0.05, 0.25), "rising")


## Builds a level holding just this hazard and returns its HUD boxes.
func _boxes(hazard: Dictionary) -> Array[Dictionary]:
	var level := RunLevel.endless("test")
	level.append_chunk({"slope": 0.0, "length": 100.0, "hazards": [hazard]})
	course.free()
	course = RunCourse.new()
	tree.root.add_child(course)
	course.build(level, INF)
	return course.boxes(course.items[0])


## Zero crossings per sample over a share of the clip.
func _pitch(wav: AudioStreamWAV, from: float, to: float) -> float:
	var n := wav.data.size() / 2
	var crossings := 0
	for i in range(int(n * from) + 1, int(n * to)):
		if (wav.data.decode_s16(i * 2) >= 0) != (wav.data.decode_s16(i * 2 - 2) >= 0):
			crossings += 1
	return crossings / (n * (to - from))
