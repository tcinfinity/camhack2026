extends "res://tests/TestCase.gd"
## CB-004 §2: the chase scene plays its scripted win and reports it, in both variants.

const DT := 1.0 / 60.0


func test_the_autoplay_destroys_the_echo_on_a_live_and_a_late_feed() -> void:
	for f: float in [0.0, Tuning.CHASE_DELAY]:
		Link.auto_step = false
		Tuning.FEED_DELAY = f
		var chase: Mission = load("res://missions/chase/Chase.tscn").instantiate()
		chase.autoplay = true
		chase.variant = "pursuit"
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


func test_the_encounter_autoplay_plays_every_beat_and_destroys_the_echo() -> void:
	for f: float in [0.0, Tuning.CHASE_DELAY]:
		Link.auto_step = false
		Tuning.FEED_DELAY = f
		var chase: Mission = load("res://missions/chase/Chase.tscn").instantiate()
		check_eq(chase.variant, "encounter", "the default")
		chase.autoplay = true
		var results: Array[Dictionary] = []
		chase.finished.connect(func(r: Dictionary) -> void: results.append(r))
		tree.root.add_child(chase)
		chase.interceptor.auto_step = false
		chase.set_process(false)
		chase.set_physics_process(false)
		var seen: Array[String] = []
		var lift := 0.0
		var darkest := 0.0
		var biggest := 0.0            # the Echo's height on screen, of the frame
		var lowest := 0.0             # the Echo on screen after the turn, 0 top .. 1 bottom
		for i in roundi(45.0 / DT):
			if not results.is_empty():
				break
			Link.advance(DT)
			chase._physics_process(DT)
			chase.interceptor.advance()
			chase._process(DT)
			if not seen.has(chase._phase):
				seen.append(chase._phase)
				check_eq(chase.interceptor.keys, chase._phase == "chase", "missile keys, %s" % chase._phase)
			var echo: Pursuer = chase._view.pursuer
			if chase.seen_outcome == "" and chase._phase in ["approach", "look"]:
				check_eq(echo.gait, "walk", chase._phase)
				check_eq(echo.speed, Tuning.CHASE_ENC_WALK_MPS, chase._phase)
			elif chase.seen_outcome == "" and chase._phase == "charge":
				check_eq(echo.gait, "run", "charge")
				check_eq(echo.speed, Tuning.CHASE_ENC_RUN_MPS, "charge")
			if chase._phase == "chase" and chase.rules.time > 3.0 and chase.rules.time < 4.0:
				check_eq(echo.gait, "run", "chase")
				check(absf(echo.speed - Tuning.RUN_SPEEDS[1]) < 1.5, "feet at %.1f m/s" % echo.speed)
			if chase._phase == "charge":
				lift = maxf(lift, chase._view.camera_shot().x)
			darkest = maxf(darkest, chase._view.fade())
			if chase._phase == "charge" and chase._view.fade() < 0.5:
				var lens: Camera3D = chase._view._camera
				var screen := lens.get_viewport().get_visible_rect().size.y
				var feet: Vector3 = chase._view.pursuer.position
				var head := lens.unproject_position(feet + Vector3.UP * Pursuer.HEIGHT).y / screen
				var tall := lens.unproject_position(feet).y / screen - head
				if tall > biggest:
					biggest = tall
					check(head > 0.05, "the Echo's head left the frame, %.2f" % head)
				var roof := lens.unproject_position(chase._view.rover.position + Vector3.UP).y / screen
				check(roof > 0.4 and roof < SUBTITLE_TOP, "the rover stays in the shot, %.2f" % roof)
			if chase._phase == "chase" and chase.seen_outcome == "" and chase.rules.time > 2.0:
				check(chase._view.fade() < 0.01, "still faded")
				check(chase._view.pursuer.position.z > chase._view.rover.position.z, "the Echo is behind")
				var camera: Camera3D = chase._view._camera
				lowest = maxf(lowest, camera.unproject_position(chase._view.echo_mark.global_position).y
					/ camera.get_viewport().get_visible_rect().size.y)
		check_eq(seen, ["approach", "stop", "look", "charge", "chase"] as Array[String])
		check(lift > Tuning.RUN_CAM_HEIGHT + 3.0, "camera lifted, %.1f" % lift)
		check(biggest > 0.28, "the Echo fills only %.2f of the frame" % biggest)
		check(darkest > 0.9, "no fade through black, %.2f" % darkest)
		check(lowest > 0.65 and lowest < SUBTITLE_TOP, "the Echo low on screen, %.2f" % lowest)
		check_eq(results.size(), 1, "finished once, f %.1f" % f)
		if not results.is_empty():
			var r := results[0]
			check_eq(r["reason"], "destroyed", "f %.1f" % f)
			check_eq(r["missiles_used"], 2, "f %.1f" % f)
			check_eq(r["hits"], 0, "rover unhurt, f %.1f" % f)
			check(r["time"] > 25.0 and r["time"] < 40.0, "length %.1f s" % r["time"])
			print("        encounter %.1f s, f %.1f" % [r["time"], f])
		chase.free()
		Tuning.FEED_DELAY = 0.0
		Link.reset(0.0)
		Link.auto_step = true


## Houston's subtitle (two lines) starts this far down the screen.
const SUBTITLE_TOP := 0.85


func test_the_echo_bracket_stays_above_the_subtitle_and_goes_when_it_falls() -> void:
	Link.auto_step = false
	var chase: Mission = load("res://missions/chase/Chase.tscn").instantiate()
	chase.variant = "pursuit"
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
	check_eq(view.pursuer.gait, "run")
	check_eq(view.pursuer.speed, float(chase.rules.state()["speed"]), "feet match the ground")
	var shown: Dictionary = chase.rules.state()
	shown["outcome"] = "destroyed"
	view.update(shown, DT)
	check(not view.echo_tracked(), "bracket on the wreck")
	check_eq(view.pursuer.gait, "idle", "down")
	chase.free()
	Link.reset(0.0)
	Link.auto_step = true
