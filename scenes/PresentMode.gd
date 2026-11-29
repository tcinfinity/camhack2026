extends Node
## --present: the live 3 minute pitch, played by a person. From the title screen:
## New Game -> the whole launch from the pad (ENTER skips the ascent) -> a taught prospecting
## run -> a taught deep dig, driven by hand ->
## the Echo chase -> the rover's haul -> the base hub, to click around ->
## The Silence, the whole fight, which plays itself -> "To be continued" -> the
## end card. The demo variant of each but the last (--present implies
## demo_mode), a one-line title card where a jump needs one, and nothing else
## between. The fight has no time limit and cannot end the pitch: its autopilot
## starts again if it ever loses.
##
## Keys: TAB (or F1, Shift+Enter) skips, anywhere and at any moment;
## Shift+TAB goes back one section. The launch is two steps: TAB on the way up
## jumps to the asteroid field, and Shift+TAB there goes back to the pad. Nothing dead-ends: a lost mission moves on.
## Every section starts from a new game in scratch saves, so a section can be
## repeated and the player's slots are never written.
##
## Run: tools/present.sh   (flags: --windowed; --autoplay [--soak] rehearses it
## and prints the section timings)

signal section_changed(id: String)

const PRESENT_STEPS: Array[String] = ["splash", "launch", "run", "dig", "chase", "home", "hub",
		"silence", 		"tbc", "end"]
## The title card that opens a section; the others start at once.
const TITLES := {"run": "MARS · SURFACE RUN", "dig": "DEEP DIG · DEEP CANYON",
	"chase": "SOMETHING IS FOLLOWING",
	"home": "BACK AT BASE", "hub": "THE BASE",
	"silence": "THE SILENCE"}
const SCENES := {
	"launch": "res://missions/launch/Launch.tscn",
	"run": "res://missions/run/Run.tscn",
	"dig": "res://missions/dig/Dig.tscn",
	"chase": "res://missions/chase/Chase.tscn",
	"silence": "res://bosses/silence/SilenceArena.tscn",
}
const RESULTS := "res://scenes/Results.tscn"
const ChaseWarm := preload("res://missions/chase/ChaseWarm.gd")
const TITLE_S := 0.9  # Timothy: the cards between sections ran too long
## Frames the arena draws behind its card before it is shown: the first ones
## are where the shaders compile.
const WARM_FRAMES := 4
const SITE := "deep_canyon"
## Shown when the run was skipped or lost, so the haul page is never empty.
const STOCK_HAUL := {"kind": "prospect", "site_id": SITE, "distance": 430.0, "banked": 4,
	"tutorial": true}
const PresentCoach := preload("res://scenes/PresentCoach.gd")
## The run's road: a real prospecting run whose chunks bring each lesson in
## turn, two uplink pads, about 80 s before RETURN.
const RUN_CHUNKS := ["start", "one_rock", "lava", "flat_patches", "pad", "rockfall", "weave",
	"one_rock", "lava", "gate", "pad", "gauntlet"]
const RUN_RETURN_AFTER_M := 860.0
const GLOBE := "res://scenes/Globe.tscn"
## The hub as a few hours' play would leave it, with things left to build on
## stage: the Optics Lab (Camera Mk II to IV), the Return Launcher, the Defence
## Grid and the Comms Array's tiers.
const HUB_BUILDINGS := {"command_hab": 2, "comms_array": 1, "workshop": 2,
	"refinery": 1, "water_plant": 1, "sensor_mast": 1, "armoury": 1}
const HUB_STOCK := 999   # of everything, so nothing is out of reach
## Every story and Earth-shipment gate, open: nothing clicked says locked.
const HUB_FLAGS: Array[String] = ["landed", "dig_done", "base_intro_seen", "unlocked_armoury",
	"unlocked_greenhouse", "unlocked_sensor_mast_t2", "unlocked_earth_missiles",
	"precision_optics", "relay_satellite"]
