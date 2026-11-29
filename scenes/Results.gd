class_name ResultsScreen
extends Control
## After a run or dig (CB-002 §2.3): the banked regolith goes through the sieve,
## then the separator, into one bin per resource. The yields are Sieve.process()
## and are earned as the screen opens, so quitting mid-animation loses nothing.
## CONTINUE (Space) skips the animation, then emits `done`. Owner: D.
##
## Set `result` (RunState.finish()) and `refinery_tier` before adding it.
## Run alone: tools/godot.sh --path . res://scenes/Results.tscn -- --results-sample
## Capture:   ... -- --capture=out/results.png --capture-after=5 --results-sample [--results-lost]

signal done

const Sieve := preload("res://data/Sieve.gd")
const COLORS := {"iron": Color("c4673b"), "ice": HudStyle.CYAN, "lumenite": HudStyle.GREEN,
		"rare": HudStyle.AMBER}
const HEADLINES := {"returned": "Back safe", "destroyed": "Rover destroyed", "battery": "Battery empty"}
const PLANT_SIZE := Vector2(960.0, 300.0)
const BIN_W := 240.0  # PLANT_SIZE.x / the four resources
const MESH_Y := 120.0
const GRAINS := 60

var result := {}
var refinery_tier := 0

var _yields := {}
var _t := 0.0
var _idle := 0.0   # time on the finished breakdown, for --autoplay
var _sent := false
var _stage_label: Label
var _counts := {}  # resource id -> Label
var _plant: Control
var _continue: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if get_tree().current_scene == self and GameState.has_arg("--results-sample"):
		_sample()
	_yields = Sieve.process(int(result.get("banked", 0)), str(result.get("site_id", "")), refinery_tier)
	Economy.earn(_yields)
	add_child(LoadoutScreen.backdrop())
	_build()
	_refresh()


func _process(delta: float) -> void:
	advance(delta)


## Moves the animation on by `delta` seconds.
func advance(delta: float) -> void:
	if stage() == "yield":
		_idle += delta
		if GameState.has_arg("--autoplay") and _idle >= Tuning.RESULTS_AUTO_CONTINUE_S:
			_finish()
	_t += delta
	_refresh()


## "sieve" | "separate" | "yield"
func stage() -> String:
	if _t < Tuning.RESULTS_SIEVE_S:
		return "sieve"
	return "separate" if _t < Tuning.RESULTS_SIEVE_S + Tuning.RESULTS_SEPARATE_S else "yield"


func button(id: String) -> Button:
	return _continue if id == "continue" else null


## F1 / Shift+Enter: straight on.
func proceed() -> void:
	_t = Tuning.RESULTS_SIEVE_S + Tuning.RESULTS_SEPARATE_S
	_refresh()
	_finish()


func _press() -> void:
	if stage() == "yield":
		_finish()
		return
	_t = Tuning.RESULTS_SIEVE_S + Tuning.RESULTS_SEPARATE_S
	_refresh()


func _finish() -> void:
	if _sent:
		return
	_sent = true
	Audio.sfx("click")
	done.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("primary") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_press()


func _build() -> void:
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	centre.add_child(page)

	var reason: String = result.get("reason", "returned")
	var site: String = result.get("site_id", "")
	var where: String = SiteCatalog.site(site).get("name", site.capitalize())
	if result.get("kind", "") != "dig" and result.has("distance"):
		where += " · %.1f km" % (float(result["distance"]) / 1000.0)
	page.add_child(_line(where, 13, HudStyle.AMBER, "caps"))
	page.add_child(_line(HEADLINES.get(reason, "Results"), 40,
			HudStyle.TEXT if reason == "returned" else HudStyle.RED, "bold"))
	var banked := int(result.get("banked", 0))
	page.add_child(_line("%d units banked" % banked if banked > 0
			else "Nothing was banked, so there is nothing to sieve", 20, HudStyle.TEXT))
	var lost := int(result.get("lost", 0))
	if lost > 0:
		page.add_child(_line("%d unbanked units lost with the rover" % lost, 20, HudStyle.AMBER))
	if reason != "returned":
		page.add_child(_line("Its paid modules and chassis are gone", HudStyle.SMALL, HudStyle.TEXT_DIM))

	_stage_label = _line("", 13, HudStyle.CYAN, "caps_bold")
	page.add_child(_stage_label)
	_plant = Control.new()
	_plant.custom_minimum_size = PLANT_SIZE
	_plant.draw.connect(_draw_plant)
	page.add_child(_plant)

	var bins := HBoxContainer.new()
	bins.add_theme_constant_override("separation", 0)
	for r: String in Economy.RESOURCES:
		var bin := VBoxContainer.new()
		bin.custom_minimum_size.x = BIN_W
		bin.add_child(_line(Globe.RESOURCE_NAMES[r], 13, COLORS[r], "caps_bold"))
		_counts[r] = _line("", 34, HudStyle.TEXT, "mono")
		bin.add_child(_counts[r])
		bins.add_child(bin)
	page.add_child(bins)

	_continue = Button.new()
	_continue.flat = true
	_continue.focus_mode = Control.FOCUS_NONE
	_continue.add_theme_font_override("font", HudStyle.font("caps_bold", 17))
	_continue.add_theme_font_size_override("font_size", 17)
	_continue.add_theme_color_override("font_color", HudStyle.CYAN)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		_continue.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_continue.pressed.connect(_press)
	page.add_child(_continue)


