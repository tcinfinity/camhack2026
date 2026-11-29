extends "res://tests/TestCase.gd"
## Link contract tests (§2). Worker A extends these in M1.

const DT := 1.0 / 60.0


class FakeCraft:
	var x := 0.0
	var extra := {}
	func get_true_state() -> Dictionary:
		var state := {"position": Vector3(x, 0, 0), "lane": 1}
		state.merge(extra)
		return state


var arrived: Array = []
var radio_lines: Array = []
var delays: Array = []
var blackout_events: Array = []


func before() -> void:
	Link.auto_step = false
	Link.downlink_scale = 1.0  # missions set 0 (live video); these tests cover the full model
	Link.reset(2.0)
	arrived = []
	radio_lines = []
	delays = []
	blackout_events = []
	Link.command_arrived.connect(_on_arrived)
	Link.radio_arrived.connect(_on_radio)
	Link.delay_changed.connect(_on_delay)
	Link.blackout_started.connect(_on_blackout_started)
	Link.blackout_ended.connect(_on_blackout_ended)


func after() -> void:
	Link.command_arrived.disconnect(_on_arrived)
	Link.radio_arrived.disconnect(_on_radio)
	Link.delay_changed.disconnect(_on_delay)
	Link.blackout_started.disconnect(_on_blackout_started)
	Link.blackout_ended.disconnect(_on_blackout_ended)
	Link.dev_scale = 1.0  # reset() deliberately keeps it
	Link.reset(0.0)
	Link.auto_step = true


func _on_arrived(cmd: Dictionary) -> void:
	arrived.append({"cmd": cmd, "at": Link.now})


func _on_radio(line_id: String, lateness: float) -> void:
	radio_lines.append({"id": line_id, "lateness": lateness, "at": Link.now})


func _on_delay(d: float) -> void:
	delays.append(d)


func _on_blackout_started(duration: float) -> void:
	blackout_events.append("start %.1f" % duration)


func _on_blackout_ended() -> void:
	blackout_events.append("end")


func _step(seconds: float, craft: FakeCraft = null, speed := 0.0) -> void:
	var n := int(round(seconds / DT))
	for i in n:
		if craft != null:
			craft.x += speed * DT
		Link.advance(DT)


func test_command_arrives_no_earlier_than_delay() -> void:
	Link.send({"type": "jump"})
	_step(1.95)
	check_eq(arrived.size(), 0, "arrived early")
	_step(0.1)
	check_eq(arrived.size(), 1, "arrived after delay")
	check(arrived[0]["at"] >= 2.0 - 0.0001, "arrival time >= delay")


func test_delivery_order_is_preserved() -> void:
	Link.send({"type": "a"})
	_step(0.5)
	Link.delay = 0.5  # the second command would overtake without ordering
	Link.send({"type": "b"})
	_step(3.0)
	check_eq(arrived.size(), 2, "both arrived")
	check_eq(arrived[0]["cmd"]["type"], "a", "first")
	check_eq(arrived[1]["cmd"]["type"], "b", "second")


func test_displayed_state_is_delayed_and_interpolated() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	check(Link.displayed_state().is_empty(), "nothing displayed before first arrival")
	_step(6.0, craft, 10.0)
	var shown: Dictionary = Link.displayed_state()
	var lag: float = craft.x - shown["position"].x
	# 2 s delay at 10 m/s = 20 m behind, plus up to two snapshot intervals of buffering.
	check(lag >= 20.0 - 0.01 and lag <= 22.5, "lag %f not in [20, 22.5]" % lag)
	var before_x: float = shown["position"].x
	_step(DT * 2.0, craft, 10.0)
	var moved: float = Link.displayed_state()["position"].x - before_x
	check(moved > 0.0 and moved < 1.0, "moves smoothly between snapshots, moved %f" % moved)
	check_eq(shown["lane"], 1, "non-numeric values pass through")


