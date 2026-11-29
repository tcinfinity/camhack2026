extends "res://tests/TestCase.gd"
## The uplink pad's rocket: it waits beside the road and flies the banked cargo
## up when Earth sees the rover bank. Looks only.

const DT := 1.0 / 60.0

var cargo: RunCargo


func before() -> void:
	var level := RunLevel.endless("test")
	level.append_chunk({"slope": 0.0, "length": 400.0, "pads": [50.0]})
	RunState.begin("prospect", "plains_of_dust", 20)
	cargo = RunCargo.new()
	tree.root.add_child(cargo)
	cargo.build(level)


func after() -> void:
	cargo.free()
	HUD.clear()
	RunState.active = false


func test_the_rocket_waits_clear_of_the_road() -> void:
	var rocket: BankRocket = cargo.pad_rocket(0)
	var half_road := Tuning.RUN_LANES * Tuning.RUN_LANE_WIDTH * 0.5
	check(absf(rocket.global_position.x) > half_road + 0.5, "x %.1f" % rocket.global_position.x)
	check(not rocket.flying, "on its stand")


func test_banking_launches_it_and_it_accelerates_away_then_goes() -> void:
	var rocket: BankRocket = cargo.pad_rocket(0)
	cargo._pads[0]["banked"] = 5
	cargo.update_view(DT, {"distance": 51.0})
	check(rocket.flying, "lit as Earth sees the bank")
	var heights: Array[float] = []
	for second in 3:
		heights.append(rocket.altitude())
		for i in 60:
			cargo.update_view(DT, {"distance": 51.0})
	check(heights[1] > heights[0] and heights[2] - heights[1] > heights[1] - heights[0],
		"accelerating: %s" % [heights])
	for i in roundi(Tuning.RUN_BANK_ROCKET_S / DT):
		cargo.update_view(DT, {"distance": 51.0})
	check(not is_instance_valid(rocket) or rocket.is_queued_for_deletion(), "gone in the end")


func test_an_empty_pass_leaves_it_on_the_stand() -> void:
	cargo._pads[0]["banked"] = 0
	cargo.update_view(DT, {"distance": 51.0})
	check(not cargo.pad_rocket(0).flying)
