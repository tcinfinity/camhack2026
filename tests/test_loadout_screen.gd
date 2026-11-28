extends "res://tests/TestCase.gd"
## CB-002 §3 loadout screen: what it costs, what it warns, and paying at launch.

var _screen: LoadoutScreen
var _launches: Array = []
var _economy := {}
var _loadout := {}


func before() -> void:
	_economy = Economy.to_dict()
	_loadout = Loadout.to_dict()
	Economy.reset()
	Loadout.from_dict({})
	_launches = []
	_open("run")


func after() -> void:
	_screen.free()
	Economy.from_dict(_economy)
	Loadout.from_dict(_loadout)


func _open(kind: String) -> void:
	if _screen != null:
		_screen.free()
	_screen = load("res://scenes/Loadout.tscn").instantiate()
	_screen.kind = kind
	_screen.launch.connect(func(site: String, k: String) -> void: _launches.append([site, k]))
	tree.root.add_child(_screen)


func _press(id: String) -> void:
	_screen.button(id).pressed.emit()


func _shown_text() -> String:
	var parts := PackedStringArray()
	for l: Label in _screen.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			parts.append(l.text)
	return "\n".join(parts)


func test_scrap_bot_is_free_and_launches_with_nothing_in_store() -> void:
	check_eq(Loadout.chassis, "scrap_bot", "the default")
	check(not _screen.button("launch").disabled, "can launch")
	_press("launch")
	check_eq(_launches, [["deep_canyon", "run"]], "launch(site, kind)")


func test_it_states_the_risk_and_the_expected_run() -> void:
	var text := _shown_text()
	check("Unbanked cargo is lost if the rover is destroyed" in text, "the CB-002 line")
	check("about 60 s" in text, "Scrap Bot battery 60: %s" % text)
	_press("module/battery")
	check("about 100 s" in _shown_text(), "a battery pack drives longer")


func test_an_unaffordable_choice_shows_the_shortfall_and_blocks_launch() -> void:
	Economy.earn({"iron": 12})
	_press("chassis/prospector")
	check_eq(Loadout.chassis, "prospector", "selected")
	check(_screen.button("launch").disabled, "blocked")
	check("Need Iron 18, Ice 10 more" in _shown_text(), "the shortfall: %s" % _shown_text())
	check(not _screen.confirm(), "refused")
	check_eq(Economy.amount("iron"), 12, "nothing taken")
	check_eq(_launches, [], "no launch")
	_press("chassis/scrap_bot")
	check(not _screen.button("launch").disabled, "the Scrap Bot is always available")


func test_launch_pays_once() -> void:
	Economy.earn({"iron": 100, "ice": 50})
	_press("chassis/prospector")
	_press("module/cargo_bay")
	check("cargo 20" in _shown_text(), "stats include the module: %s" % _shown_text())
	check(_screen.confirm(), "paid")
	check(not _screen.confirm(), "only once")
	check_eq(Economy.amount("iron"), 55, "30 + 15 iron")
	check_eq(Economy.amount("ice"), 40, "10 ice")
	check_eq(_launches.size(), 1, "one launch")


func test_skip_falls_back_to_the_free_craft() -> void:
	_press("chassis/hauler")
	_press("module/shield")
	_screen.proceed()
	check_eq(Loadout.chassis, "scrap_bot", "F1 and autoplay never get stuck")
	check_eq(Loadout.modules, [] as Array[String], "no unpaid modules")
	check_eq(_launches.size(), 1, "launched")


func test_consumables_are_for_digs_and_limited_by_slots() -> void:
	check(_screen.button("consumable/echo_probe/add") == null, "not offered on a surface run")
	_open("dig")
	for i in Tuning.LOADOUT_CONSUMABLE_SLOTS:
		_press("consumable/echo_probe/add")
	check_eq(Loadout.consumables.get("echo_probe"), Tuning.LOADOUT_CONSUMABLE_SLOTS, "carried")
	check(_screen.button("consumable/brace_kit/add").disabled, "slots full")
	_press("consumable/echo_probe/remove")
	check(not _screen.button("consumable/brace_kit/add").disabled, "a slot is free again")
	_open("run")
	check(_screen.button("consumable/echo_probe/remove") != null,
			"anything still carried is shown, because it is in the price")


func test_escape_goes_back_without_paying() -> void:
	var backs := [0]
	_screen.back.connect(func() -> void: backs[0] += 1)
	_press("back")
	check_eq(backs[0], 1, "back")
	check_eq(_launches, [], "no launch")
