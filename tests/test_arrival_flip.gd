extends "res://tests/TestCase.gd"
## Mars orbit insertion: flip on the jets, burn engine first, trim, close the orbit.

const DT := 1.0 / 60.0

var launch: Node
var arrival: MarsArrival


func before() -> void:
	Link.auto_step = false
	launch = load("res://missions/launch/Launch.tscn").instantiate()
	launch.earth = false
	tree.root.add_child(launch)
	launch.start_tutorial()
	launch._start_arrival()
	arrival = launch._arrival
	arrival.autopilot = false


func after() -> void:
	HUD.clear()
	tree.paused = false
	launch.free()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true


func test_the_ship_flips_end_over_end_before_it_burns() -> void:
	_until("flip")
	var nose := _nose()
	var pulses := 0
	var quiet := 0
	var was := false
	while arrival.phase == "flip":
		check_eq(arrival._rocket.flame, 0.0, "no burn while turning")
		var now := arrival._rcs.firing()
		pulses += int(now and not was)
		quiet += int(not now)
		was = now
		_run(DT)
	check(pulses >= 2 and quiet > 60, "pulse, coast, pulse (%d pulses, %d quiet frames)" % [pulses, quiet])
	check(_nose().dot(nose) < -0.98, "engine first (%.3f)" % _nose().dot(nose))
	_run(DT)
	check_eq(arrival._rocket.flame, 1.0, "then the burn")


func test_after_cutoff_the_jets_trim_and_the_orbit_closes_before_capture_complete() -> void:
	_until("orbit")
	var pulses := arrival._rcs.pulses
	check(arrival.orbit_closed() < 0.1, "not closed yet")
	_run(Tuning.ARRIVAL_ORBIT_S * Tuning.ARRIVAL_CLOSED + 0.1)
	check(arrival._rcs.pulses > pulses, "trimmed on the jets")
	check_eq(arrival.phase, "orbit", "still watching")
	check_near(arrival.orbit_closed(), 1.0, 0.001, "closed")
	check(arrival._rcs.rate.length() < 0.05, "settled (%.3f rad/s)" % arrival._rcs.rate.length())


func _nose() -> Vector3:
	arrival.render()
	return (arrival._rocket as Node3D).global_basis.y.normalized()


func _until(phase: String) -> void:
	for i in 3600:
		if arrival.phase == phase:
			return
		_run(DT)
	check(false, "never reached " + phase)


func _run(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		if HUD.is_teaching():
			HUD.clear()
		Link.advance(DT)
		arrival.step(DT)
		arrival.render()
