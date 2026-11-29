extends "res://tests/TestCase.gd"
## The hub's BASE view is built once and kept (its ground for the whole game);
## LOGISTICS appears with the Return Launcher and is taught on first opening.

const Tutorial := preload("res://logistics/LogisticsTutorial.gd")

var _globe: Globe
var _saved := {}


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	StoryDirector.on_event("landed")
	StoryDirector.set_flag(Buildings.OPEN_FLAG)
	StoryDirector.set_flag("base_intro_seen")
	_open_hub()


func after() -> void:
	if is_instance_valid(_globe):
		_globe.free()
	tree.paused = false
	SaveGame.restore(_saved)
	HUD.clear()


func _open_hub() -> void:
	_globe = load("res://scenes/Globe.tscn").instantiate()
	tree.root.add_child(_globe)


func _press(tab: String) -> void:
	_globe.tabs.button(tab).pressed.emit()


func _text() -> String:
	var out := ""
	for n: Node in _globe.find_children("*", "Control", true, false):
		if (n is Label or n is Button) and (n as Control).is_visible_in_tree():
			out += str(n.get("text")) + "\n"
	return out


## The walk-through on screen, or null.
func _teaching() -> CanvasLayer:
	for n: Node in _globe.find_children("*", "CanvasLayer", true, false):
		if n.has_method("is_active") and n.is_active():
			return n
	return null


func _build_launcher() -> void:
	GameState.buildings["return_launcher"] = 1
	Buildings.building_changed.emit("return_launcher", 1)


# --- loading ---------------------------------------------------------------------

func test_the_ground_is_generated_once() -> void:
	var a := BaseTerrain.new().build()
	var b := BaseTerrain.new().build()
	var mesh: Mesh = (a.get_node("Ground") as MeshInstance3D).mesh
	check(mesh != null and mesh == (b.get_node("Ground") as MeshInstance3D).mesh)
	a.free()
	b.free()


func test_the_ground_made_ahead_on_a_thread_is_the_one_used() -> void:
	BaseTerrain.forget()
	BaseTerrain.warm()
	BaseTerrain.warm()  # asking twice starts nothing more
	BaseTerrain.settle()
	check(BaseTerrain.is_warm())
	var ground := BaseTerrain.new().build()
	var mesh: ArrayMesh = (ground.get_node("Ground") as MeshInstance3D).mesh
	var arrays := mesh.surface_get_arrays(0)
	var side := BaseTerrain.CELLS + 1
	check_eq((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), side * side)
	check_eq((arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size(), side * side)
	check((arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)[side * 120 + 120].y > 0.5, "lit from above")
	ground.free()


func test_switching_tabs_keeps_the_built_base() -> void:
	_press("base")
	var base: Control = _globe.page_node()
	var world: Node3D = base.world
	_press("globe")
	check(_globe.page_node() == null)
	check(not base.is_inside_tree(), "nothing renders or listens while away")
	_press("upgrades")
	check_eq(_globe.page_node(), base)
	check_eq(base.world, world)
	check(_text().count("BASE\n") == 1, "still one tab row")


func test_only_what_changed_is_rebuilt() -> void:
	GameState.buildings = {"workshop": 1, "comms_array": 1}
	_press("base")
	var base: Control = _globe.page_node()
	var workshop: Node = base.world.plot("workshop").get_child(0)
	var comms: Node = base.world.plot("comms_array").get_child(0)
	_press("globe")
	GameState.buildings["comms_array"] = 2
	Buildings.building_changed.emit("comms_array", 2)
	_press("base")
	check_eq(base.world.plot("workshop").get_child(0), workshop)
	check(base.world.plot("comms_array").get_child(0) != comms, "the new tier stands")
	check_eq(base.world.state_of("comms_array"), "tier2")


func test_news_from_while_away_is_told_on_return_and_only_once() -> void:
	_press("base")
	_press("globe")
	GameState.buildings["workshop"] = 1
	GameState.story[Buildings.FINISHED] = ["workshop"]
	Economy.changed.emit()
	_press("base")
	check("The Workshop is built." in _text())
	_press("globe")
	_press("base")
	check(not "is built" in _text())


func test_the_kept_base_goes_with_the_hub() -> void:
	_press("base")
	var base: Control = _globe.page_node()
	_press("globe")
	_globe.free()
	check(not is_instance_valid(base))


# --- the LOGISTICS tab -------------------------------------------------------------

func test_there_is_no_logistics_tab_before_the_launcher() -> void:
	check(not _globe.tabs.button("logistics").visible)
	check(not "LOGISTICS" in _text())


func test_building_the_launcher_brings_the_tab_and_it_pulses_until_opened() -> void:
	_press("base")
	_build_launcher()
	var tab := _globe.tabs.button("logistics")
	check(tab.visible)
	check(_globe.tabs.pulsing())
	_press("logistics")
	check(not _globe.tabs.pulsing())
	for i in 5:
		await tree.process_frame
	_press("globe")
	check(tab.visible and not _globe.tabs.pulsing())


func test_the_first_opening_walks_through_logistics_once_a_save() -> void:
	_build_launcher()
	_press("logistics")
	await tree.process_frame
	await tree.process_frame
	await tree.process_frame
	await tree.process_frame
	var teach := _teaching()
	check(teach != null and tree.paused, "paused and teaching")
	if teach == null:
		return
	var seen: Array[String] = []
	while teach.is_active() and seen.size() < 10:
		seen.append(teach.element())
		var rect: Rect2 = teach.target.call(teach.element())
		check(rect.has_area(), teach.element() + " rings something")
		check(rect.end.y <= _globe.size.y + 1.0, teach.element() + " is on screen")
		teach.proceed()
	check_eq(seen, ["logistics_canister", "logistics_propellant", "logistics_transit", "logistics_returns"])
	check(not tree.paused)
	check(StoryDirector.flag(Tutorial.SEEN))
	_press("globe")
	_press("logistics")
	for i in 5:
		await tree.process_frame
	check(_teaching() == null)


func test_leaving_the_walk_through_does_not_leave_the_game_paused() -> void:
	_build_launcher()
	_press("logistics")
	for i in 5:
		await tree.process_frame
	_globe.show_page("globe")
	await tree.process_frame
	check(not tree.paused)


func test_the_walk_through_is_written_and_voiced_from_story_teach() -> void:
	var sources: Array = load("res://story/VoiceSources.gd").collect().map(
			func(l: Dictionary) -> String: return l["id"])
	for id: String in Tutorial.BEATS:
		check(StoryText.text("teach", id) != id, id + " is written")
		check("teach:" + id in sources, id + " is voiced")
