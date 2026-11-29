extends "res://tests/TestCase.gd"
## The periapsis burn at Mars: an explicit pause that says to lower, then resume.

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


func test_pauses_once_and_says_to_lower_with_the_gauge_lit() -> void:
	_run(Tuning.ARRIVAL_TEACH_AT_S - 0.1)
	check(not HUD.is_teaching(), "the picture is seen first")
	_run(0.2)
	check(HUD.is_teaching() and tree.paused, "paused to teach")
	var said := StoryText.text("teach", "periapsis")
	check(said.contains("Hold S") and said.contains("LOWER") and said.contains("green"), said)
	check(arrival._overlay.highlight, "gauge highlighted")
	check(arrival._overlay_layer.layer > HUD._teach.layer, "above the dim")
	HUD.clear()      # Space
	arrival.render()
	check(not arrival._overlay.highlight and arrival._overlay_layer.layer < HUD._teach.layer,
		"back to normal")
	_run(2.0)
	check(not HUD.is_teaching(), "once only")


func test_gauge_marker_drops_into_the_band_as_the_orbit_lowers() -> void:
	var overlay: MarsArrivalOverlay = arrival._overlay
	var high := overlay.gauge_y(Tuning.ARRIVAL_PERIAPSIS_KM)
	var top := overlay.gauge_y(Tuning.ARRIVAL_TARGET_KM + Tuning.ARRIVAL_CORRIDOR_KM)
	var aim := overlay.gauge_y(Tuning.ARRIVAL_TARGET_KM)
	check(high < top and top < aim, "screen y grows as the orbit lowers (%.0f %.0f %.0f)" % [high, top, aim])
	overlay.periapsis = Tuning.ARRIVAL_PERIAPSIS_KM
	check(overlay.order().begins_with("HOLD S TO LOWER"), overlay.order())
	overlay.periapsis = Tuning.ARRIVAL_TARGET_KM
	overlay.in_corridor = true
	check(overlay.order().begins_with("IN THE BAND"), overlay.order())
	overlay.periapsis = 100.0
	overlay.in_corridor = false
	check(overlay.order().begins_with("HOLD W TO RAISE"), overlay.order())


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		Link.advance(DT)
		arrival.step(DT)
		arrival.render()
