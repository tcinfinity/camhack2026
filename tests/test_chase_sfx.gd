extends "res://tests/TestCase.gd"
## Chase sound, proximity pulse and camera shake (CB-004 §2).

var _nodes: Array[Node] = []


func before() -> void:
	Link.auto_step = false
	Link.reset(2.0)


func after() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	Link.reset(0.0)
	Link.auto_step = true


func _keep(n: Node) -> Node:
	_nodes.append(n)
	return n


func _beats(closeness: float, seconds: float) -> int:
	var pulse: ChaseProximity = _keep(ChaseProximity.new())
	tree.root.add_child(pulse)
	pulse.set_process(false)
	pulse.set_closeness(closeness)
	var seen := [0]
	pulse.beat.connect(func(_c: float) -> void: seen[0] += 1)
	for i in int(seconds * 60.0):
		pulse.advance(1.0 / 60.0)
	return seen[0]


func test_the_heartbeat_speeds_up_as_the_pursuer_closes() -> void:
	check_near(ChaseProximity.beat_interval(0.0), ChaseProximity.FAR_BEAT_S, 0.001, "far")
	check_near(ChaseProximity.beat_interval(2.0), ChaseProximity.NEAR_BEAT_S, 0.001, "clamped")
	check(ChaseProximity.beat_interval(0.7) < ChaseProximity.beat_interval(0.3), "faster when closer")
	check(_beats(0.9, 6.0) > _beats(0.2, 6.0), "more beats when closer")
	check_eq(_beats(0.0, 6.0), 0, "silent with nothing behind")
	Link.blackout(10.0)
	check_eq(_beats(0.9, 3.0), 0, "silent in a blackout")


func test_the_whistle_sounds_once_per_missile_in_its_last_two_seconds() -> void:
	var sfx: ChaseSfx = _keep(ChaseSfx.new())
	tree.root.add_child(sfx)
	var played := []
	sfx.played.connect(func(id: String, from: float) -> void: played.append([id, from]))
	sfx.incoming(1, 4.0)
	check_eq(played.size(), 0, "not yet")
	sfx.incoming(1, 2.0)
	sfx.incoming(1, 1.5)
	check_eq(played, [["whistle", 0.0]], "once")
	sfx.incoming(2, 0.5)
	check_near(played[1][1], ChaseSfx.WHISTLE_S - 0.5, 0.001, "a late call still ends at impact")
	sfx.incoming(3, 0.0)
	check_eq(played.size(), 2, "nothing after impact")


func test_every_chase_sound_is_synthesised_and_the_whistle_rises() -> void:
	for id: String in ChaseSfx.IDS:
		var wav := ChaseSfx.stream(id)
		check(wav != null and wav.data.size() > 1000, "%s has samples" % id)
	check(ChaseSfx.stream("nonsense") == null, "unknown id")
	var whistle := ChaseSfx.stream("whistle")
	check_near(whistle.get_length(), ChaseSfx.WHISTLE_S, 0.01, "lasts the lead it is played at")
	var half := whistle.data.size() / 4
	var crossings := [0, 0]
	for i in range(1, half * 2):
		if (whistle.data.decode_s16(i * 2) >= 0) != (whistle.data.decode_s16((i - 1) * 2) >= 0):
			crossings[0 if i < half else 1] += 1
	check(crossings[1] > crossings[0] * 1.2, "pitch rises: %s" % [crossings])


func test_camera_shake_decays_back_to_rest() -> void:
	var cam: Camera3D = _keep(Camera3D.new())
	tree.root.add_child(cam)
	var shaker := ChaseShake.new()
	shaker.add(1.0)
	shaker.apply(cam, 1.0 / 60.0)
	check(Vector2(cam.h_offset, cam.v_offset).length() > 0.0, "moves")
	shaker.apply(cam, 2.0)
	check_near(cam.h_offset, 0.0, 0.0001, "h at rest")
	check_near(cam.v_offset, 0.0, 0.0001, "v at rest")
	shaker.add(1.0)
	shaker.apply(cam, 1.0 / 60.0, false)
	check_near(shaker.strength, 0.0, 0.0001, "a fairness guard stops it at once")
	check_near(cam.h_offset, 0.0, 0.0001, "still")