const CameraNotes := preload("res://hud/Notifications.gd")
const HUB_PAGES: Array[String] = ["base", "globe", "upgrades"]
const HUB_PAGE_S := 5.0   # each, under --autoplay
const SilenceKit := preload("res://bosses/silence/SilenceKit.gd")
## Volley seeds the autopilot is tested to win with; a lost fight takes the next.
const SILENCE_SEEDS: Array[int] = [7, 1, 23, 41]

var _at := -1
var _mission: Mission = null
var _screen: Control = null
var _title_left := 0.0
var _haul := {}
var _layer := CanvasLayer.new()
var _hint: Label
var _generation := 0   # bumps on every move, so a late signal cannot move twice
var _section_s := 0.0
var _sub := ""   # the launch's step: "pad" | "field"
var _total_s := 0.0
var _tbc_left := 0.0
var _losses := 0
var _autoplay := false
var _hub_s := 0.0
var _hub_quality := -1   # the presenter's own, while the hub holds it down
var _lifted := false   # the dig's rover has been sent home
var _warm_frames := -1   # the arena behind its card: frames drawn; -1 = none
var _card_frames := 0
var _loading := false    # the arena asked for on a thread
var _demo := true   # demo_mode, off only while the hub is up


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keys work in every pause
	_autoplay = GameState.has_arg("--autoplay")
	_demo = GameState.demo_mode
	_layer.layer = 20
	_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_layer)
	_add_hint()
	Debug.skip_mission.connect(_on_skip)
	Buildings.building_changed.connect(_on_building_changed)
	if DisplayServer.get_name() != "headless" and not GameState.has_arg("--windowed") \
			and not GameState.has_arg("--capture"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_go.call_deferred(maxi(PRESENT_STEPS.find(GameState.arg_value("--section")), 0))


func _exit_tree() -> void:
	GameState.demo_mode = _demo
	Debug.skip_mission.disconnect(_on_skip)
	Buildings.building_changed.disconnect(_on_building_changed)
	_restore_graphics()
	_take_arena()   # a request left hanging leaks at quit
	Link.auto_step = true


func section() -> String:
	return PRESENT_STEPS[_at] if _at >= 0 else ""


func on_title() -> bool:
	return _title_left > 0.0


func mission() -> Mission:
	return _mission


func screen() -> Control:
	return _screen


## The Esc menu's main menu: back to the pitch's own title.
func to_title() -> void:
	_go(0)


## Before any GUI or teach overlay sees it: Tab is also focus-next.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or (key.keycode != KEY_TAB and key.physical_keycode != KEY_TAB):
		return
	get_viewport().set_input_as_handled()
	if not key.pressed or key.echo:
		return
	if key.shift_pressed:
		if _at >= 0:   # from the asteroid field, back to the pad first
			_go(_at if _in_field() else maxi(_at - 1, 0))
	else:
		Debug.skip()   # as F1: anything else holding the game closes on it too


func _on_skip() -> void:
	_skip.call_deferred(_generation)


## A title card gives way to its section; anything else to the next section.
func _skip(generation: int) -> void:
	if generation != _generation or _at < 0 or section() == "end":
		return
	_release()
	if on_title():
		_open()
	elif section() == "launch" and _mission != null and _mission.in_prologue():
		_mission.skip_to_field()
	elif _mission != null:
		_mission.finish({"skipped": true})
	else:
		_go(_at + 1)


func _in_field() -> bool:
	return section() == "launch" and _mission != null and not _mission.in_prologue()


## Closes whatever is holding the game: settings, a cutscene, a teach beat.
func _release() -> void:
	Controls.settings_menu.close()
	Cutscene.skip_all()
	get_tree().paused = false


func _go(index: int) -> void:
	_release()
	_report()
	_clear()
	_at = mini(index, PRESENT_STEPS.size() - 1)
	var id := section()
	SaveGame.new_game()
	GameState.reset()
	section_changed.emit(id)
	_hint.visible = id != "end"   # nothing left to skip
	_losses = 0
	_sub = "pad" if id == "launch" else ""
	if TITLES.has(id):
		_show_title(TITLES[id])
	else:
		_open()


func _clear() -> void:
	GameState.demo_mode = _demo
	_restore_graphics()
	_generation += 1
	_title_left = 0.0
	if _warm_frames >= 0:
		_warm_frames = -1
		Link.auto_step = true
	if _mission != null:
		# out of the tree now, so its _exit_tree runs before the next _ready
		remove_child(_mission)
		_mission.queue_free()
		_mission = null
	if _screen != null:
		_layer.remove_child(_screen)
		_screen.queue_free()
		_screen = null
	if RunState.active:
		RunState.finish("returned")
	get_tree().paused = false
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")
	Audio.stop_voice()
	Audio.music("menu")


func _show_title(text: String) -> void:
	_title_left = TITLE_S
	_card_frames = 0
	_show_card(text)


func _show_card(text: String) -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := HudStyle.text(text, 54, HudStyle.TEXT, "title")
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	black.add_child(title)
	_set_screen(black)


func _set_screen(screen_now: Control) -> void:
	_screen = screen_now
	_layer.add_child(screen_now)


## The section itself, after its title card.
func _open() -> void:
	_title_left = 0.0
	if _screen != null:
		_layer.remove_child(_screen)
		_screen.queue_free()
		_screen = null
	match section():
		"splash":
			_show_splash()
		"home":
			_show_haul()
		"hub":
			_show_hub()
		"tbc":
			_show_to_be_continued()
		"end":
			_show_end()
		"silence":
			if _warm_frames < 0:
				_start_mission("silence")
			else:
				_reveal_silence()
		_:
			_start_mission(section())


func _start_mission(id: String) -> void:
	if id == "run":
		if not has_node("ChaseWarm"):
			add_child(ChaseWarm.new())   # off the chase's first frame
		_fit_out()
		RunState.begin("prospect", SITE, int(Loadout.stats().get("cargo", 8)))
	var scene: PackedScene = _take_arena() if id == "silence" else null
	if scene == null:
		scene = load(SCENES[id])
	_mission = scene.instantiate()
	_mission.process_mode = Node.PROCESS_MODE_PAUSABLE
	_lifted = false
	if id == "dig":
		_mission.set_meta("teach", true)
	if id == "silence":
		SilenceKit.grant()   # before the arena reads the loadout and the missiles
		_mission.set_meta("silence_seed", SILENCE_SEEDS[_losses % SILENCE_SEEDS.size()])
		_mission.autoplay = true
		if _warm_frames >= 0:
			_mission.set_meta("warming", true)
	if id == "run":
		_mission.set_meta("chunks", RUN_CHUNKS)
		_mission.set_meta("return_after_m", RUN_RETURN_AFTER_M)
		_mission.add_child(PresentCoach.new(_mission))
	_mission.finished.connect(_on_finished.bind(id, _generation), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	add_child(_mission)
	if id == "silence":
		_mission.set_process_unhandled_input(false)   # the autopilot alone drives
		if _warm_frames >= 0:
			_mission.warm_up()
	if _autoplay and id in ["launch", "run"]:
		var pilot := DemoPilot.new()
		pilot.mission = _mission
		pilot.kind = id
		_mission.add_child(pilot)


## Asked for during the hub, so the fight does not wait for the disk.
func _request_arena() -> void:
	if not _loading:
		_loading = ResourceLoader.load_threaded_request(SCENES["silence"]) == OK


## The scene asked for (waiting for it if need be), or null if none was.
func _take_arena() -> PackedScene:
	if not _loading:
		return null
	_loading = false
	return ResourceLoader.load_threaded_get(SCENES["silence"]) as PackedScene


## The arena, built behind the title card with Link's clock held.
func _warm_silence() -> void:
	Link.auto_step = false
	_warm_frames = 0
	_start_mission("silence")


## The card goes and the fight, its clock and its music start.
func _reveal_silence() -> void:
	_warm_frames = -1
	Link.auto_step = true
	_mission.begin()


## The run's rover: armed, roomy and tough enough for a first drive.
func _fit_out() -> void:
	GameState.buildings["armoury"] = 1
	StoryDirector.set_flag("unlocked_armoury")
	Loadout.restore_garage({"chassis": ["pathfinder"], "modules": ["rover_cannon"]})
	Loadout.from_dict({"chassis": "pathfinder", "modules": ["rover_cannon"]})


## The real hub, stocked, opening on BASE. Its tabs work; a launch, the chase or
## the fight asked for from it goes nowhere.
func _show_hub() -> void:
	GameState.demo_mode = false   # the demo hides the goal card
	_stock_hub()
	_hub_s = 0.0
	var hub: Globe = load(GLOBE).instantiate()
	_set_screen(hub)
	hub.tabs.button("loadout").hide()
	hub.show_page("base")
	_request_arena()


func _stock_hub() -> void:
	for id: String in HUB_BUILDINGS:
		GameState.buildings[id] = HUB_BUILDINGS[id]
	var stores := {}
	for r: String in Economy.RESOURCES:
		stores[r] = HUB_STOCK
	Economy.earn(stores)
	GameState.echo_shards = HUB_STOCK
	GameState.water = HUB_STOCK
	GameState.propellant = HUB_STOCK
	_hub_quality = GraphicsSettings.current.quality
	_set_hub_camera(1)
	GameState.chapter = 4
	for flag: String in HUB_FLAGS:
		StoryDirector.set_flag(flag)
	GameState.story["surface_runs"] = 3
	GameState.story["deposits"] = ["deep_canyon"]
	GameState.set_site_state("deep_canyon", "explored")
	GameState.set_site_explored("deep_canyon", 0.7)
	GameState.set_site_state("plains_of_dust", "available")
	GameState.set_site_state("ash_ridge", "available")
	SiteRegistry.from_dict({"polar_rim": {"found": true, "progress_m": 2000.0, "target_m": 5000.0}})


## The hub's camera, Mk I to IV. A graphics setting draws feeds at some least
## tier (High: Mk III), which would hide the first upgrades, so while the hub is
## up it is held no higher than the camera. Never saved; _restore_graphics().
func _set_hub_camera(tier: int) -> void:
	GraphicsSettings.current.quality = mini(tier - 1, _hub_quality)
	GameState.camera_tier = tier


## The Optics Lab built or upgraded on stage: the picture sharpens at once.
func _on_building_changed(id: String, tier: int) -> void:
	if section() != "hub" or id != "optics_lab" or not _screen is Globe:
		return
	_set_hub_camera(tier + 1)
	var camera: Dictionary = Tuning.CAMERA_TIERS[GameState.camera_tier - 1]
	var notes := CameraNotes.new()   # the HUD's own are hidden in the hub
	_screen.add_child(notes)
	notes.set_left(true)   # the goal card has the right
	notes.add("CAM %s" % camera["name"], "info", 2.5, camera["label"])


func _restore_graphics() -> void:
	if _hub_quality >= 0:
		GraphicsSettings.current.quality = _hub_quality
		_hub_quality = -1


## The game's own title screen: New Game (SPACE) goes on to the pad. It presses
## itself under --autoplay.
func _show_splash() -> void:
	var splash: Splash = load("res://scenes/Splash.tscn").instantiate()
	splash.new_game.connect(_skip.bind(_generation), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	_set_screen(splash)


## Won, lost or skipped, the pitch moves on.
func _on_finished(result: Dictionary, id: String, generation: int) -> void:
	if generation != _generation:
		return
	if id == "silence" and not result.get("skipped", false):
		if _autoplay:
			print("PRESENT silence fight %.1f s, %s" % [result.get("time", 0.0), result.get("reason", "")])
		if not result.get("won", false):
			_restart_fight()
			return
	if id == "dig" and _autoplay and not result.get("skipped", false):
		print("PRESENT dig %s, ore %d %s" % [result.get("reason", ""), result.get("ore", 0),
				result.get("resources", {})])
	if id == "run":
		if _autoplay and not result.get("skipped", false):
			print("PRESENT run %s, %.0f m, banked %d, pads %d" % [result.get("reason", ""),
					result.get("distance", 0.0), result.get("banked", 0), result.get("pad_banks", 0)])
		_haul = result if int(result.get("banked", 0)) > 0 else {}
	_go(_at + 1)


## A lost fight starts again at once, with no card and no word of it.
func _restart_fight() -> void:
	_losses += 1
	_generation += 1
	remove_child(_mission)
	_mission.queue_free()
	_mission = null
	Link.reset(0.0)
	HUD.clear()
	Audio.stop_voice()
	SaveGame.new_game()
	GameState.reset()
	_start_mission("silence")


func _show_to_be_continued() -> void:
	_tbc_left = Tuning.SILENCE_DEMO_CARD_S
	Audio.sfx("powerup")
	_show_card(StoryText.text("titles", "to_be_continued"))


## The run's rover back home, its hold sieved into the store.
func _show_haul() -> void:
	var haul: Dictionary = (STOCK_HAUL if _haul.is_empty() else _haul).duplicate()
	haul.merge({"reason": "returned", "lost": 0}, true)
	var page: ResultsScreen = load(RESULTS).instantiate()
	page.result = haul
	page.done.connect(_skip.bind(_generation), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	_set_screen(page)


func _show_end() -> void:
	var main: Node = load("res://Main.gd").new()
	var card: Control = main._end_card()   # the demo's: title and closing lines
	main.free()
	_set_screen(card)
	for child in card.get_children():
		if child is SkipHint:
			child.hide()   # the pitch ends here
	_report()
	if _autoplay:
		print("PRESENT total %.1f s" % _total_s)
		if GameState.has_arg("--soak"):
			get_tree().quit.call_deferred(0)


func _process(delta: float) -> void:
	_section_s += delta
	if _sub == "pad" and _in_field():
		_report()
		_sub = "field"
	if on_title() and not get_tree().paused:
		_tick_title(delta)
	elif section() == "dig" and _mission != null and not _autoplay and not get_tree().paused:
		_watch_dig()
	elif section() == "hub" and _autoplay and _screen is Globe:
		_turn_hub(delta)
	elif section() == "tbc" and _screen != null and not get_tree().paused:
		_tbc_left -= delta
		if _tbc_left <= 0.0:
			_go(_at + 1)


## A card goes when its time is up. The Silence's also builds the arena behind
## itself (once the card is on screen) and stays until that has been drawn.
func _tick_title(delta: float) -> void:
	_title_left -= delta
	if section() == "silence":
		_card_frames += 1
		if _warm_frames < 0 and _card_frames >= 2:
			_warm_silence()
		elif _warm_frames >= 0:
			_warm_frames += 1
		if _warm_frames < WARM_FRAMES:
			_title_left = maxf(_title_left, 0.001)
			return
	if _title_left <= 0.0:
		_open()


## Back at the shaft with ore is the end of the dig: the rover is lifted home,
## whether or not the presenter presses R. (The autoplay pilot lifts itself.)
func _watch_dig() -> void:
	var dig: DigState = _mission.world()
	if not _lifted and dig.cargo_total() > 0 and dig.at_shaft() and not dig.busy():
		_lifted = true
		_mission.send("lift", 0)


## --autoplay: the hub shows itself, page by page.
func _turn_hub(delta: float) -> void:
	_hub_s += delta
	var page := int(_hub_s / HUB_PAGE_S)
	if page >= HUB_PAGES.size():
		_go(_at + 1)
	else:
		(_screen as Globe).show_page(HUB_PAGES[page])


## One line per section as it ends (--autoplay).
func _report() -> void:
	if _at >= 0 and section() != "end" and _section_s > 0.0:
		_total_s += _section_s
		if _autoplay:
			var name_now := section() if _sub == "" else "%s:%s" % [section(), _sub]
			print("PRESENT section %-13s %6.1f s" % [name_now, _section_s])
	_section_s = 0.0


func _add_hint() -> void:
	var over := CanvasLayer.new()
	over.layer = 110   # over missions, cards and cutscenes; under Settings
	add_child(over)
	_hint = HudStyle.text("TAB  SKIP", 13, HudStyle.TEXT_DIM, "caps_bold")
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_right = -HudStyle.INSET
	_hint.offset_left = -HudStyle.INSET
	_hint.offset_bottom = -10.0
	_hint.offset_top = -10.0
	over.add_child(_hint)
