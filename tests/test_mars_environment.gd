extends "res://tests/TestCase.gd"
## MarsEnvironment as the CB-001 lighting rig: Mk I keeps the original flat PS1
## rig; Mk II-IV switch on the low sun, shadows, ACES, glow, SSAO and
## volumetric fog; tier switches keep the dust-storm fog distances.

var _env: MarsEnvironment


func before() -> void:
	GameState.camera_tier = 1
	_env = MarsEnvironment.new()


func after() -> void:
	_env.free()
	GameState.camera_tier = 1


func test_mk1_is_the_original_rig() -> void:
	var e := _env.environment
	check_eq(_env.tier, 1, "tier")
	check_eq(e.tonemap_mode, Environment.TONE_MAPPER_LINEAR, "linear tonemap")
	check_near(e.ambient_light_energy, 0.42, 0.0001, "ambient")
	check_near(_env.sun.light_energy, 0.62, 0.0001, "sun energy")
	check(_env.sun.rotation_degrees.is_equal_approx(Vector3(-42, -35, 0)), "sun angle")
	check(not _env.sun.shadow_enabled, "no shadows")
	check(not e.ssao_enabled, "no SSAO")
	check(not e.volumetric_fog_enabled, "no volumetric fog")
	check(e.fog_enabled, "depth fog on")
	check(e.glow_enabled and e.glow_hdr_threshold >= 1.0, "glow on, emissives only")


func test_upper_tiers_switch_on_the_full_rig_at_runtime() -> void:
	for t in range(2, Tuning.CAMERA_TIERS.size() + 1):
		GameState.camera_tier = t
		var e := _env.environment
		var d: Dictionary = Tuning.CAMERA_TIERS[t - 1]
		check_eq(_env.tier, t, "follows the tier")
		check_eq(e.tonemap_mode, Environment.TONE_MAPPER_ACES, "Mk %d ACES" % t)
		check_eq(_env.sun.shadow_enabled, d["shadows"], "Mk %d shadows" % t)
		check_eq(e.ssao_enabled, d["ssao"], "Mk %d SSAO" % t)
		check_eq(e.volumetric_fog_enabled, d["volumetric"], "Mk %d volumetric" % t)
		check(e.glow_enabled, "Mk %d glow" % t)
		check(_env.sun.rotation_degrees.x > -20.0 and _env.sun.rotation_degrees.x < 0.0, "Mk %d low sun" % t)
		check(absf(wrapf(_env.sun.rotation_degrees.y, -180, 180)) > 120.0, "Mk %d sun faces the camera (from -Z)" % t)
	GameState.camera_tier = 1
	check_eq(_env.environment.tonemap_mode, Environment.TONE_MAPPER_LINEAR, "back to the flat rig")


func test_fog_distances_survive_tier_switches() -> void:
	_env.set_visibility(4.0, 30.0)  # dust storm
	for t in [2, 4, 1, 3]:
		GameState.camera_tier = t
		check_near(_env.environment.fog_depth_begin, 4.0, 0.0001, "begin kept at Mk %d" % t)
		check_near(_env.environment.fog_depth_end, 30.0, 0.0001, "end kept at Mk %d" % t)
	check_near(_env.fog_begin, 4.0, 0.0001, "property kept")


func test_a_new_rig_starts_at_the_current_tier() -> void:
	GameState.camera_tier = 3
	var late := MarsEnvironment.new()
	check_eq(late.tier, 3, "starts at the current tier")
	check(late.sun.shadow_enabled, "with its features")
	late.free()
