extends "res://tests/TestCase.gd"
## Link command states (CONTRACTS §12): sent -> received -> confirmed, where
## confirmed means a snapshot taken after the command reached the craft is
## back on Earth, so the picture shows its effect.

const DT := 1.0 / 60.0


class Craft:
	var x := 0.0
	var got: Array = []
	func get_true_state() -> Dictionary:
		return {"position": Vector3(x, 0, 0), "applied": got.size()}


var craft: Craft
var confirmed: Array = []


func before() -> void:
	Link.auto_step = false
	Link.dev_scale = 1.0
	Tuning.FEED_DELAY = 2.0
	Link.reset(2.0)
	craft = Craft.new()
	Link.set_craft(craft)
	confirmed = []
	Link.command_arrived.connect(_on_arrived)
	Link.command_confirmed.connect(_on_confirmed)


func after() -> void:
	Link.command_arrived.disconnect(_on_arrived)
	Link.command_confirmed.disconnect(_on_confirmed)
	Link.dev_scale = 1.0
	Tuning.FEED_DELAY = 0.0
	Link.reset(0.0)
	Link.auto_step = true


func _on_arrived(cmd: Dictionary) -> void:
	craft.got.append(cmd)


func _on_confirmed(cmd: Dictionary) -> void:
	confirmed.append({"cmd": cmd, "at": Link.now, "shown_applied": int(Link.displayed_state().get("applied", 0))})


