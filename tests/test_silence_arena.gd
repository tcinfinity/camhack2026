extends "res://tests/TestCase.gd"
## The final arena (CB-005) plays to a win by itself with the dev kit, and a
## defeat is remembered and costs the rover.

const SCENE := preload("res://bosses/silence/SilenceArena.tscn")
const Kit := preload("res://bosses/silence/SilenceKit.gd")
const DT := 1.0 / 60.0
const LIMIT_S := 300.0

var arena: Mission
var results: Array[Dictionary] = []


func before() -> void:
	Link.auto_step = false
	SaveGame.new_game()
	Kit.grant()
	results = []


func after() -> void:
	if is_instance_valid(arena):
		arena.free()
	SaveGame.new_game()
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true


func _open(scripted: bool) -> void:
	arena = SCENE.instantiate()
	arena.autoplay = scripted
	tree.root.add_child(arena)
	arena.set_physics_process(false)  # stepped by hand
	arena.set_process(false)
	arena.finished.connect(func(r: Dictionary) -> void: results.append(r))


func _play_out() -> void:
	var t := 0.0
	while results.is_empty() and t < LIMIT_S:
		Link.advance(DT)
		arena._physics_process(DT)
		arena._process(DT)
		t += DT


func test_the_scripted_fight_is_won() -> void:
	_open(true)
	_play_out()
	check_eq(results.size(), 1, "finished")
	check_eq(results[0].get("won"), true, str(results[0]))
	check(StoryDirector.flag("silence_defeated"), "story told")
	check(Shipments.missiles() < Kit.MISSILES, "missiles were spent")


func test_a_defeat_is_counted_and_loses_the_rover() -> void:
	_open(false)
	arena.fight.rover.hull = 1
	arena.fight.rover.shield = false
	arena.fight.hazards.turret = false
	_play_out()
	check_eq(results.size(), 1, "finished")
	check_eq(results[0].get("reason"), "wrecked")
	check_eq(int(GameState.story.get("silence_attempts", 0)), 1)
	check_eq(Loadout.chassis, Loadout.FREE_CHASSIS, "the rover is lost")


func test_an_earth_missile_shakes_the_screen() -> void:
	_open(false)
	var shake := WeaponShake.of(arena._feed.world)
	shake.auto_step = false
	check_eq(shake._shake.strength, 0.0, "still")
	arena._on_event({"type": "node", "hit": true, "lane": 1, "left": 3})
	check(shake._shake.strength > 0.0, "shaken")


func test_the_fight_has_the_battle_track_until_it_is_over() -> void:
	Audio.music("menu", 0.0)
	_open(true)
	check_eq(Audio.music_track(), "final_boss", "in the fight")
	_play_out()
	check_eq(Audio.music_track(), "run", "won: back to the soundtrack")
	Audio.music("", 0.0)
