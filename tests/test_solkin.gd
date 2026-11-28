extends "res://tests/TestCase.gd"
## Solkin encounter in the Run mission (behind GameState.flags.solkin_encounter).

const DT := 1.0 / 60.0

var run: Node = null
var _flag_was := false


func before() -> void:
	Link.auto_step = false
	GameState.demo_mode = false
	GameState.ore = 0
	GameState.solkin_trust = 0
	_flag_was = GameState.flag("solkin_encounter")


func after() -> void:
	if run != null:
		run.free()
		run = null
	GameState.flags["solkin_encounter"] = _flag_was
	Link.reset(0.0)
	Link.auto_step = true
	HUD.set_mode("")


func test_off_by_default_builds_nothing() -> void:
	GameState.flags["solkin_encounter"] = false
	_start()
	check(run._solkin == null, "no encounter with the flag off")


func test_good_reply_raises_trust_and_gives_ore_two_delays_later() -> void:
	_start_on()
	_tick_until_typing()
	var e: Dictionary = run._solkin.encounters[0]
	check(run._solkin.panel.visible, "message card open")
	_tick(0.5)
	check(run._solkin.choose(0), "reply accepted while typing")
	var sent := Link.in_flight_commands()
	check(sent.size() == 1 and sent[0]["cmd"]["type"] == "reply", "reply goes up the link")
	_tick(Link.delay + 0.1)
	check_eq(GameState.solkin_trust, 0, "not yet: the answer is on its way back")
	_tick(Link.delay + 0.2)
	check_eq(GameState.solkin_trust, 1, "trust after the answer comes back")
	check_eq(GameState.ore - _ore_from_course(), Tuning.RUN_SOLKIN_ORE, "gift ore")
	check(not run._solkin.choose(1), "only one reply")
	check_eq(e["choice"], 0, "choice kept")


func test_bad_reply_gives_nothing() -> void:
	_start_on()
	_tick_until_typing()
	run._solkin.choose(1)
	_tick(Link.delay * 2.0 + 0.5)
	check_eq(GameState.solkin_trust, 0, "no trust for a bad reply")


func test_no_reply_closes_when_the_message_ends() -> void:
	_start_on()
	_tick_until_typing()
	var e: Dictionary = run._solkin.encounters[0]
	var message: String = e["message"]
	_tick(message.length() / Tuning.RUN_SOLKIN_CPS + Tuning.RUN_SOLKIN_GRACE_S + 0.2)
	check_eq(e["state"], RunSolkin.CLOSED, "closed")
	check(not run._solkin.panel.visible, "card gone")
	check(not run._solkin.choose(0), "too late to reply")


func _start_on() -> void:
	GameState.flags["solkin_encounter"] = true
	_start()
	run._rover.lane = 1   # stay out of the crate lane so ore only comes from the Solkin


func _start() -> void:
	run = load("res://missions/run/Run.tscn").instantiate()
	tree.root.add_child(run)


func _tick_until_typing() -> void:
	var guard := 0
	while run._solkin.encounters[0]["state"] != RunSolkin.TYPING and guard < 60 * 30:
		_tick(DT)
		guard += 1


## Ore the displayed rover picked up from the course (crystals, crates) so far.
func _ore_from_course() -> int:
	var ore := 0
	for item: Dictionary in run._course.items:
		if item["credited"]:
			ore += Tuning.RUN_CRATE_ORE if item["type"] == "crate" else 1
	return ore


func _tick(seconds: float) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		Link.advance(DT)
		run._physics_process(DT)
		run._process(DT)
