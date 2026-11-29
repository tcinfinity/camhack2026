extends Node
## Acts out, for tools/shortlist.sh, the things no autopilot does: building and
## upgrading in the hub, picking sites, fitting a rover, a dig program.
## Owner: release-media.
##
## Run:  tools/godot.sh --path . res://tools/ShortlistStage.tscn -- --present
##       --windowed --shot=hub|loadout|dig [--section=hub]

const Present := preload("res://scenes/PresentMode.gd")
const Report := preload("res://scenes/DigReport.gd")
const Hints := preload("res://tools/HideHints.gd")


func _ready() -> void:
	add_child(Hints.new())
	match GameState.arg_value("--shot"):
		"hub":
			_hub()
		"loadout":
			_loadout()
		"dig":
			_dig()
		"present":   # the whole pitch as it plays itself (--autoplay --soak)
			add_child(Present.new())
		"landing":   # Main reads --mission=landing itself
			add_child(load("res://Main.tscn").instantiate())
		"ridge":
			add_child(load("res://cutscenes/CliffhangerDemo.tscn").instantiate())


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Needs --section=hub: the pitch's own stocked hub, clicked through.
func _hub() -> void:
	var present: Node = Present.new()
	add_child(present)
	await _wait(3.0)
	var globe: Control = present.screen()
	var base: Control = globe._base
	var ui: Control = base.ui
	var plot := ""
	for id: String in _plots(base):
		if "optics_lab" in Buildings.options(id):
			plot = id
			break
	print("SHOT optics plot %s" % plot)
	ui.select(plot)
	for level in 3:   # Mk I -> II -> III -> IV
		await _wait(1.2)
		ui.open_menu()
		ui.choose(maxi(ui.choices.find("optics_lab"), 0))
		await _wait(1.6)
		ui.confirm()
		print("SHOT optics tier %d at %.1f" % [Buildings.tier("optics_lab"), _now()])
		await _wait(2.4)
	print("SHOT upgrades at %.1f" % _now())
	globe.show_page("upgrades")
	await _wait(7.0)
	print("SHOT globe at %.1f" % _now())
	globe.show_page("globe")
	await _wait(2.0)
	for site: String in ["plains_of_dust", "polar_rim", "ash_ridge", "deep_canyon"]:
		print("SHOT site %s %s at %.1f" % [site, globe.select(site), _now()])
		await _wait(2.0)
	print("SHOT report at %.1f" % _now())
	globe.show_page("globe")   # the report is the globe's
	globe.add_child(Report.new([{"site_id": "deep_canyon", "res": {"iron": 6, "lumenite": 4},
		"lost": false, "reason": "", "running": true, "trips": 2}]))
	await _wait(6.0)
	get_tree().quit()


func _plots(base: Control) -> Array:
	var plots: Array = []
	for id: String in BaseArt.PLOTS:
		plots.append(id)
	return plots


func _now() -> float:
	return Engine.get_process_frames() / 30.0


func _loadout() -> void:
	var lots := {}
	for r: String in Economy.RESOURCES:
		lots[r] = 400
	Economy.earn(lots)
	GameState.buildings = {"armoury": 2, "workshop": 3, "sensor_mast": 3, "water_plant": 2}
	StoryDirector.set_flag("unlocked_armoury")
	var screen: Control = load("res://scenes/Loadout.tscn").instantiate()
	add_child(screen)
	await _wait(2.0)
	for id: String in ["chassis/prospector", "module/cargo_bay", "module/rover_cannon"]:
		var button: Button = screen.button(id)
		print("SHOT %s %s at %.1f" % [id, button != null, _now()])
		if button != null:
			button.pressed.emit()
		await _wait(1.8)
	await _wait(1.0)
	get_tree().quit()


func _dig() -> void:
	GameState.buildings["sensor_mast"] = 3
	GameState.camera_tier = 4
	var dig: Mission = load("res://missions/dig/Dig.tscn").instantiate()
	add_child(dig)
	await _wait(1.0)
	var controls: Control = dig._controls
	if controls == null:
		controls = dig.find_children("*", "Control", true, false).filter(
				func(c: Node) -> bool: return c.has_method("set_mode"))[0]
	controls.set_mode("program")
	await _wait(2.5)
	dig.simulate()
	await _wait(2.5)
	print("SHOT upload at %.1f" % _now())
	dig.upload(controls.editor.program, "SWEEP")
	await _wait(22.0)
	get_tree().quit()
