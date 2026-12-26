extends "res://tests/TestCase.gd"
## Pointing at plots on the BASE view: every one can be reached, a click holds,
## and "!" marks what can be built for the first time.

const BASE := preload("res://base/Base.tscn")

var _saved := {}
var _base: Control


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	GameState.demo_mode = false
	StoryDirector.set_flag("landed")
	StoryDirector.set_flag(Buildings.OPEN_FLAG)
	StoryDirector.set_flag("base_intro_seen")


func after() -> void:
	if _base != null:
		_base.free()
		_base = null
	SaveGame.restore(_saved)
	HUD.clear()


func _open() -> void:
	_base = BASE.instantiate()
	tree.root.add_child(_base)
	for i in 3:
		await tree.process_frame
	_base.marks.place()


func test_every_plot_can_be_pointed_at_even_behind_another() -> void:
	for full: bool in [false, true]:
		if full:
			for id: String in Buildings.ids():
				GameState.buildings[id] = (Buildings.info(id)["tiers"] as Array).size()
		await _open()
		for plot: String in Buildings.ids():
			check_eq(_base.pick(_base.marks.centres[plot]), plot, "full %s: %s by its marker" % [full, plot])
		_base.free()
		_base = null


func test_markers_never_overlap_and_stay_on_screen() -> void:
	await _open()
	var plots: Array = _base.marks.centres.keys()
	check_eq(plots.size(), Buildings.ids().size(), "one each")
	for i in plots.size():
		var a: Rect2 = _base.marks._box(plots[i])
		check(Rect2(Vector2.ZERO, _base.size).encloses(a), "%s on screen: %s" % [plots[i], a])
		for j in range(i + 1, plots.size()):
			check(not a.intersects(_base.marks._box(plots[j])), "%s and %s" % [plots[i], plots[j]])


func test_the_line_of_sight_picks_the_building_not_the_box_round_it() -> void:
	await _open()
	for plot: String in Buildings.ids():
		var spec: Array = BaseArt.PLOTS[plot]
		var foot: Vector2 = _base.screen_of(BaseKit.at(spec[0].x, spec[0].y - spec[2] * 0.45, 0.1))
		var got: String = _base.pick(foot)
		if got == plot or _base.marks.at(foot) != "":
			continue
		# something else is there only if it stands in front
		check(got != "" and _away(got) < _away(plot), "the ground of %s: got '%s'" % [plot, got])


func test_a_click_holds_the_plot_until_the_next_click() -> void:
	await _open()
	_mouse(_base.marks.centres["workshop"], true)
	check_eq(_base.ui.selected, "workshop")
	_mouse(_base.marks.centres["armoury"], false)
	check_eq(_base.ui.selected, "workshop", "moving on does not change it")
	_mouse(_base.marks.centres["armoury"], true)
	check_eq(_base.ui.selected, "armoury", "a click does")


func test_what_can_first_be_built_is_marked_until_it_is_looked_at() -> void:
	check(not Buildings.any_fresh(), "nothing affordable, nothing new")
	Economy.earn({"iron": 30})
	check_eq(Buildings.fresh("workshop"), ["workshop"] as Array[String])
	check(Buildings.fresh("refinery").is_empty(), "announced on one plot only")
	await _open()
	check_eq(_base.marks.kind("workshop"), "new", "!")
	_base.select("workshop")
	check_eq(_base.marks.kind("workshop"), "build", "seen: a plain +")
	check(not Buildings.any_fresh())
	Economy.spend({"iron": 30})
	Economy.earn({"iron": 30})
	check(not Buildings.any_fresh(), "and it stays seen")
	Buildings.build("workshop")
	Economy.earn({"iron": 70, "ice": 20})
	check_eq(_base.marks.kind("workshop"), "new", "its next tier is news again")


func _away(plot: String) -> float:
	var at: Vector2 = BaseArt.PLOTS[plot][0]
	return _base.world.camera.position.distance_to(BaseKit.at(at.x, at.y, 1.0))


func _mouse(at: Vector2, click: bool) -> void:
	var event: InputEventMouse = InputEventMouseButton.new() if click else InputEventMouseMotion.new()
	if click:
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
	event.position = at
	_base._gui_input(event)
