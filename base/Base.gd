extends Control
## The hub's BASE view (CB-003 §1.1, CB-005): the diorama through the camera
## feed at the player's current camera tier. Once the base is open, point at a
## plot or its marker (PlotMarks; a click holds it until another click, or
## left/right) and Build (click, or Space/Enter); the building
## picked from the fan stands on the plot as a hologram until confirmed. The
## first time, a short pause-and-teach introduces it. Tabs that leave the base
## emit tab_pressed for the hub. Owner: WS-1.
##
## Run alone: tools/godot.sh --path . res://base/Base.tscn
## Capture:   ... -- --capture=out/base.png --capture-after=3 [--camera-tier=4]
##            [--base-state=reference|all3|empty|bare] [--base-select=armoury]
##            [--base-menu] [--base-choose=N] [--base-locked] [--base-intro]
##            [--base-tab=upgrades] [--base-run] (finish construction)

signal tab_pressed(tab: String)

const World := preload("res://base/BaseWorld.gd")
const UI := preload("res://base/BaseUI.gd")
const Marks := preload("res://base/PlotMarks.gd")
const Teach := preload("res://hud/TeachOverlay.gd")
const INTRO_SEEN := "base_intro_seen"  # GameState.story
## [element ringed, radio line]
const INTRO := [["base_plot", "base_intro_pads"], ["base_build", "base_intro_build"],
		["base_upgrades", "base_intro_upgrades"]]
## Stand-alone set-ups: id -> built tier. "reference" is
## docs/design/11-base-hub-mk4.png (with the Armoury under construction).
const SAMPLES := {
	"reference": {"command_hab": 2, "comms_array": 2, "water_plant": 2, "return_launcher": 1,
		"optics_lab": 1, "sensor_mast": 2, "workshop": 1, "refinery": 1, "greenhouse": 1},
	"empty": {},
	"bare": {},
}

var feed: FeedView
var world: World
var ui: UI
var marks: Marks
var held := false      # a clicked plot stays selected while the mouse moves on
var teach: Teach       # the introduction, while it runs
var _intro_wait := 0   # frames until it starts: the feed must be laid out first


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	feed = FeedView.new()
	add_child(feed)
	world = World.new()
	feed.world.add_child(world)
	marks = Marks.new()
	marks.anchor = _top_of
	add_child(marks)
	ui = UI.new()
	ui.tab_pressed.connect(func(tab: String) -> void: tab_pressed.emit(tab))
	ui.anchor = _top_of
	ui.pointed.connect(_on_pointed)
	add_child(ui)
	_listen()
	if get_tree().current_scene == self:
		_standalone()
	refresh()


## The hub keeps the base between tabs, out of the tree while another page is
## up: coming back, it catches up with what changed and rebuilds only that.
func _enter_tree() -> void:
	if is_node_ready():
		_listen()
		refresh()


func _listen() -> void:
	Buildings.building_changed.connect(_on_building_changed)
	Economy.changed.connect(ui.refresh)
	Economy.changed.connect(marks.refresh)


func _exit_tree() -> void:
	Buildings.building_changed.disconnect(_on_building_changed)
	Economy.changed.disconnect(ui.refresh)
	Economy.changed.disconnect(marks.refresh)
	HUD.clear()


## Puts every plot and panel in step with Buildings.
func refresh() -> void:
	var building := Buildings.pending().map(func(p: Dictionary) -> String: return p["id"])
	for plot: String in Buildings.ids():
		var id := Buildings.on_plot(plot)
		if id == "":
			world.set_building(plot, 0, false)
		else:
			world.set_building(id, Buildings.tier(id), id in building, plot)
	marks.refresh()
	ui.refresh()
	_queue_intro()


func select(plot: String) -> void:
	ui.select(plot)
	Buildings.mark_seen(plot)
	marks.refresh()


func show_tab(tab: String) -> void:
	ui.show_tab(tab)
	_queue_intro()


## The plot at screen position `at`: its marker's, else the first one the line
## of sight meets, so what shows past or over a building can be pointed at.
func pick(at: Vector2) -> String:
	var best := marks.at(at)
	if best != "":
		return best
	var nearest := INF
	var from := world.camera.position
	var along := world.ray(_uv(at), Vector2(feed.world.size))
	for plot: String in BaseArt.PLOTS:
		var spec: Array = BaseArt.PLOTS[plot]
		var centre: Vector2 = spec[0]
		var box := AABB(BaseKit.at(centre.x - spec[1] * 0.5, centre.y + spec[2] * 0.5, 0.0),
			Vector3(spec[1], _height(plot), spec[2]))
		var hit: Variant = box.intersects_ray(from, along)
		var distance: float = from.distance_to(hit) if hit != null else INF
		if distance < nearest:
			best = plot
			nearest = distance
	return best


func _uv(at: Vector2) -> Vector2:
	var rect: Rect2 = feed._feed_rect()
	return (at - rect.position) / rect.size


## World position -> position on screen.
func screen_of(point: Vector3) -> Vector2:
	var rect: Rect2 = feed._feed_rect()
	return rect.position + world.screen_uv(point, Vector2(feed.world.size)) * rect.size


