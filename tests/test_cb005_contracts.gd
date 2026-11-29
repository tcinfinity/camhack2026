extends "res://tests/TestCase.gd"
## CB-005 contracts: the layered dig's constants and layer table
## (docs/CONTRACTS.md §15). The classes are pinned by the dig owner's tests.

const LAYERS_PATH := "res://data/dig_layers.json"


func _layers() -> Array:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYERS_PATH))
	return data["layers"]


func test_the_layered_dig_constants_exist() -> void:
	check_eq(Tuning.RADIO_SHADOW_DEPTH, 60.0)
	check_eq(Tuning.DIG_LAYER_SIZE, Vector2i(20, 14))
	check(Tuning.SONAR_PING_INTERVAL > 0.0)
	check_eq(Tuning.AUTODIG_YIELD_MULT, 0.5)
	check_eq(Tuning.DIG_TUTORIAL_DELAY, 0.8)


func test_the_layers_stack_without_gaps_from_the_surface() -> void:
	var bottom := 0.0
	var id := 1
	for layer: Dictionary in _layers():
		check_eq(int(layer["id"]), id)
		check_eq(float(layer["depth_m"][0]), bottom)
		check(float(layer["depth_m"][1]) > bottom)
		bottom = float(layer["depth_m"][1])
		id += 1
	check_eq(id, 6)


func test_the_radio_shadow_sits_on_a_layer_boundary_and_marks_programs_only() -> void:
	var tops: Array = []
	for layer: Dictionary in _layers():
		tops.append(float(layer["depth_m"][0]))
		check_eq(bool(layer["programs_only"]), float(layer["depth_m"][0]) >= Tuning.RADIO_SHADOW_DEPTH)
	check(tops.has(Tuning.RADIO_SHADOW_DEPTH))


func test_the_first_two_layers_are_always_open_and_deeper_ones_name_a_requirement() -> void:
	for layer: Dictionary in _layers():
		if int(layer["id"]) <= 2:
			check_eq(layer["needs"], "")
		else:
			check(layer["needs"] != "")
			check(layer["needs_text"] != "")


func test_the_first_layer_holds_lumenite_for_the_first_dig() -> void:
	check((_layers()[0]["ore"] as Array).has("lumenite"))