func test_blackout_holds_then_releases() -> void:
	Link.send({"type": "jump"})
	_step(1.0)
	Link.blackout(5.0)
	check(Link.is_blackout(), "blackout active")
	_step(4.9)
	check_eq(arrived.size(), 0, "held during blackout")
	_step(0.2)
	check(not Link.is_blackout(), "blackout over")
	check_eq(arrived.size(), 0, "still needs the rest of its transit")
	_step(1.0)
	check_eq(arrived.size(), 1, "released after blackout")
	check(arrived[0]["at"] >= 7.0 - 0.0001, "arrived at delay + blackout")


func test_landing_distance() -> void:
	for f: float in [0.0, Link.delay]:
		Tuning.FEED_DELAY = f
		check_near(Link.landing_distance(10.0), 10.0 * (2.0 + f), 0.0001, "v * (d + %.0f)" % f)
	Tuning.FEED_DELAY = 0.0


# --- ramp ---------------------------------------------------------------------

func test_ramp_is_linear_and_ends_on_target() -> void:
	Link.ramp_delay(3.0, 4.0)
	_step(2.0)
	check_near(Link.delay, 2.5, 0.02, "halfway")
	_step(2.1)
	check_near(Link.delay, 3.0, 0.0001, "target")
	_step(1.0)
	check_near(Link.delay, 3.0, 0.0001, "stays on target")
	check(delays.size() > 100, "delay_changed fires during the ramp")
	for i in range(1, delays.size()):
		check(delays[i] >= delays[i - 1], "ramp up never steps down")


func test_ramp_with_zero_seconds_is_immediate() -> void:
	Link.ramp_delay(0.5, 0.0)
	check_near(Link.delay, 0.5, 0.0001, "immediate")
	check_eq(delays.size(), 1, "one delay_changed")


func test_assigning_delay_cancels_a_ramp() -> void:
	Link.ramp_delay(4.0, 4.0)
	_step(1.0)
	Link.delay = 1.0
	_step(2.0)
	check_near(Link.delay, 1.0, 0.0001, "ramp did not overwrite the assignment")


func test_delay_never_negative() -> void:
	Link.delay = -3.0
	check_near(Link.delay, 0.0, 0.0001, "clamped")
	Link.ramp_delay(-1.0, 1.0)
	_step(1.5)
	check_near(Link.delay, 0.0, 0.0001, "ramp target clamped")


func test_command_uses_delay_at_send_time_during_ramp() -> void:
	Link.ramp_delay(4.0, 2.0)
	_step(1.0)  # delay is now about 3.0
	var d := Link.delay
	Link.send({"type": "jump"})
	_step(d - 0.05)
	check_eq(arrived.size(), 0, "not before the delay it was sent with")
	_step(0.1)
	check_eq(arrived.size(), 1, "arrives after the delay it was sent with")


# --- radio --------------------------------------------------------------------

func test_radio_arrives_late_by_delay() -> void:
	Link.radio("run_start")
	_step(1.95)
	check_eq(radio_lines.size(), 0, "radio early")
	_step(0.1)
	check_eq(radio_lines.size(), 1, "radio arrived")
	check_eq(radio_lines[0]["id"], "run_start", "line id")
	check_near(radio_lines[0]["lateness"], 2.0, 0.03, "lateness is the delay")


func test_radio_lateness_includes_blackout() -> void:
	Link.radio("mining_conjunction")
	_step(1.0)
	Link.blackout(3.0)
	_step(3.5)
	check_eq(radio_lines.size(), 0, "held by the blackout")
	_step(0.6)
	check_eq(radio_lines.size(), 1, "released")
	check_near(radio_lines[0]["lateness"], 5.0, 0.03, "delay + blackout")


func test_radio_order_is_preserved_when_delay_drops() -> void:
	Link.radio("a")
	_step(0.5)
	Link.delay = 0.2
	Link.radio("b")
	_step(2.0)
	check_eq(radio_lines.size(), 2, "both lines")
	check_eq(radio_lines[0]["id"], "a", "first")
	check_eq(radio_lines[1]["id"], "b", "second")


