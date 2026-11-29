extends "res://tests/TestCase.gd"
## CB-004 §2: the chase scene plays its scripted win and reports it.

const DT := 1.0 / 60.0


func test_the_autoplay_destroys_the_echo_on_a_live_and_a_late_feed() -> void:
	for f: float in [0.0, Tuning.CHASE_DELAY]:
		Link.auto_step = false
		Tuning.FEED_DELAY = f
		var chase: Mission = load("res://missions/chase/Chase.tscn").instantiate()
		chase.autoplay = true
		var results: Array[Dictionary] = []
		chase.finished.connect(func(r: Dictionary) -> void: results.append(r))
		tree.root.add_child(chase)
		chase.interceptor.auto_step = false
		chase.set_process(false)
		chase.set_physics_process(false)
		for i in roundi(Tuning.CHASE_SECONDS / DT):
			Link.advance(DT)
			chase._physics_process(DT)
			chase.interceptor.advance()
			chase._process(DT)
		check_eq(results.size(), 1, "finished once, f %.1f" % f)
		if not results.is_empty():
			var r := results[0]
			check_eq(r["kind"], "chase")
			check_eq(r["reason"], "destroyed", "f %.1f" % f)
			check_eq(r["missiles_used"], 2, "f %.1f" % f)
			check_eq(r["hits"], 0, "rover unhurt, f %.1f" % f)
		chase.free()
		Tuning.FEED_DELAY = 0.0
		Link.reset(0.0)
		Link.auto_step = true


## Houston's subtitle (two lines) starts this far down the screen.
const SUBTITLE_TOP := 0.85


func test_the_echo_bracket_stays_above_the_subtitle_and_goes_when_it_falls() -> void:
	Link.auto_step = false
	var chase: Mission = load("res://missions/chase/Chase.tscn").instantiate()
	tree.root.add_child(chase)
	chase.set_process(false)
	await tree.process_frame
	var view: Node3D = chase._view
	var camera := view.find_children("*", "Camera3D", true, false)[0] as Camera3D
	var low := 0.0
	for x: float in [-0.5, 0.5]:
		for y: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				var corner: Vector3 = view.echo_mark.global_position + Vector3(x, y, z) * view.ECHO_BOX
				low = maxf(low, camera.unproject_position(corner).y)
	check(low / camera.get_viewport().get_visible_rect().size.y < SUBTITLE_TOP,
		"bracket bottom at %.2f" % (low / camera.get_viewport().get_visible_rect().size.y))
	check(view.echo_tracked(), "untracked while it runs")
	var shown: Dictionary = chase.rules.state()
	shown["outcome"] = "destroyed"
	view.update(shown, DT)
	check(not view.echo_tracked(), "bracket on the wreck")
	chase.free()
	Link.reset(0.0)
	Link.auto_step = true
