extends "res://tests/TestCase.gd"
## Hub pages seen together: nothing grows under the goal card or its neighbour.

var _saved := {}
var globe: Globe


func before() -> void:
	_saved = SaveGame.snapshot()
	SaveGame.new_game()
	StoryDirector.on_event("landed")
	StoryDirector.set_flag(Buildings.OPEN_FLAG)
	StoryDirector.set_flag("base_intro_seen")


func after() -> void:
	globe.free()
	SaveGame.restore(_saved)
	HUD.clear()


func test_late_game_stores_do_not_widen_the_upgrades_graph() -> void:
	Economy.from_dict({"iron": 9999, "ice": 9999, "lumenite": 9999, "vantrium": 9999, "areite": 9999,
			"solite": 9999})
	GameState.echo_shards = 99
	globe = load("res://scenes/Globe.tscn").instantiate()
	tree.root.add_child(globe)
	globe.show_page("upgrades")
	for i in 4:
		await tree.process_frame
	var upgrades: Control = globe.page_node().ui._upgrades
	var graph: Control = upgrades.get_child(0)
	var detail: Control = upgrades.get_child(1)
	check(graph.get_global_rect().end.x <= detail.get_global_rect().position.x,
			"graph ends at %d, the side panel starts at %d"
			% [graph.get_global_rect().end.x, detail.get_global_rect().position.x])