# --- order and in-flight views -------------------------------------------------

func test_small_command_does_not_overtake_program_upload() -> void:
	var size := int(Tuning.BANDWIDTH_BYTES_PER_S * 2.0)  # 2 s of extra transit
	Link.send({"type": "program", "name": "p", "program": [], "size_bytes": size})
	Link.send({"type": "drill"})
	_step(3.9)
	check_eq(arrived.size(), 0, "upload takes delay + size / bandwidth")
	_step(0.2)
	check_eq(arrived.size(), 2, "both arrive together")
	check_eq(arrived[0]["cmd"]["type"], "program", "program first")
	check_eq(arrived[1]["cmd"]["type"], "drill", "then the command")


func test_many_commands_keep_send_order() -> void:
	for i in 20:
		Link.send({"type": "n", "i": i})
		Link.delay = 2.0 - i * 0.09
		_step(0.05)
	_step(3.0)
	check_eq(arrived.size(), 20, "all arrived")
	for i in arrived.size():
		check_eq(arrived[i]["cmd"]["i"], i, "order")
	for i in range(1, arrived.size()):
		check(arrived[i]["at"] >= arrived[i - 1]["at"], "arrival times do not go back")


func test_in_flight_commands_report_remaining_and_progress() -> void:
	var first := Link.send({"type": "jump"})
	_step(0.5)
	var second := Link.send({"type": "lane_left"})
	check(second > first, "ids increase")
	var flying := Link.in_flight_commands()
	check_eq(flying.size(), 2, "two in flight")
	check_eq(flying[0]["id"], first, "soonest first")
	check_near(flying[0]["remaining"], 1.5, 0.02, "remaining")
	check_near(flying[0]["progress"], 0.25, 0.02, "progress")
	check_near(flying[1]["progress"], 0.0, 0.0001, "just sent")
	_step(2.6)
	check_eq(Link.in_flight_commands().size(), 0, "empty after arrival")


func test_packets_in_flight_lists_all_kinds() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	Link.send({"type": "jump"})
	Link.radio("run_start")
	_step(1.0)
	var counts := {}
	for p in Link.packets_in_flight():
		var key := "%s/%s" % [p["kind"], p["what"]]
		counts[key] = counts.get(key, 0) + 1
		check(p["progress"] >= 0.0 and p["progress"] <= 1.0, "progress in 0..1")
	check_eq(counts.get("up/cmd", 0), 1, "one command up")
	check_eq(counts.get("down/radio", 0), 1, "one radio line down")
	check(counts.get("down/telemetry", 0) >= 9, "about 10 snapshots a second going down")


# --- interpolation --------------------------------------------------------------

func test_interpolation_between_two_snapshots() -> void:
	var a := {"x": 0.0, "position": Vector3.ZERO, "p2": Vector2.ZERO, "hull": 3, "program_state": "idle"}
	var b := {"x": 10.0, "position": Vector3(4, 0, 8), "p2": Vector2(2, 6), "hull": 2, "program_state": "running"}
	var mid: Dictionary = Link._lerp_state(a, b, 0.25)
	check_near(mid["x"], 2.5, 0.0001, "float")
	check(mid["position"].is_equal_approx(Vector3(1, 0, 2)), "Vector3")
	check(mid["p2"].is_equal_approx(Vector2(0.5, 1.5)), "Vector2")
	check_eq(mid["hull"], 2, "ints take the newest value")
	check_eq(mid["program_state"], "running", "strings take the newest value")


func test_rotation_interpolates_the_short_way() -> void:
	var a := {"rotation": deg_to_rad(170.0)}
	var b := {"rotation": deg_to_rad(-170.0)}
	var mid: Dictionary = Link._lerp_state(a, b, 0.5)
	check_near(absf(wrapf(mid["rotation"], -PI, PI)), PI, 0.001, "through 180, not through 0")


