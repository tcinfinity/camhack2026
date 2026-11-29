extends "res://tests/TestCase.gd"
## CB-004: the chase pursuer model and its skeletal walk and run.

const PURSUER := "res://art/enemies/pursuer.tscn"
const DT := 1.0 / 480.0
const SIDES := ["l", "r"]


func _spawn() -> Pursuer:
	var p: Pursuer = load(PURSUER).instantiate()
	tree.root.add_child(p)
	p.set_process(false)  # the test drives animate()
	return p


## The boss's rest bounds in the pursuer's own space.
func _bounds(p: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
		var b := p.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _run_for(p: Pursuer, seconds: float) -> void:
	for i in int(seconds / DT):
		p.animate(DT)


## Settles into `gait` at `speed`, then samples two seconds of it.
func _sample(gait: String, speed: float) -> Dictionary:
	var p := _spawn()
	p.play(gait)
	p.set_speed(speed)
	_run_for(p, 1.0)
	var out := {"slip": 0.0, "float": 0.0, "lowest": INF, "planted": 0, "airborne": 0, "frames": 0,
		"lift": 0.0, "hand_z": Vector2(INF, -INF), "hips_y": Vector2(INF, -INF), "chest_z": 0.0}
	var rest_y := {}
	var rest := _spawn()
	rest.play("idle")
	_run_for(rest, 1.0)
	for side: String in SIDES:
		rest_y[side] = rest.bone_position("toe_" + side).y
	rest.free()
	var last := {}
	var was := {}
	for i in int(2.0 / DT):
		p.animate(DT)
		out["frames"] += 1
		var down := 0
		for side: String in SIDES:
			var at := p.bone_position("toe_" + side)
			var planted := p.planted(side)
			out["lowest"] = minf(out["lowest"], at.y - rest_y[side])
			out["lift"] = maxf(out["lift"], at.y - rest_y[side])
			if planted:
				down += 1
				out["planted"] += 1
				out["float"] = maxf(out["float"], absf(at.y - rest_y[side]))
				if was.get(side, false):
					# The road passes backwards (+Z) under a node moving at `speed`.
					var v: float = (at.z - (last[side] as Vector3).z) / DT
					out["slip"] = maxf(out["slip"], absf(v - speed))
			last[side] = at
			was[side] = planted
		if down == 0:
			out["airborne"] += 1
		var hand := p.bone_position("hand_l").z
		out["hand_z"] = Vector2(minf(out["hand_z"].x, hand), maxf(out["hand_z"].y, hand))
		var hips := p.bone_position("hips").y
		out["hips_y"] = Vector2(minf(out["hips_y"].x, hips), maxf(out["hips_y"].y, hips))
		out["chest_z"] += p.bone_position("neck").z - p.bone_position("hips").z
	out["chest_z"] /= out["frames"]
	p.free()
	return out


func _check_feet(gait: String, speed: float) -> Dictionary:
	var s := _sample(gait, speed)
	var label := "%s at %.1f m/s" % [gait, speed]
	check(s["planted"] > 20, label + ": the feet never plant")
	check(s["slip"] < 0.03 * speed + 0.05, "%s: slides %.2f m/s" % [label, s["slip"]])
	check(s["float"] < 0.02, "%s: planted foot %.3f m off the road" % [label, s["float"]])
	check(s["lowest"] > -0.02, "%s: foot %.3f m under the road" % [label, s["lowest"]])
	return s


func test_stands_2_4_m_tall_on_the_ground_facing_down_the_road() -> void:
	var p := _spawn()
	var box := _bounds(p)
	check_near(box.size.y, 2.4, 0.05, "height")
	check_near(box.position.y, 0.0, 0.05, "feet")
	var eyes: MeshInstance3D = p.find_child("Eyes", true, false)
	var eye: Vector3 = p.to_local(eyes.global_transform * eyes.get_aabb().get_center())
	check(eye.z < 0.0, "faces -Z")
	check(p.bone_position("hand_l").x < 0.0, "its left hand is on the left, facing -Z")
	p.free()


func test_every_mesh_is_skinned_to_the_one_skeleton() -> void:
	var p := _spawn()
	for mesh: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
		check(mesh.skin != null and mesh.get_node(mesh.skeleton) is Skeleton3D, mesh.name)
	p.free()


func test_walking_keeps_the_planted_foot_still_on_the_road() -> void:
	for speed: float in [0.8, 1.5, 3.0]:
		var s := _check_feet("walk", speed)
		check_eq(s["airborne"], 0, "walk at %.1f has a flight phase" % speed)


func test_running_keeps_the_planted_foot_still_at_the_chase_speeds() -> void:
	var speeds: Array[float] = [Tuning.CHASE_HAZARD_SPEED,
		Tuning.RUN_SPEEDS[1] + Tuning.CHASE_CHARGE_MPS, Tuning.RUN_SPEEDS[2] + Tuning.CHASE_CHARGE_MPS]
	speeds.append_array(Tuning.RUN_SPEEDS)
	for speed in speeds:
		var s := _check_feet("run", speed)
		check(s["airborne"] > s["frames"] / 5, "run at %.1f: no flight phase" % speed)
		check(s["lift"] > 0.35, "run at %.1f: feet lift only %.2f m" % [speed, s["lift"]])


func test_running_swings_the_arms_bobs_and_leans_forward() -> void:
	var walk := _sample("walk", 1.5)
	var run := _sample("run", 12.0)
	check(run["hand_z"].y - run["hand_z"].x > 0.5, "arm swing %s" % run["hand_z"])
	check(walk["hand_z"].y - walk["hand_z"].x > 0.2, "walking arm swing %s" % walk["hand_z"])
	check(run["hips_y"].y - run["hips_y"].x > 0.08, "bob %s" % run["hips_y"])
	check(run["chest_z"] < walk["chest_z"] - 0.08, "run does not lean further than walk")


func test_idle_and_pace_0_stand_on_both_feet() -> void:
	for how: String in ["idle", "pace"]:
		var p := _spawn()
		if how == "idle":
			p.play("idle")
		else:
			p.pace = 0.0
		_run_for(p, 1.0)
		var left := p.bone_position("toe_l")
		_run_for(p, 0.7)
		check(p.bone_position("toe_l").is_equal_approx(left), how + ": a foot moved")
		check(p.planted("l") and p.planted("r"), how + ": not planted")
		p.free()


func test_unknown_gait_is_ignored() -> void:
	var p := _spawn()
	p.play("walk")
	p.play("moonwalk")
	check_eq(p.gait, "walk")
	p.free()


func test_skin_and_bone_take_the_sculpted_vertex_colours() -> void:
	var p := _spawn()
	var body: MeshInstance3D = p.find_child("Body", true, false)
	for i in body.mesh.get_surface_count():
		var m := body.mesh.surface_get_material(i) as BaseMaterial3D
		check(m.vertex_color_use_as_albedo and m.vertex_color_is_srgb, "surface %d" % i)
	p.free()
