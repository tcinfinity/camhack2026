extends "res://tests/TestCase.gd"
## The Mirror arena (CB-003 §6.2) plays to the end by itself: led shots at the
## marked figure bring it down and the dead zone clears, with a live and with a
## delayed feed.

const SCENE := preload("res://bosses/MirrorArena.tscn")
const Ghost := preload("res://bosses/Ghost.gd")
const DT := 1.0 / 60.0
const LIMIT_S := 180.0

var arena: Node


func before() -> void:
	Link.auto_step = false
	SaveGame.new_game()
	GameState.solkin_trust = 2


func after() -> void:
	if is_instance_valid(arena):
		arena.free()
	Tuning.FEED_DELAY = 0.0
	SaveGame.new_game()
	HUD.clear()
	HUD.set_mode("")
	Link.reset(0.0)
	Link.auto_step = true


func _open() -> void:
	arena = SCENE.instantiate()
	arena.autoplay = true
	tree.root.add_child(arena)
	arena.set_physics_process(false)  # stepped by hand
	arena.set_process(false)


func _play_out() -> float:
	var t := 0.0
	while arena.outcome.is_empty() and t < LIMIT_S:
		Link.advance(DT)
		arena._physics_process(DT)
		arena._process(DT)
		t += DT
	return t


func test_autoplay_beats_the_mirror_and_the_link_returns() -> void:
	for f: float in [0.0, 1.4]:
		SaveGame.new_game()
		GameState.solkin_trust = 2
		Tuning.FEED_DELAY = f
		Bosses.open_dead_zone("mirror")
		_open()
		var took := _play_out()
		check_eq(arena.outcome, {"won": true}, "won after %.0f s, f=%.1f" % [took, f])
		check(not SiteRegistry.telemetry_lost("deep_canyon"), "dead zone cleared")
		check(StoryDirector.flag("mirror_defeated"), "story told")
		if f == 0.0:
			arena.free()


func test_a_wrecked_rover_loses_the_fight() -> void:
	_open()
	arena.autoplay = false
	arena.rover.hull = 1
	arena.rover.damage()
	Link.advance(DT)
	arena._physics_process(DT)
	check_eq(arena.outcome, {"won": false})


# Review #173, latent: the arena forces Mk III for the fight only
func test_the_arena_gives_the_players_camera_back() -> void:
	GameState.camera_tier = 1
	_open()
	arena.free()
	check_eq(GameState.camera_tier, 1)


func test_copies_carry_mk1_artefacts_unless_the_camera_is_mk1() -> void:
	_open()
	GameState.camera_tier = 4
	arena._process(DT)
	check(not Ghost.is_applied(arena._figures[0]), "the real one is clean")
	check(Ghost.is_applied(arena._figures[1]), "the copy is not")
	GameState.camera_tier = 1
	arena._process(DT)
	check(not Ghost.is_applied(arena._figures[1]), "Mk I cannot tell them apart")
