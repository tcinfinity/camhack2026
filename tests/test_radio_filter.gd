extends "res://tests/TestCase.gd"
## Houston's radio filter (run time, on the Comms bus): subtle near Earth, worse
## from Mars. The narrator stays clean.

var _tier := 1


func before() -> void:
	_tier = GameState.camera_tier


func after() -> void:
	Audio.stop_voice()
	Audio.set_radio_location("menu")
	GameState.camera_tier = _tier


func test_every_location_has_a_strength_and_mars_is_worse_than_earth() -> void:
	for id: String in ["menu", "launch", "landing", "run", "mining", "dig"]:
		check(Tuning.RADIO_STRENGTH.has(id), id)
	for earth: String in ["menu", "launch"]:
		for mars: String in ["landing", "run", "mining", "dig"]:
			check(RadioFilter.strength(mars) > RadioFilter.strength(earth) + 0.3, "%s vs %s" % [mars, earth])


func test_a_stronger_filter_is_narrower_noisier_and_drops_out() -> void:
	var near := RadioFilter.params(RadioFilter.strength("launch"))
	var far := RadioFilter.params(RadioFilter.strength("dig"))
	check(near["low_hz"] >= 280.0 and near["low_hz"] <= 360.0, "about 300 Hz near Earth")
	check(near["high_hz"] >= 3200.0 and near["high_hz"] <= 4000.0, "about 3.4 kHz near Earth")
	check(far["low_hz"] > near["low_hz"] and far["high_hz"] < near["high_hz"], "narrower")
	check(far["drive"] > near["drive"], "more distorted")
	check(far["static_db"] > near["static_db"] + 6.0, "more static")
	check_eq(near["dropouts_per_s"], 0.0, "no dropouts near Earth")
	check(far["dropouts_per_s"] > 0.0 and far["dropouts_per_s"] < 1.0, "slight dropouts on Mars")


func test_the_mission_in_the_tree_sets_the_filter() -> void:
	var mission := Mission.new()
	mission.scene_file_path = "res://missions/run/Run.tscn"
	tree.root.add_child(mission)
	check_eq(Audio.radio_location(), "run", "on Mars")
	check_near(_low_pass().cutoff_hz, RadioFilter.params(RadioFilter.strength("run"))["high_hz"], 1.0)
	tree.root.remove_child(mission)
	mission.free()
	check_eq(Audio.radio_location(), "menu", "back to Earth's side")
	check_near(_low_pass().cutoff_hz, RadioFilter.params(RadioFilter.strength("menu"))["high_hz"], 1.0)


func test_the_hiss_is_faint_before_any_mission_starts() -> void:
	var audio: Node = load("res://autoload/Audio.gd").new()
	tree.root.add_child(audio)
	check_near(audio._static.volume_db, RadioFilter.params(RadioFilter.strength("menu"))["static_db"], 0.01)
	audio.free()


func test_only_houston_goes_through_the_radio() -> void:
	var line := str(LaunchTeach.BEATS[0]["text"])
	Audio.voice(line, "narrator")
	check_eq(Audio.voice_bus(), "Voice", "narrator")
	Audio.voice(line, "control")
	check_eq(Audio.voice_bus(), "Comms", "Houston")
	var voice := AudioServer.get_bus_index("Voice")
	for i in AudioServer.get_bus_effect_count(voice):
		var fx := AudioServer.get_bus_effect(voice, i)
		check(fx is AudioEffectReverb or fx is AudioEffectHardLimiter, "the narrator: room and level only")


func _low_pass() -> AudioEffectLowPassFilter:
	var bus := AudioServer.get_bus_index("Comms")
	for i in AudioServer.get_bus_effect_count(bus):
		var fx := AudioServer.get_bus_effect(bus, i)
		if fx is AudioEffectLowPassFilter:
			return fx
	return null
