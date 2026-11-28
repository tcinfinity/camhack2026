extends "res://tests/TestCase.gd"
## CB-002 §1.3 HUD.teach: pause-and-teach.

class Craft:
	extends RefCounted

	func get_true_state() -> Dictionary:
		return {"position": Vector3.ZERO}


## Stands in for anything a mission simulates.
class Ticker:
	extends Node
	var ticks := 0
	var presses := 0

	func _process(_delta: float) -> void:
		ticks += 1

	func _physics_process(_delta: float) -> void:
		ticks += 1

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action("primary"):
			presses += 1


var _craft: Craft
var _done: Array[String] = []


func before() -> void:
	Link.auto_step = false
	Link.reset(1.0)
	_craft = Craft.new()
	Link.set_craft(_craft)
	HUD.clear()
	HUD.set_mode("run")
	HUD._teach.auto_continue = false
	_done = []
	HUD.teach_done.connect(_record)


func after() -> void:
	HUD.teach_done.disconnect(_record)
	HUD.clear()
	HUD.set_mode("")
	HUD._teach.auto_continue = GameState.has_arg("--autoplay")
	tree.paused = false
	Link.reset(0.0)
	Link.auto_step = true


func _record(id: String) -> void:
	_done.append(id)


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame
		await tree.physics_frame


func _space(pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_SPACE
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func test_nothing_else_moves_while_teaching() -> void:
	var ticker := Ticker.new()
	tree.root.add_child(ticker)
	Link.auto_step = true  # so Link would advance if it were not paused
	Link.send({"type": "jump"})
	await _frames(2)
	HUD.teach("queue", "Commands take time to arrive.")
	check(HUD.is_teaching(), "teaching")
	check(tree.paused, "tree paused")
	await _frames(1)
	var ticks := ticker.ticks
	var now := Link.now
	var remaining: float = Link.in_flight_commands()[0]["remaining"]
	var chip: Control = HUD._queue._chips.values()[0]
	var chip_at := chip.position
	await _frames(6)
	check_eq(ticker.ticks, ticks, "a mission node is not processed")
	check_near(Link.now, now, 0.00001, "link time stands still")
	check_near(float(Link.in_flight_commands()[0]["remaining"]), remaining, 0.00001, "the command waits")
	check_eq(chip.position, chip_at, "its row does not move")
	check_near(chip.modulate.a, 1.0, 0.001, "and shows in full, though sent just before the beat")
	HUD._teach.proceed()
	await _frames(3)
	check(ticker.ticks > ticks, "running again")
	check(Link.now > now, "link time runs again")
	ticker.free()


func test_dev_panel_and_debug_keys_still_work() -> void:
	var scale := Link.dev_scale
	HUD.teach("delay", "x")
	check(Debug.can_process(), "Debug processes while paused")
	check(Debug._panel.can_process(), "the dev panel processes while paused")
	check(Debug._panel.layer > HUD._teach.layer, "and sits above the dim")
	Debug.nudge_dev_scale(-0.1)
	check_near(Link.dev_scale, scale - 0.1, 0.001, "its controls act")
	Link.dev_scale = scale
	check(HUD.is_teaching(), "without ending the beat")


func test_space_continues_and_does_not_reach_the_game() -> void:
	var ticker := Ticker.new()
	tree.root.add_child(ticker)
	HUD.teach("delay", "x")
	_space(true)  # too soon: a mashed key must not skip the beat
	_space(false)
	check(HUD.is_teaching(), "ignored before TEACH_MIN_S")
	HUD._teach.advance(Tuning.TEACH_MIN_S + 0.05)
	_space(false)  # a release with no press during the beat (held from the game)
	check(HUD.is_teaching(), "a held Space does not count")
	_space(true)
	check(HUD.is_teaching(), "acts on release")
	_space(false)
	check(not HUD.is_teaching(), "continued")
	check_eq(_done, ["delay"] as Array[String], "teach_done")
	await _frames(2)
	check_eq(ticker.presses, 0, "the press never reached the game")
	ticker.free()


func test_autoplay_continues_by_itself() -> void:
	HUD._teach.auto_continue = true
	HUD.teach("packet_line", "x")
	HUD._teach.advance(Tuning.TEACH_AUTOPLAY_S - 0.1)
	check(HUD.is_teaching(), "holds first")
	HUD._teach.advance(0.2)
	check(not HUD.is_teaching(), "then continues")
	check_eq(_done, ["packet_line"] as Array[String], "teach_done")


func test_a_second_beat_waits_its_turn() -> void:
	HUD.teach("delay", "one")
	HUD.teach("status_light", "two")
	check_eq(HUD._teach.element(), "delay", "first up")
	HUD._teach.proceed()
	check_eq(HUD._teach.element(), "status_light", "then the second")
	check(tree.paused, "still paused between them")
	HUD._teach.proceed()
	check(not tree.paused, "running")
	check_eq(_done, ["delay", "status_light"] as Array[String], "both reported in order")


func test_clear_and_skip_drop_the_beat_and_unpause() -> void:
	for drop: Callable in [HUD.clear, func() -> void: HUD.set_mode(""),
			func() -> void: Debug.skip_mission.emit()]:
		HUD.set_mode("run")
		HUD.teach("delay", "one")
		HUD.teach("delay", "queued")
		drop.call()
		check(not HUD.is_teaching(), "dropped")
		check(not tree.paused, "unpaused")
	check_eq(_done, [] as Array[String], "no teach_done for a dropped beat")


func test_an_already_paused_tree_stays_paused() -> void:
	tree.paused = true
	HUD.teach("delay", "x")
	HUD._teach.proceed()
	check(tree.paused, "restores the state it found")
	tree.paused = false


func test_rings_land_on_shown_elements_only() -> void:
	HUD.set_status({"speed": 40.0, "speed_step": 3, "hull": 3, "ore": 0})
	HUD.set_objective("RUN TO THE MINE", "Reach the mine entrance", 0.5, "1 km")
	Link.send({"type": "jump"})
	HUD._queue.settle()
	HUD._place_panels()  # teach() does both of these
	await _frames(1)
	var screen := Rect2(Vector2.ZERO, HUD._root.size)
	for id: String in ["delay", "packet_line", "status_light", "queue", "objective", "speed", "cargo"]:
		var r: Rect2 = HUD.teach_rect(id)
		check(r.has_area(), "%s has a ring" % id)
		check(screen.encloses(r), "%s on screen: %s" % [id, r])
	check(HUD.teach_rect("delay").size.x < 430.0, "the delay ring hugs the text, not the whole block")
	check(not HUD.teach_rect("telemetry_tag").has_area(), "no anchor, no ring")
	check(not HUD.teach_rect("").has_area(), "empty id, no ring")
	HUD.set_status({"unbanked": 4, "banked": 0, "cargo_max": 40})
	HUD._place_panels()
	await _frames(1)
	var cargo_row: Rect2 = HUD._status_panel.row("cargo").get_global_rect()
	check(cargo_row.encloses(HUD.teach_rect("cargo")), "with cargo set, the ring is on the cargo row")
	HUD.clear()
	HUD.set_mode("launch")
	check(not HUD.teach_rect("speed").has_area(), "hidden row, no ring")
