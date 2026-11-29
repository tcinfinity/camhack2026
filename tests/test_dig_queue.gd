extends "res://tests/TestCase.gd"
## The dig's commands in flight sit in the right-hand column (docs/design/12, 13),
## clear of the layer stack, the tile key and the rover's numbers; a dig left running
## goes back to the hub.

const SCENE := "res://missions/dig/Dig.tscn"
## In the 1600-wide HUD space: where the column starts, and the ROVER block.
const COLUMN_X := 1150.0  # the map ends at 1140
const ROVER := Rect2(1204, 674, 348, 132)

var mission: Node
var _snap := {}


func before() -> void:
	_snap = SaveGame.snapshot()
	Link.auto_step = false
	GameState.reset()
	GameState.story = {}
	GameState.buildings = {"sensor_mast": 1}
	GameState.sites["deep_canyon"].erase("dig")
	mission = load(SCENE).instantiate()
	tree.root.add_child(mission)


func after() -> void:
	mission.free()
	if RunState.active:
		RunState.finish("returned")
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true
	SaveGame.restore(_snap)


func _send(n: int) -> Control:
	for i in n:
		mission.send("east")
	for frame in 3:
		await tree.process_frame
	return mission.controls().queue


func test_the_shared_queue_is_out_of_the_way_in_a_dig() -> void:
	await _send(8)
	check(not HUD._queue.visible, "it would cover the layer stack")
	HUD.set_mode("run")
	check(HUD._queue.visible, "and is back elsewhere")


func test_manual_lists_the_commands_under_the_keys_and_counts_the_rest() -> void:
	var queue: Control = await _send(8)
	check_eq(queue.rows().size(), 4)
	check_eq(queue.rows()[0]["text"], "Move east")
	check_eq(queue.rows()[0]["word"], "SENT")
	check_eq(queue.more(), 4)
	var box := queue.get_global_rect()
	var keys: Rect2 = mission.controls()._manual.get_global_rect()
	var abort: Rect2 = mission.controls()._shared.get_global_rect()
	check(box.position.x >= COLUMN_X, "in the column: %s" % box)
	check(box.position.y >= keys.end.y and box.end.y <= abort.position.y, "between keys and ABORT: %s %s %s" % [keys, box, abort])
	check(abort.end.y <= ROVER.position.y, "above ROVER: %s" % abort)


func test_program_mode_lists_them_under_the_rover_numbers() -> void:
	mission.controls().set_mode("program")
	var queue: Control = await _send(8)
	check_eq(queue.rows().size(), 2)
	check_eq(queue.more(), 6)
	var box := queue.get_global_rect()
	check(box.position.x >= COLUMN_X and not box.intersects(ROVER), str(box))
	check(box.end.y <= 900.0, "on screen at 16:9: %s" % box)
	var editor: Rect2 = mission.editor().get_global_rect()
	var abort: Rect2 = mission.controls()._shared.get_global_rect()
	check(editor.end.y <= abort.position.y and abort.end.y <= ROVER.position.y, "%s %s" % [editor, abort])


func test_a_dig_left_running_goes_back_to_the_hub() -> void:
	var main: Node = load("res://Main.gd").new()
	var results := GameState.results
	GameState.results = {"dig": {"background": true, "ore": 0}}
	check_eq(main._after("dig"), "globe")
	GameState.results = {"dig": {"background": true, "ore": 3}}
	check_eq(main._after("dig"), "results:dig", "what was banked is still paid there")
	GameState.results = {"dig": {"background": false, "ore": 0}}
	check_eq(main._after("dig"), "results:dig")
	GameState.results = results
	main.free()
