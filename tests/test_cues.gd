extends "res://tests/TestCase.gd"
## Scene cues (CB-005): every named cue is synthesised at a sane length and level,
## and the Audio.cues API starts, scales and stops them.

var _nodes: Array[Node] = []
var _played: Array = []


func before() -> void:
	Audio.cues.played.connect(_note)


func after() -> void:
	Audio.cues.played.disconnect(_note)
	Audio.cues.stop()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()


func _note(id: String, from_s: float) -> void:
	_played.append([id, from_s])


func _owner() -> Node:
	var n := Node.new()
	tree.root.add_child(n)
	_nodes.append(n)
	return n


## [peak, rms] of samples [from, to), 0..1.
static func _levels(wav: AudioStreamWAV, from := 0, to := -1) -> Array:
	var end := wav.data.size() / 2 if to < 0 else to
	var peak := 0.0
	var sum := 0.0
	for i in range(from, end):
		var s := wav.data.decode_s16(i * 2) / 32768.0
		peak = maxf(peak, absf(s))
		sum += s * s
	return [peak, sqrt(sum / maxi(end - from, 1))]


func test_every_cue_has_a_sane_length_and_level() -> void:
	for id: String in [
			"land_wind", "gust", "throttle", "low_fuel", "touchdown_soft", "touchdown_hard",
			"touchdown_crash", "reentry", "base_wind", "hab_hum", "transition",
			"asteroid_incoming", "asteroid_boom", "debris", "holo_shimmer", "build_confirm",
			"build_complete", "equip_chassis", "equip_module", "equip_weapon", "equip_shield",
			"equip_consumable", "shield_hum", "miniboss_sting", "final_boss_sting",
			"lumenite_found"]:
		var wav := CueSynth.stream(id)
		check(wav != null, id + " exists")
		if wav == null:
			continue
		check(wav.get_length() >= 0.08 and wav.get_length() <= 5.0, "%s length %.2f" % [id, wav.get_length()])
		var l := _levels(wav)
		check(l[0] >= 0.15 and l[0] <= 0.9, "%s peak %.2f" % [id, l[0]])
		check(l[1] >= 0.02 and l[1] <= 0.4, "%s rms %.3f" % [id, l[1]])
		check_eq(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, CueSynth.is_loop(id), id + " loops")
		var first := wav.data.decode_s16(0)
		var last := wav.data.decode_s16(wav.data.size() - 2)
		if CueSynth.is_loop(id):
			check_eq(wav.loop_end, wav.data.size() / 2, id + " loops whole")
			check(absi(first - last) < 6000, "%s seam jumps %d" % [id, absi(first - last)])
		else:
			check(absi(first) < 1000 and absi(last) < 1000, "%s starts and ends quiet" % id)
		check(CueSynth.stream(id) == wav, id + " is cached")
	check(CueSynth.stream("nonsense") == null, "unknown id")


func test_the_asteroid_tone_rises_and_ends_at_the_impact() -> void:
	var wav := CueSynth.stream("asteroid_incoming")
	check_near(wav.get_length(), CueSynth.INCOMING_S, 0.01)
	var half := wav.data.size() / 4
	var crossings := [0, 0]
	for i in range(1, half * 2):
		if (wav.data.decode_s16(i * 2) >= 0) != (wav.data.decode_s16((i - 1) * 2) >= 0):
			crossings[0 if i < half else 1] += 1
	check(crossings[1] > crossings[0] * 1.2, "pitch rises: %s" % [crossings])
	Audio.cues.incoming(1, 5.0)
	check_eq(_played.size(), 0, "not yet")
	Audio.cues.incoming(1, 1.0)
	Audio.cues.incoming(1, 0.5)
	check_eq(_played.size(), 1, "once per rock")
	check_near(_played[0][1], CueSynth.INCOMING_S - 1.0, 0.001, "joins part-way")
	Audio.cues.stop()
	Audio.cues.incoming(1, 1.0)
	check_eq(_played.size(), 2, "a restart forgets the rocks")


func test_a_loop_follows_its_level_and_dies_with_its_owner() -> void:
	var scene := _owner()
	Audio.cues.loop("throttle", scene, 0.5)
	Audio.cues.loop("throttle", scene, 0.8)
	check_near(Audio.cues.level_of("throttle"), 0.8, 0.001)
	check_eq(_played.size(), 1, "started once")
	Audio.cues.loop("throttle", scene, 0.0)
	check_near(Audio.cues.level_of("throttle"), 0.0, 0.001, "level 0 stops")
	Audio.cues.loop("hab_hum", scene)
	scene.free()
	Audio.cues.advance(0.0)
	check_near(Audio.cues.level_of("hab_hum"), 0.0, 0.001, "gone with the scene")


func test_a_gust_is_heard_from_the_side_it_blows_from_and_sweeps_across() -> void:
	Audio.cues.gust(Vector2(2.0, 0.0))   # pushes right, so it comes from the left
	check(Audio.cues.pan_of("gust") < -0.5, "starts left")
	Audio.cues.advance(10.0)
	check(Audio.cues.pan_of("gust") > 0.0, "ends right")
	var bus := AudioServer.get_bus_index("Cue_gust")
	check(bus != -1 and AudioServer.get_bus_send(bus) == &"SFX", "under the effects slider")


func test_equip_and_touchdown_pick_their_cue() -> void:
	for pair: Array in [["hauler", "equip_chassis"], ["battery", "equip_module"],
			["rover_cannon", "equip_weapon"], ["shield", "equip_shield"],
			["brace_kit", "equip_consumable"]]:
		Audio.cues.equip(pair[0])
		check_eq(_played[-1][0], pair[1], pair[0])
	for outcome: String in ["soft", "hard", "crash"]:
		Audio.cues.play("touchdown_" + outcome)
		check_eq(_played[-1][0], "touchdown_" + outcome)


## A sting takes up to 0.6 s to synthesise, too long to do when it is first heard.
func test_prewarming_builds_every_cue_off_the_main_thread() -> void:
	CueSynth._streams.clear()
	Audio.cues.prewarm()
	Audio.cues.finish_prewarm()
	for id: String in CueSynth.CUES:
		check(CueSynth.is_ready(id), id + " ready")


func test_both_low_fuel_beeps_are_equally_loud() -> void:
	var wav := CueSynth.stream("low_fuel")
	var r := CueSynth.MIX_RATE
	var first: float = _levels(wav, int(0.005 * r), int(0.1 * r))[1]
	var second: float = _levels(wav, int(0.205 * r), int(0.3 * r))[1]
	check_near(first, second, second * 0.15, "first beep swallowed")