func test_new_or_retyped_keys_take_the_newest_value() -> void:
	var mid: Dictionary = Link._lerp_state({"a": 1.0, "b": 1}, {"a": 2.0, "b": 2.0, "c": "x"}, 0.5)
	check_near(mid["a"], 1.5, 0.0001, "same type is interpolated")
	check_near(mid["b"], 2.0, 0.0001, "type changed")
	check_eq(mid["c"], "x", "key only in the newest")


func test_displayed_state_is_continuous() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	_step(3.0, craft, 10.0)
	var last: float = Link.displayed_state()["position"].x
	for i in 120:
		_step(DT, craft, 10.0)
		var x: float = Link.displayed_state()["position"].x
		var moved := x - last
		# 10 m/s at 60 Hz is 0.167 m a tick.
		check(moved >= -0.0001 and moved < 0.35, "tick %d moved %f" % [i, moved])
		last = x


func test_displayed_state_carries_snapshot_time() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	_step(4.0, craft, 1.0)
	var shown := Link.displayed_state()
	check(shown.has("t"), "has t")
	check_near(Link.now - float(shown["t"]), 2.1, 0.11, "t is about delay behind now")
	check_near(Link.displayed_age(), 2.05, 0.06, "displayed_age")


func test_set_craft_drops_snapshots_of_the_old_craft() -> void:
	var old := FakeCraft.new()
	old.x = 500.0
	Link.set_craft(old)
	_step(3.0)
	var fresh := FakeCraft.new()
	Link.set_craft(fresh)
	check(Link.displayed_state().is_empty(), "nothing shown for the new craft yet")
	_step(1.0)
	check(Link.displayed_state().is_empty(), "old snapshots in flight were dropped")
	_step(1.5)
	check_near(Link.displayed_state()["position"].x, 0.0, 0.0001, "shows the new craft")


func test_true_state_is_live() -> void:
	check(Link.true_state().is_empty(), "no craft")
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	craft.x = 7.0
	check_near(Link.true_state()["position"].x, 7.0, 0.0001, "live")


# --- blackout -------------------------------------------------------------------

func test_blackout_freezes_the_picture_and_ages_it() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	_step(4.0, craft, 10.0)
	Link.blackout(5.0)
	_step(0.2, craft, 10.0)
	var frozen: float = Link.displayed_state()["position"].x
	var age := Link.displayed_age()
	_step(4.0, craft, 10.0)
	check_near(Link.displayed_state()["position"].x, frozen, 0.0001, "picture frozen")
	check_near(Link.displayed_age(), age + 4.0, 0.02, "age counts up")
	check_near(Link.blackout_remaining(), 0.8, 0.02, "remaining")


func test_blackout_snapshots_go_to_history_but_are_not_sent() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	_step(3.0, craft, 10.0)
	Link.blackout(2.0)
	_step(0.05, craft, 10.0)
	var history_before := Link.history.size()
	var down_before := _count_packets("telemetry")
	_step(1.9, craft, 10.0)
	check(Link.history.size() >= history_before + 18, "history keeps recording")
	check_eq(_count_packets("telemetry"), down_before, "nothing new transmitted")
	_step(6.0, craft, 10.0)
	# Back to normal: shown state is delay (+ buffering) behind again.
	var lag: float = craft.x - Link.displayed_state()["position"].x
	check(lag >= 20.0 - 0.01 and lag <= 22.5, "lag after blackout %f" % lag)


func test_command_sent_during_blackout_is_held() -> void:
	Link.blackout(3.0)
	_step(1.0)
	Link.send({"type": "jump"})
	_step(1.9)
	check_eq(arrived.size(), 0, "held on Earth")
	check_near(Link.in_flight_commands()[0]["progress"], 0.0, 0.0001, "no progress while dark")
	_step(2.0)
	check_eq(arrived.size(), 0, "still in transit after the link returns")
	_step(0.2)
	check_eq(arrived.size(), 1, "arrives a full delay after the link returned")


