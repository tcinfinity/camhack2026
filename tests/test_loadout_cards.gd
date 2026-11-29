extends "res://tests/TestCase.gd"
## The loadout's translucent cards: an icon beside every upgrade, its price as
## number + resource icon, and the locked / selected / unaffordable states.

var _saved := {}
var _demo := false
var _screen: LoadoutScreen


func before() -> void:
	_saved = SaveGame.snapshot()
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	SaveGame.new_game()
	GameState.buildings = {"armoury": 1, "workshop": 1}


func after() -> void:
	if _screen != null:
		_screen.free()
	GameState.demo_mode = _demo
	SaveGame.restore(_saved)


func _open(kind := "run") -> void:
	_screen = load("res://scenes/Loadout.tscn").instantiate()
	_screen.kind = kind
	tree.root.add_child(_screen)


func _rich() -> void:
	var lots := {}
	for r: String in Economy.RESOURCES:
		lots[r] = 500
	Economy.from_dict(lots)


func _press(id: String) -> void:
	_screen.button(id).pressed.emit()


func _card(id: String) -> LoadoutCard:
	return _screen.button(id) as LoadoutCard


func test_every_upgrade_has_its_own_icon() -> void:
	var seen := {}
	for table: String in ["chassis", "modules", "consumables"]:
		for id: String in Loadout.table(table):
			check(UpgradeIcon.SHAPES.has(id), "no icon for %s" % id)
			seen[str(UpgradeIcon.SHAPES.get(id))] = true
	check_eq(seen.size(), Loadout.table("chassis").size() + Loadout.table("modules").size()
			+ Loadout.table("consumables").size(), "all different")


func test_every_card_shows_its_icon() -> void:
	_open()
	for id: String in ["chassis/scrap_bot", "chassis/pathfinder", "module/shield", "module/tachyon_lance"]:
		var icons := _card(id).find_children("*", "Control", true, false).filter(
				func(n: Node) -> bool: return n is UpgradeIcon)
		check_eq(icons.size(), 1, id)
		check_eq((icons[0] as UpgradeIcon).id, id.get_slice("/", 1), id)


func test_a_price_is_a_number_beside_each_resource_icon() -> void:
	_rich()
	_open()
	var cost := _card("chassis/prospector").cost_row
	var icons := cost.find_children("*", "Control", true, false).filter(
			func(n: Node) -> bool: return n is ResourceIcon)
	check_eq(icons.map(func(i: ResourceIcon) -> String: return i.id), ["iron", "ice"])
	var numbers := cost.find_children("*", "Label", true, false).map(
			func(l: Label) -> String: return l.text)
	check_eq(numbers, ["30", "10"])
	check_eq(cost.text, "Iron 30, Ice 10", "and in words")


func test_free_and_owned_say_so() -> void:
	_rich()
	_open()
	check_eq(_card("chassis/scrap_bot").cost_row.text, "Free")
	_press("chassis/prospector")
	_screen.confirm()
	_screen.free()
	_open()
	check_eq(_card("chassis/prospector").cost_row.text, "Owned")


func test_locked_selected_unaffordable_and_open_are_told_apart() -> void:
	Economy.from_dict({"iron": 12})
	_open()
	check_eq(_card("chassis/hauler").state, "locked")
	check_eq(_card("chassis/scrap_bot").state, "selected")
	check_eq(_card("module/shield").state, "open", "10 iron of 12")
	check_eq(_card("module/cargo_bay").state, "unaffordable", "15 iron of 12")
	check_eq(_card("module/cargo_bay").cost_row.short, ["iron"] as Array[String])
	_press("module/shield")
	check_eq(_card("module/shield").state, "selected")
	check_eq(_card("module/rover_cannon").state, "unaffordable", "nothing left after the shield")


func test_a_pick_that_cannot_be_paid_stays_selected_with_its_price_marked() -> void:
	Economy.from_dict({"iron": 12})
	_open()
	_press("module/cargo_bay")
	check_eq(_card("module/cargo_bay").state, "selected")
	check_eq(_card("module/cargo_bay").cost_row.short, ["iron"] as Array[String])


func test_cards_are_see_through_over_the_full_screen_rover() -> void:
	_open()
	await tree.process_frame
	var box: StyleBoxFlat = _card("module/shield").get_theme_stylebox("normal")
	check(box.bg_color.a > 0.2 and box.bg_color.a < 0.8, "translucent: %.2f" % box.bg_color.a)
	check_eq(_screen.preview().size, _screen.size, "the Mars scene is the whole background")
	check(_screen.preview().get_index() == 0, "behind everything")


func test_consumables_have_icons_and_prices_too() -> void:
	Economy.from_dict({"iron": 6})
	_open("dig")
	var row := _screen.consumable_card("echo_probe")
	check_eq(row.cost_row.text, "Iron 6")
	check_eq(row.state, "open")
	check_eq(_screen.consumable_card("deep_sonar").state, "unaffordable")
	_press("consumable/echo_probe/add")
	check_eq(row.state, "selected")