func _line(content: String, size: int, color: Color, kind := "label") -> Label:
	var l := HudStyle.label(content, size, color, kind)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## 0..1 through the separator.
func _separated() -> float:
	return clampf((_t - Tuning.RESULTS_SIEVE_S) / Tuning.RESULTS_SEPARATE_S, 0.0, 1.0)


func _refresh() -> void:
	var now := stage()
	_stage_label.text = {"sieve": "Sieving", "separate": "Separating", "yield": "Added to store"}[now]
	var k := _separated()
	for r: String in _counts:
		_counts[r].text = "+%d" % roundi(_yields[r] * k)
	_continue.text = "CONTINUE · SPACE" if now == "yield" else "SKIP · SPACE"
	_plant.queue_redraw()


## The sieve (a shaking mesh: rocks stay, fines fall through), then the fines
## streaming into one bin per resource, filled in proportion to the yield.
func _draw_plant() -> void:
	var now := stage()
	var feeding := int(result.get("banked", 0)) > 0
	var shake := sin(_t * 38.0) * 3.0 if now == "sieve" and feeding else 0.0
	var mesh_from := Vector2(BIN_W * 0.5 + shake, MESH_Y)
	var mesh_to := Vector2(PLANT_SIZE.x - BIN_W * 0.5 + shake, MESH_Y)
	_plant.draw_line(mesh_from, mesh_to, HudStyle.BORDER, 2.0)
	for x in range(int(mesh_from.x), int(mesh_to.x), 18):
		_plant.draw_line(Vector2(x, MESH_Y - 4.0), Vector2(x, MESH_Y + 4.0), HudStyle.BORDER, 1.0)

	var most := 1
	for r: String in _yields:
		most = maxi(most, _yields[r])
	var floor_y := PLANT_SIZE.y - 6.0
	var i_bin := 0
	for r: String in Economy.RESOURCES:
		var height: float = 120.0 * _yields[r] / most * _separated()
		var x := BIN_W * i_bin + 40.0
		_plant.draw_rect(Rect2(x, floor_y - height, BIN_W - 80.0, height), Color(COLORS[r], 0.75))
		_plant.draw_line(Vector2(x, floor_y), Vector2(x + BIN_W - 80.0, floor_y), COLORS[r], 2.0)
		i_bin += 1

	if not feeding or now == "yield":
		return
	for i in GRAINS:
		var seed_x := _scatter(i)
		var phase := fposmod(_t * 0.9 + _scatter(i + GRAINS), 1.0)
		var at := Vector2(lerpf(mesh_from.x, mesh_to.x, seed_x), 0.0)
		if now == "sieve":
			var rock := i % 4 == 0
			at.y = phase * (MESH_Y - 8.0 if rock else MESH_Y + 70.0)
			_plant.draw_circle(at, 6.0 if rock else 2.5, Color("8a5a44") if rock else Color("d8a07a"))
		else:
			var r: String = Economy.RESOURCES[i % Economy.RESOURCES.size()]
			if _yields[r] == 0:
				continue
			var to_x := BIN_W * (i % Economy.RESOURCES.size() + 0.5) + (seed_x - 0.5) * 100.0
			at = at.lerp(Vector2(to_x, floor_y - MESH_Y), phase) + Vector2(0.0, MESH_Y)
			_plant.draw_circle(at, 3.0, COLORS[r])


## A repeatable 0..1 scatter, so grains don't fall in visible rows.
static func _scatter(i: int) -> float:
	return fposmod(sin(i * 12.9898 + 4.1) * 43758.5453, 1.0)


## Captures and standalone runs only.
func _sample() -> void:
	var lost := GameState.has_arg("--results-lost")
	result = {"reason": "destroyed" if lost else "returned", "site_id": "deep_canyon",
			"kind": "prospect", "distance": 1840.0, "banked": 34, "lost": 6 if lost else 0}