func test_blackout_signals_fire_once() -> void:
	Link.blackout(2.0)
	_step(0.5)
	Link.blackout(2.0)  # extends, does not restart
	_step(1.9)
	check(Link.is_blackout(), "extended")
	_step(0.2)
	check_eq(blackout_events, ["start 2.0", "end"], "one start, one end")
	Link.blackout(0.0)
	check(not Link.is_blackout(), "zero duration is ignored")


func test_reset_ends_blackout_and_clears_everything() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	Link.send({"type": "jump"})
	Link.radio("a")
	_step(1.0)
	Link.blackout(10.0)
	Link.ramp_delay(9.0, 5.0)
	Link.reset(0.7)
	check(not Link.is_blackout(), "blackout ended")
	check_eq(blackout_events.back(), "end", "blackout_ended emitted")
	check_near(Link.delay, 0.7, 0.0001, "new delay")
	check_near(Link.now, 0.0, 0.0001, "clock reset")
	check_eq(Link.history.size(), 0, "history cleared")
	check_eq(Link.packets_in_flight().size(), 0, "queues cleared")
	_step(3.0)
	check_eq(arrived.size(), 0, "old command gone")
	check_eq(radio_lines.size(), 0, "old radio gone")
	check_near(Link.delay, 0.7, 0.0001, "old ramp gone")


func test_history_records_every_snapshot_with_time() -> void:
	var craft := FakeCraft.new()
	Link.set_craft(craft)
	_step(2.0, craft, 1.0)
	check(Link.history.size() >= 19 and Link.history.size() <= 21, "10 Hz, got %d" % Link.history.size())
	for i in range(1, Link.history.size()):
		check(Link.history[i]["t"] > Link.history[i - 1]["t"], "time increases")


func test_zero_delay_delivers_on_the_next_tick() -> void:
	Link.delay = 0.0
	Link.send({"type": "jump"})
	_step(DT)
	check_eq(arrived.size(), 1, "delivered")


func _count_packets(what: String) -> int:
	var n := 0
	for p in Link.packets_in_flight():
		if p["what"] == what:
			n += 1
	return n


# --- delay_scale ------------------------------------------------------------------

func test_delay_scale_multiplies_the_delay() -> void:
	Link.delay_scale = 0.5
	check_near(Link.delay, 1.0, 0.0001, "2.0 * 0.5")
	check_near(Link.base_delay, 2.0, 0.0001, "base unchanged")
	check_near(delays.back(), 1.0, 0.0001, "delay_changed carries the effective delay")
	Link.send({"type": "jump"})
	_step(0.95)
	check_eq(arrived.size(), 0, "not before the scaled delay")
	_step(0.1)
	check_eq(arrived.size(), 1, "arrives after the scaled delay")
	check_near(Link.landing_distance(10.0), 10.0 * (1.0 + Tuning.FEED_DELAY), 0.0001, "landing distance uses the effective delay")


func test_ramp_continues_under_delay_scale() -> void:
	Link.ramp_delay(4.0, 4.0)
	_step(1.0)
	Link.delay_scale = 0.5
	check_near(Link.delay, 1.25, 0.02, "half of 2.5")
	_step(1.0)
	check_near(Link.base_delay, 3.0, 0.02, "base keeps ramping")
	check_near(Link.delay, 1.5, 0.02, "effective follows")
	Link.delay_scale = 1.0
	check_near(Link.delay, 3.0, 0.02, "boost over: back on the ramp")
	_step(2.1)
	check_near(Link.delay, 4.0, 0.0001, "ramp finishes")


func test_assigning_delay_sets_the_base_under_a_scale() -> void:
	Link.delay_scale = 0.5
	Link.delay = 3.0
	check_near(Link.base_delay, 3.0, 0.0001, "base")
	check_near(Link.delay, 1.5, 0.0001, "effective")