## The screen box round `plot` and what stands on it.
func plot_rect(plot: String) -> Rect2:
	var spec: Array = BaseArt.PLOTS[plot]
	var centre: Vector2 = spec[0]
	var height := _height(plot)
	var box := Rect2()
	for i in 8:
		var corner := screen_of(BaseKit.at(
				centre.x + (0.5 if i & 1 else -0.5) * spec[1],
				centre.y + (0.5 if i & 2 else -0.5) * spec[2],
				height if i & 4 else 0.0))
		box = Rect2(corner, Vector2.ZERO) if i == 0 else box.expand(corner)
	return box


## Mouse on the feed: the root control takes it, so not _unhandled_input.
func _gui_input(event: InputEvent) -> void:
	if ui.tab != "base" or not Buildings.open():
		return  # a selection would switch view under the UPGRADES tab
	if event is InputEventMouseMotion:
		var plot := pick(event.position)
		if plot != "" and plot != ui.selected and not ui.menu_open and not held:
			select(plot)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var plot := pick(event.position)
		if ui.menu_open and plot != ui.selected:
			ui.close_menu()
		held = plot != ""
		if held:
			select(plot)


## Keys and pad: left/right walks the plots (or the fan), accept builds,
## cancel shuts the fan.
func _unhandled_input(event: InputEvent) -> void:
	if ui.tab != "base" or not Buildings.open() or event.is_echo():
		return
	var by := 0
	if event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"):
		by = 1
	elif event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"):
		by = -1
	if by != 0:
		if ui.menu_open:
			ui.step(by)
		else:
			var all := Buildings.ids()
			var from := all.find(ui.selected)
			select(all[posmod(from + by, all.size()) if from >= 0 else 0])
	elif event.is_action_pressed("primary") or event.is_action_pressed("ui_accept"):
		if ui.menu_open:
			ui.confirm()
		else:
			ui.open_menu()
	elif event.is_action_pressed("ui_cancel") and ui.menu_open:
		ui.close_menu()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _intro_wait > 0:
		_intro_wait -= 1
		if _intro_wait == 0:
			_start_intro()


## The first visit after the base opens (not --demo) gets the introduction.
func _queue_intro() -> void:
	if teach == null and _intro_wait == 0 and ui.tab == "base" and Buildings.open() \
			and not GameState.demo_mode and not StoryDirector.flag(INTRO_SEEN):
		_intro_wait = 3


func _start_intro() -> void:
	if ui.tab != "base" or StoryDirector.flag(INTRO_SEEN):
		return
	StoryDirector.set_flag(INTRO_SEEN)
	for plot: String in ["greenhouse", "refinery"] + Buildings.ids():  # central ones first
		if Buildings.on_plot(plot) == "":
			select(plot)
			break
	teach = Teach.new()
	teach.layer = 25  # over the hub (20)
	teach.target = _intro_rect
	teach.finished.connect(_on_intro_beat)
	teach.tree_exiting.connect(teach.cancel)  # leaving mid-way must not stay paused
	add_child(teach)
	for beat: Array in INTRO:
		teach.start(beat[0], StoryText.text("radio", beat[1]))
	_say(INTRO[0][1])


func _say(line: String) -> void:
	Audio.voice(StoryText.text("radio", line), "control", "radio:" + line)


func _on_intro_beat(element: String) -> void:
	for i in INTRO.size() - 1:
		if INTRO[i][0] == element:
			_say(INTRO[i + 1][1])


## What the introduction rings.
func _intro_rect(element: String) -> Rect2:
	match element:
		"base_plot":
			return plot_rect(ui.selected) if ui.selected != "" else Rect2()
		"base_build":
			return ui.build_button.get_global_rect() if ui.build_button.is_visible_in_tree() else Rect2()
		"base_upgrades":
			var row: HubTabs = ui.tabs if ui.tabs.visible else get_parent().get("tabs")
			return row.button("upgrades").get_global_rect() if row != null else Rect2()
	return Rect2()


func _height(plot: String) -> float:
	var id := Buildings.on_plot(plot)
	return BaseArt.PLOTS[id][3] if id != "" else 2.0


func _top_of(plot: String) -> Vector2:
	var centre: Vector2 = BaseArt.PLOTS[plot][0]
	return screen_of(BaseKit.at(centre.x, centre.y, _height(plot)))


func _on_pointed() -> void:
	marks.visible = ui.tab == "base" and Buildings.open()
	marks.selected = ui.selected
	world.highlight(ui.selected if ui.tab == "base" and Buildings.open() else "")
	var id := ui.preview_id()
	world.preview(id, Buildings.tier(id) + 1 if id != "" else 1, ui.selected)


## A build started or finished.
func _on_building_changed(_id: String, _tier: int) -> void:
	refresh()


func _standalone() -> void:
	HUD.set_mode("")
	if not GameState.has_arg("--camera-tier"):
		GameState.camera_tier = 4
	if GameState.has_arg("--base-locked"):
		Economy.from_dict({"iron": 140})
	else:
		Economy.earn({"iron": 140, "ice": 45, "lumenite": 22, "areite": 2})
	if not GameState.has_arg("--base-intro"):
		StoryDirector.set_flag(INTRO_SEEN)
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
	show_tab(GameState.arg_value("--base-tab", "base"))
	if choice != "":
		refresh()
		select(choice)
	if GameState.has_arg("--base-menu"):
		ui.open_menu()
		var pick_at := GameState.arg_value("--base-choose")
		if pick_at != "":
			ui.choose(int(pick_at))
