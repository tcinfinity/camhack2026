extends "res://tests/TestCase.gd"
## After the kill: the road beyond the Echo is cleared and the rover zooms off up
## the screen under a held camera, then Houston wonders what it was on the "Back
## safe" page. A lost chase ends as before.

const DT := 1.0 / 60.0
const Chase := preload("res://missions/chase/Chase.gd")
const ChaseTalk := preload("res://story/ChaseTalk.gd")

var _chase: Mission = null
var _done: Array[Dictionary] = []
var _demo := false


func before() -> void:
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	Link.auto_step = false
	Chase.taught = true
	_done = []


func after() -> void:
	if _chase != null:
		_chase.free()
		_chase = null
	Link.reset(0.0)
	Link.auto_step = true
	GameState.demo_mode = _demo


func _start(variant: String) -> void:
	_chase = load("res://missions/chase/Chase.tscn").instantiate()
	_chase.variant = variant
	_chase.finished.connect(func(r: Dictionary) -> void: _done.append(r))
	tree.root.add_child(_chase)
	_chase.interceptor.auto_step = false
	_chase.set_process(false)
	_chase.set_physics_process(false)
	for i in roundi(30.0 / DT):
		if _chase._phase == "chase":
			break
		_tick(DT)
	_tick(1.0)


func _tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)
		_chase._physics_process(DT)
		_chase.interceptor.advance()
		_chase._process(DT)


func _kill() -> void:
	_chase.rules.pursuer_hits = Tuning.CHASE_HITS_TO_DESTROY - 1
	_chase.rules.resolve(["pursuer"], 1)
	_chase._end("destroyed")


func _road_items(beyond: float) -> int:
	return _chase._view.get_children().filter(func(n: Node) -> bool:
		return n is Node3D and n.scene_file_path in ["res://art/rock.tscn", "res://art/lava_crack.tscn"] \
			and not n.is_queued_for_deletion() and -(n as Node3D).position.z > beyond).size()


func test_after_the_kill_the_rover_zooms_off_up_a_clear_road() -> void:
	for variant: String in ["pursuit", "encounter"]:
		_done = []
		_start(variant)
		_kill()
		var wreck: float = _chase.rules.pursuer_distance()
		check(_road_items(wreck) > 0, variant + ": no hazards to clear")
		_tick(Tuning.CHASE_OFF_BEAT_S + 0.1)
		check_eq(_road_items(wreck), 0, variant + ": hazards still drawn ahead")
		check(not _chase.rules.hazards.any(func(h: Dictionary) -> bool: return h["at"] > wreck),
			variant + ": hazards still on the road")
		var camera: Camera3D = _chase._view._camera
		var held := camera.global_transform
		var rover: Node3D = _chase._view.rover
		var far := camera.position.distance_to(rover.position)
		var up := camera.unproject_position(rover.position).y
		var steps: Array[float] = []
		for i in 3:
			var from := rover.position.z
			_tick(Tuning.CHASE_OFF_S * 0.3)
			steps.append(from - rover.position.z)
		check(camera.global_transform.is_equal_approx(held), variant + ": the camera moved")
		check(steps[0] < steps[1] and steps[1] < steps[2], "%s: not pulling away, %s" % [variant, steps])
		check(camera.unproject_position(rover.position).y < up, variant + ": not up the screen")
		var now := camera.position.distance_to(rover.position)
		check(now > far * 4.0 and now > 100.0, "%s: only %.0f -> %.0f m away" % [variant, far, now])
		check(_done.is_empty(), variant + ": cut short")
		_tick(Tuning.CHASE_OFF_S * 0.15)
		check_eq(_done.size(), 1, variant + ": not finished after the drive-off")
		_chase.free()
		_chase = null
		Link.reset(0.0)


func test_a_lost_chase_does_not_drive_off() -> void:
	_start("pursuit")
	_chase.rules.outcome = "escaped"
	_chase._end("escaped")
	var hazards: int = _chase.rules.hazards.size()
	_tick(Tuning.CHASE_END_HOLD_S - 0.1)
	check(_done.is_empty(), "early")
	_tick(0.2)
	check_eq(_done.size(), 1, "the old hold")
	check_eq(_chase.rules.hazards.size(), hazards, "road left alone")


## The demo soak has a 240 s limit: over the 3 s a won chase used to hold, the
## drive-off and the exchange (recorded or not) add at most 5 s.
func test_the_demo_cut_adds_at_most_5_s() -> void:
	GameState.demo_mode = true
	_start("pursuit")
	_kill()
	var drive := 0.0
	while _done.is_empty() and drive < 10.0:
		_tick(0.1)
		drive += 0.1
	var screen := _home()
	var talk: Node = screen.get_node("ChaseTalk")
	check(screen.stage() == "turn", "the empty box is not poured")
	var page := 0.0
	while (screen.waiting or page < Tuning.BANKED_AUTO_CONTINUE_S) and page < 20.0:
		talk.advance(DT)
		page += DT
	var added := drive - Tuning.CHASE_END_HOLD_S + page
	check(added <= 5.0, "%.1f s drive + %.1f s page adds %.1f s" % [drive, page, added])
	screen.free()


func _home() -> ResultsScreen:
	var screen: ResultsScreen = load("res://scenes/Results.tscn").instantiate()
	screen.result = {"reason": "returned", "kind": "chase", "site_id": "deep_canyon", "banked": 0, "lost": 0}
	tree.root.add_child(screen)
	screen.set_process(false)
	var talk := ChaseTalk.new(screen)
	screen.add_child(talk)
	talk.set_process(false)
	return screen


func test_houston_does_not_know_what_it_was() -> void:
	for id: String in ChaseTalk.LINES + ChaseTalk.DEMO_LINES:
		check(RadioLines.text(id) != id, id + " is not written")
	var before_ore := Economy.RESOURCES.map(func(r: String) -> int: return Economy.amount(r))
	var screen := _home()
	var talk: Node = screen.get_node("ChaseTalk")
	check_eq(Economy.RESOURCES.map(func(r: String) -> int: return Economy.amount(r)), before_ore,
		"the chase earns nothing")
	var words := func() -> String:
		var out := ""
		for l: Label in screen.find_children("*", "Label", true, false):
			if l.is_visible_in_tree():
				out += l.text + "\n"
		return out
	check("Back safe" in words.call(), "the back-safe page")
	check(not "sieve" in words.call(), "no cargo to talk about")
	var said: Array[String] = []
	for i in roundi(12.0 / DT):
		talk.advance(DT)
		for id: String in ChaseTalk.LINES:
			if RadioLines.text(id) in words.call() and not id in said:
				said.append(id)
	check_eq(said, ChaseTalk.LINES, "all said, in order")
	check(not screen.waiting, "still holding the page")
	screen.free()
