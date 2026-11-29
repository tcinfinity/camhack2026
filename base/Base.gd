extends Control
## The hub's BASE view (CB-003 §1.1): the diorama through the camera feed at the
## player's current camera tier, with the building card. Click a building or use
## left/right. Tabs that leave the base emit tab_pressed for the hub. Owner: WS-1.
##
## Run alone: tools/godot.sh --path . res://base/Base.tscn
## Capture:   ... -- --capture=out/base.png --capture-after=3 [--camera-tier=4]
##            [--base-state=reference|all3|empty] [--base-select=armoury]
##            [--base-tab=upgrades] [--base-run] (finish construction)

signal tab_pressed(tab: String)

const World := preload("res://base/BaseWorld.gd")
const UI := preload("res://base/BaseUI.gd")
## Stand-alone set-ups: id -> built tier. "reference" is
## docs/design/11-base-hub-mk4.png (with the Armoury under construction).
const SAMPLES := {
	"reference": {"command_hab": 2, "comms_array": 2, "water_plant": 2, "return_launcher": 1,
		"optics_lab": 1, "sensor_mast": 2, "workshop": 1, "refinery": 1, "greenhouse": 1},
	"empty": {},
}

var feed: FeedView
var world: World
var ui: UI


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	feed = FeedView.new()
	add_child(feed)
	world = World.new()
	feed.world.add_child(world)
	ui = UI.new()
	ui.tab_pressed.connect(func(tab: String) -> void: tab_pressed.emit(tab))
	add_child(ui)
	Buildings.building_changed.connect(_on_building_changed)
	Economy.changed.connect(ui.refresh)
	if get_tree().current_scene == self:
		_standalone()
	refresh()


func _exit_tree() -> void:
	Buildings.building_changed.disconnect(_on_building_changed)
	Economy.changed.disconnect(ui.refresh)
	HUD.clear()


## Puts every plot and panel in step with Buildings.
func refresh() -> void:
	var building := Buildings.pending().map(func(p: Dictionary) -> String: return p["id"])
	for id: String in Buildings.ids():
		world.set_building(id, Buildings.tier(id), id in building)
	ui.refresh()


func select(id: String) -> void:
	ui.select(id)


func show_tab(tab: String) -> void:
	ui.show_tab(tab)


## The building drawn at screen position `at`, nearest first; "" for none.
func pick(at: Vector2) -> String:
	var best := ""
	var nearest := INF
	for id: String in BaseArt.PLOTS:
		var plot: Array = BaseArt.PLOTS[id]
		var centre: Vector2 = plot[0]
		var box := Rect2()
		for i in 8:
			var corner := feed.project(BaseKit.at(
					centre.x + (0.5 if i & 1 else -0.5) * plot[1],
					centre.y + (0.5 if i & 2 else -0.5) * plot[2],
					plot[3] if i & 4 else 0.0))
			box = Rect2(corner, Vector2.ZERO) if i == 0 else box.expand(corner)
		var distance := feed.camera().position.distance_to(BaseKit.at(centre.x, centre.y, 1.0))
		if box.has_point(at) and distance < nearest:
			best = id
			nearest = distance
	return best


## Clicks on the feed: the root control takes them, so not _unhandled_input.
func _gui_input(event: InputEvent) -> void:
	if ui.tab != "base":
		return  # a selection would switch view under the UPGRADES tab
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := pick(event.position)
		if id != "":
			select(id)


func _unhandled_input(event: InputEvent) -> void:
	if ui.tab != "base":
		return
	var step := int(event.is_action_pressed("move_right")) - int(event.is_action_pressed("move_left"))
	if step != 0:
		var all := Buildings.ids()
		select(all[posmod(all.find(ui.selected) + step, all.size())])


## A build started or finished.
func _on_building_changed(_id: String, _tier: int) -> void:
	refresh()


func _standalone() -> void:
	HUD.set_mode("")
	if not GameState.has_arg("--camera-tier"):
		GameState.camera_tier = 4
	Economy.earn({"iron": 140, "ice": 45, "lumenite": 22, "areite": 2})
	StoryDirector.on_event("landed")
	StoryDirector.set_flag("unlocked_armoury")
	var sample := GameState.arg_value("--base-state", "reference")
	if sample == "all3":
		for id: String in Buildings.ids():
			GameState.buildings[id] = (Buildings.info(id)["tiers"] as Array).size()
	else:
		GameState.buildings = SAMPLES.get(sample, {}).duplicate()
	if sample == "reference":
		GameState.story[Buildings.PENDING] = {"armoury": {"tier": 1, "runs_left": 1}}
	if GameState.has_arg("--base-run"):
		Buildings.complete_pending()
	var choice := GameState.arg_value("--base-select")
	if choice != "":
		select(choice)
	show_tab(GameState.arg_value("--base-tab", "base"))