func _step(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		Link.advance(DT)


func _state_of(id: int) -> String:
	for s in Link.command_states():
		if s["id"] == id:
			return s["state"]
	return ""


func test_lifecycle_sent_received_confirmed_then_forgotten() -> void:
	check_eq(Link.command_status(), "idle", "idle at start")
	var id := Link.send({"type": "jump"})
	check_eq(_state_of(id), "sent", "sent")
	check_eq(Link.command_status(), "sent", "summary sent")
	_step(2.05)
	check_eq(_state_of(id), "received", "received after the delay")
	check_eq(Link.command_status(), "received", "summary received")
	_step(2.2)
	check_eq(_state_of(id), "confirmed", "confirmed about one more delay later")
	check_eq(confirmed.size(), 1, "command_confirmed once")
	_step(Tuning.COMMAND_CONFIRMED_SHOW_S + 0.1)
	check_eq(_state_of(id), "", "forgotten after the green hold")
	check_eq(Link.command_status(), "idle", "back to idle")


func test_confirmed_only_when_the_picture_shows_the_effect() -> void:
	Link.send({"type": "a"})
	_step(6.0)
	check_eq(confirmed.size(), 1, "confirmed")
	check_eq(confirmed[0]["shown_applied"], 1, "the displayed state already includes the command")


func test_delay_rising_after_arrival_does_not_confirm_early() -> void:
	Link.send({"type": "a"})
	_step(2.05)  # received
	Link.dev_scale = 1.5  # telemetry from now on takes 3 s
	_step(6.0)
	check_eq(confirmed.size(), 1, "confirmed eventually")
	check_eq(confirmed[0]["shown_applied"], 1, "never green before the picture shows it")


func test_delay_falling_confirms_with_the_faster_telemetry() -> void:
	Link.send({"type": "a"})
	_step(2.05)
	Link.dev_scale = 0.25  # 0.5 s now; snapshots already in flight keep their own time
	_step(2.3)
	check_eq(confirmed.size(), 1, "confirmed by about the old arrival time at the latest")
	check_eq(confirmed[0]["shown_applied"], 1, "and the picture shows it")


func test_blackout_after_receipt_holds_received_until_telemetry_returns() -> void:
	var id := Link.send({"type": "a"})
	_step(2.02)
	Link.blackout(5.0)
	_step(4.9)
	check_eq(_state_of(id), "received", "no snapshot left Mars: still received")
	_step(3.0)
	check_eq(_state_of(id), "confirmed", "confirmed once telemetry flows again")
	check_eq(confirmed[0]["shown_applied"], 1, "with the effect on screen")


func test_command_sent_during_blackout_stays_sent() -> void:
	Link.blackout(3.0)
	var id := Link.send({"type": "a"})
	_step(2.5)
	check_eq(_state_of(id), "sent", "held on Earth")
	check_eq(Link.command_status(), "sent", "summary")


func test_live_feed_confirms_one_snapshot_after_receipt() -> void:
	Tuning.FEED_DELAY = 0.0
	Link.send({"type": "a"})
	_step(2.02)
	var arrive_t := Link.now
	_step(0.3)
	check_eq(confirmed.size(), 1, "confirmed almost at once with live video")
	check(confirmed[0]["at"] - arrive_t <= 2.0 / Tuning.SNAPSHOT_HZ + 0.02, "within a snapshot or two")
	check_eq(confirmed[0]["shown_applied"], 1, "and visible")


func test_program_upload_follows_its_longer_transit() -> void:
	var size := int(Tuning.BANDWIDTH_BYTES_PER_S * 1.0)
	var id := Link.send({"type": "program", "name": "p", "program": [], "size_bytes": size})
	_step(2.5)
	check_eq(_state_of(id), "sent", "upload still in transit (delay + size/bandwidth)")
	_step(0.6)
	check_eq(_state_of(id), "received", "arrived after 3 s")
	_step(2.3)
	check_eq(_state_of(id), "confirmed", "confirmed one delay later")


func test_many_commands_keep_order_and_each_confirms_once() -> void:
	var ids: Array[int] = []
	for i in 12:
		ids.append(Link.send({"type": "n", "i": i}))
		if i == 6:
			Link.dev_scale = 0.6  # shorter delay part-way: later ones must not overtake
		_step(0.1)
	var seen_orders: Array = []
	for t in 80:
		_step(0.1)
		var listed := Link.command_states().map(func(s: Dictionary) -> int: return s["id"])
		var sorted := listed.duplicate()
		sorted.sort()
		check_eq(listed, sorted, "oldest first at every moment")
	check_eq(confirmed.size(), 12, "every command confirmed")
	for i in confirmed.size():
		check_eq(confirmed[i]["cmd"]["i"], i, "confirmed in send order")
		check(confirmed[i]["shown_applied"] >= i + 1, "each visible when confirmed")


func test_reset_clears_every_state() -> void:
	Link.send({"type": "a"})
	_step(2.05)
	Link.send({"type": "b"})
	Link.reset(1.0)
	check_eq(Link.command_states().size(), 0, "nothing listed")
	check_eq(Link.command_status(), "idle", "idle")
	_step(5.0)
	check_eq(confirmed.size(), 0, "nothing confirms from before the reset")


func test_without_a_craft_commands_still_confirm() -> void:
	Link.reset(1.0)  # no set_craft: title, cards, tests
	Tuning.FEED_DELAY = 1.0
	var id := Link.send({"type": "a"})
	_step(1.05)
	check_eq(_state_of(id), "received", "received")
	_step(1.2)
	check_eq(_state_of(id), "confirmed", "confirmed after a round trip")


func test_states_carry_the_contract_keys() -> void:
	Link.send({"type": "a"})
	var s: Dictionary = Link.command_states()[0]
	for k: String in ["id", "cmd", "state", "sent_at", "arrive_at"]:
		check(s.has(k), "has %s" % k)
	check_eq(Link.in_flight_commands().size(), 1, "in_flight_commands unchanged: sent only")
	_step(2.05)
	check_eq(Link.in_flight_commands().size(), 0, "received ones leave in_flight_commands")


func test_green_expires_during_a_blackout() -> void:
	var id := Link.send({"type": "a"})
	_step(4.3)
	check_eq(_state_of(id), "confirmed", "confirmed")
	Link.blackout(10.0)
	_step(Tuning.COMMAND_CONFIRMED_SHOW_S + 0.2)
	check_eq(_state_of(id), "", "the green light does not stay on through loss of signal")
	check_eq(Link.command_status(), "idle", "idle")


func test_a_freed_craft_does_not_strand_commands_in_received() -> void:
	var temp := Node.new()
	temp.set_script(null)
	Link.set_craft(temp)
	temp.free()
	var id := Link.send({"type": "a"})
	_step(4.4)
	check_eq(_state_of(id), "confirmed", "falls back to a round trip")


func test_reset_from_a_confirmed_handler_is_safe() -> void:
	var once := func(_cmd: Dictionary) -> void: Link.reset(1.0)
	Link.command_confirmed.connect(once, CONNECT_ONE_SHOT)
	Link.send({"type": "a"})
	Link.send({"type": "b"})
	_step(6.0)
	check_eq(Link.command_states().size(), 0, "cleared, no crash")
