extends "res://tests/TestCase.gd"
## Big weapons shake the camera (Timothy): more for a bigger or nearer one, a
## tremor while the laser charges, nothing when GlitchFX's guards say so. It
## adds to whatever else is shaking the camera.

const DT := 1.0 / 60.0

var _world: SubViewport
var _camera: Camera3D
var _shake: WeaponShake
var _flags := true


func before() -> void:
	_flags = GameState.flag("glitches")
	GameState.flags["glitches"] = true
	Link.auto_step = false
	Link.reset(1.0)
	_world = SubViewport.new()
	tree.root.add_child(_world)
	_camera = Camera3D.new()
	_world.add_child(_camera)
	_camera.current = true
	_shake = WeaponShake.of(_camera)
	_shake.auto_step = false


func after() -> void:
	_world.free()
	GameState.flags["glitches"] = _flags
	Link.reset(0.0)
	Link.auto_step = true


## The furthest the camera is pushed over the next `seconds`.
func _peak(seconds: float) -> float:
	var out := 0.0
	for i in roundi(seconds / DT):
		_shake.step(DT)
		out = maxf(out, maxf(absf(_camera.h_offset), absf(_camera.v_offset)))
	return out


func test_one_shaker_per_view() -> void:
	check_eq(WeaponShake.of(_camera), _shake)


func test_bigger_and_nearer_shake_more() -> void:
	check(WeaponShake.strength("earth_missiles", 30.0) > WeaponShake.strength("chase_interceptor", 30.0))
	check(WeaponShake.strength("laser_array", 30.0) > WeaponShake.strength("laser_array", 120.0))
	check(WeaponShake.strength("earth_missiles", 500.0) > 0.0, "a big one is felt far off")
	check_eq(WeaponShake.strength("rover_cannon", 10.0), 0.0, "small weapons do not")


func test_an_impact_shakes_then_settles_and_rumbles() -> void:
	var heard: Array[String] = []
	_shake.sfx.played.connect(func(id: String) -> void: heard.append(id))
	_shake.kick("earth_missiles", Vector3(0, 0, -30))
	check(_peak(0.2) > 0.1, "strong")
	check_eq(heard, ["rumble"])
	_peak(1.5)
	check_near(_peak(0.2), 0.0, 0.001, "settled")


func test_a_tremor_is_gentler_than_the_hit_and_stops_with_the_charge() -> void:
	var tremor := 0.0
	for i in 60:
		_shake.tremor("laser_array", 1.0)
		tremor = maxf(tremor, _peak(DT))
	_peak(1.0)
	_shake.kick("laser_array", Vector3(0, 0, -30))
	var hit := _peak(0.2)
	check(tremor > 0.005 and tremor < hit * 0.5, "tremor %.3f, hit %.3f" % [tremor, hit])
	_peak(1.5)
	check_near(_peak(0.2), 0.0, 0.001)


func test_adds_to_another_shaker_without_piling_up() -> void:
	_shake.kick("earth_missiles", Vector3(0, 0, -30))
	for i in 10:   # someone else writes the offset every frame, as ChaseShake does
		_camera.h_offset = 1.0
		_shake.step(DT)
		check(absf(_camera.h_offset - 1.0) <= ChaseShake.MAX_OFFSET + 0.001, "on top of theirs")
	_camera.h_offset = 0.0
	for i in 200:  # and when nobody else does, it does not accumulate
		_shake.step(DT)
		check(absf(_camera.h_offset) <= ChaseShake.MAX_OFFSET + 0.001)
	check_near(_camera.h_offset, 0.0, 0.001)


func test_no_shake_when_unfair() -> void:
	GameState.flags["glitches"] = false
	_shake.kick("earth_missiles", Vector3(0, 0, -30))
	_shake.tremor("laser_array", 1.0)
	check_near(_peak(0.3), 0.0, 0.0001)


func test_a_feed_view_s_own_guards_apply() -> void:
	var feed := FeedView.new()
	tree.root.add_child(feed)
	var camera := Camera3D.new()
	feed.world.add_child(camera)
	camera.current = true
	var shake := WeaponShake.of(camera)
	shake.auto_step = false
	feed.glitch.suppress(5.0)   # a hazard is about to arrive
	shake.kick("earth_missiles", Vector3(0, 0, -30))
	shake.step(DT)
	check_eq(Vector2(camera.h_offset, camera.v_offset), Vector2.ZERO)
	feed.free()


func test_the_orbital_strikes_shake_when_the_feed_shows_them() -> void:
	var story := GameState.story.duplicate()
	var old_delay := Tuning.FEED_DELAY
	Tuning.FEED_DELAY = Link.delay
	for id in EarthArsenal.IDS:
		EarthArsenal.grant(id)
	var arsenal := EarthArsenal.new()
	arsenal.auto_step = false
	_world.add_child(arsenal)
	var view := ArsenalView.new(arsenal, func(_lane: int, at: float) -> Vector3: return Vector3(0, 0, -at))
	view.auto_step = false
	_world.add_child(view)
	var run := func(seconds: float) -> float:
		var out := 0.0
		for i in roundi(seconds / DT):
			Link.advance(DT)
			arsenal.advance()
			view.update()
			out = maxf(out, _peak(DT))
		return out
	for id: String in EarthArsenal.IDS:
		arsenal.fire(id, 0, 40.0)
		var lead: float = arsenal.info(id)["lead_s"]
		var before_hit: float = run.call(lead + Tuning.FEED_DELAY - 0.1)
		var at_hit: float = run.call(0.4)
		check(at_hit > 0.08, "%s shakes on the hit: %.3f" % [id, at_hit])
		check(before_hit < at_hit * 0.5, "%s gentle before: %.3f / %.3f" % [id, before_hit, at_hit])
		if id == "laser_array":
			check(before_hit > 0.005, "charge-up tremor")
		run.call(45.0)
	view.free()
	arsenal.free()
	HUD.clear()
	Tuning.FEED_DELAY = old_delay
	GameState.story = story


func test_the_chase_interceptor_shakes_on_impact() -> void:
	var it: Node = load("res://combat/Interceptor.gd").new()
	it.auto_step = false
	it.aim = func(_lane: int) -> float: return 30.0
	_world.add_child(it)
	var view := StrikeView.new(it, func(_lane: int, at: float) -> Vector3: return Vector3(0, 0, -at))
	_world.add_child(view)
	it.strike(1)
	Link.advance(it.lead_s + 0.1)
	it.advance()
	check(_peak(0.2) > 0.08, "shaken")
	view.free()
	it.free()
	HUD.clear()