func test_reset_restores_delay_scale() -> void:
	Link.delay_scale = 0.25
	Link.reset(2.0)
	check_near(Link.delay_scale, 1.0, 0.0001, "scale reset")
	check_near(Link.delay, 2.0, 0.0001, "delay")


func test_delay_scale_never_negative() -> void:
	Link.delay_scale = -1.0
	check_near(Link.delay, 0.0, 0.0001, "clamped to 0")


# --- nudge_delay (debug F2/F3) -----------------------------------------------------

func test_nudge_shifts_a_running_ramp_without_cancelling_it() -> void:
	Link.ramp_delay(4.0, 4.0)  # 2.0 -> 4.0
	_step(1.0)                  # base about 2.5
	Link.nudge_delay(0.5)
	check_near(Link.delay, 3.0, 0.02, "shifted now")
	_step(1.0)
	check_near(Link.delay, 3.5, 0.02, "still ramping, 0.5 higher")
	_step(2.1)
	check_near(Link.delay, 4.5, 0.0001, "ends 0.5 above the old target")


func test_nudge_without_a_ramp_and_clamping() -> void:
	Link.nudge_delay(-0.5)
	check_near(Link.delay, 1.5, 0.0001, "down 0.5")
	Link.nudge_delay(-5.0)
	check_near(Link.delay, 0.0, 0.0001, "never below 0")
	Link.ramp_delay(1.0, 2.0)
	Link.nudge_delay(-3.0)
	_step(2.1)
	check_near(Link.delay, 0.0, 0.0001, "ramp endpoints clamp at 0 too")


func test_nudge_respects_delay_scale() -> void:
	Link.delay_scale = 0.5
	Link.nudge_delay(1.0)
	check_near(Link.base_delay, 3.0, 0.0001, "base moves")
	check_near(Link.delay, 1.5, 0.0001, "effective is base * scale")


func test_debug_f3_during_a_ramp_keeps_ramping() -> void:
	Link.ramp_delay(4.0, 4.0)
	_step(1.0)
	var key := InputEventKey.new()
	key.keycode = KEY_F3
	key.pressed = true
	Debug._unhandled_key_input(key)
	_step(3.1)
	check_near(Link.delay, 4.5, 0.0001, "issue #35 finding 5: F3 no longer cancels the ramp")


# --- dev_scale (dev panel, - / = keys) ------------------------------------------------

func test_dev_scale_multiplies_the_effective_delay() -> void:
	Link.dev_scale = 0.5
	check_near(Link.delay, 1.0, 0.0001, "2.0 * 0.5")
	check_near(Link.base_delay, 2.0, 0.0001, "base unchanged")
	check_near(Link.landing_distance(10.0), 10.0 * (1.0 + Tuning.FEED_DELAY), 0.0001, "landing distance follows")
	Link.delay_scale = 0.5
	check_near(Link.delay, 0.5, 0.0001, "stacks with delay_scale")
	Link.send({"type": "jump"})
	_step(0.45)
	check_eq(arrived.size(), 0, "not before the effective delay")
	_step(0.1)
	check_eq(arrived.size(), 1, "commands use the effective delay")
	Link.dev_scale = 1.0


func test_dev_scale_survives_reset_and_ramps() -> void:
	Link.dev_scale = 0.5
	Link.reset(3.0)
	check_near(Link.dev_scale, 0.5, 0.0001, "reset keeps dev_scale")
	check_near(Link.delay, 1.5, 0.0001, "new mission delay is scaled")
	Link.ramp_delay(4.0, 1.0)
	_step(1.1)
	check_near(Link.delay, 2.0, 0.0001, "ramp target is scaled too")
	Link.dev_scale = -1.0
	check_near(Link.delay, 0.0, 0.0001, "clamped at 0")
	Link.dev_scale = 1.0
	check_near(Link.delay, 4.0, 0.0001, "back to the game as designed")
