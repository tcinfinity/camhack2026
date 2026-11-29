extends "res://tests/TestCase.gd"
## The way into the final fight in normal play (#232): the globe offers it, Main
## takes it through the loadout and the fight, and ends it in the epilogue or the
## lost-craft page. The fight itself is faked: its result is given.

const Kit := preload("res://bosses/silence/SilenceKit.gd")

var _main: Node
var _demo := false


func before() -> void:
	_demo = GameState.demo_mode
	GameState.demo_mode = false
	SaveGame.new_game()
	GameState.results = {}


func after() -> void:
	if _main != null:
		_main.queue_free()
		_main = null
		await tree.process_frame
	Cutscene.skip_all()
	await tree.process_frame
	GameState.demo_mode = _demo
	SaveGame.new_game()
	GameState.results = {}
	Link.reset(0.0)
	HUD.clear()
	HUD.set_mode("")


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## The story at chapter `n`, with everything the fight asks for if `ready`.
func _story(n: int, ready := true) -> void:
	StoryDirector.set_flag("landed")
	GameState.chapter = n
	for c: Dictionary in StoryDirector.chapters():
		for id: Variant in [c.get("cutscene", "")] + c.get("beats", []).map(
				func(b: Dictionary) -> String: return b["cutscene"]):
			if id != "epilogue":
				GameState.story["seen_cutscene_" + str(id)] = true
	if ready:
		Kit.grant()


## Main at the hub with the story at chapter `n` (set after the splash, which
## resets the Solkin's trust). `then` runs before the hub opens.
func _hub(n: int, ready := true, then := Callable()) -> void:
	_main = load("res://Main.tscn").instantiate()
	tree.root.add_child(_main)
	await _frames(3)
	_story(n, ready)
	if then.is_valid():
		then.call()
	_main._change("globe")
	_main.transition.finish()
	await _frames(3)


func _globe() -> Globe:
	return _main.screen() as Globe


func _button(name: String) -> Button:
	return _globe().find_child(name, true, false) as Button


## Through the globe and the briefing to the loadout.
func _to_loadout() -> void:
	_button("Silence").pressed.emit()
	await _frames(2)
	_globe().briefing.engage_button.pressed.emit()
	await _frames(3)


## ... and on into the arena.
func _to_fight() -> void:
	await _to_loadout()
	_main.screen().confirm()
	await _frames(3)


## The arena reports this result.
func _end_fight(won: bool, reason: String) -> void:
	_main.mission().finish({"kind": "silence", "won": won, "reason": reason, "hits": 1, "time": 200.0})
	await _frames(3)


func test_the_globe_offers_nothing_before_the_end_of_the_story() -> void:
	await _hub(5)
	check(_button("Silence") == null, "no entry yet")
	check(not _globe().silence_on_globe(), "no site")


func test_chapter_6_reads_the_checklist_but_cannot_engage() -> void:
	await _hub(6, false)
	check(not _globe().silence_on_globe(), "the site waits for the final chapter")
	_button("Silence").pressed.emit()
	await _frames(2)
	check(_globe().briefing.engage_button.disabled, "not before chapter 7")


func test_chapter_7_puts_the_site_on_the_globe() -> void:
	await _hub(7)
	check(_globe().silence_on_globe(), "the volcanic site")
	check(_button("Silence") != null, "and its button")


func test_an_unready_player_sees_what_is_missing() -> void:
	await _hub(7, false)
	_button("Silence").pressed.emit()
	await _frames(2)
	check(_globe().briefing.engage_button.disabled, "not ready")
	_globe().briefing.back.emit()
	await _frames(2)
	check(_globe().briefing == null, "back to the globe")
	check_eq(_main.step, "globe")


func test_never_in_the_demo() -> void:
	_story(7)
	GameState.demo_mode = true
	var globe: Globe = load("res://scenes/Globe.tscn").instantiate()
	tree.root.add_child(globe)
	check(globe.find_child("Silence", true, false) == null)
	check(not globe.silence_on_globe())
	globe.free()


func test_ready_goes_loadout_then_the_fight() -> void:
	await _hub(7)
	await _to_loadout()
	check_eq(_main.step, "loadout")
	_main.screen().confirm()
	await _frames(3)
	check_eq(_main.step, "silence")
	check_eq(_main.mission().scene_file_path, "res://bosses/silence/SilenceArena.tscn")
	check(not RunState.active, "not a prospecting run")


func test_back_from_the_loadout_returns_to_the_hub() -> void:
	await _hub(7)
	await _to_loadout()
	_main.screen().back.emit()
	await _frames(3)
	check_eq(_main.step, "globe")


func test_taking_the_lance_off_at_the_loadout_goes_back_to_the_list() -> void:
	await _hub(7)
	await _to_loadout()
	Loadout.toggle_module("tachyon_lance")
	_main.screen().confirm()
	await _frames(3)
	check_eq(_main.step, "globe", "no fight without it")
	check(_globe().briefing != null, "the list says why")


## A lost rover takes its modules: the loadout is where they go back on.
func test_only_modules_to_fit_still_leads_to_the_loadout() -> void:
	await _hub(7, true, Loadout.on_craft_lost)
	_button("Silence").pressed.emit()
	await _frames(2)
	check(not _globe().briefing.engage_button.disabled, "fit out")
	_globe().briefing.engage_button.pressed.emit()
	await _frames(3)
	check_eq(_main.step, "loadout")


func test_a_win_ends_in_the_epilogue_then_the_hub() -> void:
	await _hub(7)
	await _to_fight()
	Bosses.defeated("silence")   # as the arena does before it finishes
	await _end_fight(true, "core_destroyed")
	check_eq(_main.step, "epilogue")
	check(Cutscene.is_playing(), "the cutscene is up")
	check(GameState.story.get("game_complete", false), "marked complete")
	_main.skip()
	await _frames(5)
	check_eq(_main.step, "globe", "then the hub")
	check(StoryDirector.flag("seen_cutscene_epilogue"), "seen")
	check(_button("Silence") == null, "nothing left to fight")
	check_eq(StoryDirector.next_goal(), "", "no next goal")
	check_eq(SaveGame.slot_info(SaveGame.AUTO_SLOT).get("story", {}).get("game_complete"), true, "saved")


func test_a_wreck_shows_the_lost_craft_page_and_can_be_retried() -> void:
	await _hub(7)
	await _to_fight()
	Loadout.on_craft_lost()   # as the arena does on a wreck
	await _end_fight(false, "wrecked")
	check_eq(_main.step, "results:silence")
	var page := _main.screen() as ResultsScreen
	check(page != null and page.wreck != null, "the rover-lost page")
	page.proceed()
	await _frames(3)
	check_eq(_main.step, "globe")
	check(not GameState.story.get("game_complete", false))
	check(_button("Silence") != null, "still there to try again")


## The rover drove home: nothing was lost, so no lost-craft page.
func test_running_out_of_missiles_returns_to_the_hub() -> void:
	await _hub(7)
	await _to_fight()
	await _end_fight(false, "out_of_missiles")
	check_eq(_main.step, "globe")
	check(_button("Silence") != null)
