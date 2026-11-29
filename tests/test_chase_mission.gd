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
